import SwiftUI
import UniformTypeIdentifiers

struct JSONBackup: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
struct BackupView: View {
    @EnvironmentObject var store: RPGStore
    @State private var importing = false
    @State private var exporting = false
    @State private var document = JSONBackup()
    @State private var pending: Data?
    @State private var includeAllowance = false
    var body: some View {
        Form {
            Section {
                if store.state.finances != nil {
                    Toggle("Include allowance and spending", isOn: $includeAllowance)
                }
                Button("Export backup", systemImage: "square.and.arrow.up") {
                    do {
                        document = JSONBackup(data: try Backup.export(store.state, includeAllowance: includeAllowance))
                        exporting = true
                    }
                    catch { store.error = error.localizedDescription }
                }
                Button("Import backup", systemImage: "square.and.arrow.down") { importing = true }
                Button("Export original save") {
                    do { document = JSONBackup(data: try store.originalData()); exporting = true }
                    catch { store.error = error.localizedDescription }
                }
            } footer: { Text("Backups contain dollar amounts in plain text. Turn on the allowance option to restore this month’s finances. Export original save always includes everything. Assets, practices, training quests, character quests, rewards, maintenance and healing quests are iPhone-only. The web app may drop these on re-export. Import replaces current progress after keeping a local copy.") }
        }
        .rpgPage()
        .navigationTitle("Backups")
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "quest-backup") { result in
            if case .failure(let error) = result { store.error = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                _ = try Backup.decode(data)
                pending = data
            } catch { store.error = "Import failed: " + error.localizedDescription }
        }
        .alert("Replace current progress?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            Button("Import", role: .destructive) { if let data = pending { store.importBackup(data) }; pending = nil }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: { Text("Your previous save will be retained locally before import.") }
    }
}
struct SoundView: View {
    @EnvironmentObject var store: RPGStore
    @State private var importing = false
    var body: some View {
        Form {
            Section {
                Button("Choose recording") { importing = true }
                Button("Preview sound") { store.playSound() }
                Button("Restore default", role: .destructive) { store.clearSound() }
            } footer: { Text("Choose an M4A, MP3 or WAV file up to 10 MB. Recordings stay on this device.") }
        }
        .rpgPage()
        .navigationTitle("Completion sound")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                store.saveSound(try Data(contentsOf: url))
            } catch { store.error = error.localizedDescription }
        }
    }
}

struct CatalogEntry: Decodable {
    var id: String?
    var aliases: [String]
    var match: String
    var unit: String
    var checkedOn: String?
    var date: String?
    var cents: Int?
    var observations: [Observation]?
    struct Observation: Decodable { var cents: Int }
    var price: ShoppingPrice {
        if let observations, !observations.isEmpty {
            let average = Int((Double(observations.reduce(0) { $0 + $1.cents }) / Double(observations.count)).rounded())
            return ShoppingPrice(source: "retail-catalog", cents: average, date: checkedOn, unit: unit, match: match, samples: observations.count, catalogId: id)
        }
        return ShoppingPrice(source: "bls", cents: cents ?? 0, date: date, unit: unit, match: match)
    }
}
enum PriceCatalog {
    struct Catalog: Decodable { var retail: [CatalogEntry], staples: [CatalogEntry] }
    static let entries: [CatalogEntry] = {
        guard let url = Bundle.main.url(forResource: "shoppingPriceCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url), let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else { return [] }
        return catalog.retail + catalog.staples
    }()
    static func exact(_ query: String) -> ShoppingPrice? {
        let q = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return entries.first { $0.aliases.contains(q) }?.price
    }
    static func search(_ query: String) -> [CatalogEntry] {
        let q = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return [] }
        return Array(entries.filter { entry in
            ([entry.match] + entry.aliases).contains { $0.lowercased().contains(q) }
        }.prefix(5))
    }
}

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
    var body: some View {
        Form {
            Section {
                Button("Export backup", systemImage: "square.and.arrow.up") {
                    do { document = JSONBackup(data: try Backup.encode(store.state)); exporting = true }
                    catch { store.error = error.localizedDescription }
                }
                Button("Import backup", systemImage: "square.and.arrow.down") { importing = true }
                Button("Export original save") {
                    do { document = JSONBackup(data: try store.originalData()); exporting = true }
                    catch { store.error = error.localizedDescription }
                }
            } footer: { Text("Healing quests are iPhone-only. The web app ignores them and drops them on re-export. Import replaces current progress after keeping a local copy.") }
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
struct ShoppingView: View {
    @EnvironmentObject var store: RPGStore
    @State private var name = ""
    @State private var editing: ShoppingItem?
    private var items: [ShoppingItem] { store.state.shoppingItems ?? [] }
    private func money(_ cents: Int) -> String { (Double(cents) / 100).formatted(.currency(code: "USD")) }
    private var spent: Int {
        items.filter { item in
            item.purchased && item.purchasedAt.map { Calendar.current.isDate(Rules.date($0), equalTo: Date(), toGranularity: .month) } == true
        }.reduce(0) { $0 + ($1.price?.cents ?? 0) }
    }
    var body: some View {
        List {
            Section("Shopping budget") {
                LabeledContent("Planned", value: money(items.filter { !$0.purchased }.reduce(0) { $0 + ($1.price?.cents ?? 0) }))
                LabeledContent("Purchased this month", value: money(spent))
                if let target = store.state.life?["shopping"] {
                    LabeledContent("Target", value: money(target))
                    if target > 0 {
                        ProgressView(value: Double(min(spent, target)), total: Double(target))
                            .tint(spent > target ? RPGTheme.damage : RPGTheme.gold)
                            .accessibilityLabel("Monthly spending")
                    }
                    LabeledContent(spent > target ? "Over target" : "Remaining", value: money(abs(target - spent)))
                } else { NavigationLink("Set shopping target") { StatsView(kind: .life) } }
            }
            .listRowBackground(RPGTheme.panel)
            Section("Add item") {
                TextField("Item name", text: $name)
                Button("Add item") { add(name, price: nil) }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                ForEach(Array(PriceCatalog.search(name).enumerated()), id: \.offset) { _, entry in
                    Button { add(entry.match, price: entry.price) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(entry.match).foregroundStyle(.primary)
                                Text(entry.unit).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(money(entry.price.cents))
                        }
                    }
                }
            }
            ForEach([false, true], id: \.self) { purchased in
                Section(purchased ? "Purchased" : "To buy") {
                    ForEach(items.filter { $0.purchased == purchased }.sorted { ($0.purchasedAt ?? 0) > ($1.purchasedAt ?? 0) }) { item in
                        HStack {
                            Button {
                                store.change { state in
                                    guard let i = state.shoppingItems?.firstIndex(where: { $0.id == item.id }) else { return }
                                    state.shoppingItems![i].purchased.toggle()
                                    state.shoppingItems![i].purchasedAt = purchased ? nil : Rules.millis()
                                }
                            } label: { Image(systemName: purchased ? "checkmark.circle.fill" : "circle").font(.title2) }.buttonStyle(.borderless)
                            Button { editing = item } label: {
                                VStack(alignment: .leading) {
                                    Text(item.name).foregroundStyle(.primary)
                                    if let date = item.purchasedAt { Text(Rules.date(date), format: .dateTime.month().day().hour().minute()).font(.caption).foregroundStyle(.secondary) }
                                }
                            }.buttonStyle(.borderless)
                            Spacer()
                            Button { editing = item } label: { Text(item.price.map { money($0.cents) } ?? "Set price") }.buttonStyle(.borderless)
                        }
                        .swipeActions {
                            Button("Delete", role: .destructive) { store.change { $0.shoppingItems?.removeAll { $0.id == item.id } } }
                            Button("Edit") { editing = item }.tint(.blue)
                        }
                    }
                }
            }
        }
        .rpgPage()
        .navigationTitle("Shopping list")
        .sheet(item: $editing) { ShoppingEditor(item: $0) }
    }
    private func add(_ raw: String, price: ShoppingPrice?) {
        let clean = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(90))
        guard !clean.isEmpty else { return }
        if store.change({ state in
            var items = state.shoppingItems ?? []
            items.append(ShoppingItem(name: clean, price: price ?? PriceCatalog.exact(clean)))
            state.shoppingItems = items
        }) { name = "" }
    }
}
struct ShoppingEditor: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.dismiss) var dismiss
    let item: ShoppingItem
    @State private var name: String
    @State private var amount: String
    @State private var date: Date
    init(item: ShoppingItem) {
        self.item = item
        _name = State(initialValue: item.name)
        _amount = State(initialValue: item.price.map { String(format: "%.2f", Double($0.cents) / 100) } ?? "")
        _date = State(initialValue: item.purchasedAt.map(Rules.date) ?? Date())
    }
    var body: some View {
        NavigationStack {
            Form {
                TextField("Item name", text: $name)
                TextField("Price in USD", text: $amount).keyboardType(.decimalPad)
                if item.purchased { DatePicker("Purchased at", selection: $date, in: ...Date()) }
                if let price = item.price, price.source != "manual" {
                    Text("Catalog estimate · \(price.match ?? "") · \(price.date ?? "")").font(.caption)
                }
            }
            .rpgPage()
            .navigationTitle("Edit item")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
        }
    }
    private func save() {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 90 else { store.error = "Enter a valid item name."; return }
        var price = item.price
        let initial = item.price.map { String(format: "%.2f", Double($0.cents) / 100) } ?? ""
        if amount != initial {
            if amount.isEmpty { price = nil }
            else if amount.range(of: #"^\d+(\.\d{1,2})?$"#, options: .regularExpression) != nil,
                    let value = Double(amount), value <= 999_999_999.99 {
                price = ShoppingPrice(cents: Int((value * 100).rounded()))
            } else { store.error = "Enter a nonnegative dollar amount with up to two decimals."; return }
        } else if clean != item.name { price = PriceCatalog.exact(clean) }
        if store.change({ state in
            guard let i = state.shoppingItems?.firstIndex(where: { $0.id == item.id }) else { return }
            state.shoppingItems![i].name = clean; state.shoppingItems![i].price = price
            if item.purchased { state.shoppingItems![i].purchasedAt = Rules.millis(date) }
        }) { dismiss() }
    }
}

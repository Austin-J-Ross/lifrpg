import SwiftUI
import PhotosUI
import LocalAuthentication
import ImageIO

private extension AssetCategory {
    var icon: String {
        switch self {
        case .house: "house.fill"
        case .vehicle: "car.fill"
        case .item: "shippingbox.fill"
        }
    }
}

enum AssetPhoto {
    static func thumbnail(_ data: Data) -> Data? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                       kCGImageSourceCreateThumbnailWithTransform: true,
                                       kCGImageSourceThumbnailMaxPixelSize: 720]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: thumb).jpegData(compressionQuality: 0.75)
    }
}

private struct AssetPicture: View {
    let asset: Asset
    let size: CGFloat

    var body: some View {
        Group {
            if let data = asset.photo, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: asset.category.icon).font(.system(size: size * 0.44))
                    .foregroundStyle(RPGTheme.gold)
            }
        }
        .frame(width: size, height: size).background(RPGTheme.slate)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(RPGTheme.line.opacity(0.6)))
        .accessibilityHidden(true)
    }
}

private struct AssetMeter: View {
    let stat: AssetStat
    let rating: Double
    let risk: Double

    private func tint(_ i: Int) -> Color {
        let t = min(Double(i) / 9, 1)
        let u = max(0, Double(i - 9) / 10)
        return Color(red: 0.94 - 0.3*t - 0.31*u, green: 0.35 + 0.51*t - 0.20*u, blue: 0.33 + 0.36*t + 0.31*u)
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text(stat.rawValue).font(.subheadline.weight(.medium))
                Spacer()
                if risk > 0.001 {
                    Text("\(risk.formatted(.number.precision(.fractionLength(0...2)))) at risk")
                        .font(.caption).foregroundStyle(RPGTheme.maintenance)
                }
                Text(rating.formatted(.number.precision(.fractionLength(0...2))) + "/20")
                    .font(.subheadline.bold().monospacedDigit())
            }
            Canvas { context, size in
                let gap: CGFloat = 3
                let side = max(1, min(18, (size.width - gap * 19) / 20))
                let step = side + (size.width - side * 20) / 19
                for i in 0..<20 {
                    let x = CGFloat(i) * step
                    let box = CGRect(x: x, y: 0, width: side, height: side)
                    let tile = Path(roundedRect: box, cornerRadius: 2)
                    context.fill(tile, with: .color(RPGTheme.slate))
                    let filled = CGFloat(min(1, max(0, rating - Double(i))))
                    guard filled > 0 else { continue }
                    var cell = context
                    cell.clip(to: tile)
                    cell.clip(to: Path(CGRect(x: x, y: 0, width: side * filled, height: side)))
                    cell.fill(tile, with: .color(tint(i)))
                    let safe = CGFloat(max(0, rating - risk - Double(i)))
                    guard safe < filled else { continue }
                    cell.clip(to: Path(CGRect(x: x + safe * side, y: 0, width: side, height: side)))
                    var stripes = Path()
                    for shift in stride(from: -side, to: side, by: 5) {
                        stripes.move(to: CGPoint(x: x + shift, y: side))
                        stripes.addLine(to: CGPoint(x: x + shift + side, y: 0))
                    }
                    cell.stroke(stripes, with: .color(.black.opacity(0.76)), lineWidth: 2.5)
                }
            }.frame(height: 18).accessibilityHidden(true)
        }.accessibilityElement(children: .combine)
    }
}

private struct AssetCard: View {
    @EnvironmentObject var store: RPGStore
    let asset: Asset
    var expanded = false

    var body: some View {
        let tasks = store.state.maintenance(for: asset.id)
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 13) {
                AssetPicture(asset: asset, size: expanded ? 92 : 56)
                VStack(alignment: .leading, spacing: 5) {
                    Text(asset.name).font(.headline)
                    Text([asset.category.rawValue, asset.parentID.flatMap { store.state.asset($0)?.name }]
                        .compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(RPGTheme.muted)
                }
                Spacer()
                if !expanded { Image(systemName: "chevron.right").foregroundStyle(RPGTheme.gold) }
            }
            TimelineView(.periodic(from: .now, by: 60)) { clock in
                VStack(spacing: 8) {
                    ForEach(AssetStat.allCases, id: \.self) { stat in
                        AssetMeter(stat: stat, rating: asset.rating(stat),
                                   risk: store.state.riskPoints(stat, for: asset, now: clock.date))
                    }
                }
            }
            if !tasks.isEmpty {
                Label("\(tasks.count) maintenance \(tasks.count == 1 ? "quest" : "quests")", systemImage: "hammer.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(RPGTheme.maintenance)
            }
        }.foregroundStyle(RPGTheme.ink).padding(16).metalPanel()
    }
}

struct AssetsView: View {
    @EnvironmentObject var store: RPGStore
    @State private var creating = false
    @State private var filter: AssetCategory?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if store.state.inventory.isEmpty {
                    ContentUnavailableView {
                        Label("No assets yet", systemImage: "shippingbox")
                    } description: {
                        Text("Add a house, vehicle or item to track its condition and plan maintenance.")
                    } actions: {
                        Button("Add your first asset") { creating = true }.buttonStyle(.borderedProminent)
                            .foregroundStyle(RPGTheme.paper)
                    }.padding(.top, 70)
                } else {
                    Picker("Category", selection: $filter) {
                        Text("All").tag(nil as AssetCategory?)
                        ForEach(AssetCategory.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                    }.pickerStyle(.segmented)
                    let entries = store.state.inventory.filter { filter == nil || $0.category == filter }
                    if entries.isEmpty { Text("No assets in this category").foregroundStyle(RPGTheme.muted) }
                    ForEach(entries) { asset in
                        NavigationLink(value: Destination.asset(asset.id)) {
                            AssetCard(asset: asset)
                        }.buttonStyle(.plain).accessibilityIdentifier("asset-" + asset.name)
                    }
                }
            }.padding(14)
        }.rpgPage().navigationTitle("Assets")
        .toolbar {
            Button("Add asset", systemImage: "plus") { creating = true }
        }
        .sheet(isPresented: $creating) {
            AssetEditor(original: nil, category: filter ?? .item)
        }
        .onChange(of: store.state.inventory.count) { filter = nil }
    }
}

struct AssetDetail: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    let id: String
    @State private var editing = false
    @State private var creating = false
    @State private var completing: Quest?
    @State private var editingQuest: Quest?
    @State private var editingSchedule: MaintenanceSchedule?
    @State private var revealed = false
    @State private var authError: String?

    var body: some View {
        ScrollView {
            if let asset = store.state.asset(id) {
                let tasks = store.state.maintenance(for: id)
                VStack(alignment: .leading, spacing: 15) {
                    AssetCard(asset: asset, expanded: true)
                    Button {
                        if revealed { revealed = false }
                        else { Task { await unlock() } }
                    } label: {
                        Label(revealed ? "Hide financial details" : "Show financial details",
                              systemImage: revealed ? "eye.slash" : "lock.fill")
                    }.frame(minHeight: 40)
                    if let authError { Text(authError).foregroundStyle(RPGTheme.damage) }
                    if revealed && phase == .active {
                        VStack(spacing: 8) {
                            LabeledContent("Original cost", value: dollars(asset.costCents))
                            LabeledContent("Modeled value", value: dollars(asset.valueCents))
                            ForEach(tasks) { quest in
                                if let job = quest.maintenance {
                                    LabeledContent(quest.title, value: dollars(job.cents))
                                }
                            }
                        }.padding().metalPanel().privacySensitive()
                    }
                    Button { revealed = false; creating = true } label: {
                        Label("Add maintenance quest", systemImage: "hammer.fill")
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(RPGTheme.maintenance).metalPanel()
                    }.buttonStyle(.plain)
                    let repeats = store.state.schedules.filter { $0.assetID == id }
                    if !repeats.isEmpty {
                        Text("Recurring schedules").font(.headline)
                        ForEach(repeats) { schedule in
                            Button { revealed = false; editingSchedule = schedule } label: {
                                HStack {
                                    Image(systemName: "repeat").foregroundStyle(RPGTheme.maintenance)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(schedule.title).font(.headline)
                                        Text(schedule.frequency).font(.subheadline).foregroundStyle(RPGTheme.muted)
                                        if let next = schedule.nextDue() {
                                            let release = schedule.fetch == nil ? MaintenanceSchedule.releaseDate(for: next) : next
                                            Text(schedule.fetch != nil ? "Fetch · Starts \(next.formatted(date: .abbreviated, time: .omitted))" : "Appears \(release.formatted(date: .abbreviated, time: .omitted)) · Due \(next.formatted(date: .abbreviated, time: .omitted))")
                                                .font(.caption).foregroundStyle(RPGTheme.muted)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(RPGTheme.gold)
                                }.padding(12).metalPanel()
                            }.buttonStyle(.plain).accessibilityIdentifier("schedule-" + schedule.title)
                        }
                        if !tasks.isEmpty { Text("Active maintenance").font(.headline) }
                    }
                    ForEach(tasks) { task in
                        QuestCard(quest: task, edit: { editingQuest = task }) { completing = task }
                            .contextMenu {
                                Button("Edit") { editingQuest = task }
                                if task.ready { Button("Complete") { completing = task } }
                            }
                    }
                    let children = store.state.inventory.filter { $0.parentID == id }
                    if !children.isEmpty {
                        Text("Linked assets").font(.headline)
                        ForEach(children) { child in
                            NavigationLink(child.name, value: Destination.asset(child.id))
                        }
                    }
                }.padding(14)
            }
        }.rpgPage().navigationTitle("Asset").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Edit") { revealed = false; editing = true } }
        .sheet(isPresented: $editing, onDismiss: {
            if store.state.asset(id) == nil { dismiss() }
        }) {
            if let asset = store.state.asset(id) { AssetEditor(original: asset, category: asset.category) }
        }
        .sheet(isPresented: $creating) { MaintenanceEditor(assetID: id, original: nil) }
        .sheet(item: $editingSchedule) { MaintenanceEditor(assetID: id, original: nil, schedule: $0) }
        .sheet(item: $editingQuest) { MaintenanceEditor(assetID: id, original: $0) }
        .fullScreenCover(item: $completing) { QuestCompletion(quest: $0) }
        .onChange(of: phase) { if phase != .active { revealed = false } }
        .onDisappear { revealed = false }
    }

    private func unlock() async {
        let context = LAContext()
        authError = nil
        do {
            revealed = try await context.evaluatePolicy(.deviceOwnerAuthentication,
                localizedReason: "Show financial details for this asset")
        } catch {
            authError = "Use Face ID or your device passcode to view amounts."
        }
    }
}

private struct AssetEditor: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let original: Asset?
    @State private var draft: Asset
    @State private var cost = ""
    @State private var photo: PhotosPickerItem?
    @State private var loading = false
    @State private var failure: String?

    init(original: Asset?, category: AssetCategory) {
        self.original = original
        _draft = State(initialValue: original ?? Asset(name: "", category: category, costCents: 0))
    }

    private var valid: Bool {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !loading && !name.isEmpty && name.count <= 80 && (cents(cost) != nil || (original != nil && cost.isEmpty))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        AssetPicture(asset: draft, size: 76)
                        VStack(alignment: .leading) {
                            PhotosPicker(draft.photo == nil ? "Add photo" : "Replace photo", selection: $photo, matching: .images)
                            if loading { ProgressView() }
                            if draft.photo != nil {
                                Button("Remove photo", role: .destructive) { photo = nil; draft.photo = nil }
                            }
                        }.buttonStyle(.borderless)
                    }
                    TextField("Asset name", text: $draft.name)
                    Picker("Category", selection: $draft.category) {
                        ForEach(AssetCategory.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    let parents = store.state.inventory.filter { store.state.canParent($0.id, child: draft.id) }
                    if !parents.isEmpty {
                        Picker("Part of", selection: $draft.parentID) {
                            Text("None").tag(nil as String?)
                            ForEach(parents) { Text($0.name).tag(Optional($0.id)) }
                        }
                    }
                }
                Section {
                    TextField(original == nil ? "Original cost ($)" : "New cost ($) · leave blank to keep", text: $cost)
                        .keyboardType(.decimalPad).privacySensitive()
                    if !cost.isEmpty && cents(cost) == nil { Text("Enter a positive amount with up to two decimal places.").foregroundStyle(RPGTheme.damage) }
                } header: { Label("Original cost", systemImage: "lock.fill") } footer: {
                    Text("Hidden after saving. \(draft.category.rawValue) values vary by up to ±\(Int(draft.category.range * 100))%. Function accounts for 80% and Appearance 20%.")
                }
                Section {
                    rating(.function, $draft.function)
                    rating(.appearance, $draft.appearance)
                } header: { Text("Condition") } footer: { Text("1 is critical, 10 is average and 20 is exceptional.") }
                if let original {
                    Section {
                        NavigationLink {
                            DeleteAssetView(asset: original) { dismiss() }
                        } label: {
                            Label("Delete asset", systemImage: "trash").foregroundStyle(.red)
                        }
                    }
                }
                if let failure { Text(failure).foregroundStyle(RPGTheme.damage) }
            }.rpgPage().navigationTitle(original == nil ? "New asset" : "Edit asset").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!valid) }
            }
            .task(id: photo) {
                guard let photo else { loading = false; return }
                loading = true
                failure = nil
                let data = try? await photo.loadTransferable(type: Data.self)
                guard !Task.isCancelled else { return }
                defer { loading = false }
                guard let data, let jpeg = AssetPhoto.thumbnail(data) else {
                    failure = "Could not read this picture. Try another photo."
                    return
                }
                draft.photo = jpeg
            }
        }
    }

    private func rating(_ stat: AssetStat, _ value: Binding<Double>) -> some View {
        VStack {
            AssetMeter(stat: stat, rating: value.wrappedValue, risk: 0)
            Slider(value: value, in: 1...20, step: 1).accessibilityLabel(stat.rawValue)
        }
    }

    private func save() {
        guard valid else { return }
        var asset = draft
        asset.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let amount = cents(cost) { asset.costCents = amount }
        if store.change({ state in
            if let index = state.inventory.firstIndex(where: { $0.id == asset.id }) {
                // A deadline may have passed while editing the photo or name.
                if original?.function == asset.function { asset.function = state.inventory[index].function }
                if original?.appearance == asset.appearance { asset.appearance = state.inventory[index].appearance }
                state.assets?[index] = asset
            } else if original == nil {
                state.assets = state.inventory + [asset]
            }
        }) { dismiss() }
        else { failure = store.error }
    }
}

private struct DeleteAssetView: View {
    @EnvironmentObject var store: RPGStore
    let asset: Asset
    let onDeleted: () -> Void
    @State private var typed = ""
    @State private var confirm = false
    @State private var failure: String?

    var body: some View {
        Form {
            Section {
                Label(asset.name, systemImage: asset.category.icon).font(.headline)
                let quests = store.state.quests.filter { $0.maintenance?.assetID == asset.id }
                let schedules = store.state.schedules.filter { $0.assetID == asset.id }
                ForEach(schedules) { Label($0.title, systemImage: "repeat") }
                ForEach(quests) { Label($0.title, systemImage: $0.active ? "hammer.fill" : "checkmark.circle") }
            } header: { Text("Permanently remove") } footer: {
                Text("The photo, maintenance history and recurring schedules will be deleted. Linked assets will be kept.")
            }
            Section {
                Text("Type “\(asset.name)” to continue.")
                TextField("Confirm asset name", text: $typed)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                Button("Delete permanently", role: .destructive) { confirm = true }
                    .disabled(typed != asset.name)
                if let failure { Text(failure).foregroundStyle(RPGTheme.damage) }
            }
        }.rpgPage().navigationTitle("Delete asset")
        .confirmationDialog("Delete \(asset.name)? This cannot be undone.", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete asset and maintenance", role: .destructive) {
                guard typed == asset.name else { return }
                if store.change({ $0.removeAsset(asset.id) }) { onDeleted() }
                else { failure = store.error }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct MaintenanceEditor: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let assetID: String
    let original: Quest?
    let schedule: MaintenanceSchedule?
    @State private var recurring: Bool
    @State private var interval: Int
    @State private var unit: MaintenanceSchedule.Unit
    @State private var stopping = false
    @State private var title: String
    @State private var mode: Maintenance.Mode
    @State private var stat: AssetStat
    @State private var amount = ""
    @State private var due: Date
    @State private var fetch: FetchDraft
    @State private var grace: Int
    @State private var present: PresentPlan
    @State private var failure: String?

    init(assetID: String, original: Quest?, schedule: MaintenanceSchedule? = nil) {
        self.assetID = assetID
        self.original = original
        self.schedule = schedule
        _fetch = State(initialValue: FetchDraft(schedule?.fetch ?? original?.fetch))
        _present = State(initialValue: schedule?.presentPlan ?? original?.present ?? PresentPlan(estimate: .thirty))
        _recurring = State(initialValue: schedule != nil)
        _interval = State(initialValue: schedule?.interval ?? 1)
        _unit = State(initialValue: schedule?.unit ?? .month)
        let job = original?.maintenance
        let due = schedule?.nextDue() ?? original?.due ?? Date()
        _title = State(initialValue: schedule?.title ?? original?.title ?? "")
        _mode = State(initialValue: schedule?.mode ?? job?.mode ?? .prevent)
        _stat = State(initialValue: schedule?.stat ?? job?.stat ?? .function)
        _due = State(initialValue: due)
        let days = job?.damageAt.map { Calendar.current.dateComponents([.day], from: due, to: Rules.date($0)).day ?? 7 }
        _grace = State(initialValue: max(1, schedule?.graceDays ?? days ?? 7))
    }

    private var clean: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var damageDate: Date { Calendar.current.date(byAdding: .day, value: grace, to: due) ?? due }
    private var applied: Bool {
        store.state.quests.first { $0.id == original?.id }?.maintenance?.applied == true
    }
    private var suppliesOnly: Bool { fetch.enabled && mode == .prevent }
    private var value: Int? {
        if suppliesOnly { return 0 }
        let existing = schedule?.cents ?? original?.maintenance?.cents
        return amount.isEmpty ? existing.flatMap { $0 > 0 ? $0 : nil } : cents(amount)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(store.state.asset(assetID)?.name ?? "Asset", systemImage: "hammer.fill")
                        .foregroundStyle(RPGTheme.maintenance)
                    TextField("Quest title", text: $title)
                    if !applied { FetchFields(draft: $fetch) }
                    if original == nil && schedule == nil {
                        Picker("Schedule", selection: $recurring) {
                            Text("One-off").tag(false)
                            Text("Recurring").tag(true)
                        }.pickerStyle(.segmented)
                    } else if original?.maintenance?.scheduleID != nil {
                        Text("Changes apply only to this occurrence.").font(.caption).foregroundStyle(RPGTheme.muted)
                    }
                }
                if applied {
                    Text("Damage was already applied. Completing this task will leave the current rating unchanged.")
                } else {
                    Section {
                        Picker("Effect", selection: $mode) {
                            ForEach(Maintenance.Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Attribute", selection: $stat) {
                            ForEach(AssetStat.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        if !suppliesOnly {
                            let existing = schedule?.cents ?? original?.maintenance?.cents ?? 0
                            TextField(existing == 0 ? "Amount ($)" : "New amount ($) · blank keeps current", text: $amount)
                                .keyboardType(.decimalPad).privacySensitive()
                        }
                        if !amount.isEmpty && value == nil {
                            Text("Enter a positive amount with up to two decimal places.").foregroundStyle(RPGTheme.damage)
                        }
                    } header: { Text(suppliesOnly ? "Maintenance" : mode == .prevent ? "Potential damage" : "Value restored or added") } footer: {
                        Text(suppliesOnly ? "No overdue damage for fetch quests." : "Enter the impact on the asset in dollars. The amount is hidden after saving.")
                    }
                    if recurring || !fetch.enabled {
                        Section {
                            if recurring {
                                scheduleControls
                            } else {
                                DatePicker("Due", selection: $due, displayedComponents: .date)
                            }
                            if mode == .prevent && !fetch.enabled {
                                Stepper("Grace period · \(grace) \(grace == 1 ? "day" : "days")", value: $grace, in: 1...365)
                                LabeledContent("Damage on", value: damageDate.formatted(date: .abbreviated, time: .omitted))
                                if Rules.deadline(damageDate) <= Rules.millis() {
                                    Text("This deadline has passed. Saving applies damage immediately.").foregroundStyle(RPGTheme.maintenance)
                                }
                            }
                        } footer: {
                            if !fetch.enabled {
                                Text(mode == .prevent ? "Risk builds after the due date. Complete before the damage deadline to clear it. Damage applies once at 11:59 PM." : "Completing the quest improves the selected rating. There is no overdue penalty.")
                            }
                        }
                    }
                }
                Section {
                    PresentOptions(estimate: $present.estimate, overrideTier: $present.overrideTier)
                }
                if let schedule {
                    Section {
                        Button("Stop repeating", role: .destructive) { stopping = true }
                            .confirmationDialog("Stop repeating this maintenance?", isPresented: $stopping, titleVisibility: .visible) {
                                Button("Stop future quests", role: .destructive) {
                                    if store.change({ $0.maintenanceSchedules?.removeAll { $0.id == schedule.id } }) { dismiss() }
                                    else { failure = store.error }
                                }
                            } message: {
                                Text("Already created quests will stay in the quest log.")
                            }
                    } footer: { Text("Changes affect future quests only.") }
                }
                if let failure { Text(failure).foregroundStyle(RPGTheme.damage) }
            }.rpgPage().navigationTitle(schedule == nil ? "Maintenance quest" : "Recurring maintenance").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(clean.isEmpty || clean.count > 90 || !fetch.valid || (!applied && value == nil))
                }
            }
        }
    }

    private var earliestDue: Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard var previous = schedule, previous.generated > 0 else { return today }
        previous.generated -= 1
        guard let last = previous.nextDue(), let day = calendar.date(byAdding: .day, value: 1, to: last) else { return today }
        return max(today, calendar.startOfDay(for: day))
    }

    @ViewBuilder private var scheduleControls: some View {
        DatePicker(schedule == nil || fetch.enabled ? "Start date" : "Next due", selection: $due, in: earliestDue..., displayedComponents: .date)
        Stepper("Repeat every \(interval)", value: $interval, in: 1...365)
        Picker("Frequency", selection: $unit) {
            ForEach(MaintenanceSchedule.Unit.allCases, id: \.self) {
                Text($0.rawValue.capitalized + (interval == 1 ? "" : "s")).tag($0)
            }
        }.pickerStyle(.segmented)
        let start = MaintenanceSchedule.releaseDate(for: due)
        let when = start <= Date() ? "today" : "on " + start.formatted(date: .abbreviated, time: .omitted)
        Text(fetch.enabled ? "Each start date creates a fresh checklist." : "The selected date is the due date. Each quest appears 14 days ahead. The next one appears \(when).")
            .font(.caption).foregroundStyle(RPGTheme.muted)
    }

    private func saveSchedule() {
        guard let value else { return }
        let now = Date()
        var next = MaintenanceSchedule(assetID: assetID, title: clean, stat: stat, mode: mode,
                                       cents: value, graceDays: grace, firstDue: Rules.deadline(due),
                                       interval: interval, unit: unit, fetch: fetch.list?.fresh, presentPlan: present)
        if let schedule {
            next.id = schedule.id
            if schedule.interval == interval, schedule.unit == unit, let planned = schedule.nextDue(),
               Calendar.current.isDate(planned, inSameDayAs: due) {
                next.firstDue = schedule.firstDue
                next.generated = schedule.generated
            }
        }
        var stale = false
        let saved = store.change { state in
            if let schedule {
                guard let index = state.schedules.firstIndex(of: schedule) else { stale = true; return }
                state.maintenanceSchedules?[index] = next
            } else {
                state.maintenanceSchedules = state.schedules + [next]
            }
            Rules.generateMaintenance(&state, now: now)
        }
        if stale { failure = "This schedule changed. Reopen it to edit the next occurrence." }
        else if saved { dismiss() }
        else { failure = store.error }
    }

    private func save() {
        if recurring { saveSchedule(); return }
        let now = Date()
        if store.change({ state in
            var task = original ?? Quest(title: clean, classId: "", skillId: "", deadline: Rules.deadline(due),
                                         xp: 0, rate: 0, noDamage: true, damageTargets: [])
            let index = state.quests.firstIndex { $0.id == task.id }
            if let index { task = state.quests[index] }
            guard task.active else { return }
            task.title = clean
            task.presentPlan = present
            if task.maintenance?.applied != true, let value {
                task.deadline = Rules.deadline(due)
                task.maintenance = Maintenance(assetID: assetID, stat: stat, mode: mode, cents: value,
                                               damageAt: mode == .prevent ? Rules.deadline(damageDate) : nil,
                                               scheduleID: original?.maintenance?.scheduleID)
                task.setFetch(fetch.list)
            }
            if let index { state.quests[index] = task }
            else { state.quests.append(task) }
            Rules.settleMaintenance(&state, now: now)
        }) { dismiss() }
        else { failure = store.error }
    }
}

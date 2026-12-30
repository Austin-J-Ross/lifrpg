import SwiftUI

struct ClassDetail: View {
    @EnvironmentObject var store: RPGStore
    let id: String
    @State private var editing: CharacterClass?
    @State private var skill: Skill?
    @State private var adding = false
    @State private var skills = false
    @State private var newPractice = false

    var body: some View {
        if let entry = store.state.classes.first(where: { $0.id == id }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Label(entry.domain.rawValue, systemImage: entry.domain.symbol)
                            .foregroundStyle(entry.domain.meterColor)
                        Spacer()
                        Text("Level \(entry.level)").foregroundStyle(RPGTheme.gold)
                    }.font(.subheadline.bold())
                    Picker("Class view", selection: $skills) {
                        Text("Progress").tag(false)
                        Text("Skills").tag(true)
                    }.pickerStyle(.segmented)
                    if skills { skillList(entry) }
                    else {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Class XP")
                                Spacer()
                                Text("\(entry.xp.formatted()) / \(entry.max.formatted())").monospacedDigit()
                            }.font(.subheadline.weight(.medium))
                            ProgressView(value: Double(entry.xp), total: Double(entry.max))
                                .tint(RPGTheme.xp).accessibilityLabel("Class experience")
                        }.foregroundStyle(RPGTheme.xp)
                        ClassProgressView(entry: entry, newPractice: $newPractice)
                    }
                }.padding(16)
            }.rpgPage()
                .navigationTitle(entry.name).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("Edit class", systemImage: "pencil") { editing = entry }
                }
                .sheet(item: $editing) { ClassEditor(entry: $0) }
                .sheet(item: $skill) { SkillEditor(classId: id, skill: $0) }
                .sheet(isPresented: $adding) { SkillEditor(classId: id, skill: nil) }
                .sheet(isPresented: $newPractice) { PracticeEditor(startingClassID: id) }
        }
    }

    private func skillList(_ entry: CharacterClass) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if !entry.summary.isEmpty { Text(entry.summary).foregroundStyle(RPGTheme.muted) }
            HStack {
                Button("Add skill", systemImage: "plus") { adding = true }
                Spacer()
                Button("New practice", systemImage: "scope") { newPractice = true }
            }.font(.subheadline.bold()).frame(minHeight: 44)
            ForEach(entry.skills) { item in
                Button { skill = item } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(item.name).font(.headline)
                            Spacer()
                            Image(systemName: "pencil").font(.caption).foregroundStyle(RPGTheme.muted)
                        }
                        PracticeMeter(total: store.state.practiceTotal(classID: id, skillID: item.id))
                        if item.xp > 0 {
                            let progress = Rules.skillProgress(item.xp)
                            Text("Legacy level \(progress.level) · \(progress.xp) / \(progress.next) XP")
                                .font(.caption).foregroundStyle(RPGTheme.muted)
                        }
                    }.padding(16).background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(.plain)
            }
        }
    }
}

struct ClassEditor: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.dismiss) var dismiss
    let entry: CharacterClass?
    @State private var name: String
    @State private var category: Category
    @State private var selectedDomain: Domain?
    private var domain: Domain { selectedDomain ?? category.domain(.physical) }
    @State private var summary: String
    @State private var metrics: [ClassMetric]
    @State private var levelText: String
    @State private var validation = ""
    init(entry: CharacterClass?) {
        self.entry = entry
        _name = State(initialValue: entry?.name ?? "")
        _category = State(initialValue: entry?.category ?? .personal)
        _selectedDomain = State(initialValue: entry?.domain)
        _summary = State(initialValue: entry?.summary ?? "")
        _metrics = State(initialValue: entry?.metrics ?? [])
        _levelText = State(initialValue: String(entry?.level ?? 1))
    }
    var body: some View {
        NavigationStack {
            Form {
                TextField("Class name", text: $name)
                Picker("Category", selection: $category) { ForEach(Category.allCases) { Text($0.rawValue.capitalized).tag($0) } }
                Section {
                    ForEach(Domain.allCases) { option in
                        Button { selectedDomain = option } label: {
                            HStack {
                                Label(option.rawValue, systemImage: option.symbol)
                                Spacer()
                                if domain == option { Image(systemName: "checkmark").accessibilityHidden(true) }
                            }
                            .foregroundStyle(domain == option ? RPGTheme.gold : RPGTheme.ink)
                            .frame(minHeight: 36).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("classDomain." + option.rawValue)
                        .accessibilityAddTraits(domain == option ? .isSelected : [])
                    }
                } header: { Text("Domain") } footer: {
                    Text("New tasks start with this damage target. You can change it for each task.")
                }
                Section {
                    ForEach($metrics) { $metric in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Measurement name", text: $metric.name)
                            TextField("Unit", text: $metric.unit)
                            if metric.readings.isEmpty {
                                Button("Remove", role: .destructive) { [id = metric.id] in metrics.removeAll { $0.id == id } }
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                    Button("Add measurement", systemImage: "plus") {
                        metrics.append(ClassMetric(name: "", unit: ""))
                    }
                } header: { Text("Measurements") } footer: {
                    Text(metrics.contains { !$0.readings.isEmpty }
                         ? "Label changes apply to past results. Values stay the same."
                         : "Optional. Try Rapid rating in Elo or Reading speed in WPM. Log results in Progress.")
                }
                TextField("Summary", text: $summary, axis: .vertical)
                if entry != nil { TextField("Class level", text: $levelText).keyboardType(.numberPad) }
                else { Text("Starts at level 1 with a General skill.").foregroundStyle(.secondary) }
                if !validation.isEmpty { Text(validation).foregroundStyle(.red) }
            }
            .rpgPage()
            .navigationTitle(entry == nil ? "New class" : "Edit class").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.accessibilityIdentifier("saveClass") }
            }
        }
    }
    private func save() {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 50, summary.count <= 180 else { validation = "Enter a name up to 50 characters and a summary up to 180."; return }
        guard !store.state.classes.contains(where: { $0.id != entry?.id && $0.name.lowercased() == clean.lowercased() }) else {
            validation = "A class with this name already exists."; return
        }
        guard let chosenLevel = Int(levelText), (1...45_035_996_273_703).contains(chosenLevel) else { validation = "Enter a valid level."; return }
        var updated = entry ?? CharacterClass(name: clean, category: category, domain: domain)
        if !metrics.isEmpty || entry?.measurements != nil {
            updated.metrics = metrics.map(\.trimmed)
            do { try updated.validateMeasurements() } catch {
                validation = "Give each measurement a unique name up to 50 characters and a unit up to 24 characters."
                return
            }
        }
        updated.name = clean
        updated.domain = domain
        updated.category = category; updated.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if entry != nil && chosenLevel != updated.level {
            updated.level = chosenLevel; updated.max = 500 + (chosenLevel - 1) * 200
            updated.xp = min(updated.xp, updated.max - 1)
        }
        if store.change({ state in
            if let i = state.classes.firstIndex(where: { $0.id == updated.id }) { state.classes[i] = updated }
            else { state.classes.append(updated) }
        }) { dismiss() }
    }
}
struct SkillEditor: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.dismiss) var dismiss
    let classId: String
    let skill: Skill?
    @State private var name: String
    @State private var level: String
    @State private var validation = ""
    init(classId: String, skill: Skill?) {
        self.classId = classId; self.skill = skill
        _name = State(initialValue: skill?.name ?? "")
        _level = State(initialValue: String(Rules.skillProgress(skill?.xp ?? 0).level))
    }
    var body: some View {
        NavigationStack {
            Form {
                TextField("Skill name", text: $name).disabled(skill?.name == "General")
                if skill != nil { TextField("Legacy skill level", text: $level).keyboardType(.numberPad) }
                if !validation.isEmpty { Text(validation).foregroundStyle(.red) }
            }
            .rpgPage()
            .navigationTitle(skill == nil ? "New skill" : "Edit skill").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
        }
    }
    private func save() {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 50, let level = Int(level), (1...78).contains(level),
              let entry = store.state.classes.first(where: { $0.id == classId }) else { validation = "Enter a valid name and level."; return }
        guard !entry.skills.contains(where: { $0.id != skill?.id && $0.name.lowercased() == clean.lowercased() }) else {
            validation = "That skill already exists."; return
        }
        var updated = skill ?? Skill(name: clean)
        updated.name = clean
        if skill != nil { updated.xp = Rules.skillXP(updated.xp, level: level) }
        if store.change({ state in
            guard let ci = state.classes.firstIndex(where: { $0.id == classId }) else { return }
            if let i = state.classes[ci].skills.firstIndex(where: { $0.id == updated.id }) { state.classes[ci].skills[i] = updated }
            else { state.classes[ci].skills.append(updated) }
        }) { dismiss() }
    }
}

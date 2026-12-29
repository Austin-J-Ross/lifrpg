import SwiftUI

struct ClassesView: View {
    @EnvironmentObject var store: RPGStore
    @State private var creating = false
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Text("Your classes").font(.custom("Georgia", size: 29, relativeTo: .title)).foregroundStyle(RPGTheme.gold)
                if store.state.classes.isEmpty {
                    Text("Create a class to start earning XP and building skills.").foregroundStyle(RPGTheme.muted)
                    Button("Create a class") { creating = true }.buttonStyle(.bordered)
                }
                ForEach(store.state.classes) { entry in
                    NavigationLink { ClassDetail(id: entry.id) } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: entry.domain.symbol)
                                Text(entry.name).font(.custom("Georgia", size: 20, relativeTo: .headline))
                                Spacer()
                                Text("Level \(entry.level)").font(.subheadline.bold())
                                Image(systemName: "chevron.right").font(.caption)
                            }.foregroundStyle(RPGTheme.gold)
                            Text("\(entry.category.rawValue.capitalized) · \(entry.domain.rawValue)").font(.caption).foregroundStyle(RPGTheme.muted)
                            if !entry.summary.isEmpty { Text(entry.summary).font(.subheadline) }
                            ProgressView(value: Double(entry.xp), total: Double(entry.max)).tint(RPGTheme.xp)
                            Text("\(entry.xp) / \(entry.max) XP").font(.caption.bold()).foregroundStyle(RPGTheme.xp)
                            Divider()
                            ForEach(entry.skills) { skill in
                                let progress = Rules.skillProgress(skill.xp)
                                HStack {
                                    Text(skill.name)
                                    Spacer()
                                    Text("Lv. \(progress.level)").foregroundStyle(RPGTheme.gold)
                                    Text("\(progress.xp)/\(progress.next)").monospacedDigit().foregroundStyle(RPGTheme.muted)
                                }.font(.footnote)
                                ProgressView(value: Double(progress.xp), total: Double(progress.next))
                                    .tint(RPGTheme.gold).accessibilityLabel("\(skill.name) experience")
                            }
                        }.multilineTextAlignment(.leading).foregroundStyle(RPGTheme.ink).padding(18).metalPanel()
                    }.buttonStyle(.plain)
                }
            }.padding(16)
        }
        .rpgPage()
        .navigationTitle("Classes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button { creating = true } label: { Label("New class", systemImage: "plus") }.accessibilityIdentifier("newClass") }
        .sheet(isPresented: $creating) { ClassEditor(entry: nil) }
    }
}
struct ClassDetail: View {
    @EnvironmentObject var store: RPGStore
    let id: String
    @State private var editing: CharacterClass?
    @State private var skill: Skill?
    @State private var adding = false
    var body: some View {
        if let entry = store.state.classes.first(where: { $0.id == id }) {
            List {
                Section("Class") {
                    Label(entry.domain.rawValue, systemImage: entry.domain.symbol)
                    if !entry.summary.isEmpty { Text(entry.summary) }
                    Text("Level \(entry.level) · \(entry.xp) / \(entry.max) XP")
                    ProgressView(value: Double(entry.xp), total: Double(entry.max))
                    Button("Edit class") { editing = entry }
                }
                Section {
                    ForEach(entry.skills) { item in
                        Button { skill = item } label: {
                            let progress = Rules.skillProgress(item.xp)
                            VStack(alignment: .leading, spacing: 6) {
                                HStack { Text(item.name).font(.headline); Spacer(); Text("Level \(progress.level)") }
                                ProgressView(value: Double(progress.xp), total: Double(progress.next))
                                Text("\(progress.xp) / \(progress.next) XP").font(.caption).foregroundStyle(.secondary)
                            }
                        }.tint(.primary)
                    }
                    Button("Add skill", systemImage: "plus") { adding = true }
                } header: { Text("Skills") } footer: { Text("Skill levels start at 100 XP. Each level costs 50% more.") }
            }
            .rpgPage()
            .navigationTitle(entry.name)
            .sheet(item: $editing) { ClassEditor(entry: $0) }
            .sheet(item: $skill) { SkillEditor(classId: id, skill: $0) }
            .sheet(isPresented: $adding) { SkillEditor(classId: id, skill: nil) }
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
    @State private var level: Int
    @State private var levelText: String
    @State private var validation = ""
    init(entry: CharacterClass?) {
        self.entry = entry
        _name = State(initialValue: entry?.name ?? "")
        _category = State(initialValue: entry?.category ?? .personal)
        _selectedDomain = State(initialValue: entry?.domain)
        _summary = State(initialValue: entry?.summary ?? "")
        _level = State(initialValue: entry?.level ?? 1)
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
                if skill != nil { TextField("Skill level", text: $level).keyboardType(.numberPad) }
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

import SwiftUI

func hours(_ value: Int) -> String {
    (Decimal(value) / 100).formatted(.number.grouping(.never))
}

private func readHours(_ text: String) -> Int? {
    let clean = text.replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
    guard let n = cents(clean.hasPrefix(".") ? "0" + clean : clean), n <= 2400 else { return nil }
    return n
}

extension Practice {
    func skill(in state: AppState) -> String {
        guard let entry = state.classes.first(where: { $0.id == classID }),
              let skill = entry.skills.first(where: { $0.id == skillID }) else { return "" }
        return "\(entry.name) › \(skill.name)"
    }
    var schedule: String {
        frequency == .weekly ? "Every " + Calendar.current.weekdaySymbols[weekday - 1] : frequency.rawValue
    }
}

struct PracticeMeter: View {
    let total: Int
    var body: some View {
        let p = PracticeProgress(total: total)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Practice · Level \(p.level)")
                Spacer()
                Text(p.next.map { "\(hours(total)) / \($0) h" } ?? "\(hours(total)) h · Max")
                    .monospacedDigit()
            }.font(.subheadline.weight(.medium))
            ProgressView(value: p.fraction).tint(RPGTheme.xp)
        }.foregroundStyle(RPGTheme.xp)
    }
}

enum TrainingSheet: Identifiable {
    case practice, goal, detail(String), log(Practice), edit(Practice)
    var id: String {
        switch self {
        case .edit(let p): "edit" + p.id
        case .practice: "practice"
        case .goal: "goal"
        case .detail(let id): "detail" + id
        case .log(let p): "log" + p.id
        }
    }
    @ViewBuilder var screen: some View {
        switch self {
        case .edit(let p): PracticeEditor(original: p)
        case .practice: PracticeEditor()
        case .goal: TrainingEditor()
        case .detail(let id): PracticeDetail(id: id)
        case .log(let p): LogPractice(practice: p)
        }
    }
}

struct TrainingCard: View {
    let practice: Practice
    @Binding var sheet: TrainingSheet?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Button { sheet = .detail(practice.id) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "scope").font(.title3).foregroundStyle(RPGTheme.xp)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(practice.name).font(.subheadline.bold())
                        if let goal = practice.goal {
                            HStack(spacing: 8) {
                                SessionBar(count: practice.counted(goal).count, target: goal.target)
                                Text("\(practice.remaining(goal)) left").font(.caption.monospacedDigit())
                                    .foregroundStyle(PresentTier.epic.color).fixedSize()
                            }
                        }
                    }
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .accessibilityLabel("Training details for " + (practice.goal?.name ?? practice.name))
            .accessibilityValue(practice.goal.map { "\(practice.name), \(practice.remaining($0)) sessions left" } ?? practice.schedule)
            if practice.scheduled() {
                Button { sheet = .log(practice) } label: {
                    Text("Log").font(.subheadline.bold()).foregroundStyle(RPGTheme.gold)
                        .padding(.horizontal, 15).frame(height: 34).background(RPGTheme.gold.opacity(0.12), in: Capsule())
                        .frame(minHeight: 44).contentShape(Rectangle())
                }.accessibilityLabel("Log \(practice.name)").accessibilityIdentifier("logPractice." + practice.id)
            } else if let next = practice.nextOccurrence(after: Date()) {
                Button { sheet = .detail(practice.id) } label: {
                    Text(Calendar.current.isDateInTomorrow(next) ? "Tomorrow" : next.formatted(.dateTime.weekday(.wide)))
                        .font(.caption).foregroundStyle(RPGTheme.muted).frame(minHeight: 44)
                }
            }
        }
        .buttonStyle(.plain).multilineTextAlignment(.leading).foregroundStyle(RPGTheme.ink)
        .padding(.horizontal, 12).padding(.vertical, 5)
        .background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct TrainingGoalRow: View {
    let practice: Practice
    let goal: TrainingQuest
    @Binding var sheet: TrainingSheet?
    @EnvironmentObject private var store: RPGStore
    @State private var expanded = false

    private var summary: String {
        "\(goal.estimate.rawValue) total, \(goal.tier.rawValue) present, \(practice.remaining(goal)) sessions left"
    }

    var body: some View {
        if let list = goal.fetch {
            let left = practice.remaining(goal)
            let status = left == 0 ? "Sessions met" : left == 1 ? "1 session left" : "\(left) sessions left"
            VStack(spacing: 0) {
                Button { expanded.toggle() } label: {
                    HStack(spacing: 6) {
                        FetchIcon(symbol: "figure.fencing", tint: PresentTier.epic.color)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(goal.name).font(.headline).foregroundStyle(RPGTheme.ink)
                                Spacer()
                                Text(goal.estimate.rawValue).font(.caption).foregroundStyle(RPGTheme.muted)
                                Image(systemName: goal.tier.symbol).foregroundStyle(goal.tier.color)
                            }
                            HStack {
                                Text(list.summary).foregroundStyle(Domain.physical.meterColor)
                                Spacer()
                                Text(status).foregroundStyle(PresentTier.epic.color)
                                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            }.font(.caption)
                            SessionBar(count: practice.counted(goal).count, target: goal.target)
                        }
                    }.multilineTextAlignment(.leading).padding(.vertical, 12).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Fetch " + goal.name)
                    .accessibilityValue("\(list.summary), \(summary)")
                if expanded {
                    FetchChecklist(list: list) { id, count in
                        store.change { $0.setTrainingItem(practiceID: practice.id, goalID: goal.id, itemID: id, quantity: count) }
                    }
                    Button(list.ready && practice.remaining(goal) == 0 ? "Review and claim present" : "Training details") {
                        sheet = .detail(practice.id)
                    }.buttonStyle(.borderless).frame(minHeight: 44)
                }
            }.padding(.horizontal, 12).metalPanel()
        } else {
            standardRow
        }
    }

    private var standardRow: some View {
        Button { sheet = .detail(practice.id) } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(goal.name).font(.subheadline.bold()).foregroundStyle(RPGTheme.ink)
                    Spacer()
                    Text(goal.estimate.rawValue).font(.caption).foregroundStyle(RPGTheme.muted)
                    Text("\(practice.remaining(goal)) left").font(.caption.bold()).foregroundStyle(PresentTier.epic.color)
                    Image(systemName: goal.tier.symbol).foregroundStyle(goal.tier.color)
                }
                SessionBar(count: practice.counted(goal).count, target: goal.target)
            }.padding(.horizontal, 12).padding(.vertical, 9).frame(minHeight: 44)
                .background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).accessibilityLabel("Training details for " + goal.name)
            .accessibilityValue(summary)
    }
}

private struct SessionBar: View {
    let count: Int
    let target: Int

    var body: some View {
        if target <= 24 {
            HStack(spacing: 3) {
                ForEach(0..<target, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(index < count ? PresentTier.epic.color : RPGTheme.muted.opacity(0.25))
                        .frame(height: 6)
                }
            }.accessibilityHidden(true)
        } else {
            ProgressView(value: Double(count), total: Double(target)).tint(PresentTier.epic.color)
        }
    }
}

private struct GoalSummary: View {
    let practice: Practice
    let goal: TrainingQuest
    var body: some View {
        let count = practice.counted(goal).count
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("TRAINING QUEST", systemImage: "figure.fencing")
                    .font(.caption.bold()).tracking(1).foregroundStyle(PresentTier.epic.color)
                Spacer()
                Label(goal.tier.rawValue, systemImage: goal.tier.symbol).font(.caption.weight(.semibold))
                    .foregroundStyle(goal.tier.color)
            }
            Text(goal.name).font(.custom("Georgia-Bold", size: 22, relativeTo: .title3))
            HStack {
                Text("\(count) / \(goal.target) sessions").font(.subheadline.bold())
                Spacer()
                if goal.reward != nil {
                    Text("Complete").foregroundStyle(Domain.physical.meterColor)
                } else if count == goal.target {
                    Text(goal.fetch?.ready == true ? "Ready to claim" : "Items needed")
                        .foregroundStyle(Domain.physical.meterColor)
                } else {
                    Text("\(practice.remaining(goal)) left").foregroundStyle(PresentTier.epic.color)
                }
            }.font(.caption)
            SessionBar(count: count, target: goal.target)
            Text("\(hours(practice.counted(goal).reduce(0) { $0 + $1.hundredths })) h on this quest")
                .font(.caption).foregroundStyle(RPGTheme.muted)
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

struct TrainingHub: View {
    @EnvironmentObject private var store: RPGStore
    @State private var sheet: TrainingSheet?
    var body: some View {
        List {
            Section {
                Button("New practice", systemImage: "scope") { sheet = .practice }
                Button("New training quest", systemImage: "figure.fencing") { sheet = .goal }
            }.listRowBackground(RPGTheme.panel)
            Section("Practices") {
                if store.state.practices.isEmpty {
                    Text("Start a practice for a skill, then link a training quest to count sessions.").foregroundStyle(RPGTheme.muted)
                }
                ForEach(store.state.practices.filter { !$0.archived }) { practice in
                    TrainingCard(practice: practice, sheet: $sheet)
                        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
                }
            }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            let paused = store.state.practices.filter(\.archived)
            if !paused.isEmpty {
                Section("Paused") {
                    ForEach(paused) { practice in
                        Button(practice.name) { sheet = .detail(practice.id) }
                    }
                }
            }
        }.rpgPage().navigationTitle("Training").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $sheet) { $0.screen }
    }
}

private struct PracticeDetail: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var editing = false
    @State private var training = false
    @State private var logging = false
    @State private var cancelGoal = false
    @State private var claimed: TrainingQuest?
    @State private var finished = false
    var body: some View {
        NavigationStack {
            if let p = store.state.practices.first(where: { $0.id == id }) {
                List {
                    Section {
                        Text(p.name).font(.headline)
                        Text(p.skill(in: store.state)).foregroundStyle(RPGTheme.muted)
                        Text("\(p.schedule) · \(hours(p.planned)) h per session")
                        PracticeMeter(total: store.state.practiceTotal(classID: p.classID, skillID: p.skillID))
                        if !p.archived {
                            Button(p.scheduled() ? "Log practice" : "Log extra session", systemImage: "plus.circle") { logging = true }.accessibilityIdentifier("detailLogPractice")
                        }
                        Button("Edit practice") { editing = true }
                    }.listRowBackground(RPGTheme.panel)
                    if let goal = p.goal {
                        Section {
                            GoalSummary(practice: p, goal: goal)
                            if let list = goal.fetch {
                                Label(list.summary, systemImage: "cart").foregroundStyle(Domain.physical.meterColor)
                                FetchChecklist(list: list) { itemID, count in
                                    store.change { $0.setTrainingItem(practiceID: p.id, goalID: goal.id, itemID: itemID, quantity: count) }
                                }
                                if list.ready && p.remaining(goal) == 0 {
                                    Button("Claim quest present", systemImage: goal.tier.symbol) {
                                        var result: QuestReward?
                                        if store.change({ result = $0.claimTrainingFetch(practiceID: p.id, goalID: goal.id) }), let result {
                                            var completed = goal
                                            completed.reward = result
                                            finished = false
                                            claimed = completed
                                            store.playSound()
                                        }
                                    }
                                }
                            }
                            Button("Edit training quest") { training = true }
                            Button("Cancel training quest", role: .destructive) { cancelGoal = true }
                        } footer: { Text("Each session counts once. Canceling leaves your practice hours and rewards intact.") }
                    } else if !p.archived {
                        Button("New training quest", systemImage: "figure.fencing") { training = true }
                    }
                    ForEach(p.goals.filter { $0.reward != nil }.reversed()) { goal in
                        Section {
                            GoalSummary(practice: p, goal: goal)
                            if let prize = goal.reward {
                                Label(prize.description, systemImage: prize.tier.symbol).foregroundStyle(prize.tier.color)
                            }
                        }
                    }
                    Section("Session history · \(hours(p.total)) h") {
                        ForEach(p.sessions.reversed()) { session in
                            VStack(alignment: .leading, spacing: 5) {
                                LabeledContent(Rules.date(session.at).formatted(date: .abbreviated, time: .shortened),
                                               value: "\(hours(session.hundredths)) h")
                                Label(session.reward.description, systemImage: session.reward.tier.symbol)
                                    .font(.caption).foregroundStyle(session.reward.tier.color)
                            }
                        }
                    }
                    Button(p.archived ? "Resume practice" : "Pause practice") {
                        if store.change({ state in
                            if let i = state.practices.firstIndex(where: { $0.id == id }) { state.practices[i].archived.toggle() }
                        }) { dismiss() }
                    }
                }.rpgPage().navigationTitle("Training").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Done") { dismiss() } }
                    .sheet(item: $claimed) { goal in
                        if let reward = goal.reward {
                            VStack(spacing: 16) {
                                Text(goal.name).font(.headline)
                                RewardReveal(reward: reward, tier: goal.tier, finished: $finished)
                                Button(finished ? "Done" : "Skip") {
                                    if finished { claimed = nil } else { finished = true }
                                }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                                    .accessibilityIdentifier("fetchRewardDone")
                            }.padding().frame(maxWidth: .infinity, maxHeight: .infinity).rpgPage().tint(RPGTheme.gold)
                        }
                    }
                    .sheet(isPresented: $logging) { LogPractice(practice: p) }
                    .sheet(isPresented: $editing) { PracticeEditor(original: p) }
                    .sheet(isPresented: $training) { TrainingEditor(linked: p) }
                    .confirmationDialog("Cancel this quest and keep practicing?", isPresented: $cancelGoal, titleVisibility: .visible) {
                        Button("Cancel quest", role: .destructive) {
                            store.change { state in
                                guard let i = state.practices.firstIndex(where: { $0.id == id }),
                                      state.practices[i].goal != nil else { return }
                                state.practices[i].goals.removeLast()
                            }
                        }
                    }
            }
        }.tint(RPGTheme.gold)
    }
}

struct PracticeEditor: View {
    var startingClassID: String? = nil
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    var original: Practice? = nil
    var created: ((String) -> Void)? = nil
    @State private var name = ""
    @State private var classID = ""
    @State private var skillID = ""
    @State private var planned = "0.5"
    @State private var frequency = Practice.Frequency.daily
    @State private var weekday = Calendar.current.component(.weekday, from: Date())
    @State private var estimate = QuestEstimate.thirty
    @State private var overrideTier: PresentTier?
    @State private var creatingClass = false
    @State private var creatingSkill = false
    @State private var error: String?
    @State private var loaded = false

    private var entry: CharacterClass? { store.state.classes.first { $0.id == classID } }
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(spacing: 10) {
                        TextField("Practice name", text: $name).font(.headline).frame(minHeight: 40)
                        Divider()
                        if !store.state.classes.isEmpty {
                            LabeledContent("Class") {
                                Picker("Class", selection: $classID) {
                                    ForEach(store.state.classes) { Text($0.name).tag($0.id) }
                                }.labelsHidden().disabled(original != nil)
                            }.frame(minHeight: 40)
                        }
                        if let entry {
                            LabeledContent("Skill") {
                                Picker("Skill", selection: $skillID) {
                                    ForEach(entry.skills) { Text($0.name).tag($0.id) }
                                }.labelsHidden().disabled(original != nil)
                            }.frame(minHeight: 40)
                        }
                        if original == nil {
                            HStack {
                                Button("New class", systemImage: "plus") { creatingClass = true }
                                Spacer()
                                if entry != nil { Button("New skill", systemImage: "plus") { creatingSkill = true } }
                            }.font(.subheadline)
                        }
                        Divider()
                        LabeledContent("Repeat") {
                            Picker("Repeat", selection: $frequency) {
                                ForEach(Practice.Frequency.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }.labelsHidden()
                        }.frame(minHeight: 40)
                        if frequency == .weekly {
                            LabeledContent("Day") {
                                Picker("Day", selection: $weekday) {
                                    ForEach(1...7, id: \.self) { Text(Calendar.current.weekdaySymbols[$0 - 1]).tag($0) }
                                }.labelsHidden()
                            }.frame(minHeight: 40)
                        }
                        HStack {
                            Text("Planned hours")
                            TextField("Hours", text: $planned).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .foregroundStyle(RPGTheme.gold)
                        }.frame(minHeight: 44)
                        if readHours(planned) == nil { Text("Enter 0.01–24 hours, up to two decimal places.").font(.caption) }
                    }.padding(14).background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 14))
                    PresentOptions(estimate: $estimate, overrideTier: $overrideTier)
                    Text("Only the time you log earns skill XP. Estimated time suggests a present.").font(.footnote).foregroundStyle(RPGTheme.muted)
                    if let error { Text(error).foregroundStyle(RPGTheme.damage) }
                }.padding()
            }.rpgPage().scrollDismissesKeyboard(.interactively)
                .navigationTitle(original == nil ? "New practice" : "Edit practice").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: save).accessibilityIdentifier("savePractice")
                            .disabled(!(1...90).contains(clean.count) || readHours(planned) == nil || skillID.isEmpty)
                    }
                }
                .onAppear {
                    guard !loaded else { return }
                    loaded = true
                    classID = original?.classID ?? startingClassID ?? store.state.classes.first?.id ?? ""
                    skillID = original?.skillID ?? entry?.skills.first?.id ?? ""
                    if let p = original {
                        name = p.name
                        planned = hours(p.planned)
                        estimate = p.estimate
                        overrideTier = p.overrideTier
                        frequency = p.frequency
                        weekday = p.weekday
                    }
                }
                .onChange(of: classID) { _, _ in
                    if entry?.skills.contains(where: { $0.id == skillID }) != true { skillID = entry?.skills.first?.id ?? "" }
                }
                .onChange(of: store.state.classes.count) { _, _ in classID = store.state.classes.last?.id ?? "" }
                .onChange(of: entry?.skills.count) { old, _ in
                    if creatingSkill && old != nil { skillID = entry?.skills.last?.id ?? "" }
                }
                .sheet(isPresented: $creatingClass) { ClassEditor(entry: nil) }
                .sheet(isPresented: $creatingSkill) { SkillEditor(classId: classID, skill: nil) }
        }.tint(RPGTheme.gold)
    }

    private func save() {
        guard let planned = readHours(planned) else { return }
        var p = original ?? Practice(name: clean, classID: classID, skillID: skillID)
        p.name = clean
        p.frequency = frequency
        p.weekday = weekday
        p.planned = planned
        p.estimate = estimate
        p.overrideTier = overrideTier
        if store.change({ state in
            if let i = state.practices.firstIndex(where: { $0.id == p.id }) { state.practices[i] = p }
            else { state.practices.append(p) }
        }) { created?(p.id); dismiss() }
        else { error = store.error }
    }
}


private struct TrainingEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    var linked: Practice? = nil
    @State private var practiceID = ""
    @State private var name = ""
    @State private var target = "10"
    @State private var fetch = FetchDraft()
    @State private var estimate = QuestEstimate.five
    @State private var overrideTier: PresentTier?
    @State private var creating = false
    @State private var error: String?
    @State private var loaded = false

    private var available: [Practice] {
        if let linked { return [linked] }
        return store.state.practices.filter { !$0.archived && $0.goal == nil }
    }
    private var practice: Practice? { available.first { $0.id == practiceID } }
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var minimumTarget: Int {
        guard let linked, let goal = linked.goal else { return 1 }
        if fetch.enabled && linked.remaining(goal) == 0 { return goal.target }
        return linked.sessions.count - goal.start + 1
    }
    private var count: Int? {
        guard let n = Int(target), n >= minimumTarget, n <= 9999 else { return nil }
        return n
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        TextField("Quest name", text: $name).font(.headline).frame(minHeight: 40)
                        Divider()
                        if !available.isEmpty {
                            HStack {
                                Text("Count practice")
                                Spacer()
                                Picker("Practice", selection: $practiceID) {
                                    ForEach(available) { p in
                                        Text(p.name).tag(p.id)
                                    }
                                }.labelsHidden().disabled(linked != nil)
                            }
                            if let practice {
                                Text(practice.skill(in: store.state)).font(.footnote).foregroundStyle(RPGTheme.muted)
                            }
                        } else {
                            Text("Choose a practice without an active training quest, or create a new practice.").font(.subheadline)
                        }
                        if linked == nil { Button("New practice", systemImage: "plus") { creating = true } }
                        Divider()
                        HStack {
                            Text("Sessions")
                            Spacer()
                            TextField("Session target", text: $target).keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing).frame(width: 65).foregroundStyle(RPGTheme.gold)
                            Stepper("Sessions", value: Binding(get: { count ?? min(minimumTarget, 9999) }, set: { target = String($0) }),
                                    in: min(minimumTarget, 9999)...9999).labelsHidden()
                        }
                        if let p = practice, let count {
                            Text("\(count) × \(hours(p.planned)) h · \(hours(count * p.planned)) h planned")
                                .font(.subheadline).foregroundStyle(RPGTheme.xp)
                        } else if count == nil { Text("Choose \(minimumTarget)–9,999 sessions.").foregroundStyle(RPGTheme.damage) }
                    }.padding(14).background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 14))
                    PresentOptions(estimate: $estimate, overrideTier: $overrideTier)
                    FetchFields(draft: $fetch).padding(14).background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 14))
                    Text(fetch.enabled ? "Finish all sessions and collect every item to earn the quest present. Each practice still earns its own present." : "Estimate the whole quest. Each new session counts once and earns its own present. The final session also earns this quest’s present.")
                        .font(.footnote).foregroundStyle(RPGTheme.muted)
                    if let error { Text(error).foregroundStyle(RPGTheme.damage) }
                }.padding()
            }.rpgPage().scrollDismissesKeyboard(.interactively)
                .navigationTitle(linked?.goal == nil ? "New training quest" : "Edit training quest")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: save).accessibilityIdentifier("saveTraining")
                            .disabled(!fetch.valid || practice == nil || count == nil || !(1...90).contains(clean.count))
                    }
                }
                .onAppear {
                    guard !loaded else { return }
                    loaded = true
                    practiceID = available.first?.id ?? ""
                    if let g = linked?.goal {
                        name = g.name
                        target = String(g.target)
                        fetch = FetchDraft(g.fetch)
                        estimate = g.estimate
                        overrideTier = g.overrideTier
                    }
                }
                .sheet(isPresented: $creating) { PracticeEditor(created: { practiceID = $0 }) }
        }.tint(RPGTheme.gold)
    }

    private func save() {
        guard let p = practice, let count else { return }
        let goal = TrainingQuest(id: p.goal?.id ?? UUID().uuidString, name: clean, start: p.goal?.start ?? p.sessions.count,
                                 target: count, estimate: estimate, overrideTier: overrideTier, fetch: fetch.list)
        var updated = false
        let saved = store.change { state in
            guard let i = state.practices.firstIndex(where: { $0.id == p.id }),
                  state.practices[i].goal?.id == p.goal?.id else { return }
            if p.goal != nil { state.practices[i].goals.removeLast() }
            state.practices[i].goals.append(goal)
            updated = true
        }
        if saved && updated { dismiss() } else { error = store.error ?? "Reopen this practice and try again." }
    }
}

private struct LogPractice: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    // Keep the pre-session goal stable when the parent refreshes after saving.
    @State private var practice: Practice
    @State private var draft: String
    @State private var error: String?
    @State private var saved: Practice?
    @State private var opening = false
    @State private var second = false
    @State private var finished = false

    init(practice: Practice) {
        _practice = State(initialValue: practice)
        _draft = State(initialValue: hours(practice.planned))
    }

    private var amount: Int? { readHours(draft) }
    private var total: Int { store.state.practiceTotal(classID: practice.classID, skillID: practice.skillID) }
    private var final: Bool {
        guard let goal = practice.goal else { return false }
        return goal.fetch?.ready != false && practice.sessions.count + 1 - goal.start == goal.target
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let saved { results(saved) } else { form }
                }.padding()
            }.rpgPage().scrollDismissesKeyboard(.interactively)
                .navigationTitle(saved == nil ? "Log practice" : final ? "Quest complete" : "Practice logged")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if saved == nil {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    }
                }
        }.tint(RPGTheme.gold)
    }

    private var form: some View {
        Group {
            VStack(alignment: .leading, spacing: 10) {
                Label(practice.name, systemImage: "scope").font(.title3.bold())
                Text(practice.skill(in: store.state)).foregroundStyle(RPGTheme.muted)
                Divider()
                Text("Focused practice time").font(.subheadline.bold())
                HStack {
                    Button { draft = hours(max(1, (amount ?? practice.planned) - 25)) } label: {
                        Image(systemName: "minus").frame(width: 44, height: 44)
                    }.accessibilityLabel("Subtract 15 minutes")
                    TextField("Actual hours", text: $draft).keyboardType(.decimalPad)
                        .multilineTextAlignment(.center).font(.title2.bold()).accessibilityIdentifier("actualHours")
                    Text("hours").foregroundStyle(RPGTheme.muted)
                    Button { draft = hours(min(2400, (amount ?? practice.planned) + 25)) } label: {
                        Image(systemName: "plus").frame(width: 44, height: 44)
                    }.accessibilityLabel("Add 15 minutes")
                }.background(RPGTheme.paper, in: RoundedRectangle(cornerRadius: 12))
                if let amount {
                    Text("\(hours(amount * 60)) minutes").font(.footnote).foregroundStyle(RPGTheme.muted)
                } else { Text("Enter 0.01–24 hours using up to two decimals.").foregroundStyle(RPGTheme.damage) }
            }.padding().metalPanel()
            VStack(alignment: .leading, spacing: 12) {
                if let goal = practice.goal {
                    let remaining = practice.remaining(goal)
                    Text(goal.name).font(.headline)
                    if remaining > 0 {
                        Text("\(remaining) → \(remaining - 1) sessions left").foregroundStyle(PresentTier.epic.color)
                    } else { Text("Session target met").foregroundStyle(PresentTier.epic.color) }
                    if let list = goal.fetch {
                        Label(list.summary, systemImage: "cart").foregroundStyle(Domain.physical.meterColor)
                    }
                    Divider()
                }
                present("Practice present", practice.tier)
                if final, let goal = practice.goal { present("Quest present", goal.tier) }
            }.padding().background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 14))
            Text("After this session").font(.subheadline)
            PracticeMeter(total: total + (amount ?? 0))
            Button(action: log) {
                Text(final ? "Log session & finish quest" : "Log session").font(.headline).frame(maxWidth: .infinity, minHeight: 40)
            }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper).disabled(amount == nil)
                .accessibilityIdentifier("confirmPractice")
            if let error { Text(error).foregroundStyle(RPGTheme.damage) }
        }
    }

    private func present(_ title: String, _ tier: PresentTier) -> some View {
        HStack {
            Text(title)
            Spacer()
            Label(tier.rawValue, systemImage: tier.symbol).foregroundStyle(tier.color)
        }
    }

    @ViewBuilder private func results(_ p: Practice) -> some View {
        if let session = p.sessions.last {
            let bonus = final ? p.goals.last?.reward : nil
            if opening {
                let reward = second ? bonus ?? session.reward : session.reward
                Text(second ? "Training quest" : "Practice").font(.headline).foregroundStyle(RPGTheme.gold)
                    .frame(maxWidth: .infinity)
                RewardReveal(reward: reward, tier: second ? p.goals.last?.tier ?? p.tier : p.tier, finished: $finished)
                    .id(second).frame(maxWidth: .infinity).multilineTextAlignment(.center)
                Button(finished ? (bonus != nil && !second ? "Next present" : "Done") : "Skip") {
                    if !finished { finished = true }
                    else if bonus != nil && !second { finished = false; second = true }
                    else { dismiss() }
                }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper).frame(maxWidth: .infinity)
                    .accessibilityIdentifier("practiceReveal")
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    if final, let goal = p.goals.last { GoalSummary(practice: p, goal: goal) }
                    else {
                        Label(p.name, systemImage: "checkmark.seal.fill")
                            .font(.title2.bold()).foregroundStyle(RPGTheme.gold)
                    }
                    Text(practice.skill(in: store.state)).foregroundStyle(RPGTheme.muted)
                    PracticeAwardView(award: SkillAward(total: total, gained: session.hundredths))
                    Divider()
                    present("Practice present", practice.tier)
                    if let bonusTier = p.goals.last?.tier, final { present("Quest present", bonusTier) }
                }.padding().metalPanel()
                Button { opening = true } label: {
                    Text(final ? "Open both presents" : "Open present").font(.headline).frame(maxWidth: .infinity, minHeight: 40)
                }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                if let next = p.nextOccurrence(after: Date()) {
                    Text(Calendar.current.isDateInTomorrow(next) ? "Practice returns tomorrow." :
                            "Next practice on " + next.formatted(.dateTime.weekday(.wide)) + ".")
                        .font(.footnote).foregroundStyle(RPGTheme.muted)
                }
            }
        }
    }

    private func log() {
        guard saved == nil, let amount else { return }
        var logged = false
        let committed = store.change {
            logged = $0.logPractice(practice.id, hundredths: amount, expectedCount: practice.sessions.count)
        }
        if committed && logged {
            saved = store.state.practices.first { $0.id == practice.id }
            store.playSound()
        } else { error = store.error ?? "This practice has changed. Reopen it to log a session." }
    }
}

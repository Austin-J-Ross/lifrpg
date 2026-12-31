import SwiftUI

struct RoutineItem: Identifiable {
    enum Source {
        case practice(Practice)
        case habit(String, TraitHabit)
    }
    let id: String
    let source: Source
    let name: String
    let duration: String
    let subtitle: String
    let benefit: String?
    let tier: PresentTier
    let date: Date
    var today: Bool { Calendar.current.isDateInToday(date) }
    var isPractice: Bool { if case .practice = source { return true }; return false }

    static func items(in state: AppState, practices: Bool, habits: Bool) -> [Self] {
        let now = Date()
        var items: [Self] = []
        if practices {
            for p in state.practices where !p.archived {
                guard let day = p.scheduled(now) ? now : p.nextOccurrence(after: now) else { continue }
                let minutes = max(1, Int((Double(p.planned) * 0.6).rounded()))
                items.append(Self(id: "practice-" + p.id, source: .practice(p), name: p.name,
                                  duration: "\(minutes) min", subtitle: p.skill(in: state),
                                  benefit: nil, tier: p.tier, date: day))
            }
        }
        if habits {
            for trait in state.traits {
                let progress = trait.dailyProgress(on: now)
                let rank = trait.rank > 0 ? " " + trait.label.replacingOccurrences(of: "Rank ", with: "") : ""
                for h in trait.habits {
                    guard let day = h.nextDate(now) else { continue }
                    let today = Calendar.current.isDate(day, inSameDayAs: now)
                    let bonus = today ? progress : nil
                    let benefit = [bonus, h.recoveryText(in: state)].compactMap { $0 }.joined(separator: " · ")
                    items.append(Self(id: "habit-" + h.id, source: .habit(trait.id, h), name: h.name,
                                      duration: h.estimate.rawValue, subtitle: trait.name + rank,
                                      benefit: benefit.isEmpty ? nil : benefit, tier: h.tier, date: day))
                }
            }
        }
        return items.sorted { $0.date < $1.date }
    }
}

struct RoutineCard: View {
    let item: RoutineItem
    @Binding var training: TrainingSheet?
    @Binding var traitSheet: TraitSheet?
    @EnvironmentObject private var store: RPGStore
    @State private var stopping = false

    private var linkedTraining: String? {
        guard case .practice(let practice) = item.source, let goal = practice.goal,
              practice.remaining(goal) > 0 else { return nil }
        return goal.name
    }

    private func edit() {
        switch item.source {
        case .practice(let p): training = .edit(p)
        case .habit(let id, let h): traitSheet = .edit(id, h)
        }
    }

    private func complete() {
        switch item.source {
        case .practice(let p): training = .log(p)
        case .habit(_, let h): traitSheet = .complete(h)
        }
    }

    var body: some View {
        QuestPanel(title: item.name, symbol: item.isPractice ? "scope" : QuestKind.habit.symbol,
                   tint: item.isPractice ? RPGTheme.xp : QuestKind.habit.color, complete: complete,
                   available: item.today) {
            TaskCardLines(title: item.name, tier: item.tier, duration: item.duration,
                          context: item.subtitle, date: item.date, recurring: item.isPractice,
                          training: linkedTraining, effect: item.benefit, tint: Domain.physical.meterColor)
        }
        .completionSwipe(blockedBy: item.today ? nil : "Available on the scheduled day.", action: complete)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(item.isPractice ? "Pause" : "Cancel habit", systemImage: item.isPractice ? "pause" : "xmark",
                   role: .destructive) { stopping = true }
            Button("Edit", systemImage: "pencil", action: edit).tint(RPGTheme.slate)
        }
        .contextMenu {
            if item.today { Button("Complete", action: complete) }
            Button("Edit", action: edit)
            if case .practice(let p) = item.source {
                Button("Training details") { training = .detail(p.id) }
            }
            Button(item.isPractice ? "Pause practice" : "Cancel habit", role: .destructive) { stopping = true }
        }
        .confirmationDialog(item.isPractice ? "Pause practice and keep your progress?" : "Stop this recurring habit?",
                            isPresented: $stopping, titleVisibility: .visible) {
            Button(item.isPractice ? "Pause practice" : "Stop habit", role: .destructive) {
                store.change { state in
                    switch item.source {
                    case .practice(let p):
                        if let i = state.practices.firstIndex(where: { $0.id == p.id }) { state.practices[i].archived = true }
                    case .habit(let id, let h):
                        if let i = state.traits.firstIndex(where: { $0.id == id }) {
                            state.traits[i].habits.removeAll { $0.id == h.id }
                        }
                    }
                }
            }
        }
    }
}

private extension TraitHabit {
    func recoveryText(in state: AppState) -> String? {
        let domains = self.domains.filter(state.questDomains.contains)
        guard !domains.isEmpty else { return nil }
        return domains.map { "+\(recovery) \($0.points)" }.joined(separator: "  ")
    }
}

enum TraitSheet: Identifiable {
    case edit(String?, TraitHabit?)
    case complete(TraitHabit)
    var id: String {
        switch self {
        case .edit(_, let h): "edit-" + (h?.id ?? "new")
        case .complete(let h): h.id
        }
    }
    @ViewBuilder var screen: some View {
        switch self {
        case .edit(let id, let h): HabitEditor(parent: id, original: h)
        case .complete(let h): HabitCompletion(habit: h)
        }
    }
}

struct TraitSummary: View {
    let trait: PersonalTrait
    var body: some View {
        let now = Date()
        let today = trait.habits.filter { $0.due(on: now) }
        let done = today.filter { $0.completed(on: now) }.count
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "leaf")
                Text(trait.name).font(.custom("Georgia", size: 20, relativeTo: .headline))
                Spacer()
                Text(trait.label).font(.subheadline.bold())
            }.foregroundStyle(RPGTheme.gold)
            ProgressView(value: Double(trait.points), total: Double(trait.next)).tint(Domain.physical.meterColor)
            HStack {
                Text("\(trait.points) / \(trait.next) pts").bold().foregroundStyle(Domain.physical.meterColor)
                Spacer()
                Text(today.isEmpty ? (trait.habits.isEmpty ? "Add a habit" : "Rest day") : "\(done) of \(today.count) today")
                    .foregroundStyle(RPGTheme.muted)
            }.font(.footnote)
        }.padding(16).metalPanel()
    }
}

struct TraitDetail: View {
    @EnvironmentObject private var store: RPGStore
    let id: String
    @State private var sheet: TraitSheet?
    @State private var editing = false
    @State private var cancel: TraitHabit?
    var body: some View {
        if let t = store.state.traits.first(where: { $0.id == id }) {
            List {
                TraitSummary(trait: t).listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 7, leading: 3, bottom: 7, trailing: 3))
                Section {
                    ForEach(t.habits) { h in
                        let complete = h.completed(on: Date())
                        let today = h.due(on: Date()) && !complete
                        HStack {
                            Button { sheet = .complete(h) } label: {
                                Image(systemName: complete ? "checkmark.circle.fill" : "arrow.clockwise")
                                    .foregroundStyle(today || complete ? Domain.physical.meterColor : RPGTheme.muted)
                                    .frame(width: 44, height: 44)
                            }.disabled(!today).accessibilityLabel("Complete \(h.name)")
                            Button { sheet = .edit(id, h) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(h.name).foregroundStyle(RPGTheme.ink)
                                    Text((complete ? "Done" : today ? "Today" : "Rest day") + (h.recoveryText(in: store.state).map { " · " + $0 } ?? ""))
                                        .font(.caption).foregroundStyle(RPGTheme.muted)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.accessibilityLabel("Edit \(h.name)")
                            Image(systemName: h.tier.symbol).foregroundStyle(h.tier.color)
                        }.buttonStyle(.borderless)
                            .swipeActions(allowsFullSwipe: false) {
                                Button("Cancel habit", role: .destructive) { cancel = h }
                            }
                    }
                    Button("Add habit", systemImage: "plus") { sheet = .edit(id, nil) }
                } header: { Text("Habits") } footer: {
                    Text("Finish all scheduled habits for +2 points once a day. Each midnight costs 1 point, down to zero. Missing a habit causes no health damage.")
                }.listRowBackground(RPGTheme.panel)
                Section {
                    Label("Rank V · Epic loot box", systemImage: t.earnedFive ? "checkmark.circle.fill" : PresentTier.epic.symbol)
                        .foregroundStyle(PresentTier.epic.color)
                    Label("Rank X · Legendary loot box", systemImage: t.earnedTen ? "checkmark.circle.fill" : PresentTier.legendary.symbol)
                        .foregroundStyle(RPGTheme.gold)
                } header: { Text("Rank bonuses · Every 5 ranks") } footer: {
                    Text("Each bonus is awarded once per trait, in addition to the habit loot box.")
                }.listRowBackground(RPGTheme.panel)
            }.rpgPage().navigationTitle("Trait").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Rename") { editing = true } }
                .sheet(isPresented: $editing) { TraitEditor(original: t) }
                .sheet(item: $sheet) { $0.screen }
                .confirmationDialog("Stop this habit?", isPresented: Binding(get: { cancel != nil }, set: { if !$0 { cancel = nil } }),
                                    titleVisibility: .visible) {
                    Button("Stop habit", role: .destructive) {
                        guard let h = cancel else { return }
                        store.change { state in
                            if let i = state.traits.firstIndex(where: { $0.id == id }) {
                                state.traits[i].habits.removeAll { $0.id == h.id }
                            }
                        }
                    }
                }
        }
    }
}

struct TraitEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    var original: PersonalTrait? = nil
    var created: ((String) -> Void)? = nil
    @State private var name = ""
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Trait name", text: $name)
                } footer: { Text("Examples include Organized, Mindful and Early Riser.") }
            }.rpgPage().navigationTitle(original == nil ? "New trait" : "Rename trait").navigationBarTitleDisplayMode(.inline)
                .onAppear { name = original?.name ?? "" }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let t = original ?? PersonalTrait(name: clean)
                            if store.change({ state in
                                if let i = state.traits.firstIndex(where: { $0.id == t.id }) { state.traits[i].name = clean }
                                else { state.traits.append(t) }
                            }) { created?(t.id); dismiss() }
                        }.disabled(!(1...90).contains(clean.count) || store.state.traits.contains {
                            $0.id != original?.id && $0.name.lowercased() == clean.lowercased()
                        }).accessibilityIdentifier("saveTrait")
                    }
                }
        }.tint(RPGTheme.gold)
    }
}


private struct HabitEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @State private var parent: String
    @State private var habit: TraitHabit
    @State private var creating = false
    @State private var error: String?
    private let editing: Bool
    init(parent: String?, original: TraitHabit?) {
        _parent = State(initialValue: parent ?? "")
        _habit = State(initialValue: original ?? TraitHabit(name: ""))
        editing = original != nil
    }

    private var clean: String { habit.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Habit name", text: $habit.name).font(.headline).frame(minHeight: 44)
                        Divider()
                        if !store.state.traits.isEmpty {
                            LabeledContent("Trait") {
                                Picker("Trait", selection: $parent) {
                                    ForEach(store.state.traits) { Text($0.name).tag($0.id) }
                                }.labelsHidden().disabled(editing)
                            }
                        }
                        if !editing { Button("New trait", systemImage: "plus") { creating = true }.frame(minHeight: 44) }
                        Divider()
                        Text(habit.weekdays.count == 7 ? "Every day" : "Repeat on").font(.subheadline.bold())
                        HStack(spacing: 3) {
                            ForEach(0..<7, id: \.self) { index in
                                let day = (Calendar.current.firstWeekday - 1 + index) % 7 + 1
                                let active = habit.weekdays.contains(day)
                                Button {
                                    if active { habit.weekdays.remove(day) } else { habit.weekdays.insert(day) }
                                } label: {
                                    Text(Calendar.current.veryShortWeekdaySymbols[day-1]).font(.subheadline.bold())
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .foregroundStyle(active ? RPGTheme.gold : RPGTheme.muted)
                                        .background(active ? RPGTheme.gold.opacity(0.13) : RPGTheme.paper, in: RoundedRectangle(cornerRadius: 8))
                                }.accessibilityLabel(Calendar.current.weekdaySymbols[day-1]).accessibilityAddTraits(active ? .isSelected : [])
                            }
                        }
                    }.padding(14).background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 14))
                    if !store.state.questDomains.isEmpty {
                        Text("Restore on completion (optional)").font(.subheadline.bold())
                        HStack {
                            ForEach(store.state.questDomains) { domain in
                                let active = habit.domains.contains(domain)
                                Button {
                                    if active { habit.domains.removeAll { $0 == domain } } else { habit.domains.append(domain) }
                                } label: {
                                    Label(domain.points, systemImage: domain.hudSymbol).font(.subheadline.bold())
                                        .foregroundStyle(domain.meterColor).frame(maxWidth: .infinity, minHeight: 44)
                                        .background(active ? domain.meterColor.opacity(0.17) : RPGTheme.slate, in: RoundedRectangle(cornerRadius: 10))
                                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(active ? domain.meterColor : RPGTheme.muted.opacity(0.2)))
                                        .overlay(alignment: .topTrailing) {
                                            if active { Image(systemName: "checkmark").font(.caption2).foregroundStyle(domain.meterColor).padding(4) }
                                        }
                                }.accessibilityLabel(domain.points).accessibilityAddTraits(active ? .isSelected : [])
                            }
                        }
                    }
                    if habit.recoveryText(in: store.state) != nil {
                        Stepper("+\(habit.recovery) per selected bar", value: $habit.recovery, in: 1...100)
                            .font(.subheadline).foregroundStyle(RPGTheme.muted)
                    }
                    PresentOptions(estimate: $habit.estimate, overrideTier: $habit.overrideTier)
                    if let error { Text(error).foregroundStyle(RPGTheme.damage) }
                }.padding()
            }.rpgPage().scrollDismissesKeyboard(.interactively).navigationTitle(editing ? "Edit habit" : "New habit")
                .navigationBarTitleDisplayMode(.inline)
                .onAppear { if parent.isEmpty { parent = store.state.traits.first?.id ?? "" } }
                .sheet(isPresented: $creating) { TraitEditor(created: { parent = $0 }) }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: save).accessibilityIdentifier("saveTraitHabit")
                            .disabled(parent.isEmpty || !(1...90).contains(clean.count) || habit.weekdays.isEmpty)
                    }
                }
        }.tint(RPGTheme.gold)
    }

    private func save() {
        var item = habit
        item.name = clean
        var changed = false
        let saved = store.change { state in
            guard let i = state.traits.firstIndex(where: { $0.id == parent }) else { return }
            if let j = state.traits[i].habits.firstIndex(where: { $0.id == item.id }) {
                item.completedAt = state.traits[i].habits[j].completedAt
                state.traits[i].habits[j] = item
            } else if !editing { state.traits[i].habits.append(item) }
            else { return }
            changed = true
        }
        if saved && changed { dismiss() } else { error = store.error ?? "Reopen this habit and try again." }
    }
}

private struct HabitCompletion: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let habit: TraitHabit
    @State private var result: HabitResult?
    @State private var second = false
    @State private var finished = false
    @State private var error: String?

    var body: some View {
        let parent = store.state.traits.first { $0.habits.contains(where: { $0.id == habit.id }) }
        VStack(spacing: 16) {
            Spacer()
            Text(habit.name).font(.title2.bold())
            if let parent {
                Text("\(parent.name) · \(parent.label) · \(parent.points) pts").foregroundStyle(RPGTheme.gold)
            }
            if let result {
                if result.points > 0 { Text("+\(result.points) trait points today").foregroundStyle(Domain.physical.meterColor) }
                if let bonus = result.bonusTier { Text("\(bonus.rawValue) rank bonus").foregroundStyle(bonus.color) }
                RewardReveal(reward: second ? result.bonus ?? result.reward : result.reward,
                             tier: second ? result.bonusTier ?? habit.tier : habit.tier, finished: $finished).id(second)
                Button(finished ? (!second && result.bonus != nil ? "Open rank bonus" : "Done") : "Skip") {
                    if !finished { finished = true }
                    else if !second && result.bonus != nil { finished = false; second = true }
                    else { dismiss() }
                }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
            } else {
                if let recovery = habit.recoveryText(in: store.state) {
                    Text(recovery).foregroundStyle(Domain.physical.meterColor)
                }
                Label(habit.tier.rawValue + " loot box", systemImage: habit.tier.symbol).foregroundStyle(habit.tier.color)
                Button("Confirm completion") {
                    var award: HabitResult?
                    if store.change({ award = $0.completeHabit(habit.id) }), let award {
                        result = award
                        store.playSound()
                    } else { error = store.error ?? "This habit is no longer due." }
                }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                Button("Cancel") { dismiss() }
                if let error { Text(error).foregroundStyle(RPGTheme.damage) }
            }
            Spacer()
        }.padding().frame(maxWidth: .infinity).multilineTextAlignment(.center).rpgPage().tint(RPGTheme.gold)
    }
}

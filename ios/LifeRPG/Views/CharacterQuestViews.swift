import SwiftUI

extension PresentTier {
    var art: GiftSample {
        switch self {
        case .common: .ordinary
        case .uncommon: .uncommon
        case .rare: .rare
        case .epic: .five
        case .legendary: .ten
        }
    }

    var symbol: String {
        switch self {
        case .common: "circle.fill"
        case .uncommon: "diamond.fill"
        case .rare: "star.fill"
        case .epic: "sparkles"
        case .legendary: "crown.fill"
        }
    }

    var color: Color {
        switch self {
        case .common: Color(red: 0.79, green: 0.84, blue: 0.91)
        case .uncommon: Color(red: 0.52, green: 0.86, blue: 0.65)
        case .rare: RPGTheme.xp
        case .epic: Color(red: 0.8, green: 0.61, blue: 1)
        case .legendary: RPGTheme.gold
        }
    }
}

private struct QuestChoice<Content: View>: View {
    let selected: Bool
    var tint = RPGTheme.gold
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: action) {
            content()
                .foregroundStyle(selected ? tint : RPGTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? tint.opacity(0.14) : RPGTheme.slate.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? tint : RPGTheme.muted.opacity(0.18), lineWidth: selected ? 1.5 : 1))
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(tint).padding(4).accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct GiftButtons: View {
    let tier: PresentTier
    let choose: (PresentTier) -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: type.isAccessibilitySize ? 2 : 5), spacing: 6) {
            ForEach(PresentTier.allCases, id: \.self) { option in
                QuestChoice(selected: tier == option, tint: option.color, action: { choose(option) }) {
                    VStack(spacing: 5) {
                        Image(systemName: option.symbol).font(.system(size: 18)).frame(height: 22)
                        Text(option.rawValue).font(.caption2.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.72)
                    }.foregroundStyle(option.color).padding(.horizontal, 2).padding(.vertical, 10)
                }
                .accessibilityLabel("\(option.rawValue) loot box")
                .accessibilityIdentifier("present." + option.rawValue)
            }
        }
    }
}

struct CharacterQuestEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    private let original: Quest?
    private let schedule: CharacterSchedule?
    private let defaults: Bool
    @State private var name: String
    @State private var due: Date
    @State private var fetch: FetchDraft
    @State private var options: CharacterOptions
    @State private var stop = false
    @State private var error: String?

    init(state: AppState, quest: Quest? = nil, plan: CharacterSchedule? = nil, defaults: Bool = false) {
        original = quest
        schedule = plan
        self.defaults = defaults
        _name = State(initialValue: quest?.title ?? plan?.title ?? "")
        _fetch = State(initialValue: FetchDraft(quest?.fetch ?? plan?.fetch))
        _due = State(initialValue: quest?.due ?? plan?.nextDue() ?? Date())
        var options = quest?.character?.options ?? plan?.options ?? state.characterDefaults ?? CharacterOptions()
        // Legacy selections can include FP alone or together with a second target.
        if options.targets.contains(.financial) {
            let targets = options.targets.filter { $0 != .financial }
            options.domain = targets.first
            if targets.count > 1 { options.additionalDomains = Array(targets.dropFirst()) }
        }
        _options = State(initialValue: options)
    }

    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var occurrence: Bool { original?.character?.scheduleID != nil }
    private var editing: Bool { original != nil || schedule != nil }
    private var earliest: Date {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        guard var last = schedule, last.generated > 0 else { return today }
        last.generated -= 1
        guard let previous = last.nextDue(), let next = cal.date(byAdding: .day, value: 1, to: previous) else { return today }
        return max(today, cal.startOfDay(for: next))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 19) {
                    if !defaults { identity }
                    PresentOptions(estimate: $options.estimate, overrideTier: $options.overrideTier)
                    if !fetch.enabled && !store.state.questDomains.isEmpty { damage }
                    if occurrence {
                        Text("Editing this occurrence only. Manage repeats in Character quests.")
                            .font(.footnote).foregroundStyle(RPGTheme.muted)
                    } else {
                        repetition
                    }
                    if let error { Text(error).foregroundStyle(RPGTheme.damage) }
                    if let schedule {
                        Button("Stop repeating", role: .destructive) { stop = true }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .confirmationDialog("Keep existing quests and stop future repeats?", isPresented: $stop, titleVisibility: .visible) {
                                Button("Stop future quests", role: .destructive) {
                                    if store.change({ $0.characterSchedules?.removeAll { $0.id == schedule.id } }) { dismiss() }
                                    else { error = store.error }
                                }
                            }
                    }
                }.padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button(action: save) {
                    Text(defaults ? "Save defaults" : editing ? "Save changes" : options.repeats ? "Create recurring quest" : "Create quest")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 40)
                }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                    .disabled(!defaults && (clean.isEmpty || clean.count > 90 || !fetch.valid))
                    .accessibilityIdentifier("saveCharacterQuest")
                    .padding(.horizontal, 16).padding(.vertical, 6).background(RPGTheme.paper)
            }
            .rpgPage().tint(RPGTheme.gold).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        Image(systemName: defaults ? "slider.horizontal.3" : "exclamationmark.circle")
                        Text(defaults ? "Quest defaults" : editing ? "Edit quest" : "New character quest")
                            .font(.custom("Georgia-Bold", size: 18)).minimumScaleFactor(0.76).lineLimit(1)
                    }.foregroundStyle(RPGTheme.gold)
                }
                if !defaults {
                    ToolbarItem(placement: .primaryAction) {
                        NavigationLink { CharacterQuestHub(fromEditor: true) } label: {
                            Image(systemName: "questionmark.circle")
                        }.accessibilityLabel("Character quests")
                    }
                }
            }
        }
    }

    private var identity: some View {
        VStack(spacing: 10) {
            TextField("Quest name", text: $name).font(.headline).frame(minHeight: 36)
            Divider()
            FetchFields(draft: $fetch)
            if options.repeats && !occurrence {
                DatePicker(fetch.enabled ? "Start date" : (schedule == nil ? "First due date" : "Next due"), selection: $due, in: earliest..., displayedComponents: .date)
            } else if !fetch.enabled {
                DatePicker("Due date", selection: $due, displayedComponents: .date)
            }
        }.padding(14).background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 13))
    }

    private var damage: some View {
        let affected = options.targets.filter(store.state.questDomains.contains)
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Damage domain").font(.subheadline.bold())
                Spacer()
                Text(affected.isEmpty ? "No damage" : affected.map(\.rawValue).joined(separator: ", ")).font(.footnote).foregroundStyle(RPGTheme.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: type.isAccessibilitySize ? 1 : 3)) {
                QuestChoice(selected: options.domain == nil, action: { options.domain = nil }) { Text("None").font(.subheadline) }
                ForEach(store.state.questDomains) { domain in
                    QuestChoice(selected: options.targets.contains(domain), tint: domain.meterColor, action: { options.domain = domain }) {
                        HStack(spacing: 5) {
                            Image(systemName: domain.hudSymbol).foregroundStyle(domain.meterColor)
                            Text(domain.points)
                        }.font(.subheadline.weight(.medium))
                    }.accessibilityLabel(domain.rawValue + " damage")
                }
            }
            if !affected.isEmpty {
                let points = affected.map(\.points).joined(separator: ", ")
                Stepper("−\(options.dailyDamage) \(points) per overdue day", value: $options.dailyDamage, in: 1...100)
                    .font(.subheadline).foregroundStyle(RPGTheme.muted)
            }
        }
    }

    private var repetition: some View {
        VStack(alignment: .leading, spacing: 10) {
            if schedule == nil {
                Toggle("Recurring", isOn: $options.repeats).tint(RPGTheme.gold)
                    .accessibilityIdentifier("recurringCharacterQuest")
            } else { Label("Recurring schedule", systemImage: "repeat").font(.headline) }
            if options.repeats {
                Divider()
                Stepper("Repeat every \(options.interval)", value: $options.interval, in: 1...365)
                Picker("Frequency", selection: $options.unit) {
                    ForEach(MaintenanceSchedule.Unit.allCases, id: \.self) {
                        Text($0.rawValue.capitalized + (options.interval == 1 ? "" : "s")).tag($0)
                    }
                }.pickerStyle(.segmented)
                if fetch.enabled {
                    Text("A fresh checklist appears on each start date.").font(.footnote).foregroundStyle(RPGTheme.muted)
                } else {
                    HStack {
                        Text("Show in log")
                        Spacer()
                        Picker("Advance notice", selection: $options.leadDays) {
                            ForEach(CharacterOptions.leads, id: \.self) { day in
                                Text(day == 0 ? "On due date" : "\(day) \(day == 1 ? "day" : "days") ahead").tag(day)
                            }
                        }.labelsHidden()
                    }
                    if !defaults {
                        let start = Calendar.current.date(byAdding: .day, value: -options.leadDays, to: due) ?? due
                        let release = Calendar.current.startOfDay(for: start) <= Date() ? "today" : start.formatted(date: .abbreviated, time: .omitted)
                        Text("Appears \(release). Each occurrence earns its own loot box.").font(.footnote).foregroundStyle(RPGTheme.muted)
                    }
                }
            }
            if defaults { Text("Applies to new character quests only.").font(.footnote).foregroundStyle(RPGTheme.muted) }
        }.padding(14).background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 13))
    }

    private func save() {
        var stale = false
        let saved = store.change { state in
            if defaults { state.characterDefaults = options; return }
            var options = self.options
            if fetch.enabled { options.domain = nil }
            let deadline = Rules.deadline(due)
            if options.repeats && !occurrence {
                var plan = CharacterSchedule(title: clean, options: options, firstDue: deadline, fetch: fetch.list?.fresh)
                if let schedule {
                    guard let index = state.characterPlans.firstIndex(of: schedule) else { stale = true; return }
                    plan.id = schedule.id
                    if options.interval == schedule.options.interval, options.unit == schedule.options.unit,
                       let next = schedule.nextDue(), Calendar.current.isDate(next, inSameDayAs: due) {
                        plan.generated = schedule.generated
                        plan.firstDue = schedule.firstDue
                    }
                    state.characterSchedules?[index] = plan
                } else {
                    if let original { state.quests.removeAll { $0.id == original.id } }
                    state.characterSchedules = state.characterPlans + [plan]
                }
                state.generateCharacterQuests()
            } else {
                var quest = Quest.characterQuest(clean, deadline: deadline, options: options, scheduleID: original?.character?.scheduleID)
                quest.setFetch(fetch.list)
                if let original {
                    guard let i = state.quests.firstIndex(where: { $0.id == original.id && $0.active }) else { stale = true; return }
                    quest.id = original.id
                    quest.damageDealt = state.quests[i].damageDealt
                    quest.damageByDomain = state.quests[i].damageByDomain
                    state.quests[i] = quest
                } else { state.quests.append(quest) }
            }
        }
        if stale { error = "This quest changed. Reopen it to edit the latest version." }
        else if saved { dismiss() }
        else { error = store.error }
    }
}

struct CharacterQuestHub: View {
    @EnvironmentObject private var store: RPGStore
    var fromEditor = false
    @State private var plan: CharacterSchedule?
    @State private var task: Quest?
    @State private var create = false
    @State private var defaults = false
    @State private var table = false

    var body: some View {
        List {
            Section("Settings") {
                Button { table = true } label: { Label("Reward table", systemImage: "medal.fill") }
                Button { defaults = true } label: { Label("Quest defaults", systemImage: "slider.horizontal.3") }
            }.listRowBackground(RPGTheme.panel)
            if !fromEditor {
                Section {
                    NavigationLink(value: Destination.quests) {
                        Label("Quest log", systemImage: "book.closed")
                    }
                    NavigationLink { TrainingHub() } label: {
                        Label("Training", systemImage: "figure.fencing")
                    }
                }.listRowBackground(RPGTheme.panel)
            }
            Section("Recurring quests") {
                if store.state.characterPlans.isEmpty {
                    Text("Turn on Recurring when creating a quest to see its schedule here.").foregroundStyle(RPGTheme.muted)
                }
                ForEach(store.state.characterPlans) { item in
                    Button { plan = item } label: {
                        row(item.title, item.frequency, item.nextDue(), item.options.tier)
                    }
                }
            }.listRowBackground(RPGTheme.panel)
            let singles = store.state.quests.filter { $0.active && $0.character != nil && $0.character?.scheduleID == nil }
            if !singles.isEmpty {
                Section("One-time quests") {
                    ForEach(singles) { item in
                        Button { task = item } label: {
                            row(item.title, item.fetch?.summary ?? "Due", item.due, item.character?.options.tier ?? .common)
                        }
                    }
                }.listRowBackground(RPGTheme.panel)
            }
        }
        .scrollContentBackground(.hidden).rpgPage().tint(RPGTheme.gold)
        .navigationTitle(fromEditor ? "Character quests" : "Quests").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !fromEditor {
                Button("New character quest", systemImage: "plus") { create = true }
            }
        }
        .sheet(item: $plan) { CharacterQuestEditor(state: store.state, plan: $0) }
        .sheet(item: $task) { CharacterQuestEditor(state: store.state, quest: $0) }
        .sheet(isPresented: $create) { CharacterQuestEditor(state: store.state) }
        .sheet(isPresented: $defaults) { CharacterQuestEditor(state: store.state, defaults: true) }
        .sheet(isPresented: $table) { NavigationStack { RewardsView(startOnTable: true) } }
    }

    private func row(_ title: String, _ subtitle: String, _ due: Date?, _ tier: PresentTier) -> some View {
        HStack {
            Image(systemName: tier.symbol).foregroundStyle(tier.color).accessibilityLabel(tier.rawValue)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).foregroundStyle(RPGTheme.ink)
                Text(subtitle + (due.map { " · " + $0.formatted(date: .abbreviated, time: .omitted) } ?? ""))
                    .font(.footnote).foregroundStyle(RPGTheme.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(RPGTheme.muted)
        }
    }
}

/// Everything one loot box gave, one line each.
struct RewardLines: View {
    @EnvironmentObject private var store: RPGStore
    let reward: QuestReward

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(reward.all.indices, id: \.self) { i in
                let item = reward.all[i]
                Label(item.description, systemImage: item.categoryID.flatMap { store.state.rewardChest?.category($0)?.symbol } ?? item.tier.symbol)
                    .foregroundStyle(item.tier.color)
            }
        }
    }
}

struct RewardReveal: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let reward: QuestReward
    let tier: PresentTier
    @Binding var finished: Bool
    @State private var start = Date()
    @State private var design = GiftDesign.random()
    var body: some View {
        let sample = reward.tier == .legendary && tier != .legendary ? GiftSample.surprise : reward.tier.art
        let name = reward.categoryID.flatMap { store.state.rewardChest?.category($0)?.symbol } ?? "star.fill"
        let icon = rewardArtwork(name, color: UIColor(reward.tier.color))
        return VStack(spacing: 0) {
            TimelineView(.animation(minimumInterval: 1/60, paused: finished || reduceMotion)) { frame in
                Canvas { context, size in
                    let scale = min(size.width/360, size.height/420)
                    let time = finished || reduceMotion ? sample.opening+1.3 : max(0, frame.date.timeIntervalSince(start))
                    context.withCGContext { cg in
                        cg.translateBy(x: (size.width-scale*360)/2, y: (size.height-scale*420)/2)
                        cg.scaleBy(x: scale, y: scale)
                        PresentArt(c: cg, design: design, sample: sample, wrapping: tier.art, rewardIcon: icon).render(time: time, still: reduceMotion)
                    }
                }
            }.aspectRatio(360.0/420, contentMode: .fit)
            Text(reward.description).font(.custom("Georgia-Bold", size: 24)).minimumScaleFactor(0.7)
                .accessibilityLabel("\(reward.tier.rawValue) reward, \(reward.description)")
                .opacity(finished ? 1 : 0)
            if let extras = reward.extras {
                VStack(spacing: 8) {
                    ForEach(extras.indices, id: \.self) { i in
                        let extra = extras[i]
                        HStack(spacing: 8) {
                            Image(systemName: extra.categoryID.flatMap { store.state.rewardChest?.category($0)?.symbol } ?? extra.tier.symbol)
                            Text("Bonus").font(.caption.bold())
                            Text(extra.description).font(.headline).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(extra.tier.color).padding(.horizontal, 14).padding(.vertical, 8)
                        .background(extra.tier.color.opacity(0.12), in: Capsule())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Bonus \(extra.tier.rawValue) reward, \(extra.description)")
                        .scaleEffect(finished || reduceMotion ? 1 : 0.6).opacity(finished ? 1 : 0)
                        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.4).delay(0.25 * Double(i + 1)), value: finished)
                    }
                }.padding(.top, 12)
            }
        }.task {
            guard !finished && !reduceMotion else { finished = true; return }
            do {
                try await Task.sleep(for: .seconds(sample.opening + 1.2))
                finished = true
            } catch {}
        }
    }
}


struct PresentOptions: View {
    @Binding var estimate: QuestEstimate
    @Binding var overrideTier: PresentTier?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        timing
        reward
    }

    private var timing: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Estimated time").font(.subheadline.bold())
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: type.isAccessibilitySize ? 2 : 3), spacing: 7) {
                ForEach(QuestEstimate.allCases, id: \.self) { time in
                    QuestChoice(selected: time == estimate, action: { estimate = time }) {
                        Text(time.rawValue).font(.subheadline.weight(.medium))
                    }
                }
            }
        }
    }

    private var reward: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Loot box").font(.subheadline.bold())
                Spacer()
                if overrideTier != nil {
                    Button("Use suggested") { overrideTier = nil }.font(.footnote.weight(.medium))
                } else {
                    Text("Suggested by time").font(.footnote).foregroundStyle(RPGTheme.muted)
                }
            }
            GiftButtons(tier: overrideTier ?? estimate.suggested) { tier in
                overrideTier = tier == estimate.suggested ? nil : tier
            }
        }
    }

}

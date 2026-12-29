import SwiftUI
import UIKit

enum RPGTheme {
    static let gold = Color(red: 0.94, green: 0.81, blue: 0.54)
    static let ink = Color(red: 0.95, green: 0.91, blue: 0.84)
    static let muted = Color(red: 0.79, green: 0.74, blue: 0.66)
    static let line = Color(red: 0.40, green: 0.34, blue: 0.25)
    static let xp = Color(red: 0.56, green: 0.82, blue: 1)
    static let damage = Color(red: 0.96, green: 0.61, blue: 0.53)
    static let paper = Color(red: 0.07, green: 0.065, blue: 0.08)
    static let panel = LinearGradient(colors: [Color(red: 0.21, green: 0.19, blue: 0.17),
        Color(red: 0.145, green: 0.135, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let background = RadialGradient(colors: [Color(red: 0.19, green: 0.16, blue: 0.13), paper],
                                           center: .top, startRadius: 0, endRadius: 550)
}

extension View {
    func rpgPage() -> some View {
        scrollContentBackground(.hidden)
            .background(RPGTheme.background.ignoresSafeArea())
            .toolbarBackground(RPGTheme.paper, for: .navigationBar)
    }

    func metalPanel() -> some View {
        background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(RPGTheme.line))
            .overlay(RoundedRectangle(cornerRadius: 8).inset(by: 3).strokeBorder(.black.opacity(0.32)))
    }
}

private enum Destination: Hashable {
    case classes, quests, shopping, stats(Domain)
}

extension Domain {
    var symbol: String {
        switch self {
        case .financial: "wallet.pass"
        case .mental: "brain.head.profile"
        case .physical: "heart.text.square"
        }
    }
    var stats: StatsKind {
        switch self {
        case .financial: .life
        case .mental: .mental
        case .physical: .physical
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: RPGStore
    @State private var path: [Destination] = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--screen-classes") { return [.classes] }
        if ProcessInfo.processInfo.arguments.contains("--screen-quests") { return [.quests] }
        #endif
        return []
    }()

    var body: some View {
        NavigationStack(path: $path) {
            QuestsView(home: true)
                .navigationDestination(for: Destination.self) { route in
                    switch route {
                    case .classes: ClassesView()
                    case .quests: QuestsView(home: false)
                    case .shopping: ShoppingView()
                    case .stats(let domain): StatsView(kind: domain.stats)
                    }
                }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 0) {
                Button { path = [] } label: {
                    Image(systemName: "exclamationmark").font(.title2.bold())
                        .frame(width: 44, height: 44).metalPanel()
                }.accessibilityLabel("Home").accessibilityIdentifier("homeShortcut").frame(maxWidth: .infinity)
                ForEach([Domain.financial, .mental, .physical]) { domain in
                    let hp = store.state.domainHealth?.domains[domain.rawValue]?.hp ?? 100
                    Button { path = [.stats(domain)] } label: {
                        HealthRing(domain: domain, hp: hp)
                    }
                    .accessibilityLabel("\(domain.rawValue) health")
                    .accessibilityValue("\(hp) of 100 HP")
                    .accessibilityHint("Open \(domain.stats.title)")
                    .frame(maxWidth: .infinity)
                }
                Button { path = [.shopping] } label: {
                    Image(systemName: "shippingbox").font(.title2)
                        .frame(width: 44, height: 44).metalPanel()
                }.accessibilityLabel("Shopping").frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain).foregroundStyle(RPGTheme.gold)
            .padding(.horizontal, 8).padding(.vertical, 9)
            .background(RPGTheme.panel.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Rectangle().fill(RPGTheme.line).frame(height: 1) }
        }
        .preferredColorScheme(.dark)
        .tint(RPGTheme.gold)
        .alert("LifeRPG", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK", role: .cancel) { store.error = nil }
        } message: { Text(store.error ?? "") }
    }
}

struct HealthRing: View {
    let domain: Domain
    let hp: Int
    var body: some View {
        let fraction = min(1, max(0, Double(hp) / 100))
        let color = Color(hue: fraction / 3, saturation: 0.56, brightness: 0.91)
        ZStack {
            Circle().fill(RPGTheme.paper).overlay(Circle().stroke(RPGTheme.line, lineWidth: 3))
            Circle().trim(from: 0, to: fraction).stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: domain.symbol).font(.title3).foregroundStyle(color)
        }.frame(width: 42, height: 42).padding(3)
    }
}

private struct CharacterBanner: View {
    @EnvironmentObject var store: RPGStore
    var body: some View {
        HStack(spacing: 12) {
            NavigationLink { ProfileView() } label: {
                PortraitView(portrait: store.state.profile.portrait, size: 58)
            }.accessibilityLabel("Edit profile")
            VStack(alignment: .leading, spacing: 4) {
                Text(store.state.profile.displayName)
                    .font(.custom("Georgia", size: 23, relativeTo: .title2)).foregroundStyle(RPGTheme.gold)
                if let level = store.state.classes.map(\.level).max() {
                    Text("Top class level \(level)").foregroundStyle(RPGTheme.muted).font(.subheadline)
                }
            }
            Spacer()
            Menu {
                NavigationLink("Quest log", value: Destination.quests)
                NavigationLink("Classes", value: Destination.classes)
                NavigationLink("Domain health") { HealthView() }
                NavigationLink("Completion sound") { SoundView() }
                NavigationLink("Siri & Shortcuts") { SiriHelpView() }
                NavigationLink("Backups") { BackupView() }
                NavigationLink("Settings & about") { MoreView() }
            } label: {
                Image(systemName: "line.3.horizontal").font(.title2).frame(width: 44, height: 44)
            }.accessibilityLabel("Menu")
        }.padding(.horizontal, 16).padding(.vertical, 12).background(RPGTheme.panel)
            .overlay(alignment: .bottom) { Rectangle().fill(RPGTheme.line).frame(height: 1) }
    }
}

extension QuestKind {
    var symbol: String { self == .habit ? "arrow.clockwise" : "exclamationmark" }
    var color: Color { self == .habit ? Color(red: 0.73, green: 0.80, blue: 0.63) : Color(red: 0.97, green: 0.79, blue: 0.33) }
}

private struct QuestCard: View {
    let quest: Quest
    let entry: CharacterClass?
    let complete: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let kind = quest.kind ?? .quest
        let overdue = quest.due < Date()
        let damage = quest.damageDealt ?? 0
        HStack(alignment: .top, spacing: 6) {
            Button(action: complete) {
                Image(systemName: quest.healingDomain == nil ? kind.symbol : "heart.fill").font(.title3.bold()).foregroundStyle(quest.healingDomain == nil ? kind.color : .green)
                    .frame(width: 34, height: 34).background(kind.color.opacity(0.09), in: Circle())
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.borderless).accessibilityLabel("Complete \(quest.title)")
            VStack(alignment: .leading, spacing: 6) {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                layout {
                    Text(quest.title).font(.headline).foregroundStyle(RPGTheme.ink).frame(maxWidth: .infinity, alignment: .leading)
                    if quest.healingDomain != nil, let size = quest.size {
                        Text("+\(size.healingHP) HP").font(.subheadline.bold()).foregroundStyle(.green).fixedSize()
                    } else {
                        Text("+\(quest.xp) XP").font(.subheadline.bold()).foregroundStyle(RPGTheme.xp).fixedSize()
                    }
                }
                if let domain = quest.healingDomain {
                    Text("\(domain.rawValue) · Healing quest").font(.subheadline)
                } else if let entry {
                    Text("\(entry.name) · \(entry.skills.first(where: { $0.id == quest.skillId })?.name ?? "")")
                        .font(.subheadline)
                    let targets = quest.targets(in: entry).map(\.rawValue).joined(separator: ", ")
                    Text(quest.noDamage ? "No damage" : "−\(quest.rate) HP/day · \(targets)")
                }
                HStack {
                    Text(quest.due, format: .dateTime.month().day().year()).foregroundStyle(overdue ? RPGTheme.damage : RPGTheme.gold)
                    Spacer()
                    if quest.healingDomain == nil { Text("Damage: \(damage) HP").foregroundStyle(damage > 0 ? RPGTheme.damage : RPGTheme.muted) }
                }
            }.font(.caption).foregroundStyle(RPGTheme.muted).padding(.vertical, 5)
        }
        .padding(.leading, 5).padding(.trailing, 14).padding(.vertical, 9).metalPanel()
        .overlay(alignment: .leading) {
            if overdue { Capsule().fill(RPGTheme.damage).frame(width: 3).padding(.vertical, 12) }
        }
    }
}

struct QuestsView: View {
    @EnvironmentObject var store: RPGStore
    var home: Bool
    @State private var healing: Domain?
    @State private var editing: Quest?
    @State private var newQuest = false
    @State private var firstClass = false
    @State private var completing: Quest?
    @State private var filter: QuestKind?
    @State private var deleting: Quest?
    @State private var focus: Domain?

    private var critical: Domain? {
        if let focus, store.state.reading(focus).critical { return focus }
        return Domain.allCases.first {
            let reading = store.state.reading($0)
            return reading.critical && reading.recoveryDismissed != true
        }
    }

    private var active: [Quest] {
        store.state.quests.filter { $0.active && (filter == nil || ($0.kind ?? .quest) == filter) }.sorted { a, b in
            if a.deadline != b.deadline { return a.deadline < b.deadline }
            return a.healingDomain != nil && b.healingDomain == nil
        }
    }
    private var controls: some View {
        HStack(spacing: 10) {
            ForEach(QuestKind.allCases) { kind in
                let selected = filter == kind
                Button { filter = selected ? nil : kind } label: {
                    Image(systemName: kind.symbol).font(.title3.bold())
                        .foregroundStyle(selected ? RPGTheme.paper : kind.color)
                        .frame(width: 44, height: 44)
                        .background(selected ? kind.color : .clear, in: Circle())
                        .overlay(Circle().strokeBorder(kind.color))
                }
                .accessibilityLabel(kind == .quest ? "Quests" : "Habits")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer()
            if !home || critical == nil {
                Button { healing = .physical } label: {
                    Label("Heal", systemImage: "heart.fill").font(.subheadline.bold())
                        .foregroundStyle(RPGTheme.gold).frame(minHeight: 44)
                }.accessibilityIdentifier("newHealingQuest")
            }
            Button {
                if store.state.classes.isEmpty { firstClass = true } else { newQuest = true }
            } label: {
                Image(systemName: "plus").font(.title3.bold()).foregroundStyle(RPGTheme.paper)
                    .frame(width: 44, height: 44).background(RPGTheme.gold.gradient, in: RoundedRectangle(cornerRadius: 7))
            }.accessibilityLabel(store.state.classes.isEmpty ? "Create a class" : "Add task").accessibilityIdentifier("newQuest")
        }.buttonStyle(.plain)
    }

    var body: some View {
        VStack(spacing: 0) {
            if home {
                CharacterBanner()
                HStack(spacing: 12) {
                    NavigationLink(value: Destination.classes) {
                        Label("Classes", systemImage: "shield").frame(maxWidth: .infinity, minHeight: 44).metalPanel()
                    }
                    NavigationLink(value: Destination.quests) {
                        Label("Quest log · \(store.state.outstanding)", systemImage: "scroll")
                            .frame(maxWidth: .infinity, minHeight: 44).metalPanel()
                    }.accessibilityIdentifier("questLog")
                }.font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(.top, 12)
            }
            List {
                Group {
                    if home {
                        PersonalHUD(healing: $healing, completing: $completing, focus: $focus, critical: critical)
                            .listRowInsets(EdgeInsets())
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        controls
                        if !active.isEmpty {
                            Text("Swipe left to edit · right to complete").font(.caption).foregroundStyle(RPGTheme.muted)
                        }
                    }.listRowInsets(EdgeInsets(top: 12, leading: 15, bottom: 4, trailing: 15))
                    ForEach(["Today", "Upcoming"], id: \.self) { group in
                        let items = active.filter { ($0.due < Calendar.current.startOfDay(for: Date()).nextDay) == (group == "Today") }
                        if !items.isEmpty {
                            HStack {
                                Text(group).font(.custom("Georgia", size: 20, relativeTo: .headline))
                                Text("\(items.count)").font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(RPGTheme.line.opacity(0.4), in: Capsule())
                                Rectangle().fill(RPGTheme.line).frame(height: 1)
                            }.foregroundStyle(RPGTheme.gold).accessibilityAddTraits(.isHeader)
                            ForEach(items) { quest in
                                QuestCard(quest: quest, entry: store.state.classes.first { $0.id == quest.classId }) {
                                    completing = quest
                                }
                                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) { deleting = quest } label: { Label("Delete", systemImage: "trash") }
                                    Button { editing = quest } label: { Label("Edit", systemImage: "pencil") }.tint(.brown)
                                }
                                .swipeActions(edge: .leading) {
                                    Button { completing = quest } label: { Label("Complete", systemImage: "checkmark") }.tint(.green)
                                }
                                .contextMenu {
                                    Button("Complete") { completing = quest }
                                    Button("Edit") { editing = quest }
                                    Button("Delete", role: .destructive) { deleting = quest }
                                }
                            }
                        }
                    }
                    if active.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "scroll").font(.largeTitle).foregroundStyle(RPGTheme.gold)
                            Text(filter == .habit ? "No habits yet" : "No quests yet").font(.title3.bold())
                            if store.state.classes.isEmpty {
                                NavigationLink("Create your first class", value: Destination.classes)
                            } else {
                                Button(filter == .habit ? "Add a habit" : "Add a quest") { newQuest = true }
                            }
                        }.buttonStyle(.bordered).frame(maxWidth: .infinity).padding(.vertical, 28).metalPanel()
                    }
                    if !home {
                        let completed = store.state.quests.filter {
                            !$0.active && (filter == nil || ($0.kind ?? .quest) == filter)
                        }.sorted { ($0.completedAt ?? 0) > ($1.completedAt ?? 0) }
                        DisclosureGroup("Completed · \(completed.count)") {
                            ForEach(completed) { quest in
                                VStack(alignment: .leading) {
                                    Text(quest.title)
                                    if let at = quest.completedAt { Text(Rules.date(at), style: .date).font(.caption).foregroundStyle(.secondary) }
                                }
                                .swipeActions { Button("Delete", role: .destructive) { deleting = quest } }
                            }
                        }
                    }
                }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 32)
        }
        .rpgPage()
        .navigationTitle(home ? "Home" : "Quest log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(home ? .hidden : .visible, for: .navigationBar)
        .sheet(isPresented: $firstClass, onDismiss: {
            if !store.state.classes.isEmpty { newQuest = true }
        }) { ClassEditor(entry: nil) }
        .sheet(isPresented: $newQuest) { QuestEditor(quest: nil, initialKind: filter ?? .quest) }
        .sheet(item: $healing) { domain in
            HealingEditor(domain: domain) {
                focus = nil
                if filter == .habit { filter = nil }
            }
        }
        .sheet(item: $editing) { quest in
            if let domain = quest.healingDomain { HealingEditor(domain: domain, original: quest) }
            else { QuestEditor(quest: quest) }
        }
        .fullScreenCover(item: $completing) { QuestCompletion(quest: $0) }
        .confirmationDialog("Delete this quest?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let quest = deleting { store.change { $0.quests.removeAll { $0.id == quest.id } } }
                deleting = nil
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        }
    }
}
private extension Date {
    var nextDay: Date { Calendar.current.date(byAdding: .day, value: 1, to: self) ?? self }
}

struct PortraitView: View {
    var portrait: String?
    var size: CGFloat
    var body: some View {
        Group {
            if let portrait, let data = Data(base64Encoded: String(portrait.split(separator: ",").last ?? "")), let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "diamond").resizable().scaledToFit().padding(size * 0.22)
                    .foregroundStyle(RPGTheme.gold)
            }
        }
        .frame(width: size, height: size).background(RPGTheme.paper).clipShape(RoundedRectangle(cornerRadius: 7)).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(RPGTheme.line))
    }
}

struct QuestEditor: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.dismiss) var dismiss
    let quest: Quest?
    @State private var title: String
    @State private var classId: String
    @State private var skillId: String
    @State private var date: Date
    @State private var size: QuestSize
    @State private var kind: QuestKind
    @State private var targets: Set<Domain>
    @State private var choseTargets = false
    @State private var initialized = false
    init(quest: Quest?, initialKind: QuestKind = .quest) {
        self.quest = quest
        _title = State(initialValue: quest?.title ?? "")
        _classId = State(initialValue: quest?.classId ?? "")
        _skillId = State(initialValue: quest?.skillId ?? "")
        _date = State(initialValue: quest?.due ?? Date())
        _size = State(initialValue: quest?.size ?? QuestSize.nearest(quest?.xp ?? 100))
        _kind = State(initialValue: quest?.kind ?? initialKind)
        _targets = State(initialValue: Set(quest?.damageTargets ?? []))
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Task") {
                    TextField("Title", text: $title)
                    Picker("Type", selection: $kind) { ForEach(QuestKind.allCases) { Text($0.rawValue.capitalized).tag($0) } }
                    DatePicker("Due date", selection: $date, displayedComponents: .date)
                }
                Section("Class and skill") {
                    Picker("Class", selection: $classId) {
                        ForEach(store.state.classes) { Text($0.name).tag($0.id) }
                    }
                    Picker("Skill", selection: $skillId) {
                        ForEach(store.state.classes.first { $0.id == classId }?.skills ?? []) { Text($0.name).tag($0.id) }
                    }
                }
                Section("Reward") {
                    Picker("Size", selection: $size) { ForEach(QuestSize.allCases) { Text("\($0.label) · \($0.xp) XP").tag($0) } }
                }
                Section {
                    ForEach(Domain.allCases) { domain in
                        Toggle(domain.rawValue, isOn: Binding(get: { targets.contains(domain) }, set: { enabled in
                            choseTargets = true
                            if enabled { targets.insert(domain) } else { targets.remove(domain) }
                        }))
                    }
                } header: { Text("Daily damage targets") } footer: { Text("Each selected domain takes \(size.rate) HP per day after the deadline.") }
            }
            .rpgPage()
            .navigationTitle(quest == nil ? "New task" : "Edit task").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || skillId.isEmpty)
                        .accessibilityIdentifier("saveQuest")
                }
            }
            .onAppear {
                guard !initialized else { return }
                initialized = true
                if quest == nil {
                    classId = store.state.classes.first?.id ?? ""
                    skillId = store.state.classes.first?.skills.first?.id ?? ""
                    targets = Set(store.state.classes.first.map { [$0.domain] } ?? [])
                } else if let quest, let entry = store.state.classes.first(where: { $0.id == quest.classId }) {
                    targets = Set(quest.targets(in: entry))
                }
            }
            .onChange(of: classId) { _, value in
                let entry = store.state.classes.first { $0.id == value }
                skillId = entry?.skills.first?.id ?? ""
                if quest == nil && !choseTargets { targets = Set(entry.map { [$0.domain] } ?? []) }
            }
        }
    }
    private func save() {
        let unchangedSize = quest.map { ($0.size ?? QuestSize.nearest($0.xp)) == size } ?? false
        var next = quest ?? Quest(title: "", classId: classId, skillId: skillId, deadline: 0, xp: size.xp, rate: size.rate, noDamage: false)
        next.title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(90))
        next.classId = classId; next.skillId = skillId; next.kind = kind; next.size = size
        next.deadline = quest.map { Calendar.current.isDate($0.due, inSameDayAs: date) ? $0.deadline : Rules.deadline(date) } ?? Rules.deadline(date)
        next.xp = unchangedSize ? (quest?.xp ?? size.xp) : size.xp
        next.rate = targets.isEmpty ? 0 : (unchangedSize && quest?.noDamage == false ? quest!.rate : size.rate)
        next.noDamage = targets.isEmpty
        next.damageTargets = Domain.allCases.filter { targets.contains($0) }
        if store.change({ state in
            if let i = state.quests.firstIndex(where: { $0.id == next.id }) { state.quests[i] = next }
            else { state.quests.append(next) }
        }) { dismiss() }
    }
}

private struct PersonalHUD: View {
    @EnvironmentObject var store: RPGStore
    @Binding var healing: Domain?
    @Binding var completing: Quest?
    @Binding var focus: Domain?
    let critical: Domain?

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                ForEach(Domain.allCases) { domain in
                    let reading = store.state.reading(domain)
                    Button {
                        if reading.critical { focus = domain }
                        else { healing = domain }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 3) {
                                if reading.critical { Image(systemName: "exclamationmark.circle.fill") }
                                Text(domain.rawValue).font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(reading.critical ? RPGTheme.damage : RPGTheme.muted)
                            ProgressView(value: Double(reading.hp), total: 100)
                                .tint(reading.hp < 25 ? RPGTheme.damage : reading.hp < 50 ? RPGTheme.gold : .green)
                            Text("\(reading.hp)/100").font(.caption.bold().monospacedDigit())
                        }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(domain.rawValue) \(reading.critical ? "recovery" : "healing quest")")
                    .accessibilityValue("\(reading.hp) of 100 HP")
                }
            }
            if let domain = critical {
                VStack(alignment: .leading, spacing: 8) {
                    Label("\(domain.rawValue) health · 5/100", systemImage: "exclamationmark.circle.fill")
                        .font(.headline).foregroundStyle(RPGTheme.damage)
                    if let quest = Rules.recommendedQuest(for: domain, in: store.state) {
                        Button { completing = quest } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Clear first · \(quest.rate) HP/day").font(.caption).foregroundStyle(RPGTheme.muted)
                                    Text(quest.title).font(.subheadline.bold()).multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                            }.frame(minHeight: 44)
                        }.buttonStyle(.plain)
                    } else {
                        Text("No overdue tasks are causing damage.").font(.subheadline)
                    }
                    HStack {
                        Button("Create healing quest") { healing = domain }
                            .buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                        Spacer()
                        Button("Later") {
                            focus = nil
                            store.change { $0.domainHealth?.domains[domain.rawValue]?.recoveryDismissed = true }
                        }.buttonStyle(.borderless)
                    }.font(.subheadline.weight(.semibold))
                }.padding(12).metalPanel()
            }
        }.padding(.horizontal, 16).padding(.top, 10)
    }
}

private struct HealingEditor: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let original: Quest?
    let onSave: () -> Void
    @State private var domain: Domain
    @State private var title: String
    @State private var due: Date
    @State private var size: QuestSize

    init(domain: Domain, original: Quest? = nil, onSave: @escaping () -> Void = {}) {
        self.onSave = onSave
        self.original = original
        _domain = State(initialValue: domain)
        _title = State(initialValue: original?.title ?? "")
        _size = State(initialValue: original?.size ?? .medium)
        _due = State(initialValue: original?.due ?? Date())
    }

    private var clean: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("One-time quest") {
                    TextField("What will you do?", text: $title)
                    Picker("Health", selection: $domain) {
                        ForEach(Domain.allCases) { Text($0.rawValue).tag($0) }
                    }
                    DatePicker("Due", selection: $due, displayedComponents: .date)
                }
                Section("Healing reward") {
                    Picker("Size", selection: $size) {
                        ForEach(QuestSize.allCases) { Text("\($0.label) · +\($0.healingHP) HP").tag($0) }
                    }
                    let hp = store.state.reading(domain).hp
                    let next = min(100, hp + size.healingHP)
                    LabeledContent(domain.rawValue, value: "\(hp) → \(next) HP")
                    ProgressView(value: Double(next), total: 100).tint(.green)
                    Text("Restores up to \(size.healingHP) HP on completion. No XP or late penalty.")
                        .font(.footnote).foregroundStyle(RPGTheme.muted)
                }
                if clean.count > 90 { Text("Use 90 characters or fewer.") }
            }.rpgPage()
            .navigationTitle("Healing quest").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var quest = Quest.healing(domain, title: clean, size: size, due: due)
                        if store.change({ state in
                            if let original {
                                guard let i = state.quests.firstIndex(where: { $0.id == original.id && $0.active }) else { return }
                                quest.id = original.id
                                state.quests[i] = quest
                            } else {
                                state.quests.append(quest)
                                if state.reading(domain).critical {
                                    state.domainHealth?.domains[domain.rawValue]?.recoveryDismissed = true
                                }
                            }
                        }) { onSave(); dismiss() }
                    }.disabled(clean.isEmpty || clean.count > 90)
                }
            }
        }
    }
}

import SwiftUI
import UIKit

enum RPGTheme {
    static let gold = Color(red: 1, green: 0.81, blue: 0.29)
    static let ink = Color(red: 0.95, green: 0.97, blue: 1)
    static let muted = Color(red: 0.71, green: 0.76, blue: 0.84)
    static let line = Color(red: 0.94, green: 0.70, blue: 0.18)
    static let xp = Color(red: 0.56, green: 0.82, blue: 1)
    static let damage = Color(red: 1, green: 0.52, blue: 0.49)
    static let paper = Color(red: 0.013, green: 0.018, blue: 0.029)
    static let slate = Color(red: 0.13, green: 0.17, blue: 0.23)
    static let panel = LinearGradient(colors: [Color(red: 0.10, green: 0.13, blue: 0.175),
                                                 Color(red: 0.065, green: 0.085, blue: 0.12)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)
    static let background = LinearGradient(colors: [Color(red: 0.035, green: 0.045, blue: 0.065), .black],
                                           startPoint: .top, endPoint: .bottom)
}

extension View {
    func rpgPage() -> some View {
        scrollContentBackground(.hidden)
            .background(RPGTheme.background.ignoresSafeArea())
            .toolbarBackground(RPGTheme.paper, for: .navigationBar)
    }

    func metalPanel() -> some View {
        background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(RPGTheme.line.gradient, lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 8).inset(by: 3).strokeBorder(.black.opacity(0.32)))
    }
}

private enum Destination: Hashable {
    case classes, quests, shopping, settings, stats(Domain)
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

    private func shortcut(_ title: String, _ icon: String, _ route: [Destination]) -> some View {
        Button { path = route } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption2.weight(.medium))
            }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }.accessibilityLabel(title)
    }

    var body: some View {
        NavigationStack(path: $path) {
            QuestsView(home: true)
                .navigationDestination(for: Destination.self) { route in
                    switch route {
                    case .classes: ClassesView()
                    case .quests: QuestsView(home: false)
                    case .shopping: ShoppingView()
                    case .settings: MoreView()
                    case .stats(let domain): StatsView(kind: domain.stats)
                    }
                }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 0) {
                shortcut("Home", "house", []).accessibilityIdentifier("homeShortcut")
                shortcut("Classes", "shield", [.classes])
                shortcut("Quest log", "scroll", [.quests]).accessibilityIdentifier("questLog")
                shortcut("Shopping", "shippingbox", [.shopping])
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

extension Domain {
    var hudSymbol: String {
        switch self {
        case .physical: "heart.fill"
        case .mental: "brain"
        case .financial: "dollarsign"
        }
    }
}

struct HealthRing: View {
    let domain: Domain
    let hp: Int
    var compact = false

    var body: some View {
        let fraction = min(1, max(0, Double(hp) / 100))
        let color = domain.meterColor
        let diameter: CGFloat = compact ? 32 : 42
        ZStack {
            Circle().fill(RPGTheme.paper).overlay(Circle().stroke(color.opacity(0.19), lineWidth: 3))
            Circle().trim(from: 0, to: fraction).stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: compact ? domain.hudSymbol : domain.symbol)
                .font(compact ? .system(size: 14, weight: .bold) : .title3)
                .foregroundStyle(color)
        }
        .frame(width: diameter, height: diameter)
        .padding(compact ? 6 : 3)
        .contentShape(Rectangle())
    }
}

extension Domain {
    var points: String {
        switch self {
        case .physical: "HP"
        case .mental: "MP"
        case .financial: "FP"
        }
    }

    var meterColor: Color {
        switch self {
        case .physical: Color(.sRGB, red: 0xA1 / 255.0, green: 0xD1 / 255.0, blue: 0xB5 / 255.0)
        case .mental: Color(.sRGB, red: 0x88 / 255.0, green: 0xCA / 255.0, blue: 0xF9 / 255.0)
        case .financial: Color(.sRGB, red: 0xCA / 255.0, green: 0xD6 / 255.0, blue: 0xE8 / 255.0)
        }
    }
}

private struct MeterTrack: Shape {
    var fraction: CGFloat = 1

    func path(in rect: CGRect) -> Path {
        let inset = min(rect.height * 0.22, rect.width * 0.1)
        let right = rect.minX + (rect.width - inset) * fraction
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + inset, y: rect.minY))
        path.addLine(to: CGPoint(x: right + inset, y: rect.minY))
        path.addLine(to: CGPoint(x: right, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct HealthMeter: View {
    let domain: Domain
    let reading: DomainReading

    var body: some View {
        HStack(spacing: 10) {
            Text(domain.points)
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .foregroundStyle(domain.meterColor)
                .fixedSize()
            ZStack {
                MeterTrack().fill(.black.opacity(0.65))
                MeterTrack(fraction: CGFloat(reading.hp) / 100).fill(domain.meterColor.gradient)
                MeterTrack().stroke(domain.meterColor.opacity(0.6), lineWidth: 0.8)
            }.frame(height: 13)
            Text("\(reading.hp)/100").font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(RPGTheme.ink)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .frame(minHeight: 24)
        .contentShape(Rectangle())
    }
}

private struct CharacterBanner: View {
    @EnvironmentObject var store: RPGStore
    @Binding var focus: Domain?
    @State private var showingSheet = false

    @AppStorage("minimalHUD") private var minimalHUD = false

    @ViewBuilder private func meter(_ domain: Domain, hp: Int) -> some View {
        if minimalHUD {
            HealthRing(domain: domain, hp: hp, compact: true).frame(maxWidth: .infinity)
        } else {
            HStack(spacing: 8) {
                Image(systemName: domain.hudSymbol).font(.system(size: 15, weight: .bold)).frame(width: 18)
                ZStack {
                    MeterTrack().fill(RPGTheme.paper)
                    MeterTrack(fraction: CGFloat(hp) / 100).fill(domain.meterColor)
                    MeterTrack().stroke(domain.meterColor.opacity(0.5), lineWidth: 0.8)
                }.frame(height: 10)
            }.foregroundStyle(domain.meterColor).frame(height: 28).contentShape(Rectangle())
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            Button { showingSheet = true } label: {
                if minimalHUD {
                    Image(systemName: "person.text.rectangle").resizable().scaledToFit()
                        .frame(width: 31, height: 28).frame(width: 44, height: 44)
                } else {
                    PortraitView(profile: store.state.profile, size: 74)
                }
            }.accessibilityLabel("Character sheet")
                .accessibilityValue(minimalHUD ? "Minimal HUD" : "Portrait and bars")
            let layout = minimalHUD ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                ForEach(Domain.allCases) { domain in
                    let reading = store.state.reading(domain)
                    let meter = meter(domain, hp: reading.hp)
                    Group {
                        if reading.critical {
                            Button { focus = domain } label: { meter }
                                .accessibilityLabel("\(domain.rawValue) recovery")
                        } else {
                            NavigationLink(value: Destination.stats(domain)) { meter }
                                .accessibilityLabel("\(domain.rawValue) health")
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue("\(reading.hp) of 100 \(domain.points)")
                }
            }
            Menu {
                NavigationLink("Domain health") { HealthView() }
                NavigationLink("Completion sound") { SoundView() }
                NavigationLink("Siri & Shortcuts") { SiriHelpView() }
                NavigationLink("Backups") { BackupView() }
                NavigationLink("Settings & about", value: Destination.settings)
            } label: {
                Image(systemName: "line.3.horizontal").font(.title2).frame(width: 44, height: 44)
            }.accessibilityLabel("Menu")
        }
        .padding(.leading, minimalHUD ? 12 : 18).padding(.trailing, 10)
        .frame(height: minimalHUD ? 64 : 102).background(RPGTheme.panel)
        .overlay(alignment: .bottom) { Rectangle().fill(RPGTheme.line).frame(height: 1) }
        .sheet(isPresented: $showingSheet) { CharacterSheet() }
    }
}

private struct CharacterSheet: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    let profile = store.state.profile
                    let age = store.state.physical?.stats["age"] ?? ""
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 18))
                    layout {
                        NavigationLink {
                            PortraitStudio(avatar: profile.avatar ?? Avatar()) { avatar in
                                store.change { state in
                                    state.profile.avatar = avatar
                                    state.profile.useIllustration = true
                                }
                            }
                        } label: {
                            PortraitView(profile: profile, size: 94)
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: "pencil").padding(6).background(RPGTheme.paper, in: Circle())
                                }
                        }.accessibilityLabel("Create portrait")
                        VStack(alignment: .leading, spacing: 5) {
                            Text(profile.displayName).font(.custom("Georgia", size: 26, relativeTo: .title2))
                                .foregroundStyle(RPGTheme.gold)
                            Text(age.isEmpty ? "Age not set" : "Age \(age)").foregroundStyle(RPGTheme.muted)
                            NavigationLink("Edit profile") { ProfileView() }.font(.subheadline.bold())
                        }
                    }
                    heading("Personal")
                    VStack(spacing: 12) {
                        ForEach(Domain.allCases) { domain in
                            let reading = store.state.reading(domain)
                            NavigationLink {
                                StatsView(kind: domain.stats)
                            } label: {
                                VStack(spacing: 5) {
                                    HStack {
                                        Text(domain.rawValue).font(.subheadline.bold())
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.caption)
                                    }
                                    HealthMeter(domain: domain, reading: reading)
                                }.contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(domain.rawValue) health")
                            .accessibilityValue("\(reading.hp) of 100 \(domain.points)")
                        }
                    }.padding(16).metalPanel()
                    StatusEffects()
                    heading("Classes")
                    if store.state.classes.isEmpty {
                        NavigationLink("Create your first class") { ClassesView() }
                    }
                    ForEach(store.state.classes) { entry in
                        NavigationLink { ClassDetail(id: entry.id) } label: {
                            VStack(spacing: 8) {
                                HStack {
                                    Text(entry.name).font(.headline).multilineTextAlignment(.leading)
                                    Spacer()
                                    Text("Level \(entry.level)").bold().foregroundStyle(RPGTheme.gold)
                                }
                                ProgressView(value: Double(entry.xp), total: Double(entry.max)).tint(RPGTheme.xp)
                            }.padding(14).metalPanel()
                        }.buttonStyle(.plain)
                    }
                }.padding(18).foregroundStyle(RPGTheme.ink)
            }
            .rpgPage().navigationTitle("Character sheet").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.tint(RPGTheme.gold)
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.custom("Georgia", size: 21, relativeTo: .headline))
            .foregroundStyle(RPGTheme.gold).accessibilityAddTraits(.isHeader)
    }
}

extension QuestKind {
    var symbol: String { self == .habit ? "arrow.clockwise" : "exclamationmark" }
    var color: Color { self == .habit ? Color(red: 0.73, green: 0.80, blue: 0.63) : RPGTheme.gold }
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
                    if let domain = quest.healingDomain, let size = quest.size {
                        Text("+\(size.healingHP) \(domain.points)").font(.subheadline.bold()).foregroundStyle(.green).fixedSize()
                    } else {
                        Text("+\(quest.xp) XP").font(.subheadline.bold()).foregroundStyle(RPGTheme.xp).fixedSize()
                    }
                }
                if let domain = quest.healingDomain {
                    Text("\(domain.rawValue) · Healing quest").font(.subheadline)
                } else if let entry {
                    Text("\(entry.name) · \(entry.skills.first(where: { $0.id == quest.skillId })?.name ?? "")")
                        .font(.subheadline)
                    let domains = quest.targets(in: entry)
                    let unit = domains.count == 1 ? domains[0].points : "points"
                    let targets = domains.map(\.rawValue).joined(separator: ", ")
                    Text(quest.noDamage ? "No damage" : "−\(quest.rate) \(unit)/day · \(targets)")
                }
                HStack {
                    Text(quest.due, format: .dateTime.month().day().year()).foregroundStyle(overdue ? RPGTheme.damage : RPGTheme.gold)
                    Spacer()
                    if quest.healingDomain == nil { Text("Damage: \(damage) points").foregroundStyle(damage > 0 ? RPGTheme.damage : RPGTheme.muted) }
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

    private var priority: Quest? {
        guard home, let critical else { return nil }
        return Rules.recommendedQuest(for: critical, in: store.state)
    }

    private var active: [Quest] {
        let pinned = priority?.id
        return store.state.quests.filter { $0.id != pinned && $0.active && (filter == nil || ($0.kind ?? .quest) == filter) }.sorted { a, b in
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
                CharacterBanner(focus: $focus)
            }
            List {
                Group {
                    if home, let critical {
                        RecoveryCard(healing: $healing, completing: $completing, focus: $focus, domain: critical, quest: priority)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                if let priority {
                                    Button(role: .destructive) { deleting = priority } label: { Label("Delete", systemImage: "trash") }
                                    Button { editing = priority } label: { Label("Edit", systemImage: "pencil") }.tint(RPGTheme.slate)
                                }
                            }
                            .swipeActions(edge: .leading) {
                                if let priority {
                                    Button { completing = priority } label: { Label("Complete", systemImage: "checkmark") }.tint(.green)
                                }
                            }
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
                                    .background(RPGTheme.slate, in: Capsule())
                                Rectangle().fill(RPGTheme.line).frame(height: 1)
                            }.foregroundStyle(RPGTheme.gold).accessibilityAddTraits(.isHeader)
                            ForEach(items) { quest in
                                QuestCard(quest: quest, entry: store.state.classes.first { $0.id == quest.classId }) {
                                    completing = quest
                                }
                                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) { deleting = quest } label: { Label("Delete", systemImage: "trash") }
                                    Button { editing = quest } label: { Label("Edit", systemImage: "pencil") }.tint(RPGTheme.slate)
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
                    if active.isEmpty && priority == nil {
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
    let profile: Profile
    var size: CGFloat
    var body: some View {
        Group {
            if profile.useIllustration != true, let portrait = profile.portrait, let data = Data(base64Encoded: String(portrait.split(separator: ",").last ?? "")), let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                FacetedPortrait(avatar: profile.avatar ?? Avatar())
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
                } header: { Text("Daily damage targets") } footer: { Text("Each selected domain takes \(size.rate) points per day after the deadline.") }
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

private struct RecoveryCard: View {
    @EnvironmentObject var store: RPGStore
    @Binding var healing: Domain?
    @Binding var completing: Quest?
    @Binding var focus: Domain?
    let domain: Domain
    let quest: Quest?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Priority · \(domain.rawValue)", systemImage: "exclamationmark.circle.fill")
                .font(.headline).foregroundStyle(RPGTheme.damage)
            if let quest {
                Button { completing = quest } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Clear first · \(quest.rate) \(domain.points)/day").font(.caption).foregroundStyle(RPGTheme.muted)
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
        .padding(.horizontal, 16).padding(.top, 10)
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
                        ForEach(QuestSize.allCases) { Text("\($0.label) · +\($0.healingHP) \(domain.points)").tag($0) }
                    }
                    let hp = store.state.reading(domain).hp
                    let next = min(100, hp + size.healingHP)
                    LabeledContent(domain.rawValue, value: "\(hp) → \(next) \(domain.points)")
                    ProgressView(value: Double(next), total: 100).tint(.green)
                    Text("Restores up to \(size.healingHP) \(domain.points) on completion. No XP or late penalty.")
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

private struct StatusEffects: View {
    @EnvironmentObject var store: RPGStore

    var body: some View {
        TimelineView(.everyMinute) { context in
            let effects = store.state.activeEffects(at: context.date)
            VStack(alignment: .leading, spacing: 10) {
                Text("Status effects").font(.custom("Georgia", size: 21, relativeTo: .headline))
                    .foregroundStyle(RPGTheme.gold).accessibilityAddTraits(.isHeader)
                if effects.isEmpty {
                    Text("No active effects").font(.subheadline).foregroundStyle(RPGTheme.muted)
                }
                ForEach(effects) { effect in
                    HStack(spacing: 12) {
                        Image(systemName: effect.domain.symbol).foregroundStyle(effect.domain.meterColor)
                            .font(.title3)
                        VStack(alignment: .leading) {
                            Text(effect.name).font(.headline)
                            Text(effect.domain.rawValue).font(.caption).foregroundStyle(RPGTheme.muted)
                        }
                        Spacer()
                        let end = Rules.date(effect.expiresAt)
                        Text("\(end, style: .relative) left")
                            .font(.caption).foregroundStyle(RPGTheme.muted).multilineTextAlignment(.trailing)
                    }.padding(14).metalPanel()
                }
            }
        }
    }
}

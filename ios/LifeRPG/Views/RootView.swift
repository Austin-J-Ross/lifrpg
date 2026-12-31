import SwiftUI
import UIKit

enum RPGTheme {
    static let gold = Color(red: 1, green: 0.81, blue: 0.29)
    static let ink = Color(red: 0.95, green: 0.97, blue: 1)
    static let muted = Color(red: 0.71, green: 0.76, blue: 0.84)
    static let line = Color(red: 0.94, green: 0.70, blue: 0.18)
    static let xp = Color(red: 0.56, green: 0.82, blue: 1)
    static let maintenance = Color(red: 0.83, green: 0.56, blue: 0.36)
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

enum Destination: Hashable {
    case characterQuests, treasure, siri, about
    case asset(String)
    case quests, assets, settings, stats(Domain)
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

private struct TreasureChestIcon: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRoundedRect(in: CGRect(x: 1, y: 8, width: 22, height: 11), cornerSize: CGSize(width: 2, height: 2))
        path.move(to: CGPoint(x: 1, y: 10))
        path.addLine(to: CGPoint(x: 1, y: 7))
        path.addQuadCurve(to: CGPoint(x: 7, y: 1), control: CGPoint(x: 1, y: 1))
        path.addLine(to: CGPoint(x: 17, y: 1))
        path.addQuadCurve(to: CGPoint(x: 23, y: 7), control: CGPoint(x: 23, y: 1))
        path.addLine(to: CGPoint(x: 23, y: 10))
        for x in [CGFloat(6), CGFloat(18)] {
            path.move(to: CGPoint(x: x, y: 1))
            path.addLine(to: CGPoint(x: x, y: 19))
        }
        path.addRoundedRect(in: CGRect(x: 10, y: 8, width: 4, height: 5), cornerSize: CGSize(width: 1, height: 1))
        return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 20))
    }
}

struct RootView: View {
    @EnvironmentObject var store: RPGStore
    @State private var path: [Destination] = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--screen-assets") { return [.assets] }
        if ProcessInfo.processInfo.arguments.contains("--screen-physical") { return [.stats(.physical)] }
        if ProcessInfo.processInfo.arguments.contains("--screen-quests") { return [.characterQuests] }
        #endif
        return []
    }()

    @ObservedObject private var checkIns = CheckInPrompt.shared

    private func shortcut(_ title: String, _ icon: String, _ route: [Destination]) -> some View {
        Button { path = route } label: {
            VStack(spacing: 4) {
                if route == [.treasure] {
                    TreasureChestIcon().stroke(lineWidth: 1.6).frame(width: 23, height: 20)
                } else {
                    Image(systemName: icon).font(.title3).frame(height: 21)
                }
                Text(title).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }.accessibilityLabel(title)
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            shortcut("Home", "exclamationmark", []).accessibilityIdentifier("homeShortcut")
            ForEach(Domain.allCases) { domain in
                shortcut(domain.rawValue, domain.hudSymbol, [.stats(domain)])
                    .accessibilityIdentifier("domainShortcut." + domain.rawValue)
            }
            shortcut("Rewards", "", [.treasure])
        }
        .buttonStyle(.plain).foregroundStyle(RPGTheme.gold)
        // Five fixed slots: past this size the icons and names collide.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 8).padding(.vertical, 9)
        .background(RPGTheme.panel.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(RPGTheme.line).frame(height: 1) }
    }

    var body: some View {
        // Give the stack a viewport that ends above the bar, including when
        // the Home list sits below the fixed character banner.
        VStack(spacing: 0) {
            NavigationStack(path: $path) {
                QuestsView(home: true)
                    .navigationDestination(for: Destination.self) { route in
                        switch route {
                        case .siri: SiriHelpView()
                        case .treasure: RewardsView()
                        case .characterQuests: CharacterQuestHub()
                        case .assets: AssetsView()
                        case .asset(let id): AssetDetail(id: id)
                        case .quests: QuestsView(home: false)
                        case .about: AboutView()
                        case .settings: SettingsView()
                        case .stats(let domain): StatsView(kind: domain.stats)
                        }
                    }
            }
            bottomBar
        }
        .preferredColorScheme(.dark)
        .tint(RPGTheme.gold)
        .alert("LifeRPG", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK", role: .cancel) { store.error = nil }
        } message: { Text(store.error ?? "") }
        .onReceive(checkIns.$requested) { slot in
            guard let slot else { return }
            Task { @MainActor in
                checkIns.requested = nil
                await checkIns.present(slot, store: store)
            }
        }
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

struct MeterTrack: Shape {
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

/// The character screen's health bar, for any screen that shows one domain's
/// points on its own.
struct PointsBar: View {
    let domain: Domain
    let points: Int
    var showsLabel = true
    /// The share of the bar, at its far end, that an injury closes off.
    var locked = 0.0

    var body: some View {
        HStack(spacing: 10) {
            if showsLabel {
                Text(domain.points)
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(domain.meterColor)
                    .fixedSize()
            }
            ZStack {
                MeterTrack().fill(.black.opacity(0.65))
                if locked > 0 {
                    Canvas { context, size in
                        let start = size.width * (1 - locked)
                        context.clip(to: Path(CGRect(x: start, y: 0, width: size.width - start, height: size.height)))
                        for x in stride(from: start - size.height, to: size.width, by: 5) {
                            var stripe = Path()
                            stripe.move(to: CGPoint(x: x, y: size.height)); stripe.addLine(to: CGPoint(x: x + size.height, y: 0))
                            context.stroke(stripe, with: .color(RPGTheme.damage), lineWidth: 2)
                        }
                    }.clipShape(MeterTrack())
                }
                MeterTrack(fraction: CGFloat(min(100, max(0, points))) / 100).fill(domain.meterColor.gradient)
                MeterTrack().stroke(domain.meterColor.opacity(0.6), lineWidth: 0.8)
            }.frame(height: 13)
            Text("\(points)/100").font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(RPGTheme.ink)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .frame(minHeight: 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(domain.rawValue) health")
        .accessibilityValue("\(points) of 100 \(domain.points)" + (locked > 0 ? ", part of the bar is locked" : ""))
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
    #if DEBUG
    @State private var previewPresents = ProcessInfo.processInfo.arguments.contains("--preview-presents")
    #endif
    @State private var showingSheet = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--screen-classes")
        #else
        return false
        #endif
    }()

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
                        if domain != .financial && store.state.needsHealing(domain) {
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
                Section {
                    NavigationLink(value: Destination.assets) { Label("Assets", systemImage: "shippingbox") }
                    NavigationLink(value: Destination.characterQuests) { Label("Quests", systemImage: "questionmark") }
                }
                NavigationLink(value: Destination.siri) { Label("Siri & Shortcuts", systemImage: "waveform") }
                NavigationLink(value: Destination.settings) { Label("Settings", systemImage: "gearshape") }
                NavigationLink(value: Destination.about) { Label("About", systemImage: "info.circle") }
            } label: {
                Image(systemName: "line.3.horizontal").font(.title2).frame(width: 44, height: 44)
            }.menuOrder(.fixed).accessibilityLabel("Menu")
        }
        .padding(.leading, minimalHUD ? 12 : 18).padding(.trailing, 10)
        .frame(height: minimalHUD ? 64 : 102).background(RPGTheme.panel)
        .overlay(alignment: .bottom) { Rectangle().fill(RPGTheme.line).frame(height: 1) }
        .sheet(isPresented: $showingSheet) { CharacterSheet() }
        #if DEBUG
        .fullScreenCover(isPresented: $previewPresents) { PresentPreview() }
        #endif
    }
}

/// The gold Georgia heading that sits above every panel.
struct PanelHeading: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.custom("Georgia", size: 21, relativeTo: .headline))
            .foregroundStyle(RPGTheme.gold).accessibilityAddTraits(.isHeader)
    }
}

/// The character sheet's row: an icon, a name, its value and a chevron.
/// Every panel of rows in the app is built from this, so they stay alike.
struct StatRow: View {
    let name: String
    let value: String
    /// Empty leaves the icon column out, for rows that are all alike.
    var icon: String = ""
    var tint: Color = RPGTheme.gold
    var showsChevron = true
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 10) {
            // At the largest text sizes the icon only crowds the words.
            if !icon.isEmpty, !typeSize.isAccessibilitySize {
                Image(systemName: icon).foregroundStyle(tint).frame(width: 22).accessibilityHidden(true)
            }
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) :
                AnyLayout(HStackLayout(spacing: 8))
            layout {
                Text(name).font(.body.weight(.medium)).foregroundStyle(RPGTheme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !value.isEmpty {
                    Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(tint).layoutPriority(1)
                }
            }
            if showsChevron {
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(RPGTheme.muted).accessibilityHidden(true)
            }
        }.multilineTextAlignment(.leading).padding(.vertical, 8).frame(minHeight: 46).contentShape(Rectangle())
    }
}

private struct CharacterSheet: View {
    @EnvironmentObject var store: RPGStore
    @State private var creatingTrait = false
    @State private var creatingClass = false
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
                    VStack(alignment: .leading, spacing: 8) {
                        heading("Traits")
                        VStack(spacing: 0) {
                            ForEach(store.state.traits) { trait in
                                NavigationLink { TraitDetail(id: trait.id) } label: {
                                    summaryRow(trait.name, value: trait.label, icon: "leaf", tint: Domain.physical.meterColor)
                                }.accessibilityIdentifier("trait." + trait.name)
                                Divider()
                            }
                            addButton("New trait", id: "newTrait") { creatingTrait = true }
                        }.padding(.horizontal, 14).metalPanel()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        heading("Classes")
                        VStack(spacing: 0) {
                            ForEach(store.state.classes) { entry in
                                NavigationLink { ClassDetail(id: entry.id) } label: {
                                    summaryRow(entry.name, value: "Level \(entry.level)", icon: entry.domain.symbol,
                                               tint: entry.domain.meterColor)
                                }.accessibilityIdentifier("class." + entry.id)
                                Divider()
                            }
                            addButton("New class", id: "newClass") { creatingClass = true }
                        }.padding(.horizontal, 14).metalPanel()
                    }
                }.padding(18).foregroundStyle(RPGTheme.ink)
            }
            .rpgPage().navigationTitle("Character sheet").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $creatingClass) { ClassEditor(entry: nil) }
            .sheet(isPresented: $creatingTrait) { TraitEditor() }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.tint(RPGTheme.gold)
    }

    private func summaryRow(_ name: String, value: String, icon: String, tint: Color) -> some View {
        StatRow(name: name, value: value, icon: icon, tint: tint)
    }

    private func addButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus").font(.subheadline.bold()).foregroundStyle(RPGTheme.gold)
                .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading).contentShape(Rectangle())
        }.accessibilityIdentifier(id)
    }

    private func heading(_ title: String) -> some View { PanelHeading(title) }
}

extension QuestKind {
    var symbol: String { self == .habit ? "arrow.clockwise" : "exclamationmark" }
    var color: Color { self == .habit ? Color(red: 0.73, green: 0.80, blue: 0.63) : RPGTheme.gold }
}

enum CardDate {
    static func compact(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day
        if days == 0 { return "Today" }
        if days == 1 { return "Tomorrow" }
        if days == -1 { return "Yesterday" }
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(calendar.isDate(date, equalTo: now, toGranularity: .year) ? style : style.year())
    }
}

// Keep timing on the left and consequences on the right. Reflow before
// either the title or an effect would need to be truncated.
struct TaskCardLines: View {
    let title: String
    let tier: PresentTier
    let duration: String
    var context: String?
    var date: Date?
    var recurring = false
    var training: String?
    var effect: String?
    var tint: Color = RPGTheme.muted
    var notice: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(title).font(.headline).foregroundStyle(RPGTheme.ink).fixedSize(horizontal: false, vertical: true)
            if recurring {
                Image(systemName: "repeat").accessibilityLabel("Recurring")
            }
            if let training {
                Image(systemName: "link").foregroundStyle(RPGTheme.xp).accessibilityLabel("Training quest, " + training)
            }
            Spacer(minLength: 0)
            Image(systemName: tier.symbol).foregroundStyle(tier.color)
                .accessibilityLabel(tier.rawValue + " loot box")
        }
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) :
            AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        layout {
            subtitle.frame(maxWidth: .infinity, alignment: .leading)
            if let effect {
                Text(effect).fontWeight(.medium).foregroundStyle(tint)
                    .multilineTextAlignment(.trailing).layoutPriority(1)
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil, alignment: .trailing)
            }
        }.font(.footnote).fixedSize(horizontal: false, vertical: true)
        if let notice {
            Text(notice).font(.caption.weight(.medium)).foregroundStyle(RPGTheme.damage)
                .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var subtitle: Text {
        var line = Text(duration)
        if let context { line = line + Text(" · " + context) }
        if let date, !Calendar.current.isDateInToday(date) {
            line = Text(CardDate.compact(date)).foregroundColor(date < Date() ? RPGTheme.damage : RPGTheme.gold) + Text(" · ") + line
        }
        return line
    }
}

struct QuestCard: View {
    let quest: Quest
    let edit: () -> Void
    let complete: () -> Void

    var body: some View {
        let overdue = quest.due.map { $0 < Date() } ?? false
        let tint = quest.maintenance != nil ? RPGTheme.maintenance : (quest.healingDomain == nil ? QuestKind.quest.color : .green)
        let symbol = quest.maintenance != nil ? "hammer.fill" : (quest.healingDomain == nil ? QuestKind.quest.symbol : "heart.fill")
        if let fetch = quest.fetch {
            FetchQuestPanel(quest: quest, list: fetch, symbol: symbol, tint: tint, edit: edit, complete: complete) {
                QuestDetails(quest: quest)
            }
        } else {
            QuestPanel(title: quest.title, symbol: symbol, tint: tint, overdue: overdue, complete: complete) {
                QuestDetails(quest: quest)
            }
        }
    }
}

private struct QuestDetails: View {
    @EnvironmentObject private var store: RPGStore
    let quest: Quest

    var body: some View {
        let plan = quest.present
        let job = quest.maintenance
        let recurring = quest.character?.scheduleID.map { id in store.state.characterPlans.contains { $0.id == id } } ??
            job?.scheduleID.map { id in store.state.schedules.contains { $0.id == id } } ?? false
        let asset = job.map { "\(store.state.asset($0.assetID)?.name ?? "Asset") · \($0.stat.rawValue)" }
        let damage = quest.damageDealt ?? 0
        let overdue = quest.due.map { $0 < Date() } ?? false
        let notice = damage > 0 ? "Damage taken · \(damage) pts" : nil
        let showSchedule = job != nil && quest.due != nil
        let tint = quest.healingDomain?.meterColor ?? (job?.applied == true || overdue ? RPGTheme.damage :
            (job == nil ? RPGTheme.muted : RPGTheme.maintenance))
        TaskCardLines(title: quest.title, tier: plan.tier, duration: plan.estimate.rawValue,
                      context: asset, date: showSchedule ? nil : quest.due, recurring: recurring,
                      effect: showSchedule ? nil : effect, tint: tint, notice: notice)
        if showSchedule, let due = quest.due {
            HStack(alignment: .firstTextBaseline) {
                if !Calendar.current.isDateInToday(due) {
                    Text("Due " + CardDate.compact(due)).foregroundStyle(overdue ? RPGTheme.damage : RPGTheme.gold)
                }
                Spacer(minLength: 4)
                if let effect { Text(effect).foregroundStyle(tint).multilineTextAlignment(.trailing) }
            }.font(.caption.weight(.medium))
        }
    }

    private var effect: String? {
        if let job = quest.maintenance {
            if job.applied { return "Damage applied" }
            if let end = job.damageAt { return "Damage " + CardDate.compact(Rules.date(end)) }
            return job.mode == .improve ? "Repair or upgrade" : nil
        }
        if let domain = quest.healingDomain, store.state.questDomains.contains(domain), let size = quest.size {
            return "+\(size.healingHP) \(domain.points)"
        }
        guard quest.fetch == nil, !quest.noDamage, quest.rate > 0, let domains = quest.damageTargets?.filter(store.state.questDomains.contains), !domains.isEmpty else { return nil }
        return "−\(quest.rate) \(domains.map(\.points).joined(separator: ", "))/day"
    }
}

extension View {
    // A blocked full swipe stays open on the sign. Never send it to the
    // completion handler, even if the user taps the revealed action.
    func completionSwipe(blockedBy reason: String?, action: @escaping () -> Void) -> some View {
        swipeActions(edge: .leading, allowsFullSwipe: reason == nil) {
            if let reason {
                Button {
                    UIAccessibility.post(notification: .announcement, argument: reason)
                } label: {
                    Image(uiImage: CompletionSymbol.stop)
                }
                .accessibilityLabel("Cannot complete. " + reason)
                .accessibilityIdentifier("completionBlocked")
                .tint(RPGTheme.paper)
            } else {
                Button("Complete", systemImage: "checkmark", action: action).tint(.green)
            }
        }
    }
}

private enum CompletionSymbol {
    static let stop: UIImage = {
        // Native swipe actions can replace a symbol's foreground color.
        // Flatten both layers so the mark stays black in either appearance.
        let size = CGSize(width: 30, height: 30)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let sign = UIBezierPath()
            sign.move(to: CGPoint(x: 9, y: 0))
            for point in [CGPoint(x: 21, y: 0), CGPoint(x: 30, y: 9), CGPoint(x: 30, y: 21),
                          CGPoint(x: 21, y: 30), CGPoint(x: 9, y: 30), CGPoint(x: 0, y: 21), CGPoint(x: 0, y: 9)] {
                sign.addLine(to: point)
            }
            sign.close()
            UIColor.systemRed.setFill()
            sign.fill()
            UIColor.black.setFill()
            UIBezierPath(roundedRect: CGRect(x: 13, y: 5, width: 4, height: 13), cornerRadius: 2).fill()
            UIBezierPath(ovalIn: CGRect(x: 12.75, y: 20.5, width: 4.5, height: 4.5)).fill()
        }.withRenderingMode(.alwaysOriginal)
    }()
}

struct QuestPanel<Content: View>: View {
    let title: String
    let symbol: String
    let tint: Color
    var overdue = false
    let complete: () -> Void
    var available = true
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 6) {
            Button(action: complete) {
                Image(systemName: symbol)
                    .font(.title3.bold()).foregroundStyle(tint)
                    .frame(width: 34, height: 34).background(tint.opacity(0.09), in: Circle())
                    .overlay(Circle().strokeBorder(tint.opacity(available ? 0.6 : 0.15), lineWidth: 1))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.borderless).disabled(!available).accessibilityLabel(available ? "Complete \(title)" : "Upcoming \(title)")
            VStack(alignment: .leading, spacing: 4) {
                content()
            }.font(.caption).foregroundStyle(RPGTheme.muted).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 5).padding(.trailing, 14).padding(.vertical, 9).metalPanel()
        .overlay(alignment: .leading) {
            if overdue { Capsule().fill(RPGTheme.damage).frame(width: 3).padding(.vertical, 12) }
        }
    }
}

private enum TaskFilter: String, CaseIterable {
    case all = "All tasks", quests = "Quests", habits = "Habits"
    case healing = "Healing", maintenance = "Maintenance"

    func includes(_ task: Quest) -> Bool {
        switch self {
        case .all, .quests: true
        case .habits: false
        case .healing: task.healingDomain != nil
        case .maintenance: task.maintenance != nil
        }
    }

    var showsTraining: Bool { self == .all || self == .quests }
    var showsHabits: Bool { self == .all || self == .habits }

    var emptyTitle: String {
        switch self {
        case .all, .quests: "No quests yet"
        case .habits: "No habits yet"
        case .healing: "No healing quests"
        case .maintenance: "No maintenance quests"
        }
    }
}

struct QuestsView: View {
    @EnvironmentObject var store: RPGStore
    var home: Bool
    @State private var healing: Domain?
    @State private var editing: Quest?
    @State private var personalQuest = false
    @State private var training: TrainingSheet?
    @State private var traitSheet: TraitSheet?
    @AppStorage("trainingCollapsed") private var trainingCollapsed = false
    private var trainingItems: [Practice] {
        guard filter.showsTraining else { return [] }
        return store.state.practices.filter { !$0.archived && $0.goal != nil }
    }
    private var routines: [RoutineItem] {
        RoutineItem.items(in: store.state, practices: filter.showsTraining, habits: filter.showsHabits)
    }
    @State private var completing: Quest?
    @State private var filter = TaskFilter.all
    @State private var deleting: Quest?
    @State private var focus: Domain?

    private var critical: Domain? {
        if let focus, focus != .financial, store.state.needsHealing(focus) { return focus }
        return Domain.taskDomains.first {
            store.state.needsHealing($0) && store.state.reading($0).recoveryDismissed != true
        }
    }

    private var recoveryDomain: Domain? {
        guard home, let critical else { return nil }
        if let quest = Rules.recommendedQuest(for: critical, in: store.state), !filter.includes(quest) { return nil }
        return critical
    }

    private var priority: Quest? {
        guard let recoveryDomain else { return nil }
        return Rules.recommendedQuest(for: recoveryDomain, in: store.state)
    }

    private var active: [Quest] {
        let pinned = priority?.id
        return store.state.quests.filter { $0.id != pinned && $0.active && filter.includes($0) }.sorted { a, b in
            if a.deadline != b.deadline { return (a.due ?? .distantFuture) < (b.due ?? .distantFuture) }
            return a.healingDomain != nil && b.healingDomain == nil
        }
    }
    private var controls: some View {
        HStack(spacing: 0) {
            Menu {
                Picker("Show", selection: $filter) {
                    ForEach(TaskFilter.allCases, id: \.self) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
            } label: {
                HStack(spacing: 0) {
                    Image(systemName: filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                        .font(.title2).frame(width: 44, height: 44)
                    if filter != .all {
                        Text(filter.rawValue).font(.subheadline.weight(.medium))
                    }
                }.contentShape(Rectangle())
            }
            .accessibilityLabel("Filter tasks")
            .accessibilityValue(filter.rawValue)
            .accessibilityIdentifier("taskFilter")

            Spacer()
            Menu {
                Button("Character quest", systemImage: "exclamationmark.circle") {
                    if !filter.showsTraining { filter = .all }
                    personalQuest = true
                }
                Button("Habit", systemImage: "arrow.clockwise") {
                    if !filter.showsHabits { filter = .all }
                    traitSheet = .edit(nil, nil)
                }
                Button("Practice", systemImage: "scope") {
                    if !filter.showsTraining { filter = .all }
                    training = .practice
                }
                Button("Training quest", systemImage: "figure.fencing") {
                    if !filter.showsTraining { filter = .all }
                    training = .goal
                }
                Button("Healing quest", systemImage: "heart") {
                    healing = critical ?? .physical
                }
            } label: {
                Image(systemName: "plus").font(.title2.weight(.semibold))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Add task").accessibilityIdentifier("newQuest")
        }
        .buttonStyle(.plain).foregroundStyle(RPGTheme.gold)
        .padding(.horizontal, 10)
        .background(RPGTheme.paper)
        .overlay(alignment: .bottom) { Divider().overlay(RPGTheme.slate) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if home {
                CharacterBanner(focus: $focus)
                    .onChange(of: focus) { _, domain in
                        if domain != nil { filter = .all }
                    }
            }
            controls
            List {
                Group {
                    if let critical = recoveryDomain {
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
                    if !trainingItems.isEmpty {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) { trainingCollapsed.toggle() }
                        } label: {
                            HStack {
                                Text("Training").font(.custom("Georgia", size: 20, relativeTo: .headline))
                                Rectangle().fill(RPGTheme.line).frame(height: 1)
                                Image(systemName: trainingCollapsed ? "chevron.right" : "chevron.down").font(.caption.bold())
                            }.foregroundStyle(RPGTheme.gold).frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("trainingSection")
                            .accessibilityValue(trainingCollapsed ? "Collapsed" : "Expanded")
                            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                        if !trainingCollapsed {
                            ForEach(trainingItems) { practice in
                                if let goal = practice.goal {
                                    let remaining = practice.remaining(goal)
                                    let blocked = remaining > 0 ? "Finish the remaining practice sessions first." :
                                        (goal.fetch?.ready == true ? nil : "Collect all items first.")
                                    TrainingGoalRow(practice: practice, goal: goal, sheet: $training)
                                        .completionSwipe(blockedBy: blocked) { training = .detail(practice.id) }
                                        .listRowInsets(EdgeInsets(top: 2, leading: 12, bottom: 2, trailing: 12))
                                }
                            }
                        }
                    }
                    ForEach(["Today", "Anytime", "Upcoming"], id: \.self) { group in
                        let tomorrow = Calendar.current.startOfDay(for: Date()).nextDay
                        let items = active.filter { quest in
                            guard let due = quest.due else { return group == "Anytime" }
                            return group == (due < tomorrow ? "Today" : "Upcoming")
                        }
                        let recurring = routines.filter { group == ($0.today ? "Today" : "Upcoming") }
                        if !items.isEmpty || !recurring.isEmpty {
                            HStack {
                                Text(group).font(.custom("Georgia", size: 20, relativeTo: .headline))
                                Text("\(items.count + recurring.count)").font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(RPGTheme.slate, in: Capsule())
                                Rectangle().fill(RPGTheme.line).frame(height: 1)
                            }.foregroundStyle(RPGTheme.gold).accessibilityAddTraits(.isHeader)
                            ForEach(recurring) { item in
                                RoutineCard(item: item, training: $training, traitSheet: $traitSheet)
                                    .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                            }
                            ForEach(items) { quest in
                                QuestCard(quest: quest, edit: { editing = quest }) {
                                    completing = quest
                                }
                                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) { deleting = quest } label: { Label("Delete", systemImage: "trash") }
                                    Button { editing = quest } label: { Label("Edit", systemImage: "pencil") }.tint(RPGTheme.slate)
                                }
                                .completionSwipe(blockedBy: quest.ready ? nil : "Collect all items first.") {
                                    completing = quest
                                }
                                .contextMenu {
                                    if quest.ready { Button("Complete") { completing = quest } }
                                    Button("Edit") { editing = quest }
                                    Button("Delete", role: .destructive) { deleting = quest }
                                }
                            }
                        }
                    }
                    if active.isEmpty && priority == nil && trainingItems.isEmpty && routines.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "scroll").font(.largeTitle).foregroundStyle(RPGTheme.gold)
                            Text(filter.emptyTitle).font(.title3.bold())
                            if filter == .maintenance {
                                NavigationLink("Open assets", value: Destination.assets)
                            } else if filter == .healing {
                                Button("Add a healing quest") { healing = critical ?? .physical }
                            } else if filter == .habits {
                                Button("Add a habit") { traitSheet = .edit(nil, nil) }
                            } else {
                                Button("Add a character quest") { personalQuest = true }
                            }
                        }.buttonStyle(.bordered).frame(maxWidth: .infinity).padding(.vertical, 28).metalPanel()
                    }
                    if !home {
                        let completed = store.state.quests.filter {
                            !$0.active && filter.includes($0)
                        }.sorted { ($0.completedAt ?? 0) > ($1.completedAt ?? 0) }
                        DisclosureGroup("Completed · \(completed.count)") {
                            ForEach(completed) { quest in
                                VStack(alignment: .leading) {
                                    if quest.maintenance != nil {
                                        Label(quest.title, systemImage: "hammer.fill").foregroundStyle(RPGTheme.maintenance)
                                    } else { Text(quest.title) }
                                    if let reward = quest.reward {
                                        RewardLines(reward: reward).font(.subheadline)
                                    }
                                    if let at = quest.completedAt { Text(Rules.date(at), style: .date).font(.caption).foregroundStyle(.secondary) }
                                }
                                .swipeActions { Button("Delete", role: .destructive) { deleting = quest } }
                            }
                        }
                    }
                }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .contentMargins(.bottom, home ? 10 : nil, for: .scrollContent)
            .environment(\.defaultMinListRowHeight, 32)
        }
        .rpgPage()
        .navigationTitle(home ? "Home" : "Quest log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(home ? .hidden : .visible, for: .navigationBar)
        .sheet(item: $training) { $0.screen }
        .sheet(item: $traitSheet) { $0.screen }
        .sheet(isPresented: $personalQuest) { CharacterQuestEditor(state: store.state) }
        .sheet(item: $healing) { domain in
            HealingEditor(domain: domain) {
                focus = nil
                if filter == .habits || filter == .maintenance { filter = .all }
            }
        }
        .sheet(item: $editing) { quest in
            if quest.character != nil { CharacterQuestEditor(state: store.state, quest: quest) }
            else if let job = quest.maintenance {
                MaintenanceEditor(assetID: job.assetID, original: quest)
            } else if let domain = quest.healingDomain { HealingEditor(domain: domain, original: quest) }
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
                            QuestDetails(quest: quest)
                                .multilineTextAlignment(.leading).foregroundStyle(RPGTheme.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                    }.frame(minHeight: 44)
                }.buttonStyle(.plain)
            } else if domain == .mental, store.state.tracksMental {
                let reading = store.state.mentalReading()
                Text("\(reading.points) MP · \(reading.state.rawValue)").font(.headline).foregroundStyle(domain.meterColor)
                Text(reading.state.advice)
                Text(reading.mood < 0 ? "A walk or a talk with someone you trust can help."
                     : "You're \(reading.debtText) of sleep behind. A nap or an earlier night is what moves this.")
                    .foregroundStyle(RPGTheme.muted)
                CheckInButton(title: "Check in again").buttonStyle(.bordered)
            } else if domain == .physical, store.state.tracksPhysical {
                let reading = store.state.physicalReading()
                Text("\(reading.points) HP · \(reading.state.rawValue)").font(.headline).foregroundStyle(domain.meterColor)
                Text(reading.advice).foregroundStyle(RPGTheme.muted)
                NavigationLink(value: Destination.stats(.physical)) { Text("Log food or exercise") }.buttonStyle(.bordered)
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
    @State private var fetch: FetchDraft
    @State private var present: PresentPlan
    private var size: QuestSize {
        // A full day keeps the existing maximum healing amount.
        QuestSize.allCases.first { $0.estimate == present.estimate } ?? .veryLarge
    }

    init(domain: Domain, original: Quest? = nil, onSave: @escaping () -> Void = {}) {
        self.onSave = onSave
        self.original = original
        _domain = State(initialValue: domain == .financial ? .physical : domain)
        _title = State(initialValue: original?.title ?? "")
        _present = State(initialValue: original?.present ?? PresentPlan(estimate: .hour))
        _fetch = State(initialValue: FetchDraft(original?.fetch))
        _due = State(initialValue: original?.due ?? Date())
    }

    private var clean: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("One-time quest") {
                    TextField("What will you do?", text: $title)
                    Picker("Health", selection: $domain) {
                        ForEach(Domain.taskDomains) { Text($0.rawValue).tag($0) }
                    }
                    FetchFields(draft: $fetch)
                    if !fetch.enabled { DatePicker("Due", selection: $due, displayedComponents: .date) }
                }
                Section {
                    PresentOptions(estimate: $present.estimate, overrideTier: $present.overrideTier)
                }
                if !store.state.questDomains.contains(domain) {
                    Section("Healing") {
                        Text(domain == .physical ? "This won't change HP by itself. HP comes from food, exercise and what hurts."
                             : "This won't change MP by itself. Check in afterward to see if it helped.")
                            .font(.footnote).foregroundStyle(RPGTheme.muted)
                    }
                } else { Section("Healing reward") {
                    let hp = store.state.reading(domain).hp
                    let next = min(100, hp + size.healingHP)
                    LabeledContent(domain.rawValue, value: "\(hp) → \(next) \(domain.points)")
                    ProgressView(value: Double(next), total: 100).tint(.green)
                    Text("Restores up to \(size.healingHP) \(domain.points) on completion. No XP or late penalty.")
                        .font(.footnote).foregroundStyle(RPGTheme.muted)
                } }
                if clean.count > 90 { Text("Use 90 characters or fewer.") }
            }.rpgPage()
            .navigationTitle("Healing quest").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var quest = Quest.healing(domain, title: clean, size: size, due: due)
                        quest.presentPlan = present
                        quest.setFetch(fetch.list)
                        if store.change({ state in
                            if let original {
                                guard let i = state.quests.firstIndex(where: { $0.id == original.id && $0.active }) else { return }
                                quest.id = original.id
                                state.quests[i] = quest
                            } else {
                                state.quests.append(quest)
                                if state.needsHealing(domain) {
                                    state.domainHealth?.domains[domain.rawValue]?.recoveryDismissed = true
                                }
                            }
                        }) { onSave(); dismiss() }
                    }.disabled(clean.isEmpty || clean.count > 90 || !fetch.valid)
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

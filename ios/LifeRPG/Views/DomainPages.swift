import SwiftUI

extension View {
    /// The gold title of a page, in the middle of the navigation bar.
    func pageTitle(_ title: String) -> some View {
        navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).font(.custom("Georgia", size: 20, relativeTo: .headline)).foregroundStyle(RPGTheme.gold)
                        .lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                }
            }
    }
}

// MARK: - Shared pieces

/// The bar, one line of advice, and a question mark that opens what is behind it.
private struct PointsPanel<Detail: View>: View {
    let domain: Domain
    let points: Int
    var locked = 0.0
    let state: String
    let advice: String
    @ViewBuilder let detail: Detail
    @State private var open = false
    @ScaledMetric(relativeTo: .footnote) private var ring = 28

    var body: some View {
        let name = domain.rawValue.lowercased()
        VStack(alignment: .leading, spacing: 10) {
            PointsBar(domain: domain, points: points, locked: locked).accessibilityIdentifier(name + "Points")
            HStack(alignment: .top, spacing: 10) {
                (Text(state.isEmpty ? "" : state + ". ").bold().foregroundColor(RPGTheme.gold)
                    + Text(advice).foregroundColor(RPGTheme.muted))
                    .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
                    RoundMark(symbol: "questionmark", active: open, size: ring)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(open ? "Hide what makes this number" : "What makes this number")
                .accessibilityIdentifier(name + "Detail")
            }
            if open {
                VStack(alignment: .leading, spacing: 8) { Divider(); detail }
                    .accessibilityElement(children: .contain).accessibilityIdentifier(name + "Breakdown")
            }
        }.padding(16).metalPanel()
    }
}

private struct DetailLine: View {
    let name: String
    let value: String
    var tint = RPGTheme.ink
    init(_ name: String, _ value: String, tint: Color = RPGTheme.ink) { self.name = name; self.value = value; self.tint = tint }

    var body: some View {
        HStack {
            Text(name).foregroundStyle(RPGTheme.muted)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit().foregroundStyle(tint)
        }.font(.subheadline).accessibilityElement(children: .combine)
    }
}

/// One thing you can log, with where it stands today.
private struct LogTile: Identifiable {
    let id, name, value, icon: String
    let tint: Color
    var alert = false
    let action: () -> Void
}

private struct LogTiles: View {
    let tiles: [LogTile]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Three words side by side don't fit the largest text sizes.
        if typeSize.isAccessibilitySize {
            VStack(spacing: 0) {
                ForEach(tiles) { tile in
                    if tile.id != tiles.first?.id { Divider() }
                    Button(action: tile.action) { StatRow(name: tile.name, value: tile.value, tint: tile.tint) }
                        .buttonStyle(.plain).accessibilityIdentifier(tile.id)
                }
            }.padding(.horizontal, 14).metalPanel()
        } else {
            HStack(spacing: 10) {
                ForEach(tiles) { tile in
                    Button(action: tile.action) {
                        VStack(spacing: 7) {
                            Image(systemName: tile.icon).font(.system(size: 24)).foregroundStyle(tile.tint).frame(height: 28)
                            Text(tile.name).font(.subheadline.weight(.semibold)).foregroundStyle(RPGTheme.ink)
                            Text(tile.value).font(.footnote).monospacedDigit().foregroundStyle(tile.alert ? tile.tint : RPGTheme.muted)
                        }
                        .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 106).metalPanel().contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityElement(children: .ignore)
                    .accessibilityLabel(tile.name).accessibilityValue(tile.value)
                    .accessibilityAddTraits(.isButton).accessibilityIdentifier(tile.id)
                }
            }
        }
    }
}

/// A quiet outlined button.
struct GhostLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.body.weight(.semibold)).foregroundStyle(RPGTheme.gold)
            .frame(maxWidth: .infinity, minHeight: 48)
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(RPGTheme.muted.opacity(0.45)))
            .contentShape(Rectangle())
    }
}

/// The two quieter buttons under the tiles.
private struct PageLinks<Stats: View, History: View>: View {
    @ViewBuilder let stats: Stats
    @ViewBuilder let history: History

    var body: some View {
        HStack(spacing: 10) {
            NavigationLink { stats } label: { GhostLabel("Stats") }.accessibilityIdentifier("openStats")
            NavigationLink { history } label: { GhostLabel("History") }.accessibilityIdentifier("openHistory")
        }.buttonStyle(.plain)
    }
}

// MARK: - Physical

struct PhysicalPage: View {
    @EnvironmentObject private var store: RPGStore
    @State private var addingMeal = false
    @State private var addingWorkout = false
    @State private var openingAches = false

    var body: some View {
        let state = store.state, reading = state.physicalReading(), tracked = state.tracksPhysical
        ScrollView {
            VStack(spacing: 20) {
                PointsPanel(domain: .physical, points: state.reading(.physical).hp, locked: tracked ? reading.lock : 0,
                            state: tracked ? reading.state.rawValue : "",
                            advice: tracked ? reading.advice : "Log a meal or some exercise, and HP starts to follow it.") {
                    detail(reading, tracked: tracked)
                }
                LogTiles(tiles: [
                    LogTile(id: "logMeal", name: "Food", value: food, icon: "fork.knife", tint: Domain.physical.meterColor) { addingMeal = true },
                    LogTile(id: "logExercise", name: "Exercise", value: exercise, icon: "dumbbell", tint: Domain.physical.meterColor) { addingWorkout = true },
                    LogTile(id: "logAilment", name: "Hurt or sick", value: problems, icon: "bandage",
                            tint: state.ailments().isEmpty ? Domain.physical.meterColor : RPGTheme.damage,
                            alert: !state.ailments().isEmpty) { openingAches = true },
                ])
                PageLinks { PhysicalStatsPage() } history: { HistoryPage(domain: .physical) }
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("Physical")
        .sheet(isPresented: $addingMeal) { MealSheet().environmentObject(store) }
        .sheet(isPresented: $addingWorkout) { WorkoutSheet().environmentObject(store) }
        .navigationDestination(isPresented: $openingAches) { AilmentPage() }
    }

    @ViewBuilder private func detail(_ reading: PhysicalReading, tracked: Bool) -> some View {
        if tracked {
            VStack(spacing: 6) {
                DetailLine("Food", reading.food.map { "\(Int($0.rounded()))" } ?? "Not logged")
                DetailLine("Exercise", reading.exercise.map { "\(Int($0.rounded()))" } ?? "Not logged")
                if reading.food != nil && reading.exercise != nil {
                    DetailLine("The two averaged", "\(Int(reading.base.rounded()))")
                }
                if reading.lock > 0 {
                    DetailLine(problems + ", until it clears", "−\(reading.lockedPoints)", tint: RPGTheme.damage)
                }
            }
        }
        Text("From your last \(Fitness.days) days. A rough guide, not a measurement.")
            .font(.footnote).foregroundStyle(RPGTheme.muted)
        Divider()
        NavigationLink { FullHealthView() } label: {
            StatRow(name: "What 100 HP takes", value: "")
        }.buttonStyle(.plain).accessibilityIdentifier("fullHealth")
    }

    private var food: String {
        let eaten = store.state.meals().reduce(0) { $0 + $1.calories }
        return "\(eaten.formatted()) / \(store.state.caloriePlan.target.formatted())"
    }
    private var exercise: String {
        let minutes = store.state.workouts().reduce(0) { $0 + $1.minutes }
        return minutes == 0 ? "None yet" : "\(minutes) min"
    }
    private var problems: String {
        let active = store.state.ailments()
        return active.isEmpty ? "All good" : active.count == 1 ? active[0].name : "\(active.count) things"
    }
}

// MARK: - Mental

struct MentalPage: View {
    @EnvironmentObject private var store: RPGStore
    @State private var adding: MentalExtra?

    var body: some View {
        let state = store.state, tracked = state.tracksMental, reading = state.mentalReading()
        ScrollView {
            VStack(spacing: 20) {
                PointsPanel(domain: .mental, points: tracked ? reading.points : state.reading(.mental).hp,
                            state: tracked ? reading.state.rawValue : "",
                            advice: tracked ? advice(reading) : "Check in or log a night, and MP starts to follow your sleep.") {
                    detail(reading, tracked: tracked)
                }
                LogTiles(tiles: [
                    LogTile(id: "checkIn", name: "Check in", value: lastCheckIn, icon: "sparkles", tint: Domain.mental.meterColor) {
                        CheckInPrompt.shared.requested = store.state.checkInSlot(at: Date())
                    },
                    LogTile(id: "logSleepHere", name: "Sleep", value: lastNight, icon: "bed.double", tint: Domain.mental.meterColor) { adding = .sleep },
                    LogTile(id: "logDrinkHere", name: "Caffeine", value: caffeine, icon: "cup.and.saucer", tint: Domain.mental.meterColor) { adding = .drink },
                ])
                PageLinks { MentalStatsPage() } history: { HistoryPage(domain: .mental) }
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("Mental")
        .sheet(item: $adding) { extra in
            switch extra {
            case .drink: DrinkSheet().environmentObject(store)
            case .nap: SleepSheet(start: .nap).environmentObject(store)
            case .sleep: SleepSheet().environmentObject(store)
            }
        }
    }

    @ViewBuilder private func detail(_ reading: MentalReading, tracked: Bool) -> some View {
        if tracked {
            VStack(spacing: 6) {
                DetailLine("Sleep and body clock", "\(Int(reading.rested.rounded()))")
                if reading.caffeineGain != 0 { DetailLine("Caffeine", "+\(reading.caffeineGain)") }
                if reading.mood != 0 { DetailLine("How you feel", reading.mood > 0 ? "+\(reading.mood)" : "−\(-reading.mood)") }
                DetailLine(reading.asleep ? "Asleep" : "Awake for", reading.asleep ? "Now" : Rules.spell(minutes: reading.minutesAwake))
            }
        }
        Text("Below 80 is roughly a drink or two. A rough guide, not a measurement.")
            .font(.footnote).foregroundStyle(RPGTheme.muted)
        Divider()
        NavigationLink { CheckInReminderSettings() } label: {
            StatRow(name: "Check-in reminders", value: store.state.checkInLog.reminders.enabled ? "On" : "Off",
                    tint: Domain.mental.meterColor)
        }.buttonStyle(.plain).accessibilityIdentifier("checkInSettings")
    }

    /// The one thing that says most about the number.
    private func advice(_ reading: MentalReading) -> String {
        if reading.asleep { return "Asleep now. MP is set when you wake and log the night." }
        // The debt before any night is logged is the model's guess, not yours.
        guard store.state.checkInLog.sleep.contains(where: { !$0.isNap }) else { return "Log your sleep to make this yours." }
        if reading.debtMinutes >= 30 { return "\(Rules.spell(minutes: reading.debtMinutes)) of sleep behind." }
        return reading.state.advice
    }

    private var lastCheckIn: String {
        guard let last = store.state.checkInLog.entries.map(\.at).max() else { return "Not yet" }
        let minutes = max(1, Int(Date().timeIntervalSince(Rules.date(last)) / 60))
        return minutes < 60 ? "\(minutes) min ago" : minutes < 1440 ? "\(minutes / 60) h ago" : "Not today"
    }
    private var lastNight: String {
        let night = store.state.sleep(on: Date()).filter { !$0.isNap }.reduce(0) { $0 + $1.minutes }
        return night == 0 ? "Not logged" : Rules.spell(minutes: night)
    }
    private var caffeine: String {
        let today = store.state.caffeineToday().reduce(0) { $0 + $1.milligrams }
        return today == 0 ? "None today" : "\(today) mg"
    }
}

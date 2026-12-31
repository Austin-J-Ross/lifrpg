import SwiftUI
import UIKit
import UserNotifications

/// Schedules the daily reminders and opens the check-in from a tapped one.
final class CheckInPrompt: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = CheckInPrompt()
    private static let prefix = "checkIn."
    @Published var requested: CheckInSlot?

    static func schedule(_ reminders: CheckInReminders) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: CheckInSlot.allCases.map { prefix + $0.rawValue })
        guard reminders.enabled else { return }
        for slot in CheckInSlot.allCases {
            let content = UNMutableNotificationContent()
            content.title = "\(slot.label) check-in"
            content.body = slot.kind == .morning ? "When did you fall asleep, and how do you feel?" : "How do you feel right now?"
            content.sound = .default
            let time = DateComponents(hour: reminders[slot] / 60, minute: reminders[slot] % 60)
            let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
            center.add(UNNotificationRequest(identifier: prefix + slot.rawValue, content: content, trigger: trigger))
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier, id.hasPrefix(Self.prefix),
           let slot = CheckInSlot(rawValue: String(id.dropFirst(Self.prefix.count))) {
            DispatchQueue.main.async { self.requested = slot }
        }
        completionHandler()
    }

    /// Presents above any open sheet, so an unfinished quest draft stays in place.
    @MainActor
    func present(_ slot: CheckInSlot, store: RPGStore) async {
        // At launch the window can take a moment to appear.
        for _ in 0..<30 {
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            var top = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController
            while let next = top?.presentedViewController { top = next }
            if top is CheckInController { return }
            if let top, top.viewIfLoaded?.window != nil, !top.isBeingDismissed, !top.isBeingPresented {
                let screen = CheckInController(rootView: AnyView(CheckInScreen(slot: slot).environmentObject(store)
                    .tint(RPGTheme.gold)))
                screen.overrideUserInterfaceStyle = .dark
                top.present(screen, animated: true)
                return
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }
}

private final class CheckInController: UIHostingController<AnyView> {}

struct CheckInButton: View {
    @EnvironmentObject private var store: RPGStore
    var title = "Check in"

    var body: some View {
        Button(title) { CheckInPrompt.shared.requested = store.state.checkInSlot(at: Date()) }
            .accessibilityIdentifier("checkIn")
    }
}

private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

/// Something else to log alongside a check-in.
enum MentalExtra: String, Identifiable {
    case nap, drink
    var id: String { rawValue }
}

// MARK: - The check-in

private struct CheckInScreen: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let slot: CheckInSlot
    @State private var feeling: Int?
    @State private var alertness: Int?
    @State private var fellAsleep = Date()
    @State private var wokeUp = Date()
    @State private var sleepAnswered = false
    @State private var sleepEdited = false
    @State private var skippedSleep = false
    @State private var noSleep = false
    @State private var adding: MentalExtra?
    @State private var failure: String?

    private var asksSleep: Bool { slot.kind == .morning && !store.state.sleepRecorded(on: Date()) }
    private var sleepMinutes: Int { max(0, Int(wokeUp.timeIntervalSince(fellAsleep) / 60)) }
    private var sleepUsable: Bool { sleepMinutes > 0 && sleepMinutes <= CheckIn.longestSleep }
    private var ready: Bool {
        feeling != nil && alertness != nil && (!asksSleep || (sleepAnswered && sleepUsable) || skippedSleep || noSleep)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let failure {
                        Text(failure).foregroundStyle(RPGTheme.damage).padding(12).metalPanel()
                    }
                    if asksSleep { sleepQuestion } else { extras }
                    Text("How do you feel?").font(.custom("Georgia", size: 21, relativeTo: .headline)).foregroundStyle(RPGTheme.gold)
                    result.frame(maxWidth: .infinity, minHeight: 66, alignment: .top)
                    MoodGrid(feeling: $feeling, alertness: $alertness, weights: store.state.checkInLog.mood)
                }.padding().frame(maxWidth: 460).frame(maxWidth: .infinity)
            }
            .rpgPage()
            .navigationTitle(asksSleep ? slot.kind.title : CheckInKind.anytime.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!ready).accessibilityIdentifier("saveCheckIn")
                }
            }
            .sheet(item: $adding) { extra in
                if extra == .nap { NapSheet().environmentObject(store) } else { DrinkSheet().environmentObject(store) }
            }
        }
        .onAppear {
            let slept = store.state.averageSleep() ?? Fatigue.assumedNight
            wokeUp = Date()
            fellAsleep = wokeUp.addingTimeInterval(-Double(slept) * 60)
            // The suggested times count as an answer, so Save is never stuck.
            sleepAnswered = true
        }
    }

    /// The morning one assumes you have just woken up, so it only has to ask
    /// when you fell asleep.
    private var sleepQuestion: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Last night").font(.custom("Georgia", size: 21, relativeTo: .headline)).foregroundStyle(RPGTheme.gold)
            if !skippedSleep && !noSleep {
                DatePicker("Fell asleep", selection: Binding(get: { fellAsleep }, set: {
                    fellAsleep = $0; sleepAnswered = true; sleepEdited = true
                }), displayedComponents: [.hourAndMinute])
                DatePicker("Woke up", selection: Binding(get: { wokeUp }, set: {
                    wokeUp = $0; sleepAnswered = true; sleepEdited = true
                }), in: ...Date(), displayedComponents: [.hourAndMinute])
            }
            Text(noSleep ? "No sleep" : skippedSleep ? "A typical night assumed"
                 : sleepUsable ? Rules.spell(minutes: sleepMinutes) + (sleepEdited ? "" : " · suggested, change if wrong")
                 : "Set the times")
                .font(.headline.monospacedDigit())
                .foregroundStyle(noSleep ? RPGTheme.damage : skippedSleep || !sleepEdited ? RPGTheme.muted
                                 : sleepUsable ? RPGTheme.ink : RPGTheme.damage)
                .accessibilityIdentifier("sleepAmount")
            HStack(spacing: 16) {
                Button("I don't know") {
                    sleepAnswered = false; skippedSleep = true; noSleep = false
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("skipSleep")
                Button("I didn't sleep") { sleepAnswered = false; skippedSleep = false; noSleep = true }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .tint(RPGTheme.damage).accessibilityIdentifier("noSleep")
            }.buttonStyle(.bordered).controlSize(.large).font(.subheadline)
            if skippedSleep || noSleep {
                Button("Enter the times instead") { skippedSleep = false; noSleep = false; sleepAnswered = true }
                    .font(.subheadline).frame(minHeight: 44)
            }
        }.padding(14).metalPanel()
    }

    private var extras: some View {
        HStack(spacing: 12) {
            Button("Log a nap") { adding = .nap }.accessibilityIdentifier("logNap")
            Button("Log caffeine") { adding = .drink }.accessibilityIdentifier("logDrink")
        }.buttonStyle(.bordered).font(.subheadline)
    }

    /// The state as it would be once this check-in is saved, so the preview
    /// matches what you get.
    private var pending: AppState {
        var state = store.state
        guard asksSleep else { return state }
        if sleepAnswered && sleepUsable && !noSleep && !skippedSleep {
            try? state.recordSleep(SleepSession(start: Rules.millis(fellAsleep), end: Rules.millis(wokeUp)))
        } else if noSleep {
            state.recordNoSleep()
        }
        return state
    }

    @ViewBuilder private var result: some View {
        if let feeling, let alertness {
            let reading = pending.mentalReading()
            let mood = CheckIn.moodPoints(feeling, store.state.checkInLog.mood)
                + CheckIn.alertPoints(alertness, store.state.checkInLog.mood)
            let points = min(100, max(DomainReading.floor, Int(reading.alert.rounded()) + mood))
            VStack(spacing: 4) {
                Text(CheckIn.describe(feeling: feeling, alertness: alertness)).foregroundStyle(RPGTheme.muted)
                Text("\(points) MP · \(MentalState(points: points).rawValue)").font(.title3.bold())
                    .foregroundStyle(Domain.mental.meterColor).accessibilityIdentifier("checkInResult")
                Text(mood == 0 ? "How you feel changes nothing here." : "How you feel \(mood > 0 ? "+" : "")\(mood) MP")
                    .font(.subheadline).foregroundStyle(RPGTheme.muted)
                Text("The model says you'd be \(CheckIn.describeAlertness(CheckIn.pointsAsAlertness(Int(reading.alert.rounded()))))")
                    .font(.footnote).foregroundStyle(RPGTheme.muted)
            }
        } else {
            Text("Tap the grid where you are right now.").foregroundStyle(RPGTheme.muted)
        }
    }

    private func save() {
        guard let feeling, let alertness else { return }
        let recordsSleep = asksSleep && sleepAnswered && sleepUsable && !noSleep
        let entry = CheckIn(at: Rules.millis(), slot: slot, feeling: feeling, alertness: alertness,
                            sleepMinutes: recordsSleep ? sleepMinutes : nil)
        do {
            let saved = try store.change { state in
                if recordsSleep {
                    try state.recordSleep(SleepSession(start: Rules.millis(fellAsleep), end: Rules.millis(wokeUp)))
                } else if asksSleep && noSleep {
                    state.recordNoSleep()
                } else if asksSleep && skippedSleep {
                    state.recordUnknownSleep()
                }
                try state.recordCheckIn(entry)
            }
            if saved { dismiss() } else { failure = store.error }
        } catch { failure = error.localizedDescription }
    }
}

// MARK: - Naps and drinks

struct NapSheet: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @State private var ended = Date()
    @State private var minutes = 20.0
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Woke from it", selection: $ended, in: ...Date(), displayedComponents: [.hourAndMinute])
                    HStack {
                        Text("Length")
                        Spacer()
                        Text(Rules.spell(minutes: Int(minutes))).font(.headline.monospacedDigit())
                            .accessibilityIdentifier("napLength")
                    }
                    Slider(value: $minutes, in: 5...180, step: 5).accessibilityLabel("Nap length")
                } footer: {
                    Text(effect)
                }.listRowBackground(RPGTheme.panel)
                if let failure { Text(failure).foregroundStyle(RPGTheme.damage).listRowBackground(RPGTheme.panel) }
            }
            .rpgPage().navigationTitle("Nap").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).accessibilityIdentifier("saveNap") }
            }
        }
    }

    /// What this nap would do to MP, worked out before you save it.
    private var effect: String {
        let grogginess = Int(minutes) < Fatigue.shortestGroggyNap
            ? "Short enough to avoid grogginess (Brooks and Lack, 2006)."
            : "Long enough that grogginess costs a few MP for up to two hours after."
        var after = store.state
        let end = Rules.millis(ended)
        try? after.recordSleep(SleepSession(start: end - minutes * 60_000, end: end))
        let gain = after.mentalReading().points - store.state.mentalReading().points
        return (gain == 0 ? "" : "\(gain > 0 ? "+" : "")\(gain) MP now. ") + grogginess
    }

    private func save() {
        let end = Rules.millis(ended)
        let nap = SleepSession(start: end - minutes * 60_000, end: end)
        do {
            if try store.change({ try $0.recordSleep(nap) }) { dismiss() } else { failure = store.error }
        } catch { failure = error.localizedDescription }
    }
}

struct DrinkSheet: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @State private var choice = CaffeineDose.drinks[1].name
    @State private var milligrams = CaffeineDose.drinks[1].milligrams
    @State private var at = Date()
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Drink", selection: $choice) {
                        ForEach(CaffeineDose.drinks, id: \.name) { Text($0.name).tag($0.name) }
                    }
                    .onChange(of: choice) { _, name in
                        if let drink = CaffeineDose.drinks.first(where: { $0.name == name }) { milligrams = drink.milligrams }
                    }
                    Stepper("Caffeine · \(milligrams) mg", value: $milligrams, in: 1...CaffeineDose.largest, step: 10)
                        .accessibilityIdentifier("caffeineAmount")
                    DatePicker("Drunk at", selection: $at, in: ...Date(), displayedComponents: [.hourAndMinute])
                } footer: {
                    Text(effect)
                }.listRowBackground(RPGTheme.panel)
                if let failure { Text(failure).foregroundStyle(RPGTheme.damage).listRowBackground(RPGTheme.panel) }
            }
            .rpgPage().navigationTitle("Caffeine").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).accessibilityIdentifier("saveDrink") }
            }
        }
    }

    /// What this drink would do to MP, worked out before you save it.
    private var effect: String {
        var after = store.state
        after.checkInLog.caffeine.append(CaffeineDose(at: Rules.millis(at), milligrams: milligrams, drink: choice))
        let now = store.state.mentalReading().points
        let gain = after.mentalReading().points - now
        return gain > 0 ? "That puts you at \(now + gain) MP, up \(gain). Caffeine hides the shortfall rather than filling it, and the model lands it at once."
            : "That changes MP by nothing worth showing right now. Caffeine hides the shortfall rather than filling it."
    }

    private func save() {
        let dose = CaffeineDose(at: Rules.millis(at), milligrams: milligrams, drink: choice)
        do {
            if try store.change({ try $0.recordCaffeine(dose) }) { dismiss() } else { failure = store.error }
        } catch { failure = error.localizedDescription }
    }
}

// MARK: - The grid

struct MoodGrid: View {
    @Binding var feeling: Int?
    @Binding var alertness: Int?
    var weights = MoodWeights()
    private let count = CheckIn.scale.count

    var body: some View {
        VStack(spacing: 6) {
            Text("Alert")
            GeometryReader { area in
                let cell = area.size.width / CGFloat(count)
                Canvas { context, _ in
                    for row in 0..<count {
                        for column in 0..<count {
                            let box = CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell).insetBy(dx: 1.5, dy: 1.5)
                            // Shaded by what that square does to MP.
                            let change = CheckIn.moodPoints(column + 1, weights)
                                + CheckIn.alertPoints(count - row, weights)
                            let worst = Double(min(weights.veryUpset - weights.alert, -1))
                            let share = 1 - min(1, Double(min(0, change)) / worst)
                            let chosen = feeling == column + 1 && alertness == count - row
                            context.fill(Path(roundedRect: box, cornerRadius: 5),
                                         with: .color(chosen ? RPGTheme.gold : Domain.mental.meterColor.opacity(0.08 + 0.42 * share)))
                        }
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    feeling = step(touch.location.x, cell)
                    alertness = count + 1 - step(touch.location.y, cell)
                })
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("moodGrid")
            .accessibilityLabel("Mood grid")
            .accessibilityValue(value)
            .accessibilityAction(named: "Happier") { move(feeling: 1) }
            .accessibilityAction(named: "More upset") { move(feeling: -1) }
            .accessibilityAction(named: "More alert") { move(alertness: 1) }
            .accessibilityAction(named: "More tired") { move(alertness: -1) }
            Text("Tired")
            HStack { Text("Upset"); Spacer(); Text("Happy") }
        }.font(.subheadline.weight(.medium)).foregroundStyle(RPGTheme.muted)
    }

    private var value: String {
        guard let feeling, let alertness else { return "Not set" }
        return CheckIn.describe(feeling: feeling, alertness: alertness)
    }
    private func step(_ position: CGFloat, _ cell: CGFloat) -> Int { min(count, max(1, Int(position / cell) + 1)) }
    private func move(feeling x: Int = 0, alertness y: Int = 0) {
        feeling = min(count, max(1, (feeling ?? 5) + x))
        alertness = min(count, max(1, (alertness ?? 5) + y))
    }
}

// MARK: - The Mental page

/// The top of the Mental page once the model is running.
struct MentalPointsSection: View {
    @EnvironmentObject private var store: RPGStore
    @State private var adding: MentalExtra?

    var body: some View {
        let state = store.state
        let reading = state.mentalReading()
        Section {
            HStack(spacing: 14) {
                HealthRing(domain: .mental, hp: reading.points)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Mental health").font(.custom("Georgia", size: 19, relativeTo: .headline)).foregroundStyle(RPGTheme.gold)
                    Text("\(reading.points) / 100 MP · \(reading.state.rawValue)").font(.subheadline)
                        .foregroundStyle(Domain.mental.meterColor).accessibilityIdentifier("mentalPoints")
                }
            }.padding(.vertical, 6)
            Text(reading.state.advice)
            VStack(alignment: .leading, spacing: 3) {
                breakdown("Sleep and body clock", "\(Int(reading.rested.rounded()))")
                if reading.caffeineGain != 0 { breakdown("Caffeine", "+\(reading.caffeineGain)") }
                if reading.mood != 0 { breakdown("How you feel", "\(reading.mood > 0 ? "+" : "")\(reading.mood)") }
                breakdown("Sleep debt", reading.debtText)
                breakdown(reading.asleep ? "Asleep" : "Awake for", reading.asleep ? "now" : Rules.spell(minutes: reading.minutesAwake))
            }.font(.subheadline).foregroundStyle(RPGTheme.muted)
            HStack(spacing: 12) {
                CheckInButton(title: "Check in")
                Button("Nap") { adding = .nap }.accessibilityIdentifier("logNapHere")
                Button("Caffeine") { adding = .drink }.accessibilityIdentifier("logDrinkHere")
            }
            .buttonStyle(.bordered).font(.subheadline)
            .frame(minHeight: 44)
            .sheet(item: $adding) { extra in
                if extra == .nap { NapSheet().environmentObject(store) } else { DrinkSheet().environmentObject(store) }
            }
        } footer: {
            Text("MP is modelled from the sleep you log. Quests and daily healing don't change it.")
        }
        .listRowBackground(RPGTheme.panel)
    }

    private func breakdown(_ name: String, _ value: String) -> some View {
        HStack { Text(name); Spacer(); Text(value).monospacedDigit() }
    }
}

/// Sleep by night, with modelled MP over the day you pick.
struct SleepGraph: View {
    @EnvironmentObject private var store: RPGStore
    @State private var chosen: Date?

    var body: some View {
        let nights = store.state.sleepByNight()
        let day = chosen ?? nights.last?.day ?? Calendar.current.startOfDay(for: Date())
        let curve = store.state.mentalCurve(for: day)
        List {
            Section("MP on \(day.formatted(.dateTime.weekday(.wide).month().day()))") {
                MPCurve(points: curve, reported: store.state.reportedAgainstModel(for: day))
                    .frame(height: 170).padding(.vertical, 6).accessibilityIdentifier("mpCurve")
                if let gap = store.state.modelGap() {
                    HStack {
                        Text("You against the model")
                        Spacer()
                        Text(gap.gap == 0 ? "no difference" : "\(gap.gap > 0 ? "+" : "")\(gap.gap) over \(gap.count) check-ins")
                            .monospacedDigit()
                    }.accessibilityIdentifier("modelGap")
                    if abs(gap.gap) >= 10 {
                        Text(gap.gap > 0
                             ? "You feel better than the model says. Either it has your sleep wrong, or you are better at this than it expects."
                             : "You feel worse than the model says. Sleep you haven't logged, illness or a bad stretch would all do that.")
                            .font(.footnote).foregroundStyle(RPGTheme.muted)
                    }
                }
                if let low = curve.min(by: { $0.points < $1.points }), let last = curve.last {
                    HStack { Text("Lowest"); Spacer(); Text("\(low.points) MP at \(clock(low.at))").monospacedDigit() }
                    HStack { Text(Calendar.current.isDateInToday(day) ? "Now" : "End of day"); Spacer()
                        Text("\(last.points) MP").monospacedDigit() }
                }
            }.listRowBackground(RPGTheme.panel)
            Section("Sleep") {
                SleepBars(nights: nights, chosen: day) { chosen = $0 }
                    .frame(height: 160).padding(.vertical, 6).accessibilityIdentifier("sleepBars")
                Text("Tap a night to see that day. Faded bars are nights you didn't log, which the model fills in with your average. Gold dots on the curve are how alert you said you felt.")
                    .font(.footnote).foregroundStyle(RPGTheme.muted)
            }.listRowBackground(RPGTheme.panel)
        }
        .rpgPage().navigationTitle("Sleep and MP").navigationBarTitleDisplayMode(.inline)
    }
}

private struct MPCurve: View {
    let points: [(at: Date, points: Int)]
    var reported: [(at: Date, reported: Int, modelled: Int)] = []
    private let low = 50.0, high = 100.0

    var body: some View {
        GeometryReader { area in
            Canvas { context, size in
                let left = 28.0, bottom = 18.0
                let width = size.width - left, height = size.height - bottom
                func y(_ mp: Double) -> CGFloat { height * (1 - (min(high, max(low, mp)) - low) / (high - low)) }
                // The line is placed by the time of day, so a part-finished day
                // fills part of the width and the hour labels line up with it.
                func x(_ hours: Double) -> CGFloat { left + width * CGFloat(min(24, max(0, hours)) / 24) }
                func x(_ moment: Date) -> CGFloat {
                    x(moment.timeIntervalSince(Calendar.current.startOfDay(for: moment)) / 3600)
                }
                for line in [(MentalState.healingThreshold, "80"), (MentalState.depletedThreshold, "70")] {
                    var path = Path()
                    path.move(to: CGPoint(x: left, y: y(Double(line.0))))
                    path.addLine(to: CGPoint(x: size.width, y: y(Double(line.0))))
                    context.stroke(path, with: .color(RPGTheme.muted.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    context.draw(Text(line.1).font(.caption2).foregroundStyle(RPGTheme.muted),
                                 at: CGPoint(x: left - 6, y: y(Double(line.0))), anchor: .trailing)
                }
                // The end labels are anchored inwards so they are not clipped.
                for (hour, label) in [(0, "12 am"), (6, "6 am"), (12, "12 pm"), (18, "6 pm"), (24, "12 am")] {
                    let anchor: UnitPoint = hour == 0 ? .leading : hour == 24 ? .trailing : .center
                    context.draw(Text(label).font(.caption2).foregroundStyle(RPGTheme.muted),
                                 at: CGPoint(x: x(Double(hour)), y: height + 9), anchor: anchor)
                }
                guard points.count > 1 else { return }
                var curve = Path()
                for (index, point) in points.enumerated() {
                    // Midnight at the end of the day, not the start.
                    let spot = CGPoint(x: index > 0 && x(point.at) == x(0.0) ? x(24.0) : x(point.at),
                                       y: y(Double(point.points)))
                    if index == 0 { curve.move(to: spot) } else { curve.addLine(to: spot) }
                }
                context.stroke(curve, with: .color(Domain.mental.meterColor), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                // What you reported at each check-in, to compare with the line.
                for mark in reported {
                    let spot = CGPoint(x: x(mark.at), y: min(height - 5, max(5, y(Double(mark.reported)))))
                    context.fill(Path(ellipseIn: CGRect(x: spot.x - 4, y: spot.y - 4, width: 8, height: 8)),
                                 with: .color(RPGTheme.gold))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Modelled MP through the day")
        .accessibilityValue(points.isEmpty ? "No data" :
            "From \(points.first!.points) to \(points.last!.points) MP")
    }
}

private struct SleepBars: View {
    let nights: [(day: Date, minutes: Int, logged: Bool)]
    let chosen: Date
    let pick: (Date) -> Void
    private let top = 12.0

    var body: some View {
        GeometryReader { area in
            let gap = 4.0
            let width = max(6, (area.size.width - gap * Double(max(1, nights.count - 1))) / Double(max(1, nights.count)))
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(nights, id: \.day) { night in
                    let hours = Double(night.minutes) / 60
                    let same = Calendar.current.isDate(night.day, inSameDayAs: chosen)
                    VStack(spacing: 3) {
                        Text(hours > 0 ? String(format: "%.1f", hours) : "–")
                            .font(.system(size: 9).monospacedDigit()).foregroundStyle(RPGTheme.muted)
                        Rectangle()
                            .fill(same ? RPGTheme.gold : Domain.mental.meterColor.opacity(night.logged ? 0.75 : 0.28))
                            .frame(width: width, height: max(2, (area.size.height - 34) * min(1, hours / top)))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        Text(night.day.formatted(.dateTime.day())).font(.system(size: 9)).foregroundStyle(RPGTheme.muted)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { pick(night.day) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(night.day.formatted(.dateTime.month().day()))
                    .accessibilityValue(night.minutes > 0
                        ? "\(Rules.spell(minutes: night.minutes))\(night.logged ? "" : ", assumed")" : "No sleep logged")
                    .accessibilityAddTraits(same ? [.isButton, .isSelected] : .isButton)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct CheckInLinks: View {
    @EnvironmentObject private var store: RPGStore

    var body: some View {
        Section("Check-ins") {
            if !store.state.tracksMental { CheckInButton(title: "Check in now") }
            NavigationLink("Sleep and MP") { SleepGraph() }.accessibilityIdentifier("sleepAndMP")
            if let sleep = store.state.averageSleep() {
                LabeledContent("Average sleep", value: Rules.spell(minutes: sleep))
                if sleep < AppState.shortSleepMinutes {
                    Text("You've been sleeping under 6 hours. Thinking can keep getting worse even when you don't feel more tired.")
                        .font(.subheadline).foregroundStyle(RPGTheme.damage)
                }
            }
            NavigationLink("Reminders and mood weights") { CheckInReminderSettings() }
            if store.state.tracksMental { NavigationLink("Check-in history") { CheckInHistory() } }
        }.listRowBackground(RPGTheme.panel)
    }
}

private struct CheckInHistory: View {
    @EnvironmentObject private var store: RPGStore

    var body: some View {
        let log = store.state.checkInLog
        let entries = log.entries.sorted { $0.at > $1.at }
        let sleep = log.sleep.sorted { $0.end > $1.end }
        let drinks = log.caffeine.sorted { $0.at > $1.at }
        List {
            Section("Sleep") {
                ForEach(sleep) { night in
                    HStack {
                        Text(Rules.date(night.end).formatted(date: .abbreviated, time: .omitted)).font(.headline)
                        Spacer()
                        Text("\(night.isNap ? "Nap " : "")\(Rules.spell(minutes: night.minutes))")
                            .foregroundStyle(Domain.mental.meterColor)
                    }
                    Text("\(clock(Rules.date(night.start))) to \(clock(Rules.date(night.end)))")
                        .font(.subheadline).foregroundStyle(RPGTheme.muted)
                }
                .onDelete { rows in
                    let ids = Set(rows.map { sleep[$0].id })
                    store.change { $0.checkInLog.sleep.removeAll { ids.contains($0.id) } }
                }
            }.listRowBackground(RPGTheme.panel)
            Section("Caffeine") {
                ForEach(drinks) { dose in
                    HStack {
                        Text(dose.drink)
                        Spacer()
                        Text("\(dose.milligrams) mg · \(Rules.date(dose.at).formatted(date: .abbreviated, time: .shortened))")
                            .font(.subheadline).foregroundStyle(RPGTheme.muted)
                    }
                }
                .onDelete { rows in
                    let ids = Set(rows.map { drinks[$0].id })
                    store.change { $0.checkInLog.caffeine.removeAll { ids.contains($0.id) } }
                }
            }.listRowBackground(RPGTheme.panel)
            Section("Mood") {
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(Rules.date(entry.at).formatted(date: .abbreviated, time: .shortened)).font(.headline)
                            Spacer()
                            let mood = CheckIn.moodPoints(entry.feeling, log.mood)
                                + CheckIn.alertPoints(entry.alertness, log.mood)
                            Text(mood == 0 ? "0 MP" : "\(mood > 0 ? "+" : "")\(mood) MP")
                                .foregroundStyle(Domain.mental.meterColor)
                        }
                        Text(entry.summary)
                    }.font(.subheadline)
                }
                .onDelete { rows in
                    let ids = Set(rows.map { entries[$0].id })
                    store.change { $0.checkInLog.entries.removeAll { ids.contains($0.id) } }
                }
            }.listRowBackground(RPGTheme.panel)
        }.rpgPage().navigationTitle("Check-in history").navigationBarTitleDisplayMode(.inline)
    }
}

struct CheckInReminderSettings: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var blocked = false

    var body: some View {
        Form {
            Section {
                Toggle("Remind me", isOn: Binding(get: { store.state.checkInLog.reminders.enabled }, set: { on in
                    update { $0.enabled = on }
                }))
                if store.state.checkInLog.reminders.enabled {
                    ForEach(CheckInSlot.allCases) { slot in
                        DatePicker(slot.label, selection: time(slot), displayedComponents: .hourAndMinute)
                    }
                }
            } footer: {
                Text("The morning one assumes you have just woken up and records the night. The other two just ask how you feel.")
            }.listRowBackground(RPGTheme.panel)
            Section("What how you feel is worth") {
                Stepper("Fully alert · +\(store.state.checkInLog.mood.alert) MP, fighting sleep · −\(store.state.checkInLog.mood.alert) MP",
                        value: mood(\.alert), in: 0...MoodWeights.range.upperBound)
                    .accessibilityIdentifier("alertWeight")
                Stepper("Very happy · +\(store.state.checkInLog.mood.happy) MP",
                        value: mood(\.happy), in: 0...MoodWeights.range.upperBound)
                    .accessibilityIdentifier("happyWeight")
                Stepper("Upset · \(store.state.checkInLog.mood.upset) MP",
                        value: mood(\.upset), in: MoodWeights.range.lowerBound...0)
                    .accessibilityIdentifier("upsetWeight")
                Stepper("Very upset · \(store.state.checkInLog.mood.veryUpset) MP",
                        value: mood(\.veryUpset), in: MoodWeights.range.lowerBound...0)
                    .accessibilityIdentifier("veryUpsetWeight")
            }.listRowBackground(RPGTheme.panel)
            if blocked && store.state.checkInLog.reminders.enabled {
                Section {
                    Text("iPhone is blocking LifeRPG notifications, so reminders can't appear.").foregroundStyle(RPGTheme.damage)
                    Button("Open iPhone settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }.listRowBackground(RPGTheme.panel)
            }
        }
        .rpgPage().navigationTitle("Check-ins").navigationBarTitleDisplayMode(.inline)
        .task(id: phase) { await checkPermission() }
    }

    private func mood(_ field: WritableKeyPath<MoodWeights, Int>) -> Binding<Int> {
        Binding(get: { store.state.checkInLog.mood[keyPath: field] }, set: { value in
            store.change { state in
                var weights = state.checkInLog.mood
                weights[keyPath: field] = value
                if weights.veryUpset > weights.upset { weights.veryUpset = weights.upset }
                state.checkInLog.mood = weights
            }
        })
    }

    private func time(_ slot: CheckInSlot) -> Binding<Date> {
        Binding(get: {
            let minute = store.state.checkInLog.reminders[slot]
            return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            update { $0[slot] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0) }
        })
    }

    private func update(_ edit: (inout CheckInReminders) -> Void) {
        guard store.change({ edit(&$0.checkInLog.reminders) }) else { return }
        CheckInPrompt.schedule(store.state.checkInLog.reminders)
        Task { await checkPermission() }
    }

    private func checkPermission() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        blocked = settings.authorizationStatus == .denied ||
            (settings.authorizationStatus == .authorized && settings.alertSetting != .enabled)
    }
}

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
    case nap, drink, sleep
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
    @State private var showingDetail = false
    @ScaledMetric(relativeTo: .footnote) private var ring = 28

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
                    preview
                    if asksSleep { sleepQuestion }
                    MoodGrid(feeling: $feeling, alertness: $alertness, weights: store.state.checkInLog.mood)
                    if !asksSleep { extras }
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
                switch extra {
                case .nap: SleepSheet(start: .nap).environmentObject(store)
                case .drink: DrinkSheet().environmentObject(store)
                case .sleep: SleepSheet().environmentObject(store)
                }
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
                TimeField(title: "Fell asleep", selection: Binding(get: { fellAsleep }, set: {
                    fellAsleep = CheckIn.before(wokeUp, $0); sleepAnswered = true; sleepEdited = true
                }))
                TimeField(title: "Woke up", selection: Binding(get: { wokeUp }, set: {
                    wokeUp = $0; fellAsleep = CheckIn.before($0, fellAsleep)
                    sleepAnswered = true; sleepEdited = true
                }), range: ...Date())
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

    /// The bar at the top: where MP lands if this check-in is saved, with the
    /// working behind a question mark.
    @ViewBuilder private var preview: some View {
        let reading = pending.mentalReading()
        let mood = (feeling.map { CheckIn.moodPoints($0, store.state.checkInLog.mood) } ?? 0)
            + (alertness.map { CheckIn.alertPoints($0, store.state.checkInLog.mood) } ?? 0)
        let points = min(100, max(DomainReading.floor, Int(reading.alert.rounded()) + mood))
        VStack(alignment: .leading, spacing: 10) {
            PointsBar(domain: .mental, points: points)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(ready ? "If you save this" : "Where you are now") · \(MentalState(points: points).rawValue)")
                    .font(.subheadline).foregroundStyle(RPGTheme.muted)
                    .accessibilityIdentifier("checkInResult")
                Spacer(minLength: 0)
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showingDetail.toggle() }
                } label: {
                    Image(systemName: "questionmark")
                        .font(.footnote.bold())
                        .foregroundStyle(showingDetail ? RPGTheme.gold : RPGTheme.muted)
                        .frame(width: ring, height: ring)
                        .overlay(Circle().strokeBorder(showingDetail ? RPGTheme.gold : RPGTheme.muted.opacity(0.5)))
                        .frame(width: max(44, ring), height: max(44, ring), alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showingDetail ? "Hide how this number is made" : "How this number is made")
                .accessibilityIdentifier("checkInDetail")
            }
            if showingDetail {
                VStack(alignment: .leading, spacing: 4) {
                    HStack { Text("Sleep, body clock and caffeine"); Spacer(); Text("\(Int(reading.alert.rounded()))").monospacedDigit() }
                    HStack {
                        Text("How you feel")
                        Spacer()
                        Text(mood == 0 ? "0" : "\(mood > 0 ? "+" : "")\(mood)").monospacedDigit()
                    }
                    Text("The model has you at \(CheckIn.describeAlertness(CheckIn.pointsAsAlertness(Int(reading.alert.rounded())))) right now. Your own answer doesn't change that part: it is kept to check the model against.")
                        .padding(.top, 2)
                }
                .font(.footnote).foregroundStyle(RPGTheme.muted)
                .accessibilityIdentifier("checkInBreakdown")
            }
        }.padding(14).metalPanel()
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

// MARK: - Sleep, naps and drinks

/// The caffeine shelf: pick a drink, see what it would do, then confirm.
struct DrinkSheet: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @State private var choice: String?
    @State private var milligrams = 0
    @State private var at = Date()
    @State private var custom = false
    @State private var failure: String?

    private static let symbols = [
        "Espresso": "cup.and.saucer.fill", "Coffee": "mug.fill",
        "Large coffee": "takeoutbag.and.cup.and.straw.fill", "Black tea": "mug",
        "Green tea": "leaf.fill", "Energy drink": "bolt.fill", "Cola": "waterbottle.fill",
    ]
    private var chosen: Bool { choice != nil && milligrams > 0 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let failure {
                            Text(failure).foregroundStyle(RPGTheme.damage).padding(12).metalPanel()
                        }
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(CaffeineDose.drinks, id: \.name) { drink in
                                shelfItem(name: drink.name, milligrams: drink.milligrams)
                            }
                            customItem
                        }
                        if custom {
                            Stepper("Caffeine · \(milligrams) mg", value: $milligrams, in: 1...CaffeineDose.largest, step: 10)
                                .accessibilityIdentifier("caffeineAmount")
                                .padding(14).metalPanel()
                        }
                        TimeField(title: "Drunk at", selection: $at, range: ...Date())
                            .padding(14).metalPanel()
                        if let today = todaySoFar {
                            Text(today).font(.footnote).foregroundStyle(RPGTheme.muted)
                        }
                        Text("Pick a drink, then confirm. Caffeine hides the shortfall rather than filling it, so it lifts MP most when you are furthest down, and it wears off over the day.")
                            .font(.footnote).foregroundStyle(RPGTheme.muted)
                    }.padding().frame(maxWidth: 460).frame(maxWidth: .infinity)
                }
                confirmation
            }
            .rpgPage().navigationTitle("Caffeine").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func shelfItem(name: String, milligrams amount: Int) -> some View {
        let picked = choice == name && !custom
        return Button {
            choice = name; milligrams = amount; custom = false
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: Self.symbols[name] ?? "cup.and.saucer")
                    .font(.title2).foregroundStyle(picked ? RPGTheme.gold : Domain.mental.meterColor)
                    .frame(height: 30)
                Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(RPGTheme.ink)
                HStack {
                    Text("\(amount) mg").font(.caption).foregroundStyle(RPGTheme.muted)
                    Spacer()
                    Text(gain(amount)).font(.caption.bold()).foregroundStyle(Domain.physical.meterColor)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(picked ? RPGTheme.gold : RPGTheme.line.opacity(0.35), lineWidth: picked ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("drink." + name)
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    private var customItem: some View {
        Button {
            custom = true; choice = "Something else"
            if milligrams == 0 { milligrams = 100 }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "plus").font(.title2).foregroundStyle(RPGTheme.muted).frame(height: 30)
                Text("Something else").font(.subheadline.weight(.semibold)).foregroundStyle(RPGTheme.ink)
                Text("Set the milligrams").font(.caption).foregroundStyle(RPGTheme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(custom ? RPGTheme.gold : RPGTheme.line.opacity(0.35),
                              style: StrokeStyle(lineWidth: custom ? 2 : 1, dash: custom ? [] : [4, 3])))
        }
        .buttonStyle(.plain).accessibilityIdentifier("drink.custom")
    }

    /// The bar and the button that commits the drink.
    private var confirmation: some View {
        VStack(spacing: 10) {
            PointsBar(domain: .mental, points: chosen ? after(milligrams) : store.state.mentalReading().points)
            Button(chosen ? "Log \((choice ?? "").lowercased() ) · \(milligrams) mg" : "Pick a drink", action: save)
                .buttonStyle(.borderedProminent).tint(RPGTheme.gold).foregroundStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 50)
                .disabled(!chosen)
                .accessibilityIdentifier("saveDrink")
        }
        .padding(.horizontal).padding(.top, 10).padding(.bottom, 6)
        .frame(maxWidth: 460).frame(maxWidth: .infinity)
        .background(RPGTheme.paper)
    }

    private var todaySoFar: String? {
        let start = Rules.millis(Calendar.current.startOfDay(for: Date()))
        let today = store.state.checkInLog.caffeine.filter { $0.at >= start }
        guard !today.isEmpty else { return nil }
        let total = today.reduce(0) { $0 + $1.milligrams }
        return "Today so far: \(total) mg over \(today.count) drink\(today.count == 1 ? "" : "s")."
    }

    /// MP once this drink is in, worked out before you save it.
    private func after(_ amount: Int) -> Int {
        var state = store.state
        state.checkInLog.caffeine.append(CaffeineDose(at: Rules.millis(at), milligrams: amount, drink: choice ?? "Caffeine"))
        return state.mentalReading().points
    }

    private func gain(_ amount: Int) -> String {
        let change = after(amount) - store.state.mentalReading().points
        return change > 0 ? "+\(change) MP" : "no change"
    }

    private func save() {
        guard let choice, milligrams > 0 else { return }
        let dose = CaffeineDose(at: Rules.millis(at), milligrams: milligrams, drink: choice)
        do {
            if try store.change({ try $0.recordCaffeine(dose) }) { dismiss() } else { failure = store.error }
        } catch { failure = error.localizedDescription }
    }
}

/// A date or time picker whose label moves above it at accessibility sizes,
/// where a label beside the wheels is squeezed to one letter a line.
struct TimeField: View {
    let title: String
    @Binding var selection: Date
    var range: PartialRangeThrough<Date>?
    var components: DatePickerComponents = [.hourAndMinute]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.subheadline).foregroundStyle(RPGTheme.muted)
                picker.labelsHidden()
            }.frame(maxWidth: .infinity, alignment: .leading)
        } else {
            picker
        }
    }

    @ViewBuilder private var picker: some View {
        if let range {
            DatePicker(title, selection: $selection, in: range, displayedComponents: components)
        } else {
            DatePicker(title, selection: $selection, displayedComponents: components)
        }
    }
}

/// Logging sleep after the fact: a night from the past fortnight, or a nap.
struct SleepSheet: View {
    enum Kind: String, CaseIterable, Identifiable { case night, nap
        var id: String { rawValue }
        var label: String { self == .night ? "Night" : "Nap" }
    }

    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    var start: Kind = .night
    @State private var kind = Kind.night
    @State private var napEnded = Date()
    @State private var napMinutes = 20.0
    @State private var morning = Calendar.current.startOfDay(for: Date())
    @State private var fellAsleep = Date()
    @State private var wokeUp = Date()
    @State private var failure: String?
    @State private var loaded = false

    private var minutes: Int { max(0, Int(wokeUp.timeIntervalSince(fellAsleep) / 60)) }
    private var usable: Bool { minutes > 0 && minutes <= CheckIn.longestSleep }
    private var recorded: Bool { store.state.sleepRecorded(on: morning) }
    private var isToday: Bool { Calendar.current.isDateInToday(morning) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let failure {
                        Text(failure).foregroundStyle(RPGTheme.damage).padding(12).metalPanel()
                    }
                    Picker("What are you logging?", selection: $kind) {
                        ForEach(Kind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("sleepKind")
                    if kind == .night {
                        nightPicker
                        times
                        Button("Save this night", action: save)
                            .buttonStyle(.borderedProminent).tint(RPGTheme.gold).foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .disabled(!usable)
                            .accessibilityIdentifier("saveSleep")
                        HStack(spacing: 12) {
                            Button("I don't know") { record { $0.forgetNight(morning); $0.recordUnknownSleep(on: morning) } }
                                .frame(maxWidth: .infinity, minHeight: 48).accessibilityIdentifier("unknownNight")
                            Button("I didn't sleep") { record { $0.forgetNight(morning); $0.recordNoSleep(on: morning) } }
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .tint(RPGTheme.damage).accessibilityIdentifier("awakeNight")
                        }.buttonStyle(.bordered).controlSize(.large).font(.subheadline)
                        Text("Saving a night you have already logged corrects it, and saving an earlier night redraws every day after it.")
                            .font(.footnote).foregroundStyle(RPGTheme.muted)
                    } else {
                        nap
                        Button("Save this nap", action: saveNap)
                            .buttonStyle(.borderedProminent).tint(RPGTheme.gold).foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .accessibilityIdentifier("saveNap")
                        Text(napEffect).font(.footnote).foregroundStyle(RPGTheme.muted)
                    }
                }.padding().frame(maxWidth: 460).frame(maxWidth: .infinity)
            }
            .rpgPage().navigationTitle(kind == .night ? "Log sleep" : "Log a nap")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .onAppear { if !loaded { loaded = true; kind = start; suggest() } }
    }

    /// Which night: the morning you woke up on, one step at a time.
    private var nightPicker: some View {
        HStack(spacing: 12) {
            Button { step(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .accessibilityLabel("The night before").accessibilityIdentifier("earlierNight")
            VStack(spacing: 3) {
                Text(label).font(.headline).accessibilityIdentifier("nightLabel")
                Text(recorded ? "Already logged" : "Not logged yet")
                    .font(.caption).foregroundStyle(recorded ? Domain.mental.meterColor : RPGTheme.muted)
            }.frame(maxWidth: .infinity)
            Button { step(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                .disabled(isToday)
                .accessibilityLabel("The night after").accessibilityIdentifier("laterNight")
        }.buttonStyle(.bordered).padding(.vertical, 4)
    }

    @ViewBuilder private var times: some View {
        if let answered = answer {
            VStack(alignment: .leading, spacing: 10) {
                Text(answered).font(.headline).accessibilityIdentifier("nightAnswer")
                Text("Saving times below replaces that.").font(.footnote).foregroundStyle(RPGTheme.muted)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(14).metalPanel()
        }
        VStack(alignment: .leading, spacing: 10) {
            TimeField(title: "Fell asleep", selection: Binding(get: { fellAsleep }, set: {
                fellAsleep = CheckIn.before(wokeUp, $0)
            }))
            TimeField(title: "Woke up", selection: Binding(get: { wokeUp }, set: {
                wokeUp = $0; fellAsleep = CheckIn.before($0, fellAsleep)
            }), range: ...Date())
            Text(usable ? Rules.spell(minutes: minutes) : "Set the times")
                .font(.headline.monospacedDigit())
                .foregroundStyle(usable ? RPGTheme.ink : RPGTheme.damage)
                .accessibilityIdentifier("nightLength")
        }.padding(14).metalPanel()
    }

    private var nap: some View {
        VStack(alignment: .leading, spacing: 10) {
            TimeField(title: "Woke from it", selection: $napEnded, range: ...Date(),
                      components: [.date, .hourAndMinute])
            HStack {
                Text("Length")
                Spacer()
                Text(Rules.spell(minutes: Int(napMinutes))).font(.headline.monospacedDigit())
                    .accessibilityIdentifier("napLength")
            }
            Slider(value: $napMinutes, in: 5...180, step: 5).accessibilityLabel("Nap length")
        }.padding(14).metalPanel()
    }

    /// What this nap would do to MP, worked out before you save it.
    private var napEffect: String {
        let grogginess = Int(napMinutes) < Fatigue.shortestGroggyNap
            ? "Short enough to avoid grogginess (Brooks and Lack, 2006)."
            : "Long enough that grogginess costs a few MP for up to two hours after."
        var after = store.state
        let end = Rules.millis(napEnded)
        try? after.recordSleep(SleepSession(start: end - napMinutes * 60_000, end: end))
        let gain = after.mentalReading().points - store.state.mentalReading().points
        return (gain == 0 ? "" : "\(gain > 0 ? "+" : "")\(gain) MP now. ") + grogginess
    }

    private func saveNap() {
        let end = Rules.millis(napEnded)
        let session = SleepSession(start: end - napMinutes * 60_000, end: end)
        do {
            if try store.change({ try $0.recordSleep(session) }) { dismiss() } else { failure = store.error }
        } catch { failure = error.localizedDescription }
    }

    /// What is already recorded for this night, where it isn't a stretch of
    /// sleep: the night you said you spent awake, or the one you didn't know.
    private var answer: String? {
        let calendar = Calendar.current
        if store.state.checkInLog.awake.contains(where: { calendar.isDate(Rules.date($0), inSameDayAs: morning) }) {
            return "You recorded no sleep that night."
        }
        if store.state.checkInLog.unknown.contains(where: { calendar.isDate(Rules.date($0), inSameDayAs: morning) }) {
            return "You didn't know that night, so the model assumed your average."
        }
        return nil
    }

    private var label: String {
        let evening = Calendar.current.date(byAdding: .day, value: -1, to: morning) ?? morning
        return "\(evening.formatted(.dateTime.weekday(.abbreviated).day())) → \(morning.formatted(.dateTime.weekday(.abbreviated).day().month()))"
    }

    private func step(_ days: Int) {
        guard let moved = Calendar.current.date(byAdding: .day, value: days, to: morning) else { return }
        guard moved <= Calendar.current.startOfDay(for: Date()) else { return }
        morning = moved
        suggest()
    }

    /// Fills the times from the night already logged, or from your average.
    private func suggest() {
        let calendar = Calendar.current
        if let night = store.state.checkInLog.sleep.first(where: {
            calendar.isDate(Rules.date($0.end), inSameDayAs: morning) && !$0.isNap
        }) {
            fellAsleep = Rules.date(night.start)
            wokeUp = Rules.date(night.end)
            return
        }
        let slept = store.state.averageSleep() ?? Fatigue.assumedNight
        let waking = calendar.date(bySettingHour: 7, minute: 30, second: 0, of: morning) ?? morning
        wokeUp = min(waking, Date())
        fellAsleep = wokeUp.addingTimeInterval(-Double(slept) * 60)
    }

    private func save() {
        let night = SleepSession(start: Rules.millis(fellAsleep), end: Rules.millis(wokeUp))
        do {
            if try store.change({ try $0.replaceNight(night) }) { dismiss() } else { failure = store.error }
        } catch { failure = error.localizedDescription }
    }

    private func record(_ edit: @escaping (inout AppState) -> Void) {
        if store.change({ edit(&$0) }) { dismiss() } else { failure = store.error }
    }
}

// MARK: - The two scales

/// One nine-step scale, drawn as rising bars.
struct SignalRow: View {
    let title: String
    @Binding var value: Int?
    let low: String
    let high: String
    let identifier: String
    let describe: (Int) -> String
    var points: ((Int) -> Int)?
    private let count = CheckIn.scale.count

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.custom("Georgia", size: 19, relativeTo: .headline)).foregroundStyle(RPGTheme.gold)
                Spacer(minLength: 8)
                Text(caption).font(.subheadline)
                    .foregroundStyle(value == nil ? RPGTheme.muted : Domain.mental.meterColor)
                    .accessibilityIdentifier(identifier + "Value")
            }
            GeometryReader { area in
                let gap = 5.0
                HStack(alignment: .bottom, spacing: gap) {
                    ForEach(CheckIn.scale, id: \.self) { step in
                        Button { value = step } label: {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(paint(step))
                                .frame(height: area.size.height * (0.32 + 0.68 * Double(step - 1) / Double(count - 1)))
                                .frame(maxHeight: .infinity, alignment: .bottom)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHidden(true)
                    }
                }
                .frame(width: area.size.width, height: area.size.height, alignment: .bottom)
            }
            .frame(height: 58)
            HStack { Text(low); Spacer(); Text(high) }
                .font(.caption).foregroundStyle(RPGTheme.muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(title)
        .accessibilityValue(caption)
        .accessibilityAdjustableAction { direction in
            let step = (value ?? 5) + (direction == .increment ? 1 : -1)
            value = min(count, max(1, step))
        }
    }

    private var caption: String {
        guard let value else { return "Not set" }
        let named = describe(value).prefix(1).uppercased() + describe(value).dropFirst()
        guard let points = points?(value), points != 0 else { return named }
        return "\(named) · \(points > 0 ? "+" : "")\(points) MP"
    }

    private func paint(_ step: Int) -> AnyShapeStyle {
        guard let value else { return AnyShapeStyle(RPGTheme.slate.gradient) }
        if step == value { return AnyShapeStyle(RPGTheme.gold.gradient) }
        if step < value { return AnyShapeStyle(Domain.mental.meterColor.gradient) }
        return AnyShapeStyle(RPGTheme.slate.gradient)
    }
}

/// How you feel and how awake you are, the two scales a check-in records.
struct MoodGrid: View {
    @Binding var feeling: Int?
    @Binding var alertness: Int?
    var weights = MoodWeights()

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            SignalRow(title: "How do you feel?", value: $feeling,
                      low: "Very upset", high: "Very happy", identifier: "moodRow",
                      describe: CheckIn.describeMood,
                      points: { CheckIn.moodPoints($0, weights) })
            SignalRow(title: "How awake are you?", value: $alertness,
                      low: "Fighting sleep", high: "Fully awake", identifier: "alertRow",
                      describe: CheckIn.describeAlertness,
                      points: { CheckIn.alertPoints($0, weights) })
        }
    }
}

// MARK: - MP through one day

struct MPCurve: View {
    let points: [(at: Date, points: Int)]
    var reported: [(at: Date, reported: Int, modelled: Int)] = []
    @Environment(\.dynamicTypeSize) private var typeSize
    private let low = 50.0, high = 100.0

    var body: some View {
        GeometryReader { area in
            Canvas { context, size in
                let left = 34.0, bottom = 24.0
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
                // The end labels are anchored inwards so they are not clipped,
                // and at large text sizes only the ends and noon are drawn.
                let hours = typeSize.isAccessibilitySize
                    ? [(0, "12 am"), (12, "12 pm"), (24, "12 am")]
                    : [(0, "12 am"), (6, "6 am"), (12, "12 pm"), (18, "6 pm"), (24, "12 am")]
                for (hour, label) in hours {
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
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Modelled MP through the day")
        .accessibilityValue(points.isEmpty ? "No data" :
            "From \(points.first!.points) to \(points.last!.points) MP")
    }
}

/// What caffeine is adding to MP through the day, on the MP curve's scale so
/// a drink lines up with the lift it gave.
struct CaffeineCurve: View {
    let points: [(at: Date, gain: Int)]
    let drinks: [CaffeineDose]

    var body: some View {
        let ceiling = Double(max(5, points.map(\.gain).max() ?? 0))
        return Canvas { context, size in
            // The same margins as the MP curve above it, so the hours line up.
            let left = 34.0, bottom = 24.0, top = 10.0
            let width = size.width - left, height = size.height - bottom
            func y(_ gain: Double) -> CGFloat { top + (height - top) * (1 - min(1, max(0, gain / ceiling))) }
            func x(_ hours: Double) -> CGFloat { left + width * CGFloat(min(24, max(0, hours)) / 24) }
            func x(_ moment: Date) -> CGFloat {
                x(moment.timeIntervalSince(Calendar.current.startOfDay(for: moment)) / 3600)
            }
            // The floor, and the most it reached.
            var base = Path()
            base.move(to: CGPoint(x: left, y: height))
            base.addLine(to: CGPoint(x: size.width, y: height))
            context.stroke(base, with: .color(RPGTheme.muted.opacity(0.35)), style: StrokeStyle(lineWidth: 1))
            context.draw(Text("0").font(.caption2).foregroundStyle(RPGTheme.muted),
                         at: CGPoint(x: left - 6, y: height), anchor: .trailing)
            context.draw(Text("+\(Int(ceiling))").font(.caption2).foregroundStyle(RPGTheme.muted),
                         at: CGPoint(x: left - 6, y: y(ceiling)), anchor: .trailing)
            guard points.count > 1 else { return }
            // Filled, because it is an amount in you rather than a level.
            // Midnight at the end of the day, not back at the start of it.
            func place(_ index: Int) -> CGPoint {
                let point = points[index]
                return CGPoint(x: index > 0 && x(point.at) == x(0.0) ? x(24.0) : x(point.at),
                               y: y(Double(point.gain)))
            }
            var area = Path()
            area.move(to: CGPoint(x: place(0).x, y: height))
            for index in points.indices { area.addLine(to: place(index)) }
            area.addLine(to: CGPoint(x: place(points.count - 1).x, y: height))
            area.closeSubpath()
            context.fill(area, with: .color(RPGTheme.maintenance.opacity(0.35)))
            var line = Path()
            for index in points.indices {
                let spot = place(index)
                if index == 0 { line.move(to: spot) } else { line.addLine(to: spot) }
            }
            context.stroke(line, with: .color(RPGTheme.maintenance), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            // One mark per drink, labelled only where there is room for it.
            var lastLabel = -Double.infinity
            for dose in drinks {
                let spot = x(Rules.date(dose.at))
                var tick = Path()
                tick.move(to: CGPoint(x: spot, y: height))
                tick.addLine(to: CGPoint(x: spot, y: height - 8))
                context.stroke(tick, with: .color(RPGTheme.gold), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                let place = min(size.width - 12, max(left + 12, spot))
                guard place - lastLabel > 26 else { continue }
                lastLabel = place
                context.draw(Text("\(dose.milligrams)").font(.caption2).foregroundStyle(RPGTheme.gold),
                             at: CGPoint(x: place, y: height + 9), anchor: .center)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Caffeine through the day")
        .accessibilityValue(drinks.isEmpty ? "None logged"
            : "\(drinks.reduce(0) { $0 + $1.milligrams }) milligrams over \(drinks.count) drinks, at most \(points.map(\.gain).max() ?? 0) MP")
    }
}

// MARK: - Reminders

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
                        TimeField(title: slot.label, selection: time(slot))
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

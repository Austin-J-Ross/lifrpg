import SwiftUI
import UIKit
import UserNotifications

/// Schedules the daily reminders and opens the grid from a tapped one.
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
            content.body = slot == .morning ? "How did you sleep, and how do you feel?" : "How do you feel right now?"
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

private func sleepText(_ minutes: Int) -> String {
    minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
}

private struct CheckInScreen: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let slot: CheckInSlot
    @State private var feeling: Int?
    @State private var alertness: Int?
    @State private var sleep = 7.0
    @State private var sleepAnswered = false
    @State private var skippedSleep = false
    @State private var failure: String?

    private var asksSleep: Bool { slot == .morning && !store.state.sleepRecorded(on: Date()) }
    private var ready: Bool { feeling != nil && alertness != nil && (!asksSleep || sleepAnswered || skippedSleep) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if asksSleep { sleepQuestion }
                    Text("How do you feel?").font(.custom("Georgia", size: 21, relativeTo: .headline)).foregroundStyle(RPGTheme.gold)
                    MoodGrid(feeling: $feeling, alertness: $alertness)
                    result.frame(maxWidth: .infinity, minHeight: 66, alignment: .top)
                    if let failure { Text(failure).foregroundStyle(RPGTheme.damage) }
                }.padding().frame(maxWidth: 460).frame(maxWidth: .infinity)
            }
            .rpgPage()
            .navigationTitle("\(slot.label) check-in").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!ready).accessibilityIdentifier("saveCheckIn")
                }
            }
        }
    }

    private var sleepQuestion: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("How much did you sleep?").font(.custom("Georgia", size: 21, relativeTo: .headline)).foregroundStyle(RPGTheme.gold)
                Spacer()
                Text(sleepAnswered ? sleepText(Int(sleep * 60)) : skippedSleep ? "Skipped" : "Not set")
                    .font(.headline.monospacedDigit()).foregroundStyle(sleepAnswered ? RPGTheme.ink : RPGTheme.muted)
                    .accessibilityIdentifier("sleepAmount")
            }
            HStack(spacing: 12) {
                adjust("minus", by: -0.25)
                Slider(value: Binding(get: { sleep }, set: { sleep = $0; sleepAnswered = true; skippedSleep = false }), in: 0...14, step: 0.25)
                    .accessibilityLabel("Hours of sleep").accessibilityValue(sleepText(Int(sleep * 60)))
                adjust("plus", by: 0.25)
            }
            Button("I don't know") { sleepAnswered = false; skippedSleep = true }.font(.subheadline)
        }.padding(14).metalPanel()
    }

    private func adjust(_ symbol: String, by step: Double) -> some View {
        Button {
            sleep = min(14, max(0, sleep + step)); sleepAnswered = true; skippedSleep = false
        } label: {
            Image(systemName: symbol).font(.headline).frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(RPGTheme.gold)
            .accessibilityLabel(step > 0 ? "15 minutes more" : "15 minutes less")
    }

    @ViewBuilder private var result: some View {
        if let feeling, let alertness {
            let points = CheckIn.points(feeling: feeling, alertness: alertness)
            VStack(spacing: 4) {
                Text(CheckIn.describe(feeling: feeling, alertness: alertness)).foregroundStyle(RPGTheme.muted)
                Text("\(points) MP · \(MentalState(points: points).rawValue)").font(.title3.bold())
                    .foregroundStyle(Domain.mental.meterColor).accessibilityIdentifier("checkInResult")
            }
        } else {
            Text("Tap the grid where you are right now.").foregroundStyle(RPGTheme.muted)
        }
    }

    private func save() {
        guard let feeling, let alertness else { return }
        let entry = CheckIn(at: Rules.millis(), slot: slot, feeling: feeling, alertness: alertness,
                            sleepMinutes: asksSleep && sleepAnswered ? Int(sleep * 60) : nil)
        do {
            if try store.change({ try $0.recordCheckIn(entry) }) { dismiss() } else { failure = store.error }
        } catch { failure = error.localizedDescription }
    }
}

struct MoodGrid: View {
    @Binding var feeling: Int?
    @Binding var alertness: Int?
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
                            let points = CheckIn.points(feeling: column + 1, alertness: count - row)
                            let chosen = feeling == column + 1 && alertness == count - row
                            // Brighter squares give more MP.
                            context.fill(Path(roundedRect: box, cornerRadius: 5),
                                         with: .color(chosen ? RPGTheme.gold : Domain.mental.meterColor.opacity(0.08 + 0.42 * Double(points) / 100)))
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

/// The top of the Mental page once check-ins set MP.
struct MentalPointsSection: View {
    @EnvironmentObject private var store: RPGStore

    var body: some View {
        let state = store.state
        if let last = state.latestCheckIn {
            let points = state.reading(.mental).hp
            let mood = MentalState(points: points)
            Section {
                HStack(spacing: 14) {
                    HealthRing(domain: .mental, hp: points)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mental health").font(.custom("Georgia", size: 19, relativeTo: .headline)).foregroundStyle(RPGTheme.gold)
                        Text("\(points) / 100 MP · \(mood.rawValue)").font(.subheadline).foregroundStyle(Domain.mental.meterColor)
                    }
                }.padding(.vertical, 6)
                Text(mood.advice)
                Text("\(last.summary) · \(Rules.date(last.at).formatted(date: .abbreviated, time: .shortened))")
                    .font(.subheadline).foregroundStyle(RPGTheme.muted)
            } footer: {
                Text("MP comes from your latest check-in. Quests and daily healing don't change it.")
            }.listRowBackground(RPGTheme.panel)
        }
    }
}

struct CheckInLinks: View {
    @EnvironmentObject private var store: RPGStore

    var body: some View {
        Section("Check-ins") {
            CheckInButton(title: "Check in now")
            if let sleep = store.state.averageSleep() {
                LabeledContent("Average sleep", value: sleepText(sleep))
                if sleep < AppState.shortSleepMinutes {
                    Text("You've been sleeping under 6 hours. Thinking can keep getting worse even when you don't feel more tired.")
                        .font(.subheadline).foregroundStyle(RPGTheme.damage)
                }
            }
            NavigationLink("Reminders") { CheckInReminderSettings() }
            if store.state.tracksMood { NavigationLink("Check-in history") { CheckInHistory() } }
        }.listRowBackground(RPGTheme.panel)
    }
}

private struct CheckInHistory: View {
    @EnvironmentObject private var store: RPGStore

    var body: some View {
        let entries = store.state.checkInLog.entries.sorted { $0.at > $1.at }
        List {
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(Rules.date(entry.at).formatted(date: .abbreviated, time: .shortened)).font(.headline)
                        Spacer()
                        Text("\(entry.points) MP").foregroundStyle(Domain.mental.meterColor)
                    }
                    Text(entry.summary)
                    if let sleep = entry.sleepMinutes { Text("Slept \(sleepText(sleep))").foregroundStyle(RPGTheme.muted) }
                }.font(.subheadline)
            }
            .onDelete { rows in
                let ids = Set(rows.map { entries[$0].id })
                store.change { $0.checkInLog.entries.removeAll { ids.contains($0.id) } }
            }
            .listRowBackground(RPGTheme.panel)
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
                Text("Tap a reminder to open the mood grid. The morning one also asks how much you slept.")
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
        .rpgPage().navigationTitle("Check-in reminders").navigationBarTitleDisplayMode(.inline)
        .task(id: phase) { await checkPermission() }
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

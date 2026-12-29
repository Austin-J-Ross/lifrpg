import SwiftUI
import Combine
import AppIntents

// Siri may start the app in the background before a scene exists.
extension RPGStore {
    static let shared: RPGStore = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--demo-screenshot") {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LifeRPG-Screenshot")
            try? FileManager.default.removeItem(at: dir)
            let store = RPGStore(directory: dir, badgeUpdate: { _ in })
            store.change { state in
                state = .screenshotExample()
                state.statusEffects = [
                    StatusEffect(name: "Health Conscious", domain: .physical, expiresAt: Rules.millis(Date().addingTimeInterval(2 * 86400)))
                ]
                state.physical = PhysicalProfile(stats: ["age": "29"])
                if ProcessInfo.processInfo.arguments.contains("--critical-health") {
                    var health = DomainHealth(at: Rules.millis())
                    health.domains["Physical"] = DomainReading(hp: 84)
                    health.domains["Mental"] = DomainReading(hp: 5)
                    health.domains["Financial"] = DomainReading(hp: 72)
                    state.domainHealth = health
                    state.quests.append(Quest(title: "Plan tomorrow’s priorities", classId: "writer",
                        skillId: "writing", deadline: Rules.deadline(Date().addingTimeInterval(-86400)),
                        xp: 100, rate: 4, noDamage: false, damageTargets: [.mental]))
                }
            }
            return store
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LifeRPG-UITests")
            try? FileManager.default.removeItem(at: dir)
            return RPGStore(directory: dir)
        }
        #endif
        return RPGStore()
    }()
}

@main
struct LifeRPGApp: App {
    @StateObject private var store = RPGStore.shared
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .task {
                    LifeRPGShortcuts.updateAppShortcutParameters()
                    if !ProcessInfo.processInfo.arguments.contains("--ui-testing") && !ProcessInfo.processInfo.arguments.contains("--demo-screenshot") { await store.requestBadge() }
                }
                .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
                    if phase == .active { store.refresh() }
                }
                .onChange(of: phase) { _, value in
                    if value == .active { store.refresh() }
                }
        }
    }
}

#if DEBUG
extension AppState {
    static func screenshotExample() -> AppState {
        let engineer = CharacterClass(id: "engineer", name: "Materials Engineer", category: .professional, domain: .financial, summary: "Materials modeling and development", level: 12, xp: 1450, max: 2700, skills: [Skill(id: "general", name: "General", xp: 1450), Skill(id: "python", name: "Python", xp: 250)])
        let writer = CharacterClass(id: "writer", name: "Writer", category: .artistic, domain: .mental, summary: "Creative writing", level: 3, xp: 190, max: 900, skills: [Skill(id: "writing", name: "General", xp: 190)])
        let keeper = CharacterClass(id: "keeper", name: "Housekeeper", category: .general, domain: .physical, level: 4, xp: 280, max: 1100, skills: [Skill(id: "home", name: "General", xp: 280)])
        let today = Rules.deadline(Date())
        let tomorrow = Rules.deadline(Calendar.current.date(byAdding: .day, value: 1, to: Date())!)
        return AppState(profile: Profile(firstName: "Alex", lastName: "Morgan"), classes: [engineer, writer, keeper], quests: [
            Quest(id: "q1", title: "Review materials model", classId: "engineer", skillId: "python", deadline: today, xp: 100, rate: 4, noDamage: false, damageTargets: [.financial]),
            Quest(id: "q2", title: "Write a scene", classId: "writer", skillId: "writing", deadline: today, xp: 50, rate: 2, noDamage: false, kind: .habit, size: .small, damageTargets: [.mental]),
            Quest(id: "q3", title: "Clean the desk", classId: "keeper", skillId: "home", deadline: tomorrow, xp: 25, rate: 1, noDamage: false, size: .tiny, damageTargets: [.physical])
        ])
    }
}
#endif

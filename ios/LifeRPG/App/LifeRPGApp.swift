import SwiftUI
import Combine
import AppIntents
import UserNotifications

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
                if ProcessInfo.processInfo.arguments.contains("--demo-assets") {
                    let vehicle = Asset(name: "Honda Civic", category: .vehicle, costCents: 2_000_000, function: 15, appearance: 10)
                    state.assets = [vehicle, Asset(name: "Home", category: .house, costCents: 30_000_000, function: 17, appearance: 13)]
                    let due = Calendar.current.date(byAdding: .day, value: -5, to: Date())!
                    let end = Calendar.current.date(byAdding: .day, value: 7, to: due)!
                    let service = Maintenance(assetID: vehicle.id, stat: .function, mode: .prevent, cents: 400_000, damageAt: Rules.deadline(end))
                    state.quests.append(Quest(title: "Change engine oil", classId: "", skillId: "", deadline: Rules.deadline(due),
                                              xp: 0, rate: 0, noDamage: true, maintenance: service))
                }
                if ProcessInfo.processInfo.arguments.contains("--demo-cards") {
                    let due = Calendar.current.date(byAdding: .day, value: -2, to: Date())!
                    state.quests[0].title = "Review the materials model and send the revised calculations to the team"
                    state.quests[0].deadline = Rules.deadline(due)
                    state.finances = MonthlyFinances(settings: .init(allowance: 60_000, buffer: 10_000, luxury: 0), fp: 100)
                    state.quests[0].character?.options.damage = FinancialDamage(cents: 400, daily: true)
                    state.quests[0].character?.charged = 800
                    state.quests[1].character?.options.damage = FinancialDamage()
                    state.quests.append(.healing(.mental, title: "Take a walk", size: .small, due: Date()))
                    state.traits[0].habits.append(TraitHabit(name: "Read a chapter"))
                }
                if ProcessInfo.processInfo.arguments.contains("--demo-progress") {
                    var chess = CharacterClass(id: "chess", name: "Chess Player", category: .personal,
                        domain: .mental, level: 2, xp: 280, max: 700, skills: [
                            Skill(name: "General"), Skill(id: "tactics", name: "Tactics"), Skill(id: "endgame", name: "Endgames")
                        ])
                    var rapid = ClassMetric(name: "Rapid rating", unit: "Elo")
                    state.classes.insert(chess, at: 0)
                    state.practices = [Practice(id: "puzzles", name: "Solve chess puzzles", classID: chess.id, skillID: "tactics"),
                                       Practice(id: "endings", name: "Study endgames", classID: chess.id, skillID: "endgame")]
                    let ratings = [1130, 1156, 1142, 1178, 1202, 1194, 1232, 1251, 1280]
                    for day in 0...84 {
                        let date = Calendar.current.date(byAdding: .day, value: day - 85, to: Date())!
                        if day % 7 != 0 {
                            let index = day % 3 == 0 ? 1 : 0
                            let p = state.practices[index]
                            _ = state.logPractice(p.id, hundredths: [75, 125, 100, 150][day % 4],
                                                  expectedCount: p.sessions.count, now: date)
                        }
                        if day % 10 == 0 {
                            rapid.readings.append(ClassReading(at: Rules.millis(date), value: Double(ratings[day / 10])))
                        }
                    }
                    chess.metrics = [rapid]
                    state.classes[0] = chess
                }
                if ProcessInfo.processInfo.arguments.contains("--demo-training") {
                    state.classes.append(CharacterClass(id: "guitar", name: "Guitarist", category: .artistic,
                        domain: .mental, skills: [Skill(name: "General"), Skill(id: "pick", name: "Picking")]))
                    let practice = Practice(id: "alternate", name: "Alternate picking", classID: "guitar", skillID: "pick")
                    let goals = [TrainingQuest(name: "Picking precision", start: 12, target: 10,
                        estimate: .five)]
                    // Seed older sessions before linking the goal.
                    state.practices = [practice]
                    for n in 0..<21 {
                        if n == 12 { state.practices[0].goals = goals }
                        let date = Calendar.current.date(byAdding: .day, value: n - 21, to: Date())!
                        _ = state.logPractice(practice.id, hundredths: n < 12 ? 100 : 50, expectedCount: n, now: date)
                    }
                }
                if ProcessInfo.processInfo.arguments.contains("--demo-fetch") {
                    var camp = Quest.characterQuest("Pack for camp", deadline: 0, options: CharacterOptions(estimate: .hour))
                    camp.setFetch(FetchList(items: [FetchItem(name: "Tent stakes", needed: 4, acquired: 2),
                                                   FetchItem(name: "Headlamp", acquired: 1), FetchItem(name: "Trail mix")]))
                    let car = Asset(name: "Honda Civic", category: .vehicle, costCents: 2_000_000)
                    state.assets = state.inventory + [car]
                    let job = Maintenance(assetID: car.id, stat: .function, mode: .prevent, cents: 0)
                    var maintenance = Quest(title: "Replace wiper blades", classId: "", skillId: "", deadline: nil,
                                            xp: 0, rate: 0, noDamage: true, maintenance: job)
                    maintenance.setFetch(FetchList(items: [FetchItem(name: "Driver’s blade", acquired: 1),
                                                           FetchItem(name: "Passenger’s blade")]))
                    var kit = Quest.healing(.physical, title: "Restock the first aid kit", size: .small, due: Date())
                    kit.setFetch(FetchList(items: [FetchItem(name: "Bandages", acquired: 1),
                                                   FetchItem(name: "Gauze"), FetchItem(name: "Medical tape")]))
                    state.quests = [camp, maintenance, kit]
                    state.traits = []
                    let list = FetchList(items: [FetchItem(name: "Picks", needed: 3, acquired: 2), FetchItem(name: "Metronome")])
                    if let i = state.practices.firstIndex(where: { $0.id == "alternate" }) {
                        state.practices[i].goals[0].fetch = list
                    }
                }
                if ProcessInfo.processInfo.arguments.contains("--demo-traits") {
                    state.traits = [
                        PersonalTrait(name: "Organized", habits: [
                            TraitHabit(name: "Make the bed", domains: [.mental])
                        ], points: 40),
                        PersonalTrait(name: "Mindful", habits: [
                            TraitHabit(name: "Evening reflection", domains: [.physical, .mental], estimate: .thirty)
                        ], points: 16)
                    ] + state.traits
                }
                if ProcessInfo.processInfo.arguments.contains("--demo-rewards") {
                    var chest = state.chest
                    chest.monthlyCents = 10_000
                    let now = Rules.millis()
                    chest.categories.removeAll { $0.id == "money" }
                    for (name, icon, amount, tier) in [
                        ("Hobbies", "guitars.fill", 3250, PresentTier.rare),
                        ("Treats", "birthday.cake.fill", 875, .uncommon),
                        ("Luxury items", "diamond.fill", 6000, .legendary)
                    ] {
                        let category = RewardCategory(name: name, money: true, symbol: icon)
                        chest.categories.append(category)
                        chest.entries.append(RewardEntry(categoryID: category.id, amount: amount, at: now, tier: tier))
                    }
                    chest.entries.append(RewardEntry(categoryID: "time", amount: 95, at: now, tier: .epic))
                    chest.wishlist = [WishlistItem(name: "Mechanical keyboard", cents: 4500),
                                      WishlistItem(name: "Nice candle", cents: 1800),
                                      WishlistItem(name: "Espresso machine", cents: 40_000)]
                    state.rewardChest = chest
                }
                if ProcessInfo.processInfo.arguments.contains("--demo-finances") { state.addFinancialExample() }
                state.statusEffects = [
                    StatusEffect(name: "Health Conscious", domain: .physical, expiresAt: Rules.millis(Date().addingTimeInterval(2 * 86400)))
                ]
                state.physical = PhysicalProfile(stats: ["age": "29"])
                if ProcessInfo.processInfo.arguments.contains("--demo-physical") { state.addPhysicalExample() }
                if ProcessInfo.processInfo.arguments.contains("--critical-health") {
                    var health = DomainHealth(at: Rules.millis())
                    health.domains["Physical"] = DomainReading(hp: 84)
                    health.domains["Mental"] = DomainReading(hp: 5)
                    health.domains["Financial"] = DomainReading(hp: 72)
                    state.domainHealth = health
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

    init() {
        // Set before launch finishes, so a tapped reminder can open the app.
        UNUserNotificationCenter.current().delegate = CheckInPrompt.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .task {
                    LifeRPGShortcuts.updateAppShortcutParameters()
                    if !ProcessInfo.processInfo.arguments.contains("--ui-testing") && !ProcessInfo.processInfo.arguments.contains("--demo-screenshot") {
                        await store.requestBadge()
                        CheckInPrompt.schedule(store.state.checkInLog.reminders)
                    }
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
    /// Four weeks of ordinary meals and exercise, and a sore knee.
    mutating func addPhysicalExample() {
        physical = PhysicalProfile(stats: ["age": "34", "sex": "Male", "height": "178 cm", "weight": "81 kg",
                                           "targetWeight": "78 kg", "weightPace": "1 lb"])
        let calendar = Calendar.current, now = Date()
        for back in 0..<Fitness.days {
            guard let day = calendar.date(byAdding: .day, value: -back, to: now) else { continue }
            // Today's breakfast goes in a minute ago, whatever the time is.
            let noon = back == 0 ? now.addingTimeInterval(-60) : calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
            body.meals.append(Meal(at: Rules.millis(noon), meat: 60, fruit: 100, bread: 55, sweet: 15, halfCups: 2))
            guard back > 0 else { continue }
            body.meals.append(Meal(at: Rules.millis(noon.addingTimeInterval(6 * 3600)), meat: 125, green: back % 3 == 0 ? 320 : 190,
                                   fruit: 60, bread: 110, sweet: back % 4 == 0 ? 160 : 60, halfCups: 4))
            if [2, 9, 12, 16, 19, 23, 26].contains(back) {
                body.workouts.append(Workout(at: Rules.millis(noon.addingTimeInterval(5 * 3600)),
                                             kind: back % 2 == 0 ? .lift : .run, minutes: 55, effort: 6))
            }
        }
        body.ailments = [Ailment(name: "Sore knee", part: .rightLeg, level: .limits,
                                 from: Rules.millis(now.addingTimeInterval(-86_400)))]
    }

    /// A year of spending on $600 a month, four months of it over.
    mutating func addFinancialExample() {
        let calendar = Calendar.current, now = Date()
        let start = calendar.dateInterval(of: .month, for: calendar.date(byAdding: .month, value: -11, to: now) ?? now)?.start ?? now
        var plan = MonthlyFinances(settings: .init(allowance: 70_000, buffer: 10_000, luxury: 10_000), fp: 100, now: start)
        for (n, total) in [560, 630, 540, 680, 580, 550, 660, 570, 555, 650, 582, 400].enumerated() {
            for (part, day) in [2, 5, 9, 12, 14, 17, 20, 23, 25, 27].enumerated() {
                let month = calendar.date(byAdding: .month, value: n, to: start) ?? now
                let date = calendar.date(byAdding: .hour, value: day * 24 + 12, to: month) ?? now
                guard date <= now else { continue }
                plan.advance(to: date)
                try? plan.record(total * [16, 6, 9, 13, 7, 11, 5, 14, 8, 11][part], at: date)
            }
        }
        plan.advance(to: now)
        _ = plan.take(FinancialDamage(cents: 1_200), for: "Return library books", at: calendar.startOfDay(for: now))
        finances = plan
        if quests.indices.contains(1) { quests[1].character?.options.damage = FinancialDamage() }
        var chest = self.chest
        chest.monthlyCents = 10_000
        rewardChest = chest
    }

    static func screenshotExample() -> AppState {
        let engineer = CharacterClass(id: "engineer", name: "Materials Engineer", category: .professional, domain: .financial, summary: "Materials modeling and development", level: 12, xp: 1450, max: 2700, skills: [Skill(id: "general", name: "General", xp: 1450), Skill(id: "python", name: "Python", xp: 250)])
        let writer = CharacterClass(id: "writer", name: "Writer", category: .artistic, domain: .mental, summary: "Creative writing", level: 3, xp: 190, max: 900, skills: [Skill(id: "writing", name: "General", xp: 190)])
        let keeper = CharacterClass(id: "keeper", name: "Housekeeper", category: .general, domain: .physical, level: 4, xp: 280, max: 1100, skills: [Skill(id: "home", name: "General", xp: 280)])
        let today = Rules.deadline(Date())
        let tomorrow = Rules.deadline(Calendar.current.date(byAdding: .day, value: 1, to: Date())!)
        let writing = TraitHabit(id: "q2", name: "Write a scene", estimate: .thirty)
        return AppState(personalTraits: [PersonalTrait(name: "Daily habits", habits: [writing])],
                        profile: Profile(firstName: "Alex", lastName: "Morgan"), classes: [engineer, writer, keeper], quests: [
            .characterQuest("Review materials model", deadline: today,
                            options: CharacterOptions(estimate: .hour)),
            .characterQuest("Clean the desk", deadline: tomorrow, options: CharacterOptions(estimate: .ten))
        ])
    }
}
#endif

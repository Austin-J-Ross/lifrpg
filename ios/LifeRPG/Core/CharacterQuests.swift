import Foundation

enum PresentTier: String, Codable, CaseIterable {
    case common = "Common", uncommon = "Uncommon", rare = "Rare", epic = "Epic", legendary = "Legendary"

    // One entry per reward rarity, in hundredths of one percent.
    var weights: [Int] {
        switch self {
        case .common: [9498, 500, 0, 1, 1]
        case .uncommon: [3900, 5998, 100, 1, 1]
        case .rare: [0, 3900, 5999, 100, 1]
        case .epic: [0, 0, 3500, 6000, 500]
        case .legendary: [0, 0, 500, 3500, 6000]
        }
    }

    func rarity(roll: Int) -> PresentTier { pick(weights, roll: roll) }

    private func pick(_ weights: [Int], roll: Int) -> PresentTier {
        var remaining = roll
        for (tier, weight) in zip(Self.allCases, weights) {
            remaining -= weight
            if remaining < 0 { return tier }
        }
        return self
    }

    // A loot box always gives one reward. Each bonus chance is rolled separately.
    static let bonusRolls = 2
    var bonusChance: Double {
        switch self {
        case .common: 0.1
        case .uncommon: 0.2
        case .rare: 0.35
        case .epic: 0.5
        case .legendary: 0.75
        }
    }

    // Percent odds for the tier of a bonus. Each step up is rarer, so any box can hold a treat.
    var bonusWeights: [Int] {
        switch self {
        case .common: [100, 0, 0, 0, 0]
        case .uncommon: [85, 15, 0, 0, 0]
        case .rare: [75, 20, 5, 0, 0]
        case .epic: [65, 25, 10, 0, 0]
        case .legendary: [55, 28, 14, 3, 0]
        }
    }

    func bonusRarity(roll: Int) -> PresentTier { pick(bonusWeights, roll: roll) }

    // Percent odds for what a bonus of this tier is. Cash is money or a wishlist item.
    var bonusKinds: (treat: Int, time: Int, cash: Int) {
        switch self {
        case .common: (60, 25, 15)
        case .uncommon: (35, 35, 30)
        case .rare, .epic, .legendary: (0, 50, 50)
        }
    }
}

enum QuestEstimate: String, Codable, CaseIterable {
    // In order, since the slider steps through them.
    case ten = "10 min", fifteen = "15 min", twenty = "20 min", thirty = "30 min", fortyFive = "45 min"
    case hour = "1 hour", ninety = "1.5 hours", two = "2 hours", three = "3 hours", five = "5 hours", day = "1 day"

    var step: Int { Self.allCases.firstIndex(of: self)! }
    var suggested: PresentTier {
        switch self {
        case .ten, .fifteen, .twenty, .thirty, .fortyFive: .common
        case .hour, .ninety, .two: .uncommon
        case .three, .five, .day: .rare
        }
    }
}

struct CharacterOptions: Codable, Equatable {
    var estimate = QuestEstimate.thirty
    var overrideTier: PresentTier?
    var tier: PresentTier { overrideTier ?? estimate.suggested }
    /// What a late quest takes from the monthly allowance. Nil costs nothing.
    var damage: FinancialDamage?
    var repeats = false
    var interval = 1
    var unit = MaintenanceSchedule.Unit.month
    var leadDays = 14

    static let leads = [0, 1, 3, 7, 14, 30]
    var valid: Bool {
        (1...365).contains(interval) && Self.leads.contains(leadDays) && damage?.valid != false
    }
}

struct CharacterTask: Codable {
    var options: CharacterOptions
    var scheduleID: String?
    var reward: QuestReward?
    /// Cents that being late has taken so far.
    var charged: Int?
}

struct QuestReward: Codable {
    let tier: PresentTier
    let name: String
    var categoryID: String?
    var amount: Int?
    var money: Bool?
    var time: Bool?
    var extras: [QuestReward]? // Bonus rewards from the same loot box.

    var all: [QuestReward] { [self] + (extras ?? []) }
    var validExtras: Bool {
        guard let extras else { return true }
        return (1...PresentTier.bonusRolls).contains(extras.count) && extras.allSatisfy {
            $0.extras == nil && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.name.count <= 90
        }
    }

    var description: String {
        guard let amount else { return name }
        if money == true { return "\(name) · \(dollars(amount))" }
        if time == true { return "\(name) · \(duration(amount))" }
        return amount == 1 ? name : "\(name) ×\(amount)"
    }
}

extension Quest {
    /// Late quests once took HP, MP or FP. Those rates mean nothing now.
    mutating func clearLegacyDamage() {
        noDamage = true
        rate = 0
        damageTargets = []
    }

    static func characterQuest(_ title: String, deadline: Double, options: CharacterOptions, scheduleID: String? = nil) -> Quest {
        Quest(title: title, classId: "", skillId: "", deadline: deadline, xp: 0, rate: 0, noDamage: true,
              size: nil, damageTargets: [], character: CharacterTask(options: options, scheduleID: scheduleID))
    }
}

struct CharacterSchedule: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var title: String
    var options: CharacterOptions
    var firstDue: Double
    var generated = 0
    var fetch: FetchList?

    var frequency: String {
        options.interval == 1 ? "Every \(options.unit.rawValue)" : "Every \(options.interval) \(options.unit.rawValue)s"
    }

    func nextDue(calendar: Calendar = .current) -> Date? {
        guard options.valid, (0...4_000_000).contains(generated),
              let day = calendar.date(byAdding: options.unit.component, value: generated * options.interval,
                                      to: Rules.date(firstDue)) else { return nil }
        return Rules.date(Rules.deadline(day, calendar: calendar))
    }

    func release(_ due: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: fetch == nil ? -options.leadDays : 0, to: calendar.startOfDay(for: due)) ?? due
    }
}

extension AppState {
    var characterPlans: [CharacterSchedule] { characterSchedules ?? [] }

    mutating func generateCharacterQuests(now: Date = Date(), calendar: Calendar = .current) {
        guard var plans = characterSchedules else { return }
        for i in plans.indices {
            while let due = plans[i].nextDue(calendar: calendar), plans[i].release(due, calendar: calendar) <= now {
                var quest = Quest.characterQuest(plans[i].title, deadline: Rules.millis(due),
                                                 options: plans[i].options, scheduleID: plans[i].id)
                quest.setFetch(plans[i].fetch?.fresh)
                quests.append(quest)
                plans[i].generated += 1
            }
        }
        characterSchedules = plans
    }
}

extension Backup {
    static func validateCharacterQuests(_ state: AppState) throws {
        func validName(_ text: String) -> Bool {
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.count <= 90
        }
        guard state.characterDefaults?.valid != false,
              Set(state.characterPlans.map(\.id)).count == state.characterPlans.count,
              (state.rewardTable ?? [:]).values.allSatisfy({ $0.allSatisfy(validName) })
        else { throw SaveError.invalid("Invalid quest settings or reward table.") }
        for plan in state.characterPlans {
            guard !plan.id.isEmpty, validName(plan.title), plan.options.repeats,
                  plan.fetch.map({ $0.valid && $0.acquired == 0 && plan.options.damage == nil }) ?? true,
                  (0..<253_402_300_800_000).contains(plan.firstDue),
                  let next = plan.nextDue(), Rules.millis(next) < 253_402_300_800_000 else {
                throw SaveError.invalid("Invalid character quest schedule.")
            }
        }
        for quest in state.quests {
            guard let details = quest.character else { continue }
            let options = details.options
            guard options.valid, quest.healingDomain == nil, quest.maintenance == nil,
                  quest.classId.isEmpty, quest.skillId.isEmpty, quest.kind == .quest, quest.xp == 0,
                  quest.noDamage, quest.rate == 0, quest.damageTargets?.isEmpty != false,
                  quest.fetch == nil || options.damage == nil,
                  details.charged.map({ (1...MonthlyFinances.limit).contains($0) }) ?? true,
                  quest.active == (details.reward == nil), details.reward.map({ validName($0.name) && $0.validExtras }) ?? true,
                  validName(quest.title), quest.deadline.map({ (0..<253_402_300_800_000).contains($0) }) ?? (quest.fetch != nil)
            else { throw SaveError.invalid("Invalid character quest.") }
        }
    }
}

extension QuestSize {
    var estimate: QuestEstimate {
        switch self {
        case .tiny: .ten
        case .small: .thirty
        case .medium: .hour
        case .large: .two
        case .veryLarge: .five
        }
    }

    /// The largest size that fits in the time.
    init(fitting estimate: QuestEstimate) {
        self = Self.allCases.last { $0.estimate.step <= estimate.step } ?? .tiny
    }
}

extension AppState {
    // Validate the old references before migrating. Leave closed records in
    // history without inventing rewards or replaying XP.
    mutating func migrateClassTasks() {
        var converted: [Quest] = []
        var habits: [TraitHabit] = []
        var usedIDs = Set(traits.flatMap { [$0.id] + $0.habits.map(\.id) })
        for var task in quests {
            guard task.isOpenClassTask,
                  classes.contains(where: { $0.id == task.classId }) else {
                converted.append(task)
                continue
            }
            let estimate = (task.size ?? QuestSize.nearest(task.xp)).estimate
            if task.kind == .habit {
                let id = usedIDs.insert(task.id).inserted ? task.id : UUID().uuidString
                habits.append(TraitHabit(id: id, name: task.title, estimate: estimate, startsAt: task.deadline))
                continue
            }
            task.character = CharacterTask(options: CharacterOptions(estimate: estimate))
            task.classId = ""
            task.skillId = ""
            task.kind = .quest
            task.xp = 0
            task.size = nil
            task.clearLegacyDamage()
            converted.append(task)
        }
        quests = converted
        if !habits.isEmpty {
            var name = "Daily habits"
            var number = 2
            while traits.contains(where: { $0.name.lowercased() == name.lowercased() }) {
                name = "Daily habits \(number)"
                number += 1
            }
            traits.append(PersonalTrait(name: name, habits: habits))
        }
    }
}

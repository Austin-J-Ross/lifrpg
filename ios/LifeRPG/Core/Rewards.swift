import Foundation

// All money is stored in cents. Items use whole counts.
struct RewardCategory: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var money: Bool
    var symbol: String

    func formatted(_ value: Int) -> String {
        money ? dollars(value) : "×\(value)"
    }
}

struct RewardDrop: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var tier: PresentTier
    var categoryID: String
    var amount: Int
}

struct RewardEntry: Codable, Identifiable {
    var id = UUID().uuidString
    let categoryID: String
    let amount: Int
    let at: Double
    let tier: PresentTier? // Only earnings have a tier. Spending never reduces annual earnings.
}

struct RewardBudget {
    static let threshold = 74
    let monthly: Int
    let month: Int
    var accrued: Int { monthly * month }
    let earned: Int
    let fp: Int
    var remaining: Int { max(0, accrued - earned) }
    var available: Int { fp >= Self.threshold ? remaining : 0 }
    var pause: String? {
        if fp < Self.threshold { return "Monetary rewards paused at \(fp) FP. Reach 74 FP to resume." }
        if monthly == 0 { return "Set a monthly target to enable monetary rewards." }
        return remaining == 0 ? "Monetary rewards paused. This year’s allowance so far is used up." : nil
    }
}

struct RewardChest: Codable {
    var monthlyCents = 0
    var categories: [RewardCategory] = []
    var drops: [RewardDrop] = []
    var entries: [RewardEntry] = []

    func category(_ id: String) -> RewardCategory? { categories.first { $0.id == id } }

    var balances: [String: Int] {
        entries.reduce(into: [:]) { $0[$1.categoryID, default: 0] += $1.amount }
    }

    func budget(fp: Int, now: Date = Date(), calendar: Calendar = .current) -> RewardBudget {
        var year = Calendar(identifier: .gregorian)
        year.timeZone = calendar.timeZone
        let range = year.dateInterval(of: .year, for: now)!
        let start = Rules.millis(range.start), end = Rules.millis(range.end)
        let monetary = Set(categories.filter(\.money).map(\.id))
        let earned = entries.reduce(0) { total, entry in
            guard entry.amount > 0, entry.at >= start, entry.at < end,
                  monetary.contains(entry.categoryID) else { return total }
            return total + entry.amount
        }
        return RewardBudget(monthly: monthlyCents, month: year.component(.month, from: now),
                            earned: earned, fp: fp)
    }

    func eligible(_ tier: PresentTier, budget: RewardBudget) -> [RewardDrop] {
        let allowed = Set(categories.filter { !$0.money }.map(\.id))
        return drops.filter { $0.tier == tier && (allowed.contains($0.categoryID) || $0.amount <= budget.available) }
    }

    mutating func award(_ tier: PresentTier, fp: Int, now: Date, calendar: Calendar) -> QuestReward? {
        let limit = budget(fp: fp, now: now, calendar: calendar)
        guard let drop = eligible(tier, budget: limit).randomElement(), let type = category(drop.categoryID) else { return nil }
        entries.append(RewardEntry(categoryID: type.id, amount: drop.amount, at: Rules.millis(now), tier: tier))
        return QuestReward(tier: tier, name: type.name, categoryID: type.id, amount: drop.amount, money: type.money)
    }

    mutating func use(_ id: String, amount: Int, now: Date = Date()) -> Bool {
        guard amount > 0, amount <= balances[id, default: 0] else { return false }
        entries.append(RewardEntry(categoryID: id, amount: -amount, at: Rules.millis(now), tier: nil))
        return true
    }

    func hasFallback(_ tier: PresentTier, excluding id: String? = nil) -> Bool {
        let counted = Set(categories.filter { !$0.money }.map(\.id))
        return drops.contains { $0.tier == tier && $0.id != id && counted.contains($0.categoryID) }
    }

    func validate() throws {
        let ids = Set(categories.map(\.id))
        let money = Set(categories.filter(\.money).map(\.id))
        guard (0...999_999_999_999).contains(monthlyCents), ids.count == categories.count,
              Set(drops.map(\.id)).count == drops.count, Set(entries.map(\.id)).count == entries.count,
              categories.allSatisfy({ !$0.id.isEmpty && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                  $0.name.count <= 90 && (1...80).contains($0.symbol.count) }),
              drops.allSatisfy({ !$0.id.isEmpty && ids.contains($0.categoryID) && (1...999_999_999_999).contains($0.amount) }) else {
            throw SaveError.invalid("Invalid reward table or budget.")
        }
        guard PresentTier.allCases.allSatisfy({ hasFallback($0) }) else {
            throw SaveError.invalid("Keep one nonmonetary reward in each tier for when money is paused.")
        }
        var totals: [String: Int] = [:]
        var earned = 0
        for entry in entries {
            guard !entry.id.isEmpty, ids.contains(entry.categoryID), (0..<253_402_300_800_000).contains(entry.at),
                  (-999_999_999_999...999_999_999_999).contains(entry.amount), entry.amount != 0,
                  (entry.tier != nil) == (entry.amount > 0) else { throw SaveError.invalid("Invalid reward history.") }
            totals[entry.categoryID, default: 0] += entry.amount
            if money.contains(entry.categoryID), entry.amount > 0 { earned += entry.amount }
            guard (0...9_007_199_254_740_991).contains(totals[entry.categoryID]!), earned <= 9_007_199_254_740_991 else {
                throw SaveError.invalid("Invalid chest balance.")
            }
        }
    }
}

extension AppState {
    // Stable identifiers let a first edit refer to a legacy category before the first save.
    var chest: RewardChest {
        if let rewardChest { return rewardChest }
        var result = RewardChest()
        let symbols = ["Coffee break": "cup.and.saucer.fill", "15 minutes of gaming": "gamecontroller.fill",
                       "Reading time": "book.fill", "Favorite snack": "carrot.fill", "Dinner out": "fork.knife",
                       "Movie night": "film.fill", "New game": "gamecontroller.fill"]
        var ids = [String: String]()
        func find(_ name: String) -> String {
            let key = name.lowercased()
            if let id = ids[key] { return id }
            let id = "legacy-\(ids.count)"
            result.categories.append(RewardCategory(id: id, name: name, money: false, symbol: symbols[name] ?? "star.fill"))
            ids[key] = id
            return id
        }
        for tier in PresentTier.allCases {
            for name in rewards(tier) {
                let id = find(name)
                result.drops.append(RewardDrop(id: "drop-\(result.drops.count)", tier: tier, categoryID: id, amount: 1))
            }
        }
        for quest in quests {
            if let reward = quest.character?.reward, let at = quest.completedAt {
                let id = find(reward.name)
                result.entries.append(RewardEntry(id: quest.id, categoryID: id, amount: 1, at: at, tier: reward.tier))
            }
        }
        result.entries.sort { $0.at < $1.at }
        return result
    }
}

func dollars(_ cents: Int) -> String {
    (Decimal(cents) / 100).formatted(.currency(code: "USD"))
}

func cents(_ input: String) -> Int? {
    let normalized = input.replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
    guard normalized.range(of: #"^[0-9]{1,10}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
          let amount = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")), amount > 0 else { return nil }
    return NSDecimalNumber(decimal: amount * 100).intValue
}

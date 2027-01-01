import Foundation

enum RewardKind: CaseIterable {
    case time, money, item, treat
}

// Money is stored in cents and time in minutes. Items use whole counts.
struct RewardCategory: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var money: Bool
    var symbol: String
    var time: Bool?
    // A retired bucket keeps its balance and history but stops receiving rewards.
    var retired: Bool?
    // Small treats, like a piece of candy, are counted and can be won again and again.
    var treat: Bool?
    var daily: Int? // The most of this treat that loot boxes give in one day.

    var kind: RewardKind { money ? .money : time == true ? .time : treat == true ? .treat : .item }

    func formatted(_ value: Int) -> String {
        switch kind {
        case .money: dollars(value)
        case .time: duration(value)
        case .item, .treat: "×\(value)"
        }
    }
}

struct WishlistItem: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var cents: Int // Zero until a cost is entered. Unpriced items cannot be won.
}

/// A minimum and maximum shared by all tiers. Each tier's bell curve peaks at an evenly spaced
/// point between them: Common at the minimum, Legendary at the maximum.
struct RewardRange: Codable, Equatable {
    var min: Int
    var max: Int

    static let defaultMoney = RewardRange(min: 200, max: 5_000)
    static let defaultTime = RewardRange(min: 10, max: 180)

    func average(_ tier: PresentTier) -> Double {
        let step = Double(PresentTier.allCases.firstIndex(of: tier)!) / Double(PresentTier.allCases.count - 1)
        return Double(min) + Double(max - min) * step
    }

    /// 97% of a normal distribution lies within 2.17 deviations of its center. The cap keeps a spread
    /// much wider than the range from rerolling for long. Rolls are already almost even by then.
    private func deviation(_ spread: Int) -> Double { Swift.min(Double(spread) / 2.17, Double(max - min) * 10) }

    /// 97% of rolls land within `spread` of the tier's average.
    /// Results outside the range are rolled again, so they never pile up at either end.
    func roll<G: RandomNumberGenerator>(_ tier: PresentTier, spread: Int, using generator: inout G) -> Int {
        guard max > min else { return min }
        let deviation = deviation(spread)
        while true {
            let radius = (-2 * log(1 - Double.random(in: 0..<1, using: &generator))).squareRoot()
            let normal = radius * cos(2 * Double.pi * Double.random(in: 0..<1, using: &generator))
            let value = (average(tier) + deviation * normal).rounded()
            if value >= Double(min), value <= Double(max) { return Int(value) }
        }
    }

    /// The chance that a roll lands between two amounts, inclusive.
    func chance(_ tier: PresentTier, spread: Int, from low: Int, to high: Int) -> Double {
        let low = Swift.max(low, min), high = Swift.min(high, max)
        guard low <= high else { return 0 }
        guard max > min else { return 1 }
        let deviation = deviation(spread)
        func below(_ value: Double) -> Double { erf((value - average(tier)) / (deviation * 2.0.squareRoot())) }
        return (below(Double(high) + 0.5) - below(Double(low) - 0.5)) / (below(Double(max) + 0.5) - below(Double(min) - 0.5))
    }
}

struct RewardEntry: Codable, Identifiable {
    var id = UUID().uuidString
    let categoryID: String
    let amount: Int
    let at: Double
    let tier: PresentTier? // Only earnings have a tier. Spending never reduces annual earnings.
    var cents: Int? // What a wishlist item costs. This counts toward the reward budget.
    var bonus: Bool? // An extra reward from a loot box that already gave one.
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
    static let amountLimit = 999_999_999_999
    static let timeLimit = 10_080 // One week
    static let treatTiers: Set<PresentTier> = [.common, .uncommon]
    static let dailyLimit = 20

    var monthlyCents = 0
    var moneyRange = RewardRange.defaultMoney
    var timeRange = RewardRange.defaultTime
    var moneySpread = 500 // 97% of rolls land this close to their tier's average, in cents and in minutes.
    var timeSpread = 5
    var categories: [RewardCategory] = [Self.gamingTime, Self.spendingMoney]
    var wishlist: [WishlistItem] = []
    var entries: [RewardEntry] = []

    private static let gamingTime = RewardCategory(id: "time", name: "Gaming time", money: false, symbol: "gamecontroller.fill", time: true)
    private static let spendingMoney = RewardCategory(id: "money", name: "Spending money", money: true, symbol: "banknote.fill")

    func category(_ id: String) -> RewardCategory? { categories.first { $0.id == id } }

    func buckets(_ kind: RewardKind) -> [RewardCategory] {
        kind == .item ? [] : categories.filter { $0.kind == kind && $0.retired != true }
    }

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
            guard entry.amount > 0, entry.at >= start, entry.at < end else { return total }
            return total + (monetary.contains(entry.categoryID) ? entry.amount : entry.cents ?? 0)
        }
        return RewardBudget(monthly: monthlyCents, month: year.component(.month, from: now),
                            earned: earned, fp: fp)
    }

    // Receives time when nothing else can be won, even if every bucket has been removed from the table.
    private var fallback: RewardCategory? { buckets(.time).first ?? categories.first { $0.kind == .time } }

    mutating func retire(_ id: String) {
        if let i = categories.firstIndex(where: { $0.id == id }) { categories[i].retired = true }
    }

    /// Treats this tier can give now. They cost nothing from the reward budget.
    func treats(_ tier: PresentTier, now: Date, calendar: Calendar) -> [RewardCategory] {
        guard Self.treatTiers.contains(tier) else { return [] }
        return buckets(.treat).filter { treat in
            guard let daily = treat.daily else { return true }
            let today = entries.filter { $0.categoryID == treat.id && $0.amount > 0 && calendar.isDate(Rules.date($0.at), inSameDayAs: now) }
            return today.reduce(0) { $0 + $1.amount } < daily
        }
    }

    /// A roll wins items it can pay for. Items under half the roll are left for smaller rolls.
    func matches(_ roll: Int, budget: RewardBudget) -> [WishlistItem] {
        wishlist.filter { $0.cents > 0 && $0.cents <= roll && $0.cents >= roll - $0.cents && $0.cents <= budget.available }
    }

    /// How often this tier's money roll matches an item, before the draw between reward types.
    func chance(of item: WishlistItem, in tier: PresentTier) -> Double {
        item.cents > 0 ? moneyRange.chance(tier, spread: moneySpread, from: item.cents, to: item.cents * 2) : 0
    }

    mutating func open(_ box: PresentTier, fp: Int, now: Date, calendar: Calendar) -> QuestReward? {
        var generator = SystemRandomNumberGenerator()
        return open(box, fp: fp, now: now, calendar: calendar, using: &generator)
    }

    /// Every loot box gives one reward and may add bonuses. Each reward sees the budget, wishlist
    /// and daily limits that the ones before it left.
    mutating func open<G: RandomNumberGenerator>(_ box: PresentTier, fp: Int, now: Date, calendar: Calendar,
                                                 using generator: inout G) -> QuestReward? {
        let tier = box.rarity(roll: Int.random(in: 0..<10_000, using: &generator))
        guard var reward = award(tier, fp: fp, now: now, calendar: calendar, using: &generator) else { return nil }
        var extras: [QuestReward] = []
        for _ in 0..<PresentTier.bonusRolls where Double.random(in: 0..<1, using: &generator) < box.bonusChance {
            let tier = box.bonusRarity(roll: Int.random(in: 0..<100, using: &generator))
            if let extra = award(tier, fp: fp, now: now, calendar: calendar, bonus: true, using: &generator) { extras.append(extra) }
        }
        if !extras.isEmpty { reward.extras = extras }
        return reward
    }

    // The tier rolls money first. That amount decides which rewards are possible, then each possible type
    // has equal odds. With no other option the reward is time, so an empty table or a paused budget
    // never blocks a completion.
    mutating func award<G: RandomNumberGenerator>(_ tier: PresentTier, fp: Int, now: Date, calendar: Calendar,
                                                  bonus: Bool = false, using generator: inout G) -> QuestReward? {
        let limit = budget(fp: fp, now: now, calendar: calendar)
        let roll = moneyRange.roll(tier, spread: moneySpread, using: &generator)
        let items = matches(roll, budget: limit)
        let treats = treats(tier, now: now, calendar: calendar)
        let kinds = RewardKind.allCases.filter { kind in
            switch kind {
            case .time: !buckets(.time).isEmpty
            case .money: !buckets(.money).isEmpty && roll <= limit.available
            case .item: !items.isEmpty
            case .treat: !treats.isEmpty
            }
        }
        let kind = (bonus ? bonusKind(tier, from: kinds, using: &generator) : kinds.randomElement(using: &generator)) ?? .time
        let type: RewardCategory
        var amount = 1
        var cost: Int?
        switch kind {
        case .time, .money:
            guard let bucket = buckets(kind).randomElement(using: &generator) ?? fallback else { return nil }
            type = bucket
            amount = kind == .money ? roll : timeRange.roll(tier, spread: timeSpread, using: &generator)
        case .treat:
            guard let treat = treats.randomElement(using: &generator) else { return nil }
            type = treat
        case .item:
            // A won item moves from the wishlist to the chest.
            guard let item = items.randomElement(using: &generator) else { return nil }
            type = RewardCategory(id: item.id, name: item.name, money: false, symbol: "gift.fill")
            categories.append(type)
            wishlist.removeAll { $0.id == item.id }
            cost = item.cents
        }
        entries.append(RewardEntry(categoryID: type.id, amount: amount, at: Rules.millis(now), tier: tier, cents: cost,
                                   bonus: bonus ? true : nil))
        return QuestReward(tier: tier, name: type.name, categoryID: type.id, amount: amount, money: type.money, time: type.time)
    }

    // A bonus that isn't available becomes time. Without a time bucket, the other types split its odds.
    private func bonusKind<G: RandomNumberGenerator>(_ tier: PresentTier, from kinds: [RewardKind], using generator: inout G) -> RewardKind? {
        let odds = tier.bonusKinds
        let cash = kinds.filter { $0 == .money || $0 == .item }
        let treat = kinds.contains(.treat) ? odds.treat : 0
        let money = cash.isEmpty ? 0 : odds.cash
        let time = kinds.contains(.time) ? 100 - treat - money : 0
        guard treat + money + time > 0 else { return nil }
        let roll = Int.random(in: 0..<(treat + money + time), using: &generator)
        if roll < treat { return .treat }
        return roll < treat + money ? cash.randomElement(using: &generator) : .time
    }

    mutating func use(_ id: String, amount: Int, now: Date = Date()) -> Bool {
        guard amount > 0, amount <= balances[id, default: 0] else { return false }
        entries.append(RewardEntry(categoryID: id, amount: -amount, at: Rules.millis(now), tier: nil))
        return true
    }

    func validate() throws {
        func named(_ name: String) -> Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 90 }
        let ids = Set(categories.map(\.id))
        let money = Set(categories.filter(\.money).map(\.id))
        guard (0...Self.amountLimit).contains(monthlyCents), ids.count == categories.count,
              Set(entries.map(\.id)).count == entries.count,
              categories.allSatisfy({ !$0.id.isEmpty && named($0.name) && (1...80).contains($0.symbol.count) &&
                  [$0.money, $0.time == true, $0.treat == true].filter { $0 }.count <= 1 &&
                  ($0.daily.map { (1...Self.dailyLimit).contains($0) } ?? true) && ($0.daily == nil || $0.treat == true) }) else {
            throw SaveError.invalid("Invalid reward buckets or budget.")
        }
        guard moneyRange.min >= 1, moneyRange.min <= moneyRange.max, moneyRange.max <= Self.amountLimit,
              timeRange.min >= 1, timeRange.min <= timeRange.max, timeRange.max <= Self.timeLimit,
              (1...Self.amountLimit).contains(moneySpread), (1...Self.timeLimit).contains(timeSpread) else {
            throw SaveError.invalid("Invalid reward range.")
        }
        guard Set(wishlist.map(\.id)).count == wishlist.count, ids.isDisjoint(with: wishlist.map(\.id)),
              wishlist.allSatisfy({ !$0.id.isEmpty && named($0.name) && (0...Self.amountLimit).contains($0.cents) }) else {
            throw SaveError.invalid("Invalid wishlist.")
        }
        guard fallback != nil else {
            throw SaveError.invalid("The reward chest has no time bucket.")
        }
        var totals: [String: Int] = [:]
        var earned = 0
        for entry in entries {
            guard !entry.id.isEmpty, ids.contains(entry.categoryID), (0..<253_402_300_800_000).contains(entry.at),
                  (-Self.amountLimit...Self.amountLimit).contains(entry.amount), entry.amount != 0,
                  (entry.tier != nil) == (entry.amount > 0),
                  (entry.bonus != true || entry.amount > 0),
                  entry.cents.map({ (1...Self.amountLimit).contains($0) && entry.amount > 0 && !money.contains(entry.categoryID) }) ?? true
            else { throw SaveError.invalid("Invalid reward history.") }
            totals[entry.categoryID, default: 0] += entry.amount
            if entry.amount > 0 { earned += money.contains(entry.categoryID) ? entry.amount : entry.cents ?? 0 }
            guard (0...9_007_199_254_740_991).contains(totals[entry.categoryID]!), earned <= 9_007_199_254_740_991 else {
                throw SaveError.invalid("Invalid chest balance.")
            }
        }
    }
}

extension RewardChest {
    private enum CodingKeys: String, CodingKey {
        case monthlyCents, moneyRange, timeRange, moneySpread, timeSpread, categories, wishlist, entries
    }
    private enum LegacyKeys: String, CodingKey { case drops }
    private struct LegacyDrop: Decodable { let categoryID: String }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        monthlyCents = try values.decode(Int.self, forKey: .monthlyCents)
        categories = try values.decode([RewardCategory].self, forKey: .categories)
        entries = try values.decode([RewardEntry].self, forKey: .entries)
        moneyRange = try values.decodeIfPresent(RewardRange.self, forKey: .moneyRange) ?? .defaultMoney
        timeRange = try values.decodeIfPresent(RewardRange.self, forKey: .timeRange) ?? .defaultTime
        moneySpread = try values.decodeIfPresent(Int.self, forKey: .moneySpread) ?? moneySpread
        timeSpread = try values.decodeIfPresent(Int.self, forKey: .timeSpread) ?? timeSpread
        if let saved = try values.decodeIfPresent([WishlistItem].self, forKey: .wishlist) {
            wishlist = saved
            return
        }
        // Older tables held fixed drops. Allowances become money buckets, and items the user
        // added move to the wishlist until they have a cost. Balances and history do not change.
        let drops = try decoder.container(keyedBy: LegacyKeys.self).decodeIfPresent([LegacyDrop].self, forKey: .drops) ?? []
        let dropped = Set(drops.map(\.categoryID))
        addWishes(categories.filter { $0.kind == .item && dropped.contains($0.id) }.map(\.name))
        categories.append(Self.gamingTime)
        if buckets(.money).isEmpty { categories.append(Self.spendingMoney) }
        convertGaming()
    }

    // "15 minutes of gaming" used to be a counted treat. Each one becomes 15 minutes in the time bucket.
    // The category keeps its identifier because completed sessions refer to it.
    fileprivate mutating func convertGaming() {
        guard let old = categories.first(where: { $0.kind == .item && $0.name.lowercased() == "15 minutes of gaming" }) else { return }
        categories.removeAll { $0.id == old.id || $0.id == Self.gamingTime.id }
        categories.insert(RewardCategory(id: old.id, name: Self.gamingTime.name, money: false,
                                         symbol: Self.gamingTime.symbol, time: true), at: 0)
        entries = entries.map { entry in
            guard entry.categoryID == old.id else { return entry }
            return RewardEntry(id: entry.id, categoryID: entry.categoryID, amount: entry.amount * 15, at: entry.at, tier: entry.tier)
        }
    }

    // Earlier versions filled the table with these treats. They are never carried over.
    private static let formerDefaults: Set = ["coffee break", "15 minutes of gaming", "reading time", "favorite snack",
                                              "dinner out", "movie night", "new game"]

    fileprivate mutating func addWishes(_ names: [String]) {
        var seen = Self.formerDefaults
        for name in names where seen.insert(name.lowercased()).inserted {
            wishlist.append(WishlistItem(id: "legacy-wish-\(wishlist.count)", name: name, cents: 0))
        }
    }
}

extension AppState {
    // Stable identifiers let a first edit refer to a legacy category before the first save.
    var chest: RewardChest {
        if let rewardChest { return rewardChest }
        var result = RewardChest()
        if let rewardTable { result.addWishes(PresentTier.allCases.flatMap { rewardTable[$0.rawValue] ?? [] }) }
        var ids = [String: String]()
        for quest in quests {
            guard let reward = quest.character?.reward, let at = quest.completedAt else { continue }
            let key = reward.name.lowercased()
            let id = ids[key] ?? "legacy-\(ids.count)"
            if ids.updateValue(id, forKey: key) == nil {
                result.categories.append(RewardCategory(id: id, name: reward.name, money: false, symbol: "star.fill"))
            }
            result.entries.append(RewardEntry(id: quest.id, categoryID: id, amount: 1, at: at, tier: reward.tier))
        }
        result.entries.sort { $0.at < $1.at }
        result.convertGaming()
        return result
    }
}

func duration(_ minutes: Int) -> String {
    let hours = minutes / 60, rest = minutes % 60
    if hours == 0 { return "\(rest) min" }
    return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
}

func dollars(_ cents: Int) -> String {
    (Decimal(cents) / 100).formatted(.currency(code: "USD"))
}

/// Without the cents when there are none, for tight places.
func shortDollars(_ cents: Int) -> String {
    (Decimal(cents) / 100).formatted(.currency(code: "USD").precision(.fractionLength(cents % 100 == 0 ? 0 : 2)))
}

func cents(_ input: String) -> Int? {
    let normalized = input.replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
    guard normalized.range(of: #"^[0-9]{1,10}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
          let amount = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")), amount > 0 else { return nil }
    return NSDecimalNumber(decimal: amount * 100).intValue
}

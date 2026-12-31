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
    var daily: Int? // The most of this treat that presents give in one day.
    // Money and time buckets each have their own range. Items have none.
    var range: RewardRange?

    var kind: RewardKind { money ? .money : time == true ? .time : treat == true ? .treat : .item }

    func formatted(_ value: Int) -> String {
        switch kind {
        case .money: dollars(value)
        case .time: duration(value)
        case .item, .treat: "×\(value)"
        }
    }

    func roll<G: RandomNumberGenerator>(_ tier: PresentTier, using generator: inout G) -> Int? {
        range?.roll(tier, deviation: kind == .time ? RewardRange.timeDeviation : nil, using: &generator)
    }
}

struct WishlistItem: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var cents: Int // Zero until a cost is entered. Unpriced items cannot be won.
}

/// A bucket's minimum and maximum. Each tier's bell curve peaks at an evenly spaced
/// point between them: Common at the minimum, Legendary at the maximum.
struct RewardRange: Codable, Equatable {
    var min: Int
    var max: Int

    // Only for the two starter buckets, and for buckets saved before they had ranges.
    static let starterMoney = RewardRange(min: 200, max: 5_000)
    static let starterTime = RewardRange(min: 10, max: 180)

    func valid(money: Bool) -> Bool {
        min >= 1 && min <= max && max <= (money ? RewardChest.amountLimit : RewardChest.timeLimit)
    }

    func average(_ tier: PresentTier) -> Double {
        let step = Double(PresentTier.allCases.firstIndex(of: tier)!) / Double(PresentTier.allCases.count - 1)
        return Double(min) + Double(max - min) * step
    }

    // Half the distance between neighboring tiers, so they overlap without blurring together.
    var deviation: Double { Double(max - min) / 8 }

    // Time stays close to each tier's average: at least 95% of rolls land within 5 minutes of it.
    static let timeDeviation = 5 / 1.96

    /// Results outside the range are rolled again, so they never pile up at either end.
    func roll<G: RandomNumberGenerator>(_ tier: PresentTier, deviation: Double? = nil, using generator: inout G) -> Int {
        guard max > min else { return min }
        while true {
            let radius = (-2 * log(1 - Double.random(in: 0..<1, using: &generator))).squareRoot()
            let normal = radius * cos(2 * Double.pi * Double.random(in: 0..<1, using: &generator))
            let value = (average(tier) + (deviation ?? self.deviation) * normal).rounded()
            if value >= Double(min), value <= Double(max) { return Int(value) }
        }
    }

    /// The chance that a roll lands between two amounts, inclusive.
    func chance(_ tier: PresentTier, from low: Int, to high: Int) -> Double {
        let low = Swift.max(low, min), high = Swift.min(high, max)
        guard low <= high else { return 0 }
        guard max > min else { return 1 }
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
    var categories: [RewardCategory] = [Self.gamingTime, Self.spendingMoney]
    var wishlist: [WishlistItem] = []
    var entries: [RewardEntry] = []

    private static let gamingTime = RewardCategory(id: "time", name: "Gaming time", money: false, symbol: "gamecontroller.fill", time: true,
                                                    range: .starterTime)
    private static let spendingMoney = RewardCategory(id: "money", name: "Spending money", money: true, symbol: "banknote.fill",
                                                       range: .starterMoney)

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
    /// Each money bucket is equally likely to make the roll.
    func chance(of item: WishlistItem, in tier: PresentTier) -> Double {
        let ranges = buckets(.money).compactMap(\.range)
        guard item.cents > 0, !ranges.isEmpty else { return 0 }
        return ranges.reduce(0) { $0 + $1.chance(tier, from: item.cents, to: item.cents * 2) } / Double(ranges.count)
    }

    mutating func award(_ tier: PresentTier, fp: Int, now: Date, calendar: Calendar) -> QuestReward? {
        var generator = SystemRandomNumberGenerator()
        return award(tier, fp: fp, now: now, calendar: calendar, using: &generator)
    }

    // A random money bucket rolls first, from its own range. That amount decides which rewards are possible,
    // then each possible type has equal odds. With no other option the reward is time, so an empty table or a paused budget
    // never blocks a completion.
    mutating func award<G: RandomNumberGenerator>(_ tier: PresentTier, fp: Int, now: Date, calendar: Calendar,
                                                  using generator: inout G) -> QuestReward? {
        let limit = budget(fp: fp, now: now, calendar: calendar)
        let purse = buckets(.money).randomElement(using: &generator)
        let roll = purse?.roll(tier, using: &generator) ?? 0
        let items = matches(roll, budget: limit)
        let treats = treats(tier, now: now, calendar: calendar)
        let kinds = RewardKind.allCases.filter { kind in
            switch kind {
            case .time: !buckets(.time).isEmpty
            case .money: roll > 0 && roll <= limit.available
            case .item: !items.isEmpty
            case .treat: !treats.isEmpty
            }
        }
        let kind = kinds.randomElement(using: &generator) ?? .time
        let type: RewardCategory
        var amount = 1
        var cost: Int?
        switch kind {
        case .money:
            guard let purse else { return nil }
            type = purse
            amount = roll
        case .time:
            guard let bucket = buckets(.time).randomElement(using: &generator) ?? fallback,
                  let minutes = bucket.roll(tier, using: &generator) else { return nil }
            type = bucket
            amount = minutes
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
        entries.append(RewardEntry(categoryID: type.id, amount: amount, at: Rules.millis(now), tier: tier, cents: cost))
        return QuestReward(tier: tier, name: type.name, categoryID: type.id, amount: amount, money: type.money, time: type.time)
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
        guard categories.allSatisfy({ $0.kind == .item || $0.kind == .treat ? $0.range == nil : $0.range?.valid(money: $0.money) == true }) else {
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
        case monthlyCents, categories, wishlist, entries
    }
    private enum LegacyKeys: String, CodingKey { case drops, moneyRange, timeRange }
    private struct LegacyDrop: Decodable { let categoryID: String }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        monthlyCents = try values.decode(Int.self, forKey: .monthlyCents)
        categories = try values.decode([RewardCategory].self, forKey: .categories)
        entries = try values.decode([RewardEntry].self, forKey: .entries)
        // Buckets used to share one money range and one time range. Each starts with a copy of its own.
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        let money = try legacy.decodeIfPresent(RewardRange.self, forKey: .moneyRange) ?? .starterMoney
        let time = try legacy.decodeIfPresent(RewardRange.self, forKey: .timeRange) ?? .starterTime
        for i in categories.indices where [.money, .time].contains(categories[i].kind) && categories[i].range == nil {
            categories[i].range = categories[i].money ? money : time
        }
        if let saved = try values.decodeIfPresent([WishlistItem].self, forKey: .wishlist) {
            wishlist = saved
            return
        }
        // Older tables held fixed drops. Allowances become money buckets, and items the user
        // added move to the wishlist until they have a cost. Balances and history do not change.
        let drops = try legacy.decodeIfPresent([LegacyDrop].self, forKey: .drops) ?? []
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
                                         symbol: Self.gamingTime.symbol, time: true,
                                         range: Self.gamingTime.range), at: 0)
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

func cents(_ input: String) -> Int? {
    let normalized = input.replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
    guard normalized.range(of: #"^[0-9]{1,10}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
          let amount = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")), amount > 0 else { return nil }
    return NSDecimalNumber(decimal: amount * 100).intValue
}

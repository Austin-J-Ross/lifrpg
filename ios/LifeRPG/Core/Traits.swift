import Foundation

struct TraitHabit: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var name: String
    var domains: [Domain] = []
    var recovery = 1
    var estimate = QuestEstimate.ten
    var overrideTier: PresentTier?
    var weekdays = Set(1...7)
    var completedAt: Double?
    var startsAt: Double?
    var tier: PresentTier { overrideTier ?? estimate.suggested }

    func due(on date: Date, calendar: Calendar = .current) -> Bool {
        if let startsAt, calendar.compare(date, to: Rules.date(startsAt), toGranularity: .day) == .orderedAscending { return false }
        return weekdays.contains(calendar.component(.weekday, from: date))
    }

    func completed(on date: Date, calendar: Calendar = .current) -> Bool {
        completedAt.map { calendar.isDate(Rules.date($0), inSameDayAs: date) } ?? false
    }

    func nextDate(_ now: Date = Date(), calendar: Calendar = .current) -> Date? {
        let start = max(now, startsAt.map { calendar.startOfDay(for: Rules.date($0)) } ?? now)
        for offset in 0...7 {
            if let date = calendar.date(byAdding: .day, value: offset, to: start),
               due(on: date, calendar: calendar), !completed(on: date, calendar: calendar) { return date }
        }
        return nil
    }
}

struct PersonalTrait: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var name: String
    var habits: [TraitHabit] = []
    var points = 0
    var asOf = Rules.millis()
    var lastAward: Double?
    var earnedFive = false
    var earnedTen = false

    static let levels = [0, 2, 12, 22, 32, 42, 52, 62, 72, 82, 92]
    static let labels = ["Unranked", "Rank I", "Rank II", "Rank III", "Rank IV", "Rank V",
                         "Rank VI", "Rank VII", "Rank VIII", "Rank IX", "Rank X"]
    var rank: Int { Self.levels.lastIndex { points >= $0 } ?? 0 }
    var label: String { Self.labels[rank] }
    var next: Int { Self.levels[min(10, rank + 1)] }

    // Only the last outstanding habit can trigger today's trait award.
    func dailyProgress(on date: Date, calendar: Calendar = .current) -> String? {
        guard lastAward.map({ calendar.isDate(Rules.date($0), inSameDayAs: date) }) != true else { return nil }
        let due = habits.filter { $0.due(on: date, calendar: calendar) }
        let done = due.filter { $0.completed(on: date, calendar: calendar) }.count
        guard done < due.count else { return nil }
        var current = self
        current.advance(to: date, calendar: calendar)
        let gain = min(2, Self.levels.last! - current.points)
        guard gain > 0 else { return nil }
        if done + 1 == due.count { return gain == 1 ? "+1 pt" : "+2 pts" }
        return "\(done)/\(due.count)"
    }

    mutating func advance(to date: Date, calendar: Calendar) {
        let start = calendar.startOfDay(for: Rules.date(asOf))
        let end = calendar.startOfDay(for: date)
        guard let days = calendar.dateComponents([.day], from: start, to: end).day, days > 0 else { return }
        points = max(0, points - days)
        asOf = Rules.millis(date)
    }
}

struct HabitResult {
    let points: Int
    let reward: QuestReward
    let bonusTier: PresentTier?
    let bonus: QuestReward?
}

extension AppState {
    var traits: [PersonalTrait] {
        get { personalTraits ?? [] }
        set { personalTraits = newValue }
    }
    var pendingHabits: [String] {
        let now = Date()
        return traits.flatMap(\.habits).filter { $0.due(on: now) && !$0.completed(on: now) }.map(\.name)
    }

    mutating func completeHabit(_ id: String, now: Date = Date(), calendar: Calendar = .current) -> HabitResult? {
        guard let i = traits.firstIndex(where: { $0.habits.contains { $0.id == id } }) else { return nil }
        var trait = traits[i]
        trait.advance(to: now, calendar: calendar)
        guard let j = trait.habits.firstIndex(where: { $0.id == id }) else { return nil }
        let habit = trait.habits[j]
        guard habit.due(on: now, calendar: calendar), !habit.completed(on: now, calendar: calendar) else { return nil }
        trait.habits[j].completedAt = Rules.millis(now)
        let start = trait.points
        var milestone: PresentTier?
        if trait.lastAward.map({ calendar.isDate(Rules.date($0), inSameDayAs: now) }) != true,
           trait.habits.allSatisfy({ !$0.due(on: now, calendar: calendar) || $0.completed(on: now, calendar: calendar) }) {
            trait.points = min(92, trait.points + 2)
            trait.lastAward = Rules.millis(now)
            if trait.rank == 5 && !trait.earnedFive { trait.earnedFive = true; milestone = .epic }
            if trait.rank == 10 && !trait.earnedTen { trait.earnedTen = true; milestone = .legendary }
        }
        var ledger = chest
        let fp = reading(.financial).hp
        func roll(_ tier: PresentTier) -> QuestReward? {
            ledger.award(tier.rarity(roll: Int.random(in: 0..<10_000)), fp: fp, now: now, calendar: calendar)
        }
        guard let prize = roll(habit.tier) else { return nil }
        let bonus = milestone.flatMap(roll)
        guard milestone == nil || bonus != nil else { return nil }
        if !habit.domains.isEmpty {
            var health = domainHealth ?? DomainHealth(at: Rules.millis(now))
            for domain in habit.domains where domain != .financial {
                health.domains[domain.rawValue, default: DomainReading()].restore(habit.recovery)
            }
            domainHealth = health
        }
        traits[i] = trait
        rewardChest = ledger
        rewardTable = nil
        return HabitResult(points: trait.points - start, reward: prize, bonusTier: milestone, bonus: bonus)
    }

    func validateTraits() throws {
        var ids = Set<String>(), names = Set<String>()
        func validName(_ text: String) -> Bool {
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.count <= 90
        }
        func validDate(_ value: Double) -> Bool { (0..<253_402_300_800_000).contains(value) }
        for t in traits {
            guard !t.id.isEmpty, ids.insert(t.id).inserted, validName(t.name), names.insert(t.name.lowercased()).inserted,
                  validDate(t.asOf), t.lastAward.map(validDate) ?? true, (0...92).contains(t.points),
                  (t.rank < 5 || t.earnedFive), (t.rank < 10 || t.earnedTen), (!t.earnedTen || t.earnedFive)
            else { throw SaveError.invalid("Invalid trait or rank.") }
            for h in t.habits {
                guard !h.id.isEmpty, ids.insert(h.id).inserted, validName(h.name),
                      h.domains.count == Set(h.domains).count,
                      (1...100).contains(h.recovery), !h.weekdays.isEmpty, h.weekdays.isSubset(of: Set(1...7)),
                      h.startsAt.map(validDate) ?? true, h.completedAt.map(validDate) ?? true else { throw SaveError.invalid("Invalid trait habit.") }
            }
        }
    }
}

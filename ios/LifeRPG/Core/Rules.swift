import Foundation

enum Rules {
    static func millis(_ date: Date = Date()) -> Double { date.timeIntervalSince1970 * 1000 }
    static func date(_ ms: Double) -> Date { Date(timeIntervalSince1970: ms / 1000) }
    static func skillProgress(_ total: Int) -> (level: Int, xp: Int, next: Int) {
        var level = 1, xp = max(0, total), next = 100
        while xp >= next {
            xp -= next
            level += 1
            next = Int(ceil(100 * pow(1.5, Double(level - 1))))
        }
        return (level, xp, next)
    }
    static func skillXP(_ total: Int, level: Int) -> Int {
        let current = skillProgress(total)
        var base = 0
        if level > 1 {
            for i in 0..<(level - 1) { base += Int(ceil(100 * pow(1.5, Double(i)))) }
        }
        let next = Int(ceil(100 * pow(1.5, Double(level - 1))))
        return base + min(current.xp, next - 1)
    }
    static func classProgress(_ entry: inout CharacterClass, award: Int) {
        entry.xp += award
        while entry.xp >= entry.max {
            entry.xp -= entry.max
            entry.level += 1
            entry.max += 200
        }
    }
    static func deadline(_ day: Date, calendar: Calendar = .current) -> Double {
        millis(calendar.date(bySettingHour: 23, minute: 59, second: 0, of: day) ?? day)
    }
    static func nextBoundary(_ date: Date, hour: Int, calendar: Calendar) -> Date {
        let today = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date)!
        if today > date { return today }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: date)!
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: tomorrow)!
    }
    static func recommendedQuest(for domain: Domain, in state: AppState, now: Date = Date()) -> Quest? {
        state.quests.filter { quest in
            guard quest.active, !quest.noDamage, quest.rate > 0, quest.due < now,
                  let entry = state.classes.first(where: { $0.id == quest.classId }) else { return false }
            return quest.targets(in: entry).contains(domain)
        }.min { a, b in
            a.rate == b.rate ? a.deadline < b.deadline : a.rate > b.rate
        }
    }
    static func complete(_ id: String, in state: inout AppState, now: Date = Date(), calendar: Calendar = .current) {
        guard let qi = state.quests.firstIndex(where: { $0.id == id && $0.active }) else { return }
        if let domain = state.quests[qi].healingDomain, let size = state.quests[qi].size {
            var health = state.domainHealth ?? DomainHealth(at: millis(now))
            health.domains[domain.rawValue, default: DomainReading()].restore(size.healingHP)
            state.domainHealth = health
            state.quests[qi].completedAt = millis(now)
            return
        }
        guard let ci = state.classes.firstIndex(where: { $0.id == state.quests[qi].classId }),
              let si = state.classes[ci].skills.firstIndex(where: { $0.id == state.quests[qi].skillId }) else { return }
        let quest = state.quests[qi]
        state.quests[qi].completedAt = millis(now)
        state.classes[ci].skills[si].xp += quest.xp
        classProgress(&state.classes[ci], award: quest.xp)
        if quest.kind == .habit {
            var next = quest
            next.id = UUID().uuidString
            next.deadline = deadline(calendar.date(byAdding: .day, value: 1, to: now)!, calendar: calendar)
            next.completedAt = nil
            next.damageDealt = nil
            next.damageByDomain = nil
            state.quests.append(next)
        }
    }
    static func advanceHealth(_ state: inout AppState, now: Date = Date(), calendar: Calendar = .current) {
        guard let previous = state.domainHealth else {
            state.domainHealth = DomainHealth(at: millis(now))
            return
        }
        let start = date(previous.at)
        guard now > start else { return }
        var midnight = nextBoundary(start, hour: 0, calendar: calendar)
        var morning = nextBoundary(start, hour: 7, calendar: calendar)
        guard min(midnight, morning) <= now else { return }
        var health = previous
        let classes = Dictionary(state.classes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        while min(midnight, morning) <= now {
            if midnight < morning {
                var damage: [Domain: Int] = [:]
                for i in state.quests.indices {
                    let quest = state.quests[i]
                    guard quest.active, !quest.noDamage, quest.rate > 0,
                          let entry = classes[quest.classId], quest.due < midnight else { continue }
                    let targets = quest.targets(in: entry)
                    for target in targets {
                        damage[target] = min(100, (damage[target] ?? 0) + quest.rate)
                        state.quests[i].damageByDomain = state.quests[i].damageByDomain ?? [:]
                        state.quests[i].damageByDomain![target.rawValue] = min(9_007_199_254_740_991, (state.quests[i].damageByDomain![target.rawValue] ?? 0) + quest.rate)
                    }
                    state.quests[i].damageDealt = min(9_007_199_254_740_991, (quest.damageDealt ?? 0) + quest.rate * targets.count)
                }
                for domain in Domain.allCases {
                    var reading = health.domains[domain.rawValue] ?? DomainReading()
                    reading.hp = max(DomainReading.floor, reading.hp - (damage[domain] ?? 0))
                    health.domains[domain.rawValue] = reading
                }
                health.at = millis(midnight)
                midnight = nextBoundary(midnight, hour: 0, calendar: calendar)
            } else {
                for domain in Domain.allCases {
                    var reading = health.domains[domain.rawValue] ?? DomainReading()
                    reading.restore(reading.healing)
                    health.domains[domain.rawValue] = reading
                }
                health.at = millis(morning)
                morning = nextBoundary(morning, hour: 7, calendar: calendar)
            }
        }
        state.domainHealth = health
    }
}

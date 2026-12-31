import Foundation

enum Rules {
    static func millis(_ date: Date = Date()) -> Double { date.timeIntervalSince1970 * 1000 }
    static func date(_ ms: Double) -> Date { Date(timeIntervalSince1970: ms / 1000) }
    /// A timestamp inside the range the save format accepts.
    static func plausible(_ ms: Double) -> Bool { (0..<253_402_300_800_000).contains(ms) }
    static func spell(minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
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
        guard state.questDomains.contains(domain) else { return nil }
        return state.quests.filter { quest in
            guard quest.active, !quest.noDamage, quest.rate > 0, let due = quest.due, due < now else { return false }
            return quest.damageTargets?.contains(domain) == true
        }.min { a, b in
            a.rate == b.rate ? (a.due ?? .distantFuture) < (b.due ?? .distantFuture) : a.rate > b.rate
        }
    }
    static func complete(_ id: String, in state: inout AppState, now: Date = Date(), calendar: Calendar = .current) {
        guard let qi = state.quests.firstIndex(where: { $0.id == id && $0.active && $0.ready }) else { return }
        let quest = state.quests[qi]
        guard quest.character != nil || quest.maintenance != nil || (quest.healingDomain != nil && quest.size != nil) else { return }
        var chest = state.chest
        guard let result = chest.open(quest.present.tier, fp: state.reading(.financial).hp, now: now, calendar: calendar) else { return }
        state.rewardChest = chest
        state.rewardTable = nil
        if quest.character != nil {
            state.quests[qi].character?.reward = result
        } else {
            state.quests[qi].bonusReward = result
        }
        if let job = state.quests[qi].maintenance {
            settleMaintenance(&state, now: now)
            if job.mode == .improve, let index = state.assets?.firstIndex(where: { $0.id == job.assetID }) {
                state.assets?[index].apply(job.cents, to: job.stat)
            }
        } else if let domain = quest.healingDomain, state.questDomains.contains(domain), let size = quest.size {
            var health = state.domainHealth ?? DomainHealth(at: millis(now))
            health.domains[domain.rawValue, default: DomainReading()].restore(size.healingHP)
            state.domainHealth = health
        }
        state.quests[qi].completedAt = millis(now)
    }
    static func advanceHealth(_ state: inout AppState, now: Date = Date(), calendar: Calendar = .current) {
        state.finances?.advance(to: now, calendar: calendar)
        for i in state.traits.indices { state.personalTraits?[i].advance(to: now, calendar: calendar) }
        state.generateCharacterQuests(now: now, calendar: calendar)
        generateMaintenance(&state, now: now, calendar: calendar)
        settleMaintenance(&state, now: now)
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
        while min(midnight, morning) <= now {
            if midnight < morning {
                var damage: [Domain: Int] = [:]
                for i in state.quests.indices {
                    let quest = state.quests[i]
                    guard quest.active, !quest.noDamage, quest.rate > 0, let due = quest.due, due < midnight else { continue }
                    let targets = (quest.damageTargets ?? []).filter(state.questDomains.contains)
                    guard !targets.isEmpty else { continue }
                    for target in targets {
                        damage[target] = min(100, (damage[target] ?? 0) + quest.rate)
                        state.quests[i].damageByDomain = state.quests[i].damageByDomain ?? [:]
                        state.quests[i].damageByDomain![target.rawValue] = min(9_007_199_254_740_991, (state.quests[i].damageByDomain![target.rawValue] ?? 0) + quest.rate)
                    }
                    state.quests[i].damageDealt = min(9_007_199_254_740_991, (quest.damageDealt ?? 0) + quest.rate * targets.count)
                }
                for domain in state.questDomains {
                    var reading = health.domains[domain.rawValue] ?? DomainReading()
                    reading.hp = max(DomainReading.floor, reading.hp - (damage[domain] ?? 0))
                    health.domains[domain.rawValue] = reading
                }
                health.at = millis(midnight)
                midnight = nextBoundary(midnight, hour: 0, calendar: calendar)
            } else {
                for domain in state.questDomains {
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

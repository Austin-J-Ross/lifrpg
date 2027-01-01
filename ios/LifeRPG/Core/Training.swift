import Foundation

struct PracticeSession: Codable, Identifiable {
    var id = UUID().uuidString
    let at: Double
    let hundredths: Int
    let reward: QuestReward
}

struct TrainingQuest: Codable, Identifiable {
    var id = UUID().uuidString
    var name: String
    let start: Int // Index of the first eligible session in the linked practice.
    var target: Int
    var estimate: QuestEstimate
    var overrideTier: PresentTier?
    var reward: QuestReward?
    var fetch: FetchList?
    var tier: PresentTier { overrideTier ?? estimate.suggested }
}

struct Practice: Codable, Identifiable {
    enum Frequency: String, Codable, CaseIterable {
        case daily = "Daily", weekdays = "Weekdays", three = "Mon, Wed, Fri", weekends = "Weekends", weekly = "Weekly"
    }

    var id = UUID().uuidString
    var name: String
    var classID: String
    var skillID: String
    var planned = 50
    var estimate = QuestEstimate.thirty
    var overrideTier: PresentTier?
    var frequency = Frequency.daily
    var weekday = Calendar.current.component(.weekday, from: Date())
    var archived = false
    var sessions: [PracticeSession] = []
    var goals: [TrainingQuest] = []

    var tier: PresentTier { overrideTier ?? estimate.suggested }
    var goal: TrainingQuest? { goals.last.flatMap { $0.reward == nil ? $0 : nil } }
    var total: Int { sessions.reduce(0) { $0 + $1.hundredths } }

    func counted(_ goal: TrainingQuest) -> ArraySlice<PracticeSession> {
        sessions.dropFirst(goal.start).prefix(goal.target)
    }

    func remaining(_ goal: TrainingQuest) -> Int {
        goal.target - counted(goal).count
    }

    // One recurring task per practice. Resolve dates in local calendar days so
    // the next occurrence survives DST, app restarts and time away.
    func nextOccurrence(after now: Date, calendar: Calendar = .current) -> Date? {
        guard !archived else { return nil }
        let start = calendar.startOfDay(for: now)
        for offset in 1...7 {
            if let day = calendar.date(byAdding: .day, value: offset, to: start),
               scheduled(day, calendar: calendar) { return day }
        }
        return nil
    }

    func scheduled(_ now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard !archived else { return false }
        if let last = sessions.last, calendar.isDate(Rules.date(last.at), inSameDayAs: now) { return false }
        let day = calendar.component(.weekday, from: now)
        switch frequency {
        case .daily: return true
        case .weekdays: return (2...6).contains(day)
        case .three: return [2, 4, 6].contains(day)
        case .weekends: return day == 1 || day == 7
        case .weekly: return day == weekday
        }
    }
}

struct PracticeProgress {
    static let thresholds = [0,20,80,140,210,300,420,580,800,1100,1500,2000,2650,3500,4600,6000,7700,9800,12500,15800,20000]
    let total: Int
    var level: Int { Self.thresholds.lastIndex { total >= $0 * 100 } ?? 0 }
    var next: Int? { level < 20 ? Self.thresholds[level + 1] : nil }
    var fraction: Double {
        guard let next else { return 1 }
        let base = Self.thresholds[level] * 100
        return Double(total - base) / Double(next * 100 - base)
    }
}

extension AppState {
    var practices: [Practice] {
        get { practiceLog ?? [] }
        set { practiceLog = newValue }
    }

    func practiceTotal(classID: String, skillID: String) -> Int {
        practices.filter { $0.classID == classID && $0.skillID == skillID }.reduce(0) { $0 + $1.total }
    }

    var trainingTasks: [String] {
        practices.filter { $0.scheduled() }.map(\.name)
    }

    // Both rolls and the session share one save. The second roll sees the first one's spending.
    mutating func logPractice(_ id: String, hundredths: Int, expectedCount: Int,
                              now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard (1...2400).contains(hundredths), let i = practices.firstIndex(where: { $0.id == id && !$0.archived }),
              practices[i].sessions.count == expectedCount else { return false }
        var practice = practices[i]
        guard let classIndex = classes.firstIndex(where: { $0.id == practice.classID }),
              classes[classIndex].skills.contains(where: { $0.id == practice.skillID }) else { return false }
        var ledger = chest
        let fp = reading(.financial).hp
        func roll(_ tier: PresentTier) -> QuestReward? {
            ledger.open(tier, fp: fp, now: now, calendar: calendar)
        }
        guard let reward = roll(practice.tier) else { return false }
        practice.sessions.append(PracticeSession(at: Rules.millis(now), hundredths: hundredths, reward: reward))
        if let goal = practice.goal, practice.sessions.count - goal.start == goal.target, goal.fetch?.ready != false {
            guard let prize = roll(goal.tier) else { return false }
            practice.goals[practice.goals.count - 1].reward = prize
        }
        // Four first skill levels fill the initial 500 class XP bar.
        // Count the combined hours of every practice linked to this skill.
        let previous = practiceTotal(classID: practice.classID, skillID: practice.skillID)
        let before = PracticeProgress(total: previous).level
        let after = PracticeProgress(total: previous + hundredths).level
        if after > before {
            let xp = ((before + 1)...after).reduce(0) { $0 + 125 * $1 }
            Rules.classProgress(&classes[classIndex], award: xp)
        }
        practices[i] = practice
        rewardChest = ledger
        rewardTable = nil
        return true
    }

    func validateTraining() throws {
        let invalid = SaveError.invalid("Invalid practice, training quest or session history.")
        var ids = Set<String>()
        func unique(_ id: String) -> Bool { !id.isEmpty && ids.insert(id).inserted }
        func valid(_ name: String) -> Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 90 }
        let categories = Set(rewardChest?.categories.map(\.id) ?? [])
        func saved(_ reward: QuestReward) -> Bool {
            reward.validExtras && reward.all.allSatisfy {
                valid($0.name) && categories.contains($0.categoryID ?? "") && (1...999_999_999_999).contains($0.amount ?? 0)
            }
        }
        for practice in practices {
            guard unique(practice.id), valid(practice.name), (1...2400).contains(practice.planned),
                  (1...7).contains(practice.weekday),
                  classes.first(where: { $0.id == practice.classID })?.skills.contains(where: { $0.id == practice.skillID }) == true
            else { throw invalid }
            for entry in practice.sessions {
                guard unique(entry.id), (1...2400).contains(entry.hundredths), saved(entry.reward),
                      (0..<253_402_300_800_000).contains(entry.at) else { throw invalid }
            }
            var end = 0
            for goal in practice.goals {
                guard unique(goal.id), valid(goal.name), goal.start >= end, goal.start <= practice.sessions.count,
                      (1...9999).contains(goal.target)
                else { throw invalid }
                end = goal.start + goal.target
                guard goal.fetch?.valid != false,
                      (goal.reward == nil ? (goal.fetch != nil || end > practice.sessions.count) : (end <= practice.sessions.count && goal.fetch?.ready != false)),
                      goal.reward != nil || goal.id == practice.goals.last?.id,
                      goal.reward.map(saved) ?? true else { throw invalid }
            }
        }
    }
}

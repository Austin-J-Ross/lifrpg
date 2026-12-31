import Foundation

enum CheckInSlot: String, Codable, CaseIterable, Identifiable {
    case morning, midday, night
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

/// One tap on the mood grid. Both axes run from 1 to 9.
struct CheckIn: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var at: Double
    var slot: CheckInSlot
    var feeling: Int // 1 is very upset, 9 is very happy.
    var alertness: Int // 1 is fighting sleep, 9 is fully alert.
    var sleepMinutes: Int?

    static let scale = 1...9
    static let longestSleep = 24 * 60
    // Points lost at each step from 1 to 9. Tiredness costs more than mood
    // because its effect on attention and working memory is larger. Feeling
    // better than neutral adds nothing. These values are a starting point.
    private static let tiredCost = [70, 55, 40, 25, 15, 8, 3, 0, 0]
    private static let upsetCost = [40, 28, 18, 8, 5, 0, 0, 0, 0]

    static func points(feeling: Int, alertness: Int) -> Int {
        max(DomainReading.floor, 100 - tiredCost[alertness - 1] - upsetCost[feeling - 1])
    }
    var points: Int { Self.points(feeling: feeling, alertness: alertness) }
    var mostlyTired: Bool { Self.tiredCost[alertness - 1] >= Self.upsetCost[feeling - 1] }

    static func describe(feeling: Int, alertness: Int) -> String {
        let moods = ["Very upset", "Upset", "Upset", "A little upset", "Neutral", "Fairly happy", "Happy", "Happy", "Very happy"]
        let energy = ["fighting sleep", "very sleepy", "sleepy", "a little tired", "neither tired nor alert",
                      "fairly alert", "alert", "very alert", "fully alert"]
        return moods[feeling - 1] + ", " + energy[alertness - 1]
    }
    var summary: String { Self.describe(feeling: feeling, alertness: alertness) }

    var valid: Bool {
        !id.isEmpty && (0..<253_402_300_800_000).contains(at) && Self.scale.contains(feeling)
            && Self.scale.contains(alertness) && sleepMinutes.map { (0...Self.longestSleep).contains($0) } ?? true
    }
}

enum MentalState: String {
    case clear = "Clear", strained = "Strained", depleted = "Depleted"
    static let healingThreshold = 60
    static let depletedThreshold = 30

    init(points: Int) {
        self = points > Self.healingThreshold ? .clear : points > Self.depletedThreshold ? .strained : .depleted
    }
    var advice: String {
        switch self {
        case .clear: "Good for big decisions and hard problems."
        case .strained: "Heal soon. Hold off on big decisions if you can."
        case .depleted: "Heal first. Leave big decisions for later."
        }
    }
}

struct CheckInReminders: Codable, Equatable {
    var enabled = true
    // Minutes after local midnight.
    var morning = 8 * 60, midday = 13 * 60, night = 21 * 60

    subscript(slot: CheckInSlot) -> Int {
        get {
            switch slot {
            case .morning: morning
            case .midday: midday
            case .night: night
            }
        }
        set {
            switch slot {
            case .morning: morning = newValue
            case .midday: midday = newValue
            case .night: night = newValue
            }
        }
    }
    var valid: Bool { CheckInSlot.allCases.allSatisfy { (0..<1440).contains(self[$0]) } }
}

struct CheckInLog: Codable, Equatable {
    var entries: [CheckIn] = []
    var reminders = CheckInReminders()
}

extension AppState {
    static let shortSleepMinutes = 6 * 60

    var checkInLog: CheckInLog {
        get { checkIns ?? CheckInLog() }
        set { checkIns = newValue }
    }
    var latestCheckIn: CheckIn? { checkIns?.entries.max { $0.at < $1.at } }
    /// From the first check-in on, MP comes only from the grid.
    var tracksMood: Bool { checkIns?.entries.isEmpty == false }
    /// The domains that quests, habits and daily healing can change.
    var questDomains: [Domain] { tracksMood ? [.physical] : Domain.taskDomains }

    func needsHealing(_ domain: Domain) -> Bool {
        if domain == .mental && tracksMood { return reading(.mental).hp <= MentalState.healingThreshold }
        return reading(domain).critical
    }

    mutating func recordCheckIn(_ entry: CheckIn) throws {
        guard entry.valid else { throw SaveError.invalid("Invalid check-in.") }
        checkInLog.entries.append(entry)
        // A new low reading should show the recovery card again.
        domainHealth?.domains[Domain.mental.rawValue]?.recoveryDismissed = nil
    }

    /// The part of the day for a check-in started without a reminder.
    func checkInSlot(at date: Date, calendar: Calendar = .current) -> CheckInSlot {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let times = checkInLog.reminders
        // Between midnight and 4 a.m. still counts as the night before.
        if minute < min(4 * 60, times.morning) || minute >= max(times.night, times.midday) { return .night }
        return minute >= times.midday ? .midday : .morning
    }

    func sleepRecorded(on date: Date, calendar: Calendar = .current) -> Bool {
        checkInLog.entries.contains { $0.sleepMinutes != nil && calendar.isDate(Rules.date($0.at), inSameDayAs: date) }
    }

    /// Average of the last seven recorded nights from the past two weeks.
    func averageSleep(at date: Date = Date()) -> Int? {
        let start = Rules.millis(date) - 14 * 86_400_000
        let nights = checkInLog.entries.filter { $0.at > start && $0.at <= Rules.millis(date) }
            .sorted { $0.at > $1.at }.compactMap(\.sleepMinutes).prefix(7)
        guard nights.count >= 3 else { return nil }
        return nights.reduce(0, +) / nights.count
    }

    func validateCheckIns() throws {
        guard let log = checkIns else { return }
        guard log.reminders.valid, log.entries.allSatisfy(\.valid),
              Set(log.entries.map(\.id)).count == log.entries.count else {
            throw SaveError.invalid("Invalid check-in data.")
        }
    }
}

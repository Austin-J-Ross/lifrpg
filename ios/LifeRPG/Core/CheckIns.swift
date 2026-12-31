import Foundation

/// Which reminder a check-in came from. There are three reminders a day, but
/// only two kinds of check-in: the morning one, which knows you just woke up,
/// and every other one.
enum CheckInSlot: String, Codable, CaseIterable, Identifiable {
    case morning, midday, night
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var kind: CheckInKind { self == .morning ? .morning : .anytime }
}

enum CheckInKind {
    case morning, anytime
    var title: String { self == .morning ? "Morning check-in" : "Check-in" }
}

/// One tap on the mood grid.
///
/// Mood is the part of MP you report. Sleepiness is no longer reported: the
/// model works it out from the sleep you have logged, so the alertness tap is
/// kept only to compare what you feel with what the model predicts.
struct CheckIn: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var at: Double
    var slot: CheckInSlot
    var feeling: Int // 1 is very upset, 9 is very happy.
    var alertness: Int // 1 is fighting sleep, 9 is fully alert.
    /// Minutes of sleep recorded by a morning check-in, kept for the history.
    var sleepMinutes: Int?

    static let scale = 1...9
    static let longestSleep = 24 * 60

    /// What mood does to MP, under the weights you set. Mood is a milder swing
    /// than sleep: feeling good gives a small bonus, feeling bad takes more.
    static func moodPoints(_ feeling: Int, _ weights: MoodWeights) -> Int {
        let step: Double
        switch feeling {
        case 5: step = 0
        case 6...9: step = Double(feeling - 5) / 4 * Double(weights.happy)
        case 3...4: step = Double(5 - feeling) / 2 * Double(weights.upset)
        default: step = Double(weights.upset) + Double(3 - feeling) / 2 * Double(weights.veryUpset - weights.upset)
        }
        return Int(step.rounded())
    }

    /// What how tired or alert you feel does to MP. Small either way: the model
    /// works your sleepiness out from your sleep, and this only corrects it.
    static func alertPoints(_ alertness: Int, _ weights: MoodWeights) -> Int {
        Int((Double(alertness - 5) / 4 * Double(weights.alert)).rounded())
    }

    /// The nine steps of the tired-to-alert axis read as MP, so what you report
    /// can be drawn against what the model says: 1 is 60 and 9 is 100.
    static func alertnessAsPoints(_ alertness: Int) -> Int { 60 + (alertness - 1) * 5 }
    static func pointsAsAlertness(_ points: Int) -> Int {
        min(9, max(1, Int(((Double(points) - 60) / 5).rounded()) + 1))
    }

    /// A time-only picker keeps whatever day it started on, so the day a
    /// bedtime lands on means nothing. Takes the clock time and returns the
    /// last time it struck before waking, whichever day the picker chose.
    static func before(_ waking: Date, _ bedtime: Date, calendar: Calendar = .current) -> Date {
        let time = calendar.dateComponents([.hour, .minute], from: bedtime)
        guard let onWakingDay = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0,
                                              second: 0, of: waking) else { return bedtime }
        if onWakingDay < waking { return onWakingDay }
        return calendar.date(byAdding: .day, value: -1, to: onWakingDay) ?? onWakingDay
    }

    static func describeMood(_ feeling: Int) -> String {
        ["Very upset", "Upset", "Upset", "A little upset", "Neutral",
         "Fairly happy", "Happy", "Happy", "Very happy"][feeling - 1]
    }
    static func describeAlertness(_ alertness: Int) -> String {
        ["fighting sleep", "very sleepy", "sleepy", "a little tired", "neither tired nor alert",
         "fairly alert", "alert", "very alert", "fully alert"][alertness - 1]
    }
    static func describe(feeling: Int, alertness: Int) -> String {
        describeMood(feeling) + ", " + describeAlertness(alertness)
    }
    var summary: String { Self.describe(feeling: feeling, alertness: alertness) }

    var valid: Bool {
        !id.isEmpty && Rules.plausible(at) && Self.scale.contains(feeling) && Self.scale.contains(alertness)
            && sleepMinutes.map { (0...Self.longestSleep).contains($0) } ?? true
    }
}

/// A stretch of sleep: a night from a morning check-in, or a nap.
struct SleepSession: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var start: Double
    var end: Double

    var minutes: Int { Int(((end - start) / 60_000).rounded()) }
    /// Short enough that the sleep research calls it a nap.
    var isNap: Bool { minutes <= Fatigue.longestNap }
    var valid: Bool {
        !id.isEmpty && Rules.plausible(start) && Rules.plausible(end)
            && end > start && minutes <= CheckIn.longestSleep
    }
}

/// One caffeinated drink. Amounts are the usual published figures.
struct CaffeineDose: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var at: Double
    var milligrams: Int
    var drink: String

    static let drinks: [(name: String, milligrams: Int)] = [
        ("Espresso", 64), ("Coffee", 95), ("Large coffee", 200),
        ("Black tea", 47), ("Green tea", 28), ("Energy drink", 80), ("Cola", 34),
    ]
    static let largest = 600
    var valid: Bool { !id.isEmpty && Rules.plausible(at) && (1...Self.largest).contains(milligrams) && drink.count <= 40 }
}

/// The published fatigue model behind MP.
///
/// SAFTE (Hursh and others, *Aviation, Space and Environmental Medicine* 2004)
/// carries a sleep reservoir. Being awake drains it at a fixed rate, sleep
/// refills it faster when the body clock favours sleep and when the debt is
/// large, and the score it reports is effectiveness on a 0 to 100 scale.
/// Caffeine is the dose-response model of Ramakrishnan and others (*Journal of
/// Sleep Research* 2014), which multiplies what is missing rather than adding
/// points back.
enum Fatigue {
    static let capacity = 2880.0 // Units of sleep the reservoir holds.
    static let drainPerMinute = 0.5
    static let sleepPropensity = 0.55 // How much the body clock speeds sleep up.
    static let debtFill = 0.002_656_4 // Extra fill per minute for each unit of debt.
    static let fastestFill = 4.4 // Units a minute.
    static let circadianWeight = 7.0 // a1: the clock's swing when rested.
    static let debtWeight = 5.0 // a2: how much debt widens that swing.
    static let peakHour = 18.0
    static let secondPeakOffset = 3.0
    static let inertiaMax = 5.0 // Grogginess, in points, at the moment of waking.
    static let inertiaRate = 0.04
    static let inertiaMinutes = 120.0
    /// Brooks and Lack (2006) found grogginess after a 30 minute nap but none
    /// after 10, so the model's grogginess is switched off below this.
    static let shortestGroggyNap = 25
    static let longestNap = 179
    static let stepMinutes = 5.0
    static let historyDays = 14
    /// What a night with nothing logged is assumed to be.
    static let assumedNight = 7 * 60 + 30

    // Caffeine, Study A of Ramakrishnan 2014. Dose is in grams.
    static let caffeineM = 9.86, caffeineK = 0.49, caffeineZ = 1.63
    static let caffeineHours = 24.0

    /// The 24 hour clock term plus the 12 hour one that makes the afternoon dip.
    static func circadian(_ hour: Double) -> Double {
        cos(2 * .pi * (hour - peakHour) / 24) + 0.5 * cos(4 * .pi * (hour - peakHour - secondPeakOffset) / 24)
    }

    /// The share of the shortfall that caffeine leaves behind. The published
    /// model has no absorption term, so a drink lands as soon as it is logged.
    static func caffeineFactor(hoursSince: Double, milligrams: Double) -> Double {
        guard hoursSince >= 0, hoursSince <= caffeineHours, milligrams > 0 else { return 1 }
        let grams = milligrams / 1000
        let scale = caffeineM * grams
        let rate = caffeineK * exp(-caffeineZ * grams)
        return 1 / (1 + scale * exp(-rate * hoursSince))
    }
}

/// Everything behind one MP number.
struct MentalReading {
    var points: Int
    /// Effectiveness from the reservoir alone.
    var rested: Double
    /// After caffeine.
    var alert: Double
    /// What the latest check-in's mood and reported alertness added or took away.
    var mood: Int
    var debtMinutes: Int
    var minutesAwake: Int
    var asleep: Bool
    var state: MentalState { MentalState(points: points) }

    var caffeineGain: Int { Int((alert - rested).rounded()) }
    var debtText: String { Rules.spell(minutes: debtMinutes) }
}

enum MentalState: String {
    case clear = "Clear", strained = "Strained", depleted = "Depleted"
    /// Williamson and Feyer (2000) found 17 to 19 hours awake performs like a
    /// blood alcohol of 0.05%, and longer like 0.1%. Run through SAFTE, those
    /// two points land on 80 and 70.
    static let healingThreshold = 80
    static let depletedThreshold = 70

    init(points: Int) {
        self = points >= Self.healingThreshold ? .clear : points >= Self.depletedThreshold ? .strained : .depleted
    }
    var advice: String {
        switch self {
        case .clear: "A good stretch for hard problems."
        case .strained: "Roughly a drink or two, going by the research."
        case .depleted: "A long way down. Sleep is what fixes this."
        }
    }
    var reason: String {
        switch self {
        case .clear: "Rested"
        case .strained: "About 17 hours awake"
        case .depleted: "About 19 hours awake"
        }
    }
}

/// How far mood can move MP. Adjustable on the check-in settings screen.
struct MoodWeights: Codable, Equatable {
    /// Points at very happy.
    var happy = 2
    /// Points at upset.
    var upset = -5
    /// Points at very upset.
    var veryUpset = -10
    /// Points at fully alert, and the same taken off at fighting sleep.
    var alert = 2

    static let range = -40...20
    enum CodingKeys: String, CodingKey { case happy, upset, veryUpset, alert }

    init(happy: Int = 2, upset: Int = -5, veryUpset: Int = -10, alert: Int = 2) {
        self.happy = happy
        self.upset = upset
        self.veryUpset = veryUpset
        self.alert = alert
    }

    /// A save written before a field existed keeps its default rather than
    /// failing to load.
    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        happy = try fields.decodeIfPresent(Int.self, forKey: .happy) ?? 2
        upset = try fields.decodeIfPresent(Int.self, forKey: .upset) ?? -5
        veryUpset = try fields.decodeIfPresent(Int.self, forKey: .veryUpset) ?? -10
        alert = try fields.decodeIfPresent(Int.self, forKey: .alert) ?? 2
    }
    var valid: Bool {
        Self.range.contains(happy) && Self.range.contains(upset) && Self.range.contains(veryUpset)
            && (0...Self.range.upperBound).contains(alert)
            && happy >= 0 && upset <= 0 && veryUpset <= upset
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
    var sleep: [SleepSession] = []
    var caffeine: [CaffeineDose] = []
    /// Start of each day you reported not sleeping, so the model doesn't
    /// assume a night for it.
    var awake: [Double] = []
    /// Start of each day whose night you were asked about and didn't know, so
    /// you aren't asked again.
    var unknown: [Double] = []
    var reminders = CheckInReminders()
    var mood = MoodWeights()

    enum CodingKeys: String, CodingKey { case entries, sleep, caffeine, awake, unknown, reminders, mood }

    init() {}

    /// Older saves have only the entries and the reminders.
    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        entries = try fields.decodeIfPresent([CheckIn].self, forKey: .entries) ?? []
        sleep = try fields.decodeIfPresent([SleepSession].self, forKey: .sleep) ?? []
        caffeine = try fields.decodeIfPresent([CaffeineDose].self, forKey: .caffeine) ?? []
        awake = try fields.decodeIfPresent([Double].self, forKey: .awake) ?? []
        unknown = try fields.decodeIfPresent([Double].self, forKey: .unknown) ?? []
        reminders = try fields.decodeIfPresent(CheckInReminders.self, forKey: .reminders) ?? CheckInReminders()
        mood = try fields.decodeIfPresent(MoodWeights.self, forKey: .mood) ?? MoodWeights()
    }
}

extension AppState {
    static let shortSleepMinutes = 6 * 60

    var checkInLog: CheckInLog {
        get { checkIns ?? CheckInLog() }
        set { checkIns = newValue }
    }
    var latestCheckIn: CheckIn? { checkIns?.entries.max { $0.at < $1.at } }
    /// From the first check-in or night on, MP comes from the model.
    var tracksMental: Bool { !(checkIns?.entries.isEmpty ?? true) || !(checkIns?.sleep.isEmpty ?? true) }
    /// The domains that quests, habits and daily healing can change.
    var questDomains: [Domain] { Domain.taskDomains.filter { $0 == .mental ? !tracksMental : !tracksPhysical } }

    func needsHealing(_ domain: Domain) -> Bool {
        if domain == .mental && tracksMental { return reading(.mental).hp < MentalState.healingThreshold }
        if domain == .physical && tracksPhysical { return physicalReading().state == .rundown }
        return reading(domain).critical
    }

    // MARK: - The model

    /// Sleep the model will use, with a plain night assumed for any night that
    /// has nothing logged. Without that, unlogged days would read as weeks awake.
    func sleepForModel(at date: Date, calendar: Calendar) -> [(start: Double, end: Double)] {
        let now = Rules.millis(date)
        let from = now - Double(Fatigue.historyDays) * 86_400_000
        var spans = checkInLog.sleep.filter { $0.end > from && $0.start < now }
            .map { (start: max($0.start, from), end: $0.end) }
        let logged = checkInLog.sleep.filter { !$0.isNap }
        let wakeMinute = checkInLog.reminders.morning
        let assumed = Double(averageSleep(at: date) ?? Fatigue.assumedNight)
        for day in 0...Fatigue.historyDays {
            guard let midnight = calendar.date(byAdding: .day, value: -day, to: calendar.startOfDay(for: date)) else { continue }
            let wake = Rules.millis(midnight) + Double(wakeMinute) * 60_000
            let start = wake - assumed * 60_000
            guard start < now else { continue }
            guard start > from - assumed * 60_000 else { continue }
            // A night you recorded replaces the assumed one. A nap does not:
            // it only shortens it, so that a morning nap can't erase the night.
            if logged.contains(where: { $0.start < wake && $0.end > start }) { continue }
            if checkInLog.awake.contains(where: { calendar.isDate(Rules.date($0), inSameDayAs: midnight) }) { continue }
            // Before your usual wake time, the night is assumed to be running.
            var end = wake
            for nap in spans where nap.start < end && nap.end > start { end = min(end, nap.start) }
            guard end > max(start, from) else { continue }
            spans.append((start: max(start, from), end: end))
        }
        return spans.sorted { $0.start < $1.start }
    }

    /// Runs the reservoir forward over the window and reports where it lands.
    func mentalReading(at date: Date = Date(), calendar: Calendar = .current) -> MentalReading {
        let now = Rules.millis(date)
        let from = now - Double(Fatigue.historyDays) * 86_400_000
        let spans = sleepForModel(at: date, calendar: calendar)
        let offset = Double(calendar.timeZone.secondsFromGMT(for: date))

        var reservoir = Fatigue.capacity
        var index = 0
        var minutesAsleep = 0.0, minutesAwake = 0.0, lastSleepMinutes = 0.0
        var asleep = false
        var moment = from
        while moment < now {
            let step = min(Fatigue.stepMinutes, (now - moment) / 60_000)
            // Does this step fall inside a sleep span?
            while index < spans.count, spans[index].end <= moment { index += 1 }
            let sleeping = index < spans.count && spans[index].start <= moment
            let hour = ((moment + offset * 1000) / 3_600_000).truncatingRemainder(dividingBy: 24)
            if sleeping {
                if !asleep { minutesAsleep = 0 }
                let clock = Fatigue.sleepPropensity * -Fatigue.circadian(hour)
                let fill = min(Fatigue.fastestFill, clock + Fatigue.debtFill * (Fatigue.capacity - reservoir))
                reservoir = min(Fatigue.capacity, reservoir + max(0, fill) * step)
                minutesAsleep += step
                minutesAwake = 0
            } else {
                if asleep { lastSleepMinutes = minutesAsleep; minutesAwake = 0 }
                reservoir = max(0, reservoir - Fatigue.drainPerMinute * step)
                minutesAwake += step
            }
            asleep = sleeping
            moment += max(step, 0.001) * 60_000
        }
        // Take the state at exactly the moment asked for, not at the last step.
        asleep = spans.contains { $0.start <= now && $0.end > now }
        if asleep {
            lastSleepMinutes = minutesAsleep
            minutesAwake = 0
        } else if let ended = spans.filter({ $0.end <= now }).max(by: { $0.end < $1.end }) {
            lastSleepMinutes = (ended.end - ended.start) / 60_000
            minutesAwake = (now - ended.end) / 60_000
        }

        let hour = ((now + offset * 1000) / 3_600_000).truncatingRemainder(dividingBy: 24)
        let debt = Fatigue.capacity - reservoir
        var score = 100 * reservoir / Fatigue.capacity
            + Fatigue.circadian(hour) * (Fatigue.circadianWeight + Fatigue.debtWeight * debt / Fatigue.capacity)
        // Grogginess after waking, skipped for a nap short enough to avoid it.
        if !asleep, minutesAwake < Fatigue.inertiaMinutes, lastSleepMinutes > 0,
           Int(lastSleepMinutes) >= Fatigue.shortestGroggyNap {
            score -= Fatigue.inertiaMax * exp(-Fatigue.inertiaRate * minutesAwake)
        }
        let rested = min(100, max(0, score))

        var alert = rested
        for dose in checkInLog.caffeine where dose.at <= now && dose.at > now - Fatigue.caffeineHours * 3_600_000 {
            let factor = Fatigue.caffeineFactor(hoursSince: (now - dose.at) / 3_600_000,
                                                milligrams: Double(dose.milligrams))
            alert = 100 - (100 - alert) * factor
        }

        // Mood resets through the day, so only a recent check-in counts.
        let recent = checkInLog.entries.filter { $0.at <= now && $0.at > now - 12 * 3_600_000 }
            .max { $0.at < $1.at }
        let mood = recent.map {
            CheckIn.moodPoints($0.feeling, checkInLog.mood) + CheckIn.alertPoints($0.alertness, checkInLog.mood)
        } ?? 0
        let points = min(100, max(DomainReading.floor, Int(alert.rounded()) + mood))
        return MentalReading(points: points, rested: rested, alert: alert, mood: mood,
                             // A reservoir unit is about a minute of sleep.
                             debtMinutes: Int(debt.rounded()),
                             minutesAwake: Int(minutesAwake), asleep: asleep)
    }

    // MARK: - Recording

    mutating func recordCheckIn(_ entry: CheckIn) throws {
        guard entry.valid else { throw SaveError.invalid("Invalid check-in.") }
        checkInLog.entries.append(entry)
        // A new low reading should show the recovery card again.
        domainHealth?.domains[Domain.mental.rawValue]?.recoveryDismissed = nil
    }

    mutating func recordSleep(_ session: SleepSession) throws {
        guard session.valid else { throw SaveError.invalid("Invalid sleep.") }
        guard !checkInLog.sleep.contains(where: { $0.start < session.end && $0.end > session.start }) else {
            throw SaveError.invalid("That overlaps sleep you already recorded.")
        }
        checkInLog.sleep.append(session)
        domainHealth?.domains[Domain.mental.rawValue]?.recoveryDismissed = nil
    }

    /// Clears whatever is recorded for the night that ended on `morning`, so
    /// an answer given before can be corrected.
    mutating func forgetNight(_ morning: Date, calendar: Calendar = .current) {
        checkInLog.sleep.removeAll { !$0.isNap && calendar.isDate(Rules.date($0.end), inSameDayAs: morning) }
        checkInLog.awake.removeAll { calendar.isDate(Rules.date($0), inSameDayAs: morning) }
        checkInLog.unknown.removeAll { calendar.isDate(Rules.date($0), inSameDayAs: morning) }
    }

    /// Logging a night again corrects it.
    mutating func replaceNight(_ session: SleepSession, calendar: Calendar = .current) throws {
        guard session.valid, !session.isNap else { throw SaveError.invalid("Invalid sleep.") }
        forgetNight(Rules.date(session.end), calendar: calendar)
        try recordSleep(session)
    }

    /// Records that you were asked about last night and didn't know, so the
    /// morning check-in stops asking and the model keeps its assumption.
    mutating func recordUnknownSleep(on date: Date = Date(), calendar: Calendar = .current) {
        let day = Rules.millis(calendar.startOfDay(for: date))
        guard !checkInLog.unknown.contains(day) else { return }
        checkInLog.unknown.append(day)
    }

    /// Records that you did not sleep last night.
    mutating func recordNoSleep(on date: Date = Date(), calendar: Calendar = .current) {
        let day = Rules.millis(calendar.startOfDay(for: date))
        guard !checkInLog.awake.contains(day) else { return }
        checkInLog.awake.append(day)
        domainHealth?.domains[Domain.mental.rawValue]?.recoveryDismissed = nil
    }

    mutating func recordCaffeine(_ dose: CaffeineDose) throws {
        guard dose.valid else { throw SaveError.invalid("Invalid drink.") }
        checkInLog.caffeine.append(dose)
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
        checkInLog.sleep.contains { calendar.isDate(Rules.date($0.end), inSameDayAs: date) && !$0.isNap }
            || checkInLog.awake.contains { calendar.isDate(Rules.date($0), inSameDayAs: date) }
            || checkInLog.unknown.contains { calendar.isDate(Rules.date($0), inSameDayAs: date) }
    }

    /// Average of the last seven recorded nights from the past two weeks.
    func averageSleep(at date: Date = Date()) -> Int? {
        let now = Rules.millis(date)
        let nights = checkInLog.sleep.filter { $0.end > now - 14 * 86_400_000 && $0.end <= now && !$0.isNap }
            .sorted { $0.end > $1.end }.prefix(7).map(\.minutes)
        guard nights.count >= 3 else { return nil }
        return nights.reduce(0, +) / nights.count
    }

    func napsToday(at date: Date = Date(), calendar: Calendar = .current) -> [SleepSession] {
        checkInLog.sleep.filter { $0.isNap && calendar.isDate(Rules.date($0.end), inSameDayAs: date) }
            .sorted { $0.start > $1.start }
    }

    func caffeineToday(at date: Date = Date(), calendar: Calendar = .current) -> [CaffeineDose] {
        checkInLog.caffeine.filter { calendar.isDate(Rules.date($0.at), inSameDayAs: date) }
            .sorted { $0.at > $1.at }
    }

    /// MP across one day, sampled every half hour and stopping at the present.
    func mentalCurve(for day: Date, calendar: Calendar = .current) -> [(at: Date, points: Int)] {
        let start = calendar.startOfDay(for: day)
        let now = Date()
        var points: [(at: Date, points: Int)] = []
        for half in 0...48 {
            guard let moment = calendar.date(byAdding: .minute, value: half * 30, to: start), moment <= now else { break }
            points.append((at: moment, points: mentalReading(at: moment, calendar: calendar).points))
        }
        // Today ends at the present, not at the last half hour gone by.
        if let last = points.last, last.at < now, now < start.addingTimeInterval(86_400) {
            points.append((at: now, points: mentalReading(at: now, calendar: calendar).points))
        }
        return points
    }

    /// What caffeine is adding to MP through a day, at the same half hours as
    /// the MP curve, with the drinks that caused it.
    func caffeineCurve(for day: Date, calendar: Calendar = .current) -> [(at: Date, gain: Int)] {
        let start = calendar.startOfDay(for: day)
        let now = Date()
        var points: [(at: Date, gain: Int)] = []
        for half in 0...48 {
            guard let moment = calendar.date(byAdding: .minute, value: half * 30, to: start), moment <= now else { break }
            points.append((at: moment, gain: mentalReading(at: moment, calendar: calendar).caffeineGain))
        }
        if let last = points.last, last.at < now, now < start.addingTimeInterval(86_400) {
            points.append((at: now, gain: mentalReading(at: now, calendar: calendar).caffeineGain))
        }
        return points
    }

    /// The drinks logged on one day, earliest first.
    func caffeine(on day: Date, calendar: Calendar = .current) -> [CaffeineDose] {
        checkInLog.caffeine.filter { calendar.isDate(Rules.date($0.at), inSameDayAs: day) }
            .sorted { $0.at < $1.at }
    }

    /// Sleep for each of the last `days` nights, with the night counted as the
    /// sleep that ended on that day. `logged` is false where nothing was
    /// recorded and the model assumed a plain night.
    func sleepByNight(days: Int = 14, to date: Date = Date(), calendar: Calendar = .current)
        -> [(day: Date, minutes: Int, logged: Bool)] {
        let today = calendar.startOfDay(for: date)
        let assumed = averageSleep(at: date) ?? Fatigue.assumedNight
        return (0..<days).reversed().compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { return nil }
            let night = checkInLog.sleep.filter { !$0.isNap && calendar.isDate(Rules.date($0.end), inSameDayAs: day) }
            if checkInLog.awake.contains(where: { calendar.isDate(Rules.date($0), inSameDayAs: day) }) {
                return (day: day, minutes: 0, logged: true)
            }
            if night.isEmpty {
                // Today's night is only assumed once the morning has passed.
                let wake = Rules.millis(day) + Double(checkInLog.reminders.morning) * 60_000
                return (day: day, minutes: wake <= Rules.millis(date) ? assumed : 0, logged: false)
            }
            return (day: day, minutes: night.reduce(0) { $0 + $1.minutes }, logged: true)
        }
    }

    /// MP at noon on each of the last 28 days since the first entry, and now
    /// for today.
    func mentalByDay(at date: Date = Date(), calendar: Calendar = .current) -> [(day: Date, points: Int)] {
        let log = checkInLog
        guard let started = (log.entries.map(\.at) + log.sleep.map(\.end)).min() else { return [] }
        let today = calendar.startOfDay(for: date)
        return (0..<Fitness.days).reversed().compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today),
                  let next = calendar.date(byAdding: .day, value: 1, to: day), Rules.millis(next) > started,
                  let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) else { return nil }
            return (day: day, points: mentalReading(at: back == 0 ? date : noon, calendar: calendar).points)
        }
    }
    func checkIns(on day: Date, calendar: Calendar = .current) -> [CheckIn] {
        checkInLog.entries.filter { calendar.isDate(Rules.date($0.at), inSameDayAs: day) }.sorted { $0.at < $1.at }
    }
    /// Sleep counts for the day it ended on.
    func sleep(on day: Date, calendar: Calendar = .current) -> [SleepSession] {
        checkInLog.sleep.filter { calendar.isDate(Rules.date($0.end), inSameDayAs: day) }.sorted { $0.end < $1.end }
    }

    /// What you reported against what the model said at that moment, for the
    /// graph. The model's figure leaves out what the check-in itself adds, so
    /// the two are independent.
    func reportedAgainstModel(for day: Date? = nil, calendar: Calendar = .current)
        -> [(at: Date, reported: Int, modelled: Int)] {
        checkInLog.entries
            .filter { entry in
                guard let day else { return true }
                return calendar.isDate(Rules.date(entry.at), inSameDayAs: day)
            }
            .sorted { $0.at < $1.at }
            .map { entry in
                let moment = Rules.date(entry.at)
                return (at: moment,
                        reported: CheckIn.alertnessAsPoints(entry.alertness),
                        modelled: Int(mentalReading(at: moment, calendar: calendar).alert.rounded()))
            }
    }

    /// How far what you feel sits from what the model says, over the window.
    /// A large gap means the model has you wrong, or that you have stopped
    /// noticing: under a run of short nights, self-report flattens out while
    /// performance keeps falling.
    func modelGap(at date: Date = Date(), calendar: Calendar = .current) -> (gap: Int, count: Int)? {
        let from = Rules.millis(date) - Double(Fatigue.historyDays) * 86_400_000
        let recent = checkInLog.entries.filter { $0.at > from && $0.at <= Rules.millis(date) }
        guard recent.count >= 3 else { return nil }
        let gaps = recent.map { entry -> Int in
            let moment = Rules.date(entry.at)
            return CheckIn.alertnessAsPoints(entry.alertness)
                - Int(mentalReading(at: moment, calendar: calendar).alert.rounded())
        }
        return (gap: gaps.reduce(0, +) / gaps.count, count: gaps.count)
    }

    func validateCheckIns() throws {
        guard let log = checkIns else { return }
        let ids = log.entries.map(\.id) + log.sleep.map(\.id) + log.caffeine.map(\.id)
        guard log.reminders.valid, log.mood.valid, log.awake.allSatisfy(Rules.plausible), log.unknown.allSatisfy(Rules.plausible), log.entries.allSatisfy(\.valid), log.sleep.allSatisfy(\.valid),
              log.caffeine.allSatisfy(\.valid), Set(ids).count == ids.count else {
            throw SaveError.invalid("Invalid check-in data.")
        }
    }
}

import Foundation

/// What a quest takes from the monthly allowance when it's late, in cents.
struct FinancialDamage: Codable, Equatable {
    var cents = 2_500
    /// Every day late, instead of only the first.
    var daily = false

    var valid: Bool { (1...MonthlyFinances.limit).contains(cents) }
}

/// One change to a month's spending: a purchase, what a late quest took, or a corrected total.
struct Expense: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    let at: Double
    /// Below zero only when a correction lowers the total.
    let cents: Int
    /// The late quest that took it.
    var quest: String?
    var correction: Bool?

    var purchase: Bool { quest == nil && correction != true }
    var valid: Bool {
        !id.isEmpty && Rules.plausible(at) && cents != 0 && abs(cents) <= MonthlyFinances.limit &&
            (cents > 0 || correction == true) && (quest.map { (1...90).contains($0.count) } ?? true)
    }
}

/// How a finished month ended.
struct MonthResult: Codable, Equatable {
    let month: Int
    let spent: Int
    let available: Int
    let fp: Int
}

/// Monetary fields are USD cents.
struct MonthlyFinances: Codable, Equatable {
    static let limit = 999_999_999_999
    struct Settings: Codable, Equatable {
        var allowance: Int
        var buffer: Int
        var luxury: Int

        var available: Int { allowance - luxury }
        var valid: Bool {
            (0...limit).contains(allowance) && (1...limit).contains(buffer) && (0...allowance).contains(luxury)
        }
    }

    var settings: Settings
    private(set) var month: Int
    private(set) var openingFP: Double
    private(set) var spent = 0
    /// The part of this month's spending that late quests took.
    private(set) var lateQuests: Int?
    /// Missing in saves from before 1.8, which kept only the total.
    private(set) var expenses: [Expense]?
    private(set) var months: [MonthResult]?

    /// Finished months to keep.
    static let history = 120

    init(settings: Settings, fp: Int, now: Date = Date(), calendar: Calendar = .current) {
        self.settings = settings
        openingFP = Double(fp)
        month = Self.monthIndex(now, calendar)
    }

    static func monthIndex(_ date: Date, _ calendar: Calendar) -> Int {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone
        return local.component(.year, from: date) * 12 + local.component(.month, from: date) - 1
    }

    var valid: Bool {
        settings.valid && (12..<120_000).contains(month) &&
            (0...100).contains(openingFP) && (0...Self.limit).contains(spent) &&
            (0...spent).contains(lateQuests ?? 0) && validHistory
    }
    private var validHistory: Bool {
        let expenses = expenses ?? [], months = months ?? []
        return expenses.allSatisfy(\.valid) && Set(expenses.map(\.id)).count == expenses.count &&
            months.allSatisfy { (12..<month).contains($0.month) && (0...Self.limit).contains($0.spent)
                && (0...Self.limit).contains($0.available) && (0...100).contains($0.fp) } &&
            zip(months, months.dropFirst()).allSatisfy { $0.month < $1.month }
    }

    var remaining: Int { settings.available - spent }

    func points(_ cents: Int) -> Double {
        Double(cents) * 50 / Double(settings.buffer)
    }

    // Recompute from the opening balance so rounding and corrections never stack.
    private var currentFP: Double { max(0, openingFP + points(min(0, remaining))) }
    var fp: Int { Int(currentFP.rounded()) }
    /// What the money left would restore on the first.
    var healing: Int { Int(min(100, currentFP + points(max(0, remaining))).rounded()) - fp }

    /// The same month under another plan or with one more purchase, to show before saving.
    func with(_ settings: Settings) -> Self { var next = self; next.settings = settings; return next }
    func spending(_ amount: Int) -> Self { var next = self; next.spent = min(Self.limit, max(0, next.spent + amount)); return next }

    mutating func advance(to now: Date, calendar: Calendar = .current) {
        let next = Self.monthIndex(now, calendar)
        guard next > month else { return }
        // The deficit is already reflected in currentFP. Only completed months earn recovery.
        let skipped = next - month - 1
        var results = months ?? []
        results.append(MonthResult(month: month, spent: spent, available: settings.available, fp: fp))
        let closing = min(100, currentFP + points(max(0, remaining)))
        // Months the app was never opened in count as unspent.
        for n in max(0, skipped - Self.history)..<max(0, skipped) {
            let start = min(100, closing + Double(n) * points(settings.available))
            results.append(MonthResult(month: month + n + 1, spent: 0, available: settings.available, fp: Int(start.rounded())))
        }
        months = Array(results.suffix(Self.history))
        openingFP = min(100, closing + Double(skipped) * points(settings.available))
        month = next
        spent = 0
        lateQuests = nil
    }

    mutating func record(_ amount: Int, at now: Date = Date()) throws { try add(amount, at: now, quest: nil) }

    private mutating func add(_ amount: Int, at now: Date, quest: String?) throws {
        guard amount > 0, amount <= Self.limit - spent else {
            throw SaveError.invalid("Enter a positive expense within the monthly limit.")
        }
        spent += amount
        expenses = (expenses ?? []) + [Expense(at: Rules.millis(now), cents: amount, quest: quest)]
    }

    mutating func correctTotal(_ amount: Int, at now: Date = Date()) throws {
        guard (0...Self.limit).contains(amount) else { throw SaveError.invalid("Invalid spending total.") }
        if amount != spent {
            expenses = (expenses ?? []) + [Expense(at: Rules.millis(now), cents: amount - spent, correction: true)]
        }
        spent = amount
        lateQuests = lateQuests.map { min($0, amount) }
    }

    /// Whether a logged purchase can still be removed. Finished months are settled.
    func removable(_ expense: Expense, calendar: Calendar = .current) -> Bool {
        expense.purchase && Self.monthIndex(Rules.date(expense.at), calendar) == month
    }

    mutating func remove(_ id: String, calendar: Calendar = .current) {
        guard let index = expenses?.firstIndex(where: { $0.id == id }), let expense = expenses?[index],
              removable(expense, calendar: calendar) else { return }
        expenses?.remove(at: index)
        spent = max(0, spent - expense.cents)
        lateQuests = lateQuests.map { min($0, spent) }
    }

    /// Takes a late quest's damage. False when the month can't hold any more.
    mutating func take(_ damage: FinancialDamage, for quest: String, at midnight: Date) -> Bool {
        guard (try? add(damage.cents, at: midnight, quest: quest)) != nil else { return false }
        lateQuests = (lateQuests ?? 0) + damage.cents
        return true
    }

    func expenses(on day: Date, calendar: Calendar = .current) -> [Expense] {
        (expenses ?? []).filter { calendar.isDate(Rules.date($0.at), inSameDayAs: day) }.sorted { $0.at > $1.at }
    }
    /// What each late quest took this month, most first.
    func lateThisMonth(calendar: Calendar = .current) -> [LateQuest] {
        let taken = (expenses ?? []).filter { $0.quest != nil && Self.monthIndex(Rules.date($0.at), calendar) == month }
        return Dictionary(grouping: taken) { $0.quest ?? "" }
            .map { LateQuest(title: $0.key, times: $0.value.count, cents: $0.value.reduce(0) { $0 + $1.cents }) }
            .sorted { ($1.cents, $0.title) < ($0.cents, $1.title) }
    }
}

struct LateQuest: Equatable, Identifiable {
    let title: String
    let times: Int
    let cents: Int
    var id: String { title }
}

extension AppState {
    /// Charges quests that are late at this midnight, to the month it opens.
    /// Without an allowance nothing is taken, and one-off damage waits for one.
    mutating func chargeLateQuests(at midnight: Date, calendar: Calendar) {
        guard var plan = finances else { return }
        plan.advance(to: midnight, calendar: calendar)
        for i in quests.indices {
            guard quests[i].active, let due = quests[i].due, due < midnight,
                  let task = quests[i].character, let damage = task.options.damage,
                  damage.daily || task.charged == nil,
                  plan.take(damage, for: quests[i].title, at: midnight) else { continue }
            quests[i].character?.charged = min(MonthlyFinances.limit, (task.charged ?? 0) + damage.cents)
        }
        finances = plan
    }
}

extension RPGStore {
    /// Both Shortcuts and manual entry use the same serialized store mutation.
    func recordExpense(cents amount: Int) throws {
        guard state.finances != nil else {
            throw SaveError.invalid("Set up your allowance under Financial in LifeRPG first.")
        }
        guard try change({ try $0.finances?.record(amount) }) else {
            throw SaveError.invalid("LifeRPG could not save the expense.")
        }
    }
}

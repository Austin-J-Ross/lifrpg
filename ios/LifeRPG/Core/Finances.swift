import Foundation

/// What a quest takes from the monthly allowance when it's late, in cents.
struct FinancialDamage: Codable, Equatable {
    var cents = 2_500
    /// Every day late, instead of only the first.
    var daily = false

    var valid: Bool { (1...MonthlyFinances.limit).contains(cents) }
}

/// Monetary fields are USD cents. Only the current month's total is retained.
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

    init(settings: Settings, fp: Int, now: Date = Date(), calendar: Calendar = .current) {
        self.settings = settings
        openingFP = Double(fp)
        month = Self.monthIndex(now, calendar)
    }

    private static func monthIndex(_ date: Date, _ calendar: Calendar) -> Int {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone
        return local.component(.year, from: date) * 12 + local.component(.month, from: date) - 1
    }

    var valid: Bool {
        settings.valid && (12..<120_000).contains(month) &&
            (0...100).contains(openingFP) && (0...Self.limit).contains(spent) &&
            (0...spent).contains(lateQuests ?? 0)
    }

    var remaining: Int { settings.available - spent }

    private func points(_ cents: Int) -> Double {
        Double(cents) * 50 / Double(settings.buffer)
    }

    // Recompute from the opening balance so rounding and corrections never stack.
    private var currentFP: Double { max(0, openingFP + points(min(0, remaining))) }
    var fp: Int { Int(currentFP.rounded()) }

    mutating func advance(to now: Date, calendar: Calendar = .current) {
        let next = Self.monthIndex(now, calendar)
        guard next > month else { return }
        // The deficit is already reflected in currentFP. Only completed months earn recovery.
        let skipped = next - month - 1
        openingFP = min(100, currentFP + points(max(0, remaining)) + Double(skipped) * points(settings.available))
        month = next
        spent = 0
        lateQuests = nil
    }

    mutating func record(_ amount: Int) throws {
        guard amount > 0, amount <= Self.limit - spent else {
            throw SaveError.invalid("Enter a positive expense within the monthly limit.")
        }
        spent += amount
    }

    mutating func correctTotal(_ amount: Int) throws {
        guard (0...Self.limit).contains(amount) else { throw SaveError.invalid("Invalid spending total.") }
        spent = amount
        lateQuests = lateQuests.map { min($0, amount) }
    }

    /// Takes a late quest's damage. False when the month can't hold any more.
    mutating func take(_ damage: FinancialDamage) -> Bool {
        guard (try? record(damage.cents)) != nil else { return false }
        lateQuests = (lateQuests ?? 0) + damage.cents
        return true
    }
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
                  damage.daily || task.charged == nil, plan.take(damage) else { continue }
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

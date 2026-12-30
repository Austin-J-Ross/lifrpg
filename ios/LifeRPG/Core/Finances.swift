import Foundation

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
            (0...100).contains(openingFP) && (0...Self.limit).contains(spent)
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

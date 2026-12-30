import Foundation

struct ClassReading: Identifiable, Codable {
    var id = UUID().uuidString
    var at: Double
    var value: Double
}

struct ClassMetric: Identifiable, Codable {
    var id = UUID().uuidString
    var name: String
    var unit: String
    var readings: [ClassReading] = []

    var latest: ClassReading? { readings.max { $0.at < $1.at } }
    var valid: Bool {
        [name, unit].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            && name.count <= 50 && unit.count <= 24
    }
}

extension CharacterClass {
    var metrics: [ClassMetric] {
        get { measurements ?? [] }
        set { measurements = newValue }
    }
    var latestMetric: ClassMetric? {
        metrics.max { ($0.latest?.at ?? -1) < ($1.latest?.at ?? -1) }
    }

    func validateMeasurements() throws {
        var ids = Set<String>(), names = Set<String>()
        let invalid = SaveError.invalid("Invalid class measurement or history.")
        for metric in metrics {
            guard metric.valid, !metric.id.isEmpty, ids.insert(metric.id).inserted,
                  names.insert(metric.name.lowercased()).inserted else { throw invalid }
            for reading in metric.readings {
                guard !reading.id.isEmpty, ids.insert(reading.id).inserted,
                      (0..<253_402_300_800_000).contains(reading.at),
                      reading.value.isFinite, abs(reading.value) <= 1e15 else { throw invalid }
            }
        }
    }
}

// A reading is tied to time, so recording it later still places it at the
// correct practice total. Pausing a practice does not erase its sessions.
struct ClassProgress {
    struct Point: Identifiable {
        let date: Date
        let total: Int
        var id: Date { date }
    }

    let sessions: [PracticeSession]
    private let totals: [Int]
    let days: [Point]
    var total: Int { totals.last ?? 0 }

    init(classID: String, practices: [Practice], calendar: Calendar = .current) {
        let ordered = practices.filter { $0.classID == classID }.flatMap(\.sessions).sorted { $0.at < $1.at }
        var running = 0, sums = [Int](), points = [Point]()
        for session in ordered {
            running += session.hundredths
            sums.append(running)
            let day = calendar.startOfDay(for: Rules.date(session.at))
            if points.last?.date == day { points.removeLast() }
            points.append(Point(date: day, total: running))
        }
        sessions = ordered
        totals = sums
        days = points
    }

    func total(at timestamp: Double) -> Int {
        var low = 0, high = sessions.count
        while low < high {
            let mid = (low + high) / 2
            if sessions[mid].at <= timestamp { low = mid + 1 }
            else { high = mid }
        }
        return low == 0 ? 0 : totals[low - 1]
    }
}

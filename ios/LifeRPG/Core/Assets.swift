import Foundation

enum AssetCategory: String, Codable, CaseIterable {
    case house = "House", vehicle = "Vehicle", item = "Item"
    var range: Double {
        switch self {
        case .house: 0.2
        case .vehicle: 0.5
        case .item: 1
        }
    }
}

enum AssetStat: String, Codable, CaseIterable {
    case function = "Function", appearance = "Appearance"
    var weight: Double { self == .function ? 0.8 : 0.2 }
}

struct Asset: Codable, Identifiable {
    var id = UUID().uuidString
    var name: String
    var category: AssetCategory
    var costCents: Int
    var function = 10.0, appearance = 10.0
    var parentID: String?
    var photo: Data?

    func rating(_ stat: AssetStat) -> Double { stat == .function ? function : appearance }

    // Nine steps below baseline, ten above. Convert to money before crossing 10.
    private func span(_ stat: AssetStat) -> Double { Double(costCents) * category.range * stat.weight }
    private func offset(_ stat: AssetStat) -> Double {
        let points = rating(stat) - 10
        return span(stat) * points / (points < 0 ? 9 : 10)
    }
    var valueCents: Int {
        Int((Double(costCents) + offset(.function) + offset(.appearance)).rounded())
    }
    func adjusted(_ stat: AssetStat, by cents: Double) -> Double {
        let delta = (offset(stat) + cents) / span(stat)
        return min(20, max(1, 10 + delta * (delta < 0 ? 9 : 10)))
    }
    mutating func apply(_ cents: Int, to stat: AssetStat) {
        let result = adjusted(stat, by: Double(cents))
        if stat == .function { function = result } else { appearance = result }
    }
}

struct Maintenance: Codable, Equatable {
    enum Mode: String, Codable, CaseIterable { case prevent = "Prevent damage", improve = "Repair or upgrade" }
    var assetID: String
    var stat: AssetStat
    var mode: Mode
    var cents: Int
    var damageAt: Double?
    var applied = false
    var scheduleID: String?

    func risk(due: Double, now: Date) -> Double {
        guard mode == .prevent, !applied, let end = damageAt, end > due else { return 0 }
        return Double(cents) * min(1, max(0, (Rules.millis(now) - due) / (end - due)))
    }
}

struct MaintenanceSchedule: Codable, Identifiable, Equatable {
    enum Unit: String, Codable, CaseIterable {
        case day, week, month, year
        var component: Calendar.Component {
            switch self {
            case .day: .day
            case .week: .weekOfYear
            case .month: .month
            case .year: .year
            }
        }
    }

    var id = UUID().uuidString
    var assetID: String
    var title: String
    var stat: AssetStat
    var mode: Maintenance.Mode
    var cents: Int
    var graceDays: Int
    var firstDue: Double
    var interval: Int
    var unit: Unit
    // Persist a cursor relative to the original date. Jan 31 → Feb 28 → Mar 31.
    var generated = 0
    var fetch: FetchList?
    var presentPlan: PresentPlan?

    var frequency: String {
        interval == 1 ? "Every \(unit.rawValue)" : "Every \(interval) \(unit.rawValue)s"
    }

    func nextDue(calendar: Calendar = .current) -> Date? {
        guard generated >= 0, generated <= 4_000_000, (1...365).contains(interval),
              let day = calendar.date(byAdding: unit.component, value: generated * interval, to: Rules.date(firstDue))
        else { return nil }
        return Rules.date(Rules.deadline(day, calendar: calendar))
    }

    static func releaseDate(for due: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: due)
        return calendar.date(byAdding: .day, value: -14, to: day) ?? day
    }

    func occurrence(due: Date, calendar: Calendar) -> Quest {
        let damageDay = calendar.date(byAdding: .day, value: graceDays, to: due) ?? due
        let job = Maintenance(assetID: assetID, stat: stat, mode: mode, cents: cents,
                              damageAt: mode == .prevent ? Rules.deadline(damageDay, calendar: calendar) : nil,
                              scheduleID: id)
        var task = Quest(title: title, classId: "", skillId: "", deadline: Rules.millis(due),
                     xp: 0, rate: 0, noDamage: true, damageTargets: [], maintenance: job, presentPlan: presentPlan)
        task.setFetch(fetch?.fresh)
        return task
    }
}

extension AppState {
    var schedules: [MaintenanceSchedule] { maintenanceSchedules ?? [] }

    var inventory: [Asset] { assets ?? [] }
    func asset(_ id: String) -> Asset? { inventory.first { $0.id == id } }

    func canParent(_ candidate: String, child: String) -> Bool {
        var seen: Set<String> = [child]
        var next: String? = candidate
        while let id = next {
            guard seen.insert(id).inserted, let entry = asset(id) else { return false }
            next = entry.parentID
        }
        return true
    }

    func maintenance(for id: String) -> [Quest] {
        quests.filter { $0.active && $0.maintenance?.assetID == id }.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }

    mutating func removeAsset(_ id: String) {
        quests.removeAll { $0.maintenance?.assetID == id }
        maintenanceSchedules?.removeAll { $0.assetID == id }
        assets?.removeAll { $0.id == id }
        for index in inventory.indices where inventory[index].parentID == id {
            assets?[index].parentID = nil
        }
    }

    func riskPoints(_ stat: AssetStat, for asset: Asset, now: Date) -> Double {
        let risk = quests.reduce(0.0) { total, quest in
            guard quest.active, let job = quest.maintenance, job.assetID == asset.id, job.stat == stat else { return total }
            guard let due = quest.deadline else { return total }
            return total + job.risk(due: due, now: now)
        }
        return max(0, asset.rating(stat) - asset.adjusted(stat, by: -risk))
    }
}

extension Rules {
    static func generateMaintenance(_ state: inout AppState, now: Date, calendar: Calendar = .current) {
        guard var schedules = state.maintenanceSchedules, !schedules.isEmpty else { return }
        var changed = false
        for i in schedules.indices {
            while let due = schedules[i].nextDue(calendar: calendar),
                  (schedules[i].fetch == nil ? MaintenanceSchedule.releaseDate(for: due, calendar: calendar) : calendar.startOfDay(for: due)) <= now {
                state.quests.append(schedules[i].occurrence(due: due, calendar: calendar))
                schedules[i].generated += 1
                changed = true
            }
        }
        if changed { state.maintenanceSchedules = schedules }
    }

    static func settleMaintenance(_ state: inout AppState, now: Date) {
        let timestamp = millis(now)
        for i in state.quests.indices {
            guard state.quests[i].active, let job = state.quests[i].maintenance,
                  job.mode == .prevent, !job.applied, let end = job.damageAt, end <= timestamp,
                  let index = state.assets?.firstIndex(where: { $0.id == job.assetID }) else { continue }
            state.assets?[index].apply(-job.cents, to: job.stat)
            state.quests[i].maintenance?.applied = true
        }
    }
}

extension Backup {
    static func validateAssets(_ state: AppState) throws {
        let entries = state.inventory
        let ids = Set(entries.map(\.id))
        guard ids.count == entries.count, !ids.contains("") else { throw SaveError.invalid("Invalid asset IDs.") }
        for asset in entries {
            guard !asset.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, asset.name.count <= 80,
                  (1...999_999_999_999).contains(asset.costCents),
                  (1...20).contains(asset.function), (1...20).contains(asset.appearance),
                  asset.parentID.map({ state.canParent($0, child: asset.id) }) ?? true
            else { throw SaveError.invalid("Invalid asset or parent.") }
        }
        var scheduleIDs = Set<String>()
        for schedule in state.schedules {
            guard !schedule.id.isEmpty, scheduleIDs.insert(schedule.id).inserted, ids.contains(schedule.assetID),
                  !schedule.title.isEmpty, schedule.title.count <= 90, (1...365).contains(schedule.graceDays),
                  schedule.fetch.map({ $0.valid && $0.acquired == 0 }) ?? true,
                  ((schedule.fetch != nil && schedule.mode == .prevent ? 0 : 1)...999_999_999_999).contains(schedule.cents),
                  (0..<253_402_300_800_000).contains(schedule.firstDue),
                  let next = schedule.nextDue(), Rules.millis(next) < 253_402_300_800_000 else {
                throw SaveError.invalid("Invalid recurring maintenance schedule.")
            }
        }
        for quest in state.quests {
            guard let job = quest.maintenance else { continue }
            guard ids.contains(job.assetID),
                  ((quest.fetch != nil && job.mode == .prevent ? 0 : 1)...999_999_999_999).contains(job.cents),
                  quest.deadline.map({ (0..<253_402_300_800_000).contains($0) }) ?? (quest.fetch != nil) else {
                throw SaveError.invalid("Invalid maintenance target or amount.")
            }
            if job.mode == .prevent, let due = quest.deadline {
                guard let end = job.damageAt, end > due, end < 253_402_300_800_000 else {
                    throw SaveError.invalid("Damage must occur after the due date.")
                }
            } else if job.damageAt != nil || job.applied {
                throw SaveError.invalid("Repairs cannot cause damage.")
            }
        }
    }
}

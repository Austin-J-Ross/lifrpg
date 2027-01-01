import Foundation
import SwiftUI
import UserNotifications
import AVFoundation

enum SaveError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { if case .invalid(let message) = self { return message }; return nil }
}

enum Backup {
    static func decode(_ data: Data) throws -> AppState {
        guard data.count <= 20_000_000,
              var raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = raw["version"] as? Int else { throw SaveError.invalid("Invalid backup.") }
        if version == 1 {
            guard var classes = raw["classes"] as? [[String: Any]],
                  var quests = raw["quests"] as? [[String: Any]] else { throw SaveError.invalid("Invalid legacy backup.") }
            for i in classes.indices {
                classes[i]["id"] = "legacy-class-\(i)"
                classes[i]["category"] = classes[i]["category"] ?? "general"
                classes[i]["summary"] = classes[i]["summary"] ?? ""
                var skills = classes[i]["skills"] as? [[String: Any]] ?? []
                for j in skills.indices { skills[j]["id"] = "legacy-skill-\(i)-\(j)" }
                classes[i]["skills"] = skills
            }
            for i in quests.indices {
                guard let ci = quests[i]["classId"] as? Int, classes.indices.contains(ci),
                      let skills = classes[ci]["skills"] as? [[String: Any]],
                      let skill = skills.first(where: { ($0["name"] as? String) == (quests[i]["skill"] as? String) }) else {
                    throw SaveError.invalid("A legacy quest has a missing class or skill.")
                }
                quests[i]["id"] = "legacy-quest-\(i)"
                quests[i]["classId"] = classes[ci]["id"]
                quests[i]["skillId"] = skill["id"]
                quests[i]["noDamage"] = quests[i]["noDamage"] as? Bool ?? false
                if quests[i]["noDamage"] as? Bool == true { quests[i]["rate"] = 0 }
            }
            raw["classes"] = classes; raw["quests"] = quests; raw["version"] = 2
        } else if version != 2 { throw SaveError.invalid("Unsupported backup version.") }
        if var classes = raw["classes"] as? [[String: Any]] {
            for i in classes.indices where ["Shelter", "Monetary"].contains(classes[i]["domain"] as? String ?? "") {
                classes[i]["domain"] = "Financial"
            }
            raw["classes"] = classes
        }
        if var health = raw["domainHealth"] as? [String: Any], var domains = health["domains"] as? [String: Any],
           domains["Financial"] == nil {
            domains["Financial"] = domains["Monetary"] ?? domains["Shelter"]
            health["domains"] = domains; raw["domainHealth"] = health
        }
        var profile = raw["profile"] as? [String: Any] ?? [:]
        for key in ["firstName", "lastName", "pronouns", "location", "bio"] where profile[key] == nil { profile[key] = "" }
        raw["profile"] = profile
        if let extra = raw["healingQuests"] {
            guard let healing = extra as? [[String: Any]], let quests = raw["quests"] as? [[String: Any]],
                  healing.allSatisfy({ $0["healingDomain"] is String }) else {
                throw SaveError.invalid("Invalid healing quests.")
            }
            raw["quests"] = quests + healing
        }
        if let extra = raw["maintenanceQuests"] {
            guard let maintenance = extra as? [[String: Any]], let quests = raw["quests"] as? [[String: Any]],
                  maintenance.allSatisfy({ $0["maintenance"] is [String: Any] }) else {
                throw SaveError.invalid("Invalid maintenance quests.")
            }
            raw["quests"] = quests + maintenance
        }
        if let extra = raw["characterQuests"] {
            guard let personal = extra as? [[String: Any]], let quests = raw["quests"] as? [[String: Any]],
                  personal.allSatisfy({ $0["character"] is [String: Any] }) else {
                throw SaveError.invalid("Invalid character quests.")
            }
            raw["quests"] = quests + personal
        }
        var state = try JSONDecoder().decode(AppState.self, from: JSONSerialization.data(withJSONObject: raw))
        for i in state.quests.indices where state.quests[i].character != nil { state.quests[i].clearLegacyDamage() }
        // Older saves allowed zero HP. Reject invalid readings outside the legacy range.
        for d in Domain.taskDomains where (0..<DomainReading.floor).contains(state.reading(d).hp) {
            state.domainHealth?.domains[d.rawValue]?.hp = DomainReading.floor
        }
        try validate(state)
        if state.quests.contains(where: \.isOpenClassTask) {
            state.migrateClassTasks()
            try validate(state)
        }
        if state.moveOldAches() { try validate(state) }
        if state.rewardChest == nil {
            state.rewardChest = state.chest
            state.rewardTable = nil
            try state.rewardChest?.validate()
        }
        return state
    }
    static func validate(_ state: AppState) throws {
        func unique(_ ids: [String]) -> Bool { Set(ids).count == ids.count && ids.allSatisfy { !$0.isEmpty } }
        guard state.version == 2, unique(state.classes.map(\.id)), unique(state.quests.map(\.id)),
              unique(state.classes.map { $0.name.lowercased() }),
              state.profile.firstName.count <= 40, state.profile.lastName.count <= 40,
              state.profile.bio.count <= 300 else { throw SaveError.invalid("Invalid character data.") }
        if let finances = state.finances, !finances.valid {
            throw SaveError.invalid("Invalid monthly finances.")
        }
        if let effects = state.statusEffects {
            guard unique(effects.map(\.id)), effects.allSatisfy({
                !$0.name.isEmpty && $0.name.count <= 90 && (0..<253_402_300_800_000).contains($0.expiresAt)
            }) else { throw SaveError.invalid("Invalid status effects.") }
        }
        for entry in state.classes {
            try entry.validateMeasurements()
            guard !entry.name.isEmpty, entry.name.count <= 50, entry.level >= 1,
                  entry.level <= 45_035_996_273_703, entry.max > 0, entry.max <= 9_007_199_254_740_991,
                  entry.xp >= 0, entry.xp < entry.max, unique(entry.skills.map(\.id)),
                  unique(entry.skills.map { $0.name.lowercased() }),
                  entry.skills.contains(where: { $0.name == "General" }),
                  entry.skills.allSatisfy({ !$0.name.isEmpty && $0.name.count <= 50 && $0.xp >= 0 && $0.xp <= 9_007_199_254_740_991 }) else {
                throw SaveError.invalid("Invalid class or skill data.")
            }
        }
        try validateAssets(state)
        try validateCharacterQuests(state)
        try state.rewardChest?.validate()
        try state.validateTraining()
        try state.validateTraits()
        try state.validateCheckIns()
        try state.validateBody()
        for q in state.quests {
            if q.presentPlan != nil || q.bonusReward != nil {
                guard q.healingDomain != nil || q.maintenance != nil,
                      q.character == nil, !q.active || q.bonusReward == nil,
                      q.bonusReward.map({ (1...90).contains($0.name.count) && $0.validExtras }) ?? true else {
                    throw SaveError.invalid("Invalid quest loot box.")
                }
            }
            if q.maintenance != nil {
                guard q.classId.isEmpty, q.skillId.isEmpty, q.kind == .quest, q.healingDomain == nil,
                      q.noDamage, q.xp == 0 else { throw SaveError.invalid("Invalid maintenance quest.") }
            } else if q.healingDomain != nil {
                guard q.classId.isEmpty, q.skillId.isEmpty, q.kind == .quest, q.size != nil,
                      q.noDamage, q.xp == 0 else { throw SaveError.invalid("Invalid healing quest.") }
            } else if q.character == nil {
                guard let entry = state.classes.first(where: { $0.id == q.classId }),
                      entry.skills.contains(where: { $0.id == q.skillId }) else {
                    throw SaveError.invalid("Missing class or skill.")
                }
            }
            guard !q.title.isEmpty, q.title.count <= 90,
                  (q.deadline == nil) == (q.fetch != nil),
                  q.deadline.map({ $0.isFinite && abs($0) < 8_640_000_000_000_000 }) ?? true,
                  q.fetch.map({ $0.valid && q.kind != .habit && q.noDamage && (q.active || $0.ready) }) ?? true,
                  q.xp >= 0, q.xp <= 9_007_199_254_740_991, q.rate >= 0, q.rate <= 9_007_199_254_740_991,
                  !q.noDamage || q.rate == 0,
                  q.completedAt.map({ $0.isFinite && $0 >= 0 }) ?? true,
                  q.damageTargets.map({ Set($0).count == $0.count && q.noDamage == $0.isEmpty }) ?? true else {
                throw SaveError.invalid("Invalid quest data.")
            }
        }
        if let health = state.domainHealth {
            guard health.at.isFinite, health.at >= 0, health.at < 253_402_300_800_000,
                  Domain.allCases.allSatisfy({ domain in
                      guard let reading = health.domains[domain.rawValue] else { return false }
                      let floor = domain == .financial ? 0 : DomainReading.floor
                      return (floor...100).contains(reading.hp) && (0...100).contains(reading.healing)
                  }) else { throw SaveError.invalid("Invalid domain health.") }
        }
        guard (state.shoppingItems ?? []).allSatisfy({ !$0.name.isEmpty && $0.name.count <= 90 && ($0.price.map { (0...99_999_999_999).contains($0.cents) } ?? true) }),
              (state.life ?? [:]).values.allSatisfy({ $0 >= 0 && $0 <= 99_999_999_999 }) else {
            throw SaveError.invalid("Invalid shopping or life data.")
        }
    }
    static func export(_ state: AppState, includeAllowance: Bool) throws -> Data {
        var copy = state
        if !includeAllowance, let plan = state.finances {
            // Keep the score when omitting all allowance and spending data.
            var health = copy.domainHealth ?? DomainHealth(at: Rules.millis())
            health.domains[Domain.financial.rawValue]?.hp = plan.fp
            copy.domainHealth = health
            copy.finances = nil
        }
        return try encode(copy)
    }

    static func encode(_ state: AppState) throws -> Data {
        let data = try encodedState(state)
        guard data.count <= 20_000_000 else {
            throw SaveError.invalid("This save exceeds 20 MB. Remove an asset photo or choose a smaller picture.")
        }
        return data
    }
    private static func encodedState(_ state: AppState) throws -> Data {
        try validate(state)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(state)
        // Version 2 backups require class and skill references on every ordinary quest.
        guard state.quests.contains(where: { $0.healingDomain != nil || $0.maintenance != nil || $0.character != nil }) else { return data }
        guard var raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let quests = raw["quests"] as? [[String: Any]] else { throw SaveError.invalid("Invalid quests.") }
        raw["quests"] = quests.filter { $0["healingDomain"] == nil && $0["maintenance"] == nil && $0["character"] == nil }
        raw["characterQuests"] = quests.filter { $0["character"] != nil }
        raw["maintenanceQuests"] = quests.filter { $0["maintenance"] != nil }
        raw["healingQuests"] = quests.filter { $0["healingDomain"] != nil }
        return try JSONSerialization.data(withJSONObject: raw, options: [.prettyPrinted, .sortedKeys])
    }
}

struct LocalError: Codable, Identifiable {
    var id = UUID().uuidString
    var at = Date()
    var message: String
}

@MainActor
final class RPGStore: ObservableObject {
    @Published private(set) var state = AppState()
    @Published var error: String? {
        didSet {
            if let error { recordError(error) }
        }
    }
    @Published private(set) var logs: [LocalError] = []
    private let directory: URL
    private var blocked = false
    private let badgeCenter: UNUserNotificationCenter
    private let badgeUpdate: ((Int) -> Void)?
    private var player: AVAudioPlayer?
    init(directory: URL? = nil, badgeCenter: UNUserNotificationCenter = .current(), badgeUpdate: ((Int) -> Void)? = nil) {
        self.badgeUpdate = badgeUpdate
        self.badgeCenter = badgeCenter
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LifeRPG", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
            var url = self.directory
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try url.setResourceValues(values)
            if let data = try? Data(contentsOf: logURL) {
                logs = (try? JSONDecoder().decode([LocalError].self, from: data)) ?? []
            }
            if FileManager.default.fileExists(atPath: saveURL.path) {
                state = try Backup.decode(Data(contentsOf: saveURL))
            }
        } catch {
            blocked = true
            self.error = "Could not read local progress. Import a valid backup to resume saving. " + error.localizedDescription
        }
        refresh()
    }
    private var logURL: URL { directory.appendingPathComponent("errors.json") }
    private func recordError(_ message: String) {
        logs.insert(LocalError(message: message), at: 0)
        logs = Array(logs.prefix(50))
        if let data = try? JSONEncoder().encode(logs) { try? data.write(to: logURL, options: .atomic) }
    }
    func clearLogs() {
        logs = []
        try? FileManager.default.removeItem(at: logURL)
    }
    func originalData() throws -> Data { try Data(contentsOf: saveURL) }
    private var saveURL: URL { directory.appendingPathComponent("character.json") }
    var soundURL: URL { directory.appendingPathComponent("completion-audio") }
    func requestBadge() async {
        do { _ = try await badgeCenter.requestAuthorization(options: [.badge, .alert, .sound]) }
        catch { self.error = "Notification permission could not be requested: " + error.localizedDescription }
        updateBadge()
    }
    private func updateBadge() {
        let count = state.outstanding
        if let badgeUpdate { badgeUpdate(count) }
        else { badgeCenter.setBadgeCount(count) { _ in } }
    }
    func refresh() {
        var next = state
        Rules.advanceHealth(&next)
        // Saving at launch also establishes the health clock.
        let maintenanceChanged = next.maintenanceSchedules != state.maintenanceSchedules ||
            next.quests.map(\.maintenance) != state.quests.map(\.maintenance)
        if !blocked && (next.finances != state.finances || next.personalTraits != state.personalTraits || next.characterSchedules != state.characterSchedules || state.domainHealth == nil || next.domainHealth?.at != state.domainHealth?.at || maintenanceChanged) {
            commit(next)
        } else { updateBadge() }
    }
    @discardableResult
    func change(_ operation: (inout AppState) throws -> Void) rethrows -> Bool {
        guard !blocked else { error = "Saving is paused. Import a valid backup first."; return false }
        var next = state
        Rules.advanceHealth(&next)
        try operation(&next)
        return commit(next)
    }
    @discardableResult
    private func commit(_ next: AppState) -> Bool {
        do {
            var next = next
            if next.quests.contains(where: \.isOpenClassTask) {
                try Backup.validate(next)
                next.migrateClassTasks()
            }
            let data = try Backup.encode(next)
            try data.write(to: saveURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            state = next
            updateBadge()
            return true
        } catch { self.error = "Could not save progress: " + error.localizedDescription; return false }
    }
    func importBackup(_ data: Data) {
        do {
            var next = try Backup.decode(data)
            Rules.advanceHealth(&next)
            if FileManager.default.fileExists(atPath: saveURL.path) {
                let backup = directory.appendingPathComponent("before-import-\(UUID().uuidString).json")
                try Data(contentsOf: saveURL).write(to: backup, options: .atomic)
            }
            if commit(next) { blocked = false }
        } catch { self.error = "Import failed: " + error.localizedDescription }
    }
    func saveSound(_ data: Data) {
        do {
            guard !data.isEmpty, data.count <= 10 * 1024 * 1024 else { throw SaveError.invalid("Choose an audio file up to 10 MB.") }
            _ = try AVAudioPlayer(data: data)
            try data.write(to: soundURL, options: .atomic)
        } catch { self.error = error.localizedDescription }
    }
    func clearSound() { try? FileManager.default.removeItem(at: soundURL) }
    func playSound() {
        do {
            let data = try? Data(contentsOf: soundURL)
            player = try AVAudioPlayer(data: data ?? Self.chime())
            player?.play()
        } catch { /* Audio must never prevent completion. */ }
    }
    private static func chime() -> Data {
        let rate = 22050, count = 6600
        var pcm = Data()
        func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            let local = t >= 0.09 ? t - 0.09 : t
            let freq = t >= 0.09 ? 783.99 : 523.25
            let envelope = min(1, local / 0.015) * exp(-local * 22)
            append(Int16(4200 * envelope * sin(2 * .pi * freq * local)), to: &pcm)
        }
        var wav = Data("RIFF".utf8)
        append(UInt32(36 + pcm.count), to: &wav); wav.append(Data("WAVEfmt ".utf8))
        append(UInt32(16), to: &wav); append(UInt16(1), to: &wav); append(UInt16(1), to: &wav)
        append(UInt32(rate), to: &wav); append(UInt32(rate * 2), to: &wav)
        append(UInt16(2), to: &wav); append(UInt16(16), to: &wav); wav.append(Data("data".utf8))
        append(UInt32(pcm.count), to: &wav); wav.append(pcm)
        return wav
    }
}

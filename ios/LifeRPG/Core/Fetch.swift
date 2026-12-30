import Foundation

struct FetchItem: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name = ""
    var needed = 1
    var acquired = 0
}

struct FetchList: Codable, Equatable {
    var items: [FetchItem]

    var valid: Bool {
        !items.isEmpty && Set(items.map(\.id)).count == items.count && items.allSatisfy {
            !$0.id.isEmpty && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            $0.name.count <= 90 && (1...999).contains($0.needed) && (0...$0.needed).contains($0.acquired)
        }
    }
    var ready: Bool { !items.isEmpty && items.allSatisfy { $0.acquired == $0.needed } }
    var total: Int { items.reduce(0) { $0 + $1.needed } }
    var acquired: Int { items.reduce(0) { $0 + $1.acquired } }
    var summary: String { ready ? "All items acquired" : "\(acquired) / \(total) acquired" }
    var fresh: Self {
        Self(items: items.map { FetchItem(name: $0.name, needed: $0.needed) })
    }

    mutating func set(_ itemID: String, to quantity: Int) {
        guard let i = items.firstIndex(where: { $0.id == itemID }),
              (0...items[i].needed).contains(quantity) else { return }
        items[i].acquired = quantity
    }
}

extension Quest {
    var ready: Bool { fetch?.ready ?? true }

    mutating func setFetch(_ list: FetchList?) {
        fetch = list
        guard list != nil else { return }
        deadline = nil
        noDamage = true
        damageTargets = []
        rate = 0
        character?.options.domain = nil
        maintenance?.damageAt = nil
    }
}

extension AppState {
    mutating func setAcquired(questID: String, itemID: String, quantity: Int) {
        if let i = quests.firstIndex(where: { $0.active && $0.id == questID }) {
            quests[i].fetch?.set(itemID, to: quantity)
        }
    }

    mutating func setTrainingItem(practiceID: String, goalID: String, itemID: String, quantity: Int) {
        guard let i = practices.firstIndex(where: { $0.id == practiceID && $0.goal?.id == goalID }) else { return }
        let last = practices[i].goals.count - 1
        practices[i].goals[last].fetch?.set(itemID, to: quantity)
    }

    // When sessions finish first, claim the goal without adding a practice session.
    mutating func claimTrainingFetch(practiceID: String, goalID: String, now: Date = Date(),
                                     calendar: Calendar = .current) -> QuestReward? {
        guard let i = practices.firstIndex(where: { $0.id == practiceID }),
              let goal = practices[i].goal, goal.id == goalID, goal.fetch?.ready == true,
              practices[i].remaining(goal) == 0 else { return nil }
        var ledger = chest
        guard let reward = ledger.award(goal.tier.rarity(roll: Int.random(in: 0..<10_000)),
                                        fp: reading(.financial).hp, now: now, calendar: calendar) else { return nil }
        let last = practices[i].goals.count - 1
        practices[i].goals[last].reward = reward
        rewardChest = ledger
        rewardTable = nil
        return reward
    }
}

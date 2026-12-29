import Foundation

enum Domain: String, Codable, CaseIterable, Identifiable {
    case physical = "Physical", mental = "Mental", financial = "Financial"
    var id: String { rawValue }
}
enum Category: String, Codable, CaseIterable, Identifiable {
    case personal, artistic, professional, general
    var id: String { rawValue }
    func domain(_ selected: Domain) -> Domain {
        switch self {
        case .general: return selected
        case .professional: return .financial
        default: return .mental
        }
    }
}
enum QuestKind: String, Codable, CaseIterable, Identifiable {
    case quest, habit
    var id: String { rawValue }
}
enum QuestSize: String, Codable, CaseIterable, Identifiable, Sendable {
    case tiny, small, medium, large, veryLarge
    var id: String { rawValue }
    var label: String { self == .veryLarge ? "Very large" : rawValue.capitalized }
    var xp: Int { [25, 50, 100, 200, 400][Self.allCases.firstIndex(of: self)!] }
    var rate: Int { xp / 25 }
    static func nearest(_ xp: Int) -> Self {
        allCases.min { abs(Double($0.xp) - Double(xp)) < abs(Double($1.xp) - Double(xp)) } ?? .medium
    }
}
struct Profile: Codable {
    var firstName = "", lastName = "", pronouns = "", location = "", bio = ""
    var portrait: String? = nil
    var displayName: String { [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ").isEmpty ? "Adventurer" : [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ") }
}
struct Skill: Codable, Identifiable {
    var id = UUID().uuidString
    var name: String
    var xp = 0
}
struct CharacterClass: Codable, Identifiable {
    var id = UUID().uuidString
    var name: String
    var category: Category
    var domain: Domain
    var summary = "", level = 1, xp = 0, max = 500
    var color = "#637b56", tint = "#e9eee3"
    var skills: [Skill] = [Skill(name: "General")]
}
struct Quest: Codable, Identifiable {
    var id = UUID().uuidString
    var title: String
    var classId: String
    var skillId: String
    var deadline: Double
    var xp: Int
    var rate: Int
    var noDamage: Bool
    var kind: QuestKind? = .quest, size: QuestSize? = .medium
    var completedAt: Double? = nil, damageTargets: [Domain]? = nil
    var damageDealt: Int? = nil, damageByDomain: [String: Int]? = nil
    var active: Bool { completedAt == nil }
    var due: Date { Date(timeIntervalSince1970: deadline / 1000) }
    func targets(in entry: CharacterClass) -> [Domain] {
        damageTargets ?? (noDamage ? [] : [entry.domain])
    }
}
struct DomainReading: Codable {
    var hp = 100, healing = 5
}
struct DomainHealth: Codable {
    var at: Double
    var domains: [String: DomainReading] = Dictionary(uniqueKeysWithValues: Domain.allCases.map { ($0.rawValue, DomainReading()) })
}
struct BodyStatus: Codable, Identifiable {
    var id = UUID().uuidString
    var at: Double
    var section: String
    var message: String
}
struct PhysicalProfile: Codable {
    var stats: [String: String] = [:], statuses: [BodyStatus] = []
    var units: String? = nil
}
struct MentalLog: Codable, Identifiable {
    var id = UUID().uuidString
    var at: Double
    var title: String
    var description: String
    var sentiment: String
}
struct MentalProfile: Codable {
    var stats: [String: String] = [:], logs: [MentalLog] = []
}
struct ShoppingPrice: Codable {
    var source = "manual"
    var cents: Int
    var date: String? = nil, unit: String? = nil, match: String? = nil
    var samples: Int? = nil, catalogId: String? = nil
}
struct ShoppingItem: Codable, Identifiable {
    var id = UUID().uuidString
    var name: String
    var purchased = false
    var purchasedAt: Double? = nil, price: ShoppingPrice? = nil
}
struct Measurement: Codable {
    var kind: String
    var date: String
    var value: Double
    var unit: String
}
struct AppState: Codable {
    var version = 2, profile = Profile()
    var classes: [CharacterClass] = [], quests: [Quest] = []
    var shoppingItems: [ShoppingItem]? = nil, measurements: [Measurement]? = nil
    var physical: PhysicalProfile? = nil, mental: MentalProfile? = nil
    var life: [String: Int]? = nil, domainHealth: DomainHealth? = nil
    var outstanding: Int { quests.filter(\.active).count }
}

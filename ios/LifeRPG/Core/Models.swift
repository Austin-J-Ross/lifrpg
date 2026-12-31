import Foundation

enum Domain: String, Codable, CaseIterable, Identifiable {
    case physical = "Physical", mental = "Mental", financial = "Financial"
    static let taskDomains: [Domain] = [.physical, .mental]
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
    var rate: Int { [1, 2, 4, 8, 16][Self.allCases.firstIndex(of: self)!] }
    var healingHP: Int {
        switch self {
        case .tiny: 5
        case .small: 10
        case .medium: 15
        case .large: 25
        case .veryLarge: 40
        }
    }
    static func nearest(_ xp: Int) -> Self {
        allCases.min { abs(Double($0.rate * 25) - Double(xp)) < abs(Double($1.rate * 25) - Double(xp)) } ?? .medium
    }
}
struct Avatar: Codable, Equatable {
    enum Cut: String, Codable, CaseIterable {
        case swept, crop, waves, long, shaved
        case buzzed, horseshoe = "bald top", bun, bob, mohawk
    }
    enum Jaw: String, Codable, CaseIterable { case angular, soft, broad }
    enum Expression: String, Codable, CaseIterable { case focused, calm, bright }
    enum Beard: String, Codable, CaseIterable { case full, none, goatee, mustache, short }
    enum Detail: String, Codable, CaseIterable { case plain, glasses, scar, earring }
    enum Nose: String, Codable, CaseIterable { case straight, button, curved, wide }
    enum Ear: String, Codable, CaseIterable { case small, round, pointed, large }
    enum Brow: String, Codable, CaseIterable { case angled, flat, arched, thick }
    enum Chin: String, Codable, CaseIterable { case classic, round, square, pointed }
    enum Scene: String, Codable, CaseIterable { case peaks, castle, forest, city }
    enum Outfit: String, Codable, CaseIterable {
        case armor, hoodie, tee = "T-shirt", sweater
    }
    struct Dyes: Codable, Equatable {
        var main = 6, secondary = 0, trim = 3
    }
    var jaw = Jaw.angular
    var expression = Expression.focused
    var cut = Cut.swept
    var beard = Beard.full
    // Older portraits stored a single detail and no size adjustments.
    var detail = Detail.plain
    private(set) var layers: Set<Detail>?
    private(set) var pigments: [String: Int]?
    private(set) var proportions: [String: Int]?

    enum Feature: String { case nose, eye, ear }

    func size(_ feature: Feature) -> Int {
        min(135, max(70, proportions?[feature.rawValue] ?? 100))
    }

    mutating func resize(_ feature: Feature, to percent: Int) {
        proportions = (proportions ?? [:]).merging([feature.rawValue: percent]) { _, new in new }
    }

    var details: Set<Detail> {
        get { layers ?? (detail == .plain ? [] : [detail]) }
        set {
            layers = newValue.subtracting([.plain])
            detail = Detail.allCases.first(where: { newValue.contains($0) && $0 != .plain }) ?? .plain
        }
    }

    func pigment(_ item: Detail) -> Int? { pigments?[item.rawValue] }

    mutating func recolor(_ item: Detail, to index: Int) {
        pigments = (pigments ?? [:]).merging([item.rawValue: index]) { _, new in new }
    }
    var skin = 2, hair = 0, sky = 0
    var nose = Nose.straight
    var ear = Ear.small
    var brow = Brow.angled
    var chin = Chin.classic
    var eyes = 0
    var outfit = Outfit.armor
    var scene = Scene.peaks
    private(set) var outfits: [String: Dyes] = [:]
    var dyes: Dyes {
        get { outfits[outfit.rawValue] ?? Dyes() }
        set { outfits[outfit.rawValue] = newValue }
    }
}

struct Profile: Codable {
    var firstName = "", lastName = "", pronouns = "", location = "", bio = ""
    var portrait: String? = nil
    var avatar: Avatar?
    var useIllustration: Bool?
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
    var measurements: [ClassMetric]?
}
struct PresentPlan: Codable, Equatable {
    var estimate: QuestEstimate
    var overrideTier: PresentTier?
    var tier: PresentTier { overrideTier ?? estimate.suggested }
}

struct Quest: Codable, Identifiable {
    var id = UUID().uuidString
    var title: String
    var classId: String
    var skillId: String
    var deadline: Double?
    var xp: Int
    var rate: Int
    var noDamage: Bool
    var kind: QuestKind? = .quest, size: QuestSize? = .medium
    var completedAt: Double? = nil, damageTargets: [Domain]? = nil
    var damageDealt: Int? = nil, damageByDomain: [String: Int]? = nil
    var character: CharacterTask?
    var maintenance: Maintenance?
    var healingDomain: Domain? = nil
    var fetch: FetchList?
    // Healing and maintenance saves made before presents have neither field.
    var presentPlan: PresentPlan?
    var bonusReward: QuestReward?
    var reward: QuestReward? { character?.reward ?? bonusReward }
    var present: PresentPlan {
        if let options = character?.options {
            return PresentPlan(estimate: options.estimate, overrideTier: options.overrideTier)
        }
        return presentPlan ?? PresentPlan(estimate: healingDomain == nil ? .thirty : (size ?? .medium).estimate)
    }
    static func healing(_ domain: Domain, title: String, size: QuestSize, due: Date) -> Quest {
        Quest(title: title, classId: "", skillId: "", deadline: Rules.deadline(due),
              xp: 0, rate: 0, noDamage: true, size: size, damageTargets: [], healingDomain: domain)
    }
    var active: Bool { completedAt == nil }
    var isOpenClassTask: Bool { active && character == nil && maintenance == nil && healingDomain == nil }
    var due: Date? { deadline.map(Rules.date) }
    func targets(in entry: CharacterClass) -> [Domain] {
        damageTargets ?? (noDamage ? [] : [entry.domain])
    }
}
struct DomainReading: Codable {
    static let floor = 5
    var hp = 100, healing = 5
    var critical: Bool { hp <= Self.floor }
    var recoveryDismissed: Bool?
    mutating func restore(_ amount: Int) {
        hp = min(100, hp + amount)
        if !critical { recoveryDismissed = nil }
    }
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
    var severity: String? = nil, resolvedAt: Double? = nil
    /// The exact place, where `section` holds only the nearest of six.
    var detail: String? = nil
}
/// A day in the log that came before meals and exercise. Nothing reads it any
/// more; it is here so that saving keeps it.
struct PhysicalDay: Codable {
    struct Food: Codable { var id: String, name: String, calories: Int, healthy: Bool }
    var foods: [Food] = []
    var calorieTarget: Int? = nil, exerciseMinutes: Int? = nil, sleepMinutes: Int? = nil
}
struct PhysicalProfile: Codable {
    var stats: [String: String] = [:], statuses: [BodyStatus] = []
    var units: String? = nil
    /// Kept for old saves, like PhysicalDay.
    var days: [String: PhysicalDay]? = nil, halfPoint: Int? = nil
    /// Set once the old aches have been copied to the injuries.
    var movedAches: Bool? = nil
    var metric: Bool { units == "metric" }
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
struct StatusEffect: Codable, Identifiable {
    var id = UUID().uuidString
    var name: String
    var domain: Domain
    var expiresAt: Double
}

struct AppState: Codable {
    var finances: MonthlyFinances?
    var assets: [Asset]?
    var characterSchedules: [CharacterSchedule]?
    var characterDefaults: CharacterOptions?
    var personalTraits: [PersonalTrait]?
    var practiceLog: [Practice]?
    var rewardChest: RewardChest?
    var rewardTable: [String: [String]]?
    var maintenanceSchedules: [MaintenanceSchedule]?
    var statusEffects: [StatusEffect]?
    var checkIns: CheckInLog?
    var bodyLog: BodyLog?
    func activeEffects(at date: Date) -> [StatusEffect] {
        (statusEffects ?? []).filter { $0.expiresAt > Rules.millis(date) }
            .sorted { $0.expiresAt < $1.expiresAt }
    }

    var version = 2, profile = Profile()
    var classes: [CharacterClass] = [], quests: [Quest] = []
    var shoppingItems: [ShoppingItem]? = nil, measurements: [Measurement]? = nil
    var physical: PhysicalProfile? = nil, mental: MentalProfile? = nil
    var life: [String: Int]? = nil, domainHealth: DomainHealth? = nil
    func reading(_ domain: Domain) -> DomainReading {
        var result = domainHealth?.domains[domain.rawValue] ?? DomainReading()
        if domain == .financial, let finances { result.hp = finances.fp }
        if domain == .physical, tracksPhysical { result.hp = physicalReading().points }
        if domain == .mental, tracksMental { result.hp = mentalReading().points }
        return result
    }
    var outstanding: Int { quests.filter(\.active).count + trainingTasks.count + pendingHabits.count }
}

import AppIntents
import Foundation

struct QuestClass: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Class"
    static let defaultQuery = QuestClassQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
    init(_ entry: CharacterClass) { id = entry.id; name = entry.name }
}

struct QuestClassQuery: EntityStringQuery {
    @MainActor func suggestedEntities() async throws -> [QuestClass] {
        RPGStore.shared.state.classes.map(QuestClass.init)
    }

    func entities(for identifiers: [String]) async throws -> [QuestClass] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [QuestClass] {
        try await suggestedEntities().filter { $0.name.localizedStandardContains(string) }
    }
}

extension QuestSize: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Task size"
    static let caseDisplayRepresentations: [QuestSize: DisplayRepresentation] = [
        .tiny: "Tiny (25 XP)", .small: "Small (50 XP)", .medium: "Medium (100 XP)",
        .large: "Large (200 XP)", .veryLarge: "Very large (400 XP)"
    ]
}

struct ShortcutTask {
    let title: String
    let kind: QuestKind
    let skill: String?
    let due: Date?
    let size: QuestSize

    // Let Siri match a phrase with no supplied parameters, then ask for
    // the title. Configured Shortcuts can still provide the title directly.
    static func resolveTitle(_ input: String?, ask: () async throws -> String) async throws -> String {
        if let title = input?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            return title
        }
        return try await ask()
    }

    @MainActor
    func save(in store: RPGStore, selected: QuestClass?,
              choose: ([QuestClass]) async throws -> QuestClass) async throws -> String {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...90).contains(clean.count) else {
            throw SaveError.invalid("Give your task a title between 1 and 90 characters.")
        }
        let options = store.state.classes.map(QuestClass.init)
        guard let first = options.first else {
            throw SaveError.invalid("Create a class in LifeRPG before adding tasks.")
        }
        let choice: QuestClass
        if let selected { choice = selected }
        else if options.count == 1 { choice = first }
        else { choice = try await choose(options) }

        // Recheck IDs after Siri's prompt in case the character changed meanwhile.
        guard let entry = store.state.classes.first(where: { $0.id == choice.id }) else {
            throw SaveError.invalid("That class is no longer available. Choose another class.")
        }
        let requested = skill?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let name = requested.isEmpty ? "General" : requested
        guard let linked = entry.skills.first(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) else {
            throw SaveError.invalid("Choose an existing skill in \(entry.name), or leave Skill blank to use General.")
        }
        let task = Quest(title: clean, classId: entry.id, skillId: linked.id, deadline: Rules.deadline(due ?? Date()),
                         xp: size.xp, rate: size.rate, noDamage: false, kind: kind, size: size, damageTargets: [entry.domain])
        guard store.change({ $0.quests.append(task) }) else {
            throw SaveError.invalid("LifeRPG couldn't save this task. Open the app to check your save.")
        }
        return "Added \(kind.rawValue) \(clean) to \(entry.name), due \(task.due.formatted(date: .abbreviated, time: .omitted))."
    }
}

struct CreateQuestIntent: AppIntent {
    static let title: LocalizedStringResource = "Create Quest"
    static let description = IntentDescription("Add a quest to your local quest log. Defaults to today and the General skill.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Quest title") var taskTitle: String?
    @Parameter(title: "Class") var characterClass: QuestClass?
    @Parameter(title: "Skill") var skill: String?
    @Parameter(title: "Due date") var due: Date?
    @Parameter(title: "Size") var size: QuestSize?

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let title = try await ShortcutTask.resolveTitle(taskTitle) {
            try await $taskTitle.requestValue("What should I call the quest?")
        }
        let task = ShortcutTask(title: title, kind: .quest, skill: skill, due: due, size: size ?? .medium)
        let message = try await task.save(in: .shared, selected: characterClass) { options in
            try await $characterClass.requestDisambiguation(among: options, dialog: "Which class is this quest for?")
        }
        return .result(dialog: "\(message)")
    }
}

struct CreateHabitIntent: AppIntent {
    static let title: LocalizedStringResource = "Create Habit"
    static let description = IntentDescription("Add a habit that repeats the day after you complete it.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Habit title") var taskTitle: String?
    @Parameter(title: "Class") var characterClass: QuestClass?
    @Parameter(title: "Skill") var skill: String?
    @Parameter(title: "First due date") var due: Date?
    @Parameter(title: "Size") var size: QuestSize?

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let title = try await ShortcutTask.resolveTitle(taskTitle) {
            try await $taskTitle.requestValue("What should I call the habit?")
        }
        let task = ShortcutTask(title: title, kind: .habit, skill: skill, due: due, size: size ?? .medium)
        let message = try await task.save(in: .shared, selected: characterClass) { options in
            try await $characterClass.requestDisambiguation(among: options, dialog: "Which class is this habit for?")
        }
        return .result(dialog: "\(message)")
    }
}

struct OutstandingQuestsIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Outstanding Quests"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static func summary(_ state: AppState) -> String {
        let tasks = state.quests.filter(\.active).sorted { $0.deadline < $1.deadline }
        guard !tasks.isEmpty else { return "You have no outstanding quests or habits." }
        let titles = tasks.prefix(5).map(\.title).joined(separator: ", ")
        let more = tasks.count > 5 ? " And \(tasks.count - 5) more." : ""
        return "You have \(tasks.count) open \(tasks.count == 1 ? "task" : "tasks"). \(titles).\(more)"
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let message = Self.summary(RPGStore.shared.state)
        return .result(value: message, dialog: "\(message)")
    }
}

struct LifeRPGShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CreateQuestIntent(), phrases: [
            "Create a quest in \(.applicationName)", "Add a quest in \(.applicationName)",
            "New quest in \(.applicationName)", "Create a new quest in \(.applicationName)",
            "Add a new quest in \(.applicationName)", "\(.applicationName) quest time"
        ], shortTitle: "Create Quest", systemImageName: "scroll")
        AppShortcut(intent: CreateHabitIntent(), phrases: [
            "Add a habit in \(.applicationName)", "Create a habit in \(.applicationName)",
            "Create a new habit in \(.applicationName)", "\(.applicationName) habit time"
        ], shortTitle: "Create Habit", systemImageName: "arrow.clockwise")
        AppShortcut(intent: OutstandingQuestsIntent(), phrases: [
            "Show my outstanding quests in \(.applicationName)", "Show my quests in \(.applicationName)"
        ], shortTitle: "Show Outstanding Quests", systemImageName: "list.bullet")
    }
}

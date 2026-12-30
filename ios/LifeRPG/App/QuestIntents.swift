import AppIntents
import Foundation

extension QuestSize: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Task size"
    static let caseDisplayRepresentations: [QuestSize: DisplayRepresentation] = [
        .tiny: "Tiny", .small: "Small", .medium: "Medium",
        .large: "Large", .veryLarge: "Very large"
    ]
}

struct ShortcutTask {
    let title: String
    let kind: QuestKind
    let due: Date?
    let size: QuestSize?
    var traitName: String? = nil

    // Let Siri match a phrase with no supplied parameters, then ask for
    // the title. Configured Shortcuts can still provide the title directly.
    static func resolveTitle(_ input: String?, ask: () async throws -> String) async throws -> String {
        if let title = input?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            return title
        }
        return try await ask()
    }

    @MainActor
    func save(in store: RPGStore) throws -> String {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...90).contains(clean.count) else {
            throw SaveError.invalid("Give your task a title between 1 and 90 characters.")
        }
        let date = due ?? Date()
        let trait = traitName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard trait.count <= 90 else { throw SaveError.invalid("Use up to 90 characters for the trait.") }
        let name = trait.isEmpty ? "Daily habits" : trait
        guard store.change({ state in
            switch kind {
            case .quest:
                var options = state.characterDefaults ?? CharacterOptions()
                options.repeats = false
                if let size { options.estimate = size.estimate }
                state.quests.append(.characterQuest(clean, deadline: Rules.deadline(date), options: options))
            case .habit:
                let habit = TraitHabit(name: clean, estimate: size?.estimate ?? .ten, startsAt: Rules.millis(date))
                if let i = state.traits.firstIndex(where: { $0.name.lowercased() == name.lowercased() }) {
                    state.traits[i].habits.append(habit)
                } else {
                    state.traits.append(PersonalTrait(name: name, habits: [habit]))
                }
            }
        }) else {
            throw SaveError.invalid("LifeRPG couldn't save this task. Open the app to check your save.")
        }
        if kind == .habit { return "Added \(clean) to \(name)." }
        return "Added \(clean), due \(date.formatted(date: .abbreviated, time: .omitted))."
    }
}

struct CreateQuestIntent: AppIntent {
    static let title: LocalizedStringResource = "Create Quest"
    static let description = IntentDescription("Add a character quest due today or on a chosen date.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Quest title") var taskTitle: String?
    @Parameter(title: "Due date") var due: Date?
    @Parameter(title: "Size") var size: QuestSize?

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let title = try await ShortcutTask.resolveTitle(taskTitle) {
            try await $taskTitle.requestValue("What should I call the quest?")
        }
        let task = ShortcutTask(title: title, kind: .quest, due: due, size: size)
        let message = try task.save(in: .shared)
        return .result(dialog: "\(message)")
    }
}

struct CreateHabitIntent: AppIntent {
    static let title: LocalizedStringResource = "Create Habit"
    static let description = IntentDescription("Add a daily habit to a trait.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Trait") var traitName: String?
    @Parameter(title: "Habit title") var taskTitle: String?
    @Parameter(title: "First due date") var due: Date?
    @Parameter(title: "Size") var size: QuestSize?

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let title = try await ShortcutTask.resolveTitle(taskTitle) {
            try await $taskTitle.requestValue("What should I call the habit?")
        }
        let task = ShortcutTask(title: title, kind: .habit, due: due, size: size, traitName: traitName)
        let message = try task.save(in: .shared)
        return .result(dialog: "\(message)")
    }
}

struct OutstandingQuestsIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Outstanding Quests"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    static func summary(_ state: AppState) -> String {
        let tasks = state.quests.filter(\.active).sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }.map(\.title) + state.trainingTasks + state.pendingHabits
        guard !tasks.isEmpty else { return "You have no outstanding quests or habits." }
        let titles = tasks.prefix(5).joined(separator: ", ")
        let more = tasks.count > 5 ? " And \(tasks.count - 5) more." : ""
        return "You have \(tasks.count) open \(tasks.count == 1 ? "task" : "tasks"). \(titles).\(more)"
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        RPGStore.shared.refresh()
        let message = Self.summary(RPGStore.shared.state)
        return .result(value: message, dialog: "\(message)")
    }
}

struct RecordExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Record Expense"
    static let description = IntentDescription("Add a USD purchase to this month’s LifeRPG spending.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Amount", requestValueDialog: "How many dollars did you spend?")
    var amount: Double

    static var parameterSummary: some ParameterSummary {
        Summary("Record \(\.$amount) USD in spending")
    }

    @MainActor
    static func record(_ dollars: Double, in store: RPGStore) throws {
        guard dollars.isFinite, dollars > 0, dollars <= Double(MonthlyFinances.limit) / 100,
              let value = cents(String(dollars)) else {
            throw SaveError.invalid("Use a positive USD amount with up to two decimal places.")
        }
        try store.recordExpense(cents: value)
    }

    @MainActor func perform() async throws -> some IntentResult {
        try Self.record(amount, in: .shared)
        return .result()
    }
}

struct LifeRPGShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: RecordExpenseIntent(), phrases: [
            "Record an expense in \(.applicationName)"
        ], shortTitle: "Record Expense", systemImageName: "creditcard")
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

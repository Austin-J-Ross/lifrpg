import SwiftUI

struct WalletInstructions: View {
    var body: some View {
        Text("Set up your monthly plan under Financial first.")
        Text("In Shortcuts, create a Transaction automation for the cards you use in USD. Choose Run Immediately, then add LifeRPG’s Record Expense action.")
        Text("Set Amount to Shortcut Input, tap the variable and choose Amount. Use only one automation per card.")
        Text("Check your total after the first tap. Add missed purchases manually. Exclude subscriptions already deducted from the allowance.")
    }
}

private struct WalletSetupPage: View {
    var body: some View {
        List { WalletInstructions().listRowBackground(RPGTheme.panel) }
            .rpgPage().pageTitle("Wallet setup")
    }
}

private let fpTint = Domain.financial.meterColor

private func monthName(_ index: Int, _ style: Date.FormatStyle.Symbol.Month = .abbreviated) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = Calendar.current.timeZone
    return (calendar.date(from: DateComponents(year: index / 12, month: index % 12 + 1, day: 1)) ?? Date())
        .formatted(.dateTime.month(style))
}
private func signed(_ points: Int) -> String { points > 0 ? "+\(points)" : points < 0 ? "−\(-points)" : "0" }

/// An amount, in the damage color when it is a loss.
private func signedDollars(_ cents: Int) -> String { cents < 0 ? "−" + shortDollars(-cents) : shortDollars(cents) }

// MARK: - The page

struct FinancialPage: View {
    private enum Page: Hashable { case spend, plan, late, rewards }

    @EnvironmentObject private var store: RPGStore
    @State private var opening: Page?

    var body: some View {
        let plan = store.state.finances
        ScrollView {
            VStack(spacing: 20) {
                PointsPanel(domain: .financial, points: store.state.reading(.financial).hp,
                            state: plan.map { $0.remaining < 0 ? "Over budget" : "On budget" } ?? "",
                            alert: (plan?.remaining ?? 0) < 0, advice: advice(plan)) {
                    if let plan { detail(plan) }
                    else {
                        Text("Your plan says what you can spend each month. Going over it costs FP, and what you don’t spend heals FP on the first.")
                            .font(.footnote).foregroundStyle(RPGTheme.muted)
                    }
                }
                LogTiles(tiles: tiles(plan))
                PageLinks { FinancialStatsPage() } history: { FinancialHistoryPage() }
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("Financial")
        .navigationDestination(item: $opening) { page in
            switch page {
            case .spend: SpendPage()
            case .plan: MonthlyPlanPage()
            case .late: LateQuestsPage()
            case .rewards: RewardBudgetView()
            }
        }
    }

    private func advice(_ plan: MonthlyFinances?) -> String {
        guard let plan else { return "Set your monthly plan, and FP starts to follow your spending." }
        return plan.remaining < 0 ? "\(shortDollars(-plan.remaining)) over this month."
            : "\(shortDollars(plan.remaining)) left this month."
    }

    private func tiles(_ plan: MonthlyFinances?) -> [LogTile] {
        let late = plan?.lateQuests ?? 0, over = (plan?.remaining ?? 0) < 0
        return [
            LogTile(id: "recordExpense", name: "Spend",
                    value: plan.map { "\(shortDollars($0.spent)) / \(shortDollars($0.settings.available))" } ?? "Set up",
                    icon: "creditcard", tint: over ? RPGTheme.damage : fpTint, alert: over) { opening = plan == nil ? .plan : .spend },
            LogTile(id: "lateQuests", name: "Late quests", value: late > 0 ? "−" + shortDollars(late) : "None", icon: "clock",
                    tint: late > 0 ? RPGTheme.damage : fpTint, alert: late > 0) { opening = .late },
            LogTile(id: "rewardBudget", name: "Rewards", value: rewards, icon: "gift", tint: fpTint) { opening = .rewards },
        ]
    }
    private var rewards: String {
        let budget = store.rewardBudget
        if budget.monthly == 0 { return "Not set" }
        return budget.fp < RewardBudget.threshold ? "Paused" : "\(shortDollars(budget.remaining)) left"
    }

    @ViewBuilder private func detail(_ plan: MonthlyFinances) -> some View {
        VStack(spacing: 6) {
            DetailLine("Started \(monthName(plan.month, .wide)) at", "\(Int(plan.openingFP.rounded()))")
            if plan.remaining < 0 {
                DetailLine("\(shortDollars(-plan.remaining)) over budget", signed(plan.fp - Int(plan.openingFP.rounded())), tint: RPGTheme.damage)
            } else {
                DetailLine("Over budget", "No")
            }
            DetailLine("Heals on \(monthName(plan.month + 1)) 1", signed(plan.healing))
        }
        Text("Going over by \(shortDollars(plan.settings.buffer)) costs 50 FP. What you don’t spend heals FP on the first, at the same rate.")
            .font(.footnote).foregroundStyle(RPGTheme.muted)
    }
}

// MARK: - Spend

/// A big amount, what it would do, and a keypad.
private struct SpendPage: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    /// Replaces the month's total instead of adding to it.
    var correcting = false
    @State private var text = ""
    @State private var failure: String?
    @State private var fixing = false
    /// The month as this page opened it, so that a correction can't erase a purchase that came in meanwhile.
    @State private var opened: MonthlyFinances?

    private var amount: Int? {
        let typed = text.hasSuffix(".") ? String(text.dropLast()) : text
        return Double(typed) == 0 && correcting ? 0 : cents(typed)
    }
    /// What was typed, with commas. A point or zeros still being typed stay as they are.
    private var shown: String {
        let dollars = text.prefix { $0 != "." }
        return "$" + (Int(dollars) ?? 0).formatted(.number.locale(Locale(identifier: "en_US"))) + text.dropFirst(dollars.count)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    Text(shown).font(.system(size: 52, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.top, 8).accessibilityIdentifier("spendAmount")
                    if let plan = store.state.finances {
                        effect(plan)
                        if !correcting {
                            Button { fixing = true } label: {
                                StatRow(name: "Fix this month’s total", value: shortDollars(plan.spent), tint: fpTint)
                            }.buttonStyle(.plain).padding(.horizontal, 14).metalPanel().accessibilityIdentifier("correctTotal")
                        }
                    }
                    if let failure { Text(failure).font(.footnote).foregroundStyle(RPGTheme.damage) }
                }.padding(18).frame(maxWidth: 460).frame(maxWidth: .infinity)
            }
            ConfirmBar(title: (correcting ? "Set total to " : "Add ") + shown, ready: amount != nil,
                       identifier: "saveFinance", action: save) {
                MoneyKeypad(text: $text)
            }
        }
        .foregroundStyle(RPGTheme.ink)
        .rpgPage().pageTitle(correcting ? "Fix total" : "Spend")
        .navigationDestination(isPresented: $fixing) { SpendPage(correcting: true) }
        .onAppear { if opened == nil { opened = store.state.finances } }
    }

    private func effect(_ plan: MonthlyFinances) -> some View {
        let next = plan.spending((amount ?? 0) - (correcting && amount != nil ? plan.spent : 0))
        let color = next.remaining < 0 ? RPGTheme.damage : RPGTheme.ink
        return VStack(spacing: 6) {
            if correcting { DetailLine("Total now", shortDollars(plan.spent)) }
            DetailLine(next.remaining < 0 ? "Over budget by" : "Left this month", shortDollars(abs(next.remaining)), tint: color)
            DetailLine("FP after this", "\(next.fp)", tint: color)
        }.padding(16).metalPanel()
    }

    private func save() {
        guard let amount else { return }
        do {
            if correcting {
                guard try store.change({ state in
                    guard let opened, state.finances == opened else {
                        throw SaveError.invalid("Spending changed. Reopen this page to check the latest total.")
                    }
                    try state.finances?.correctTotal(amount)
                }) else { failure = store.error; return }
            } else {
                try store.recordExpense(cents: amount)
            }
            dismiss()
        } catch { failure = error.localizedDescription }
    }
}

/// Types dollars and up to two decimals into a string that always has a point.
private struct MoneyKeypad: View {
    @Binding var text: String

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "delete"], id: \.self) { key in
                Button { press(key) } label: {
                    Group {
                        if key == "delete" { Image(systemName: "delete.left") } else { Text(key) }
                    }
                    .font(.title2.weight(.medium)).frame(maxWidth: .infinity, minHeight: 48)
                    .background(RPGTheme.slate, in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).buttonRepeatBehavior(key == "delete" ? .enabled : .disabled)
                .accessibilityLabel(key == "delete" ? "Delete" : key == "." ? "Decimal point" : key)
                .accessibilityIdentifier("key." + key)
            }
        }.dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func press(_ key: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        switch key {
        case "delete": if !text.isEmpty { text.removeLast() }
        case ".": if parts.count < 2 { text = (text.isEmpty ? "0" : text) + "." }
        default:
            if parts.count == 2 { if parts[1].count < 2 { text += key } }
            else if text == "0" { text = key }
            else if text.count < 8 { text += key }
        }
    }
}

// MARK: - Late quests

private struct LateQuestsPage: View {
    @EnvironmentObject private var store: RPGStore
    @State private var editing: Quest?

    var body: some View {
        let plan = store.state.finances
        let taken = plan?.lateThisMonth() ?? []
        let next = store.state.quests.filter { $0.active && $0.character?.options.damage != nil && $0.character?.charged == nil && $0.due != nil }
            .sorted { ($0.deadline ?? 0) < ($1.deadline ?? 0) }
        // From before each charge was logged, or lowered by a corrected total.
        let earlier = (plan?.lateQuests ?? 0) - taken.reduce(0) { $0 + $1.cents }
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !taken.isEmpty || earlier > 0 {
                    panel("Took money") {
                        ForEach(taken) { late in
                            if late.id != taken.first?.id { Divider() }
                            row(late.title, late.times == 1 ? "Late" : "\(late.times) days late", "−" + shortDollars(late.cents),
                                RPGTheme.damage, quest(late.title))
                        }
                        if earlier > 0 {
                            if !taken.isEmpty { Divider() }
                            row("Earlier this month", "Before the app kept each one", "−" + shortDollars(earlier), RPGTheme.damage, nil)
                        }
                    }
                }
                if !next.isEmpty {
                    panel("Not late yet") {
                        ForEach(next) { quest in
                            if quest.id != next.first?.id { Divider() }
                            row(quest.title, due(quest), cost(quest), fpTint, quest)
                        }
                    }
                }
                if taken.isEmpty && next.isEmpty && earlier <= 0 {
                    Text("No quest has financial damage. Turn it on when you create or edit a quest.")
                        .font(.subheadline).foregroundStyle(RPGTheme.muted)
                } else {
                    Text(plan == nil ? "Late quests cost nothing until you set your monthly plan."
                         : "Late quests come out of your monthly allowance.")
                        .font(.footnote).foregroundStyle(RPGTheme.muted)
                }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("Late quests")
        .sheet(item: $editing) { CharacterQuestEditor(state: store.state, quest: $0).environmentObject(store) }
    }

    private func panel<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelHeading(title)
            VStack(spacing: 0) { rows() }.padding(.horizontal, 14).metalPanel()
        }
    }
    /// The open quest behind a charge. Finished and deleted ones have none.
    private func quest(_ title: String) -> Quest? {
        store.state.quests.first { $0.active && $0.title == title && $0.character?.charged != nil }
    }
    private func due(_ quest: Quest) -> String {
        guard let due = quest.due else { return "" }
        if Calendar.current.isDateInTomorrow(due) { return "Due tomorrow" }
        return "Due " + (Calendar.current.isDateInToday(due) ? "today" : dayTitle(due))
    }
    private func cost(_ quest: Quest) -> String {
        guard let damage = quest.character?.options.damage else { return "" }
        return shortDollars(damage.cents) + (damage.daily ? " a day late" : " if late")
    }

    @ViewBuilder private func row(_ title: String, _ note: String, _ value: String, _ color: Color, _ quest: Quest?) -> some View {
        let content = HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.medium))
                Text(note).font(.footnote).foregroundStyle(RPGTheme.muted)
            }
            Spacer(minLength: 4)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(color)
            if quest != nil {
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(RPGTheme.muted).accessibilityHidden(true)
            }
        }.multilineTextAlignment(.leading).padding(.vertical, 8).frame(minHeight: 58).contentShape(Rectangle())
        if let quest {
            Button { editing = quest } label: { content }.buttonStyle(.plain).accessibilityIdentifier("lateQuest")
        } else {
            content.accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Stats

/// A number kept in the older cost and home stats.
private struct LifeField: Identifiable {
    let key, name: String
    var money = false
    var id: String { key }

    static let costs = [LifeField(key: "subscriptions", name: "Subscriptions", money: true), LifeField(key: "food", name: "Food", money: true),
                        LifeField(key: "housing", name: "Housing", money: true), LifeField(key: "utilities", name: "Utilities", money: true),
                        LifeField(key: "stuffFun", name: "Stuff and fun", money: true)]
    static let home = [LifeField(key: "clutter", name: "Clutter"), LifeField(key: "cleanliness", name: "Cleanliness"),
                       LifeField(key: "maintenance", name: "Maintenance"), LifeField(key: "stock", name: "Stock")]
}

private struct FinancialStatsPage: View {
    @EnvironmentObject private var store: RPGStore
    @State private var editing: LifeField?
    @State private var planning = false

    var body: some View {
        let settings = store.state.finances?.settings
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                section("Monthly plan") {
                    plan("Allowance", settings.map { shortDollars($0.allowance) }, "plan.allowance"); Divider()
                    plan("Luxury subscriptions", settings.map { shortDollars($0.luxury) }, "plan.luxury"); Divider()
                    plan("To spend", settings.map { shortDollars($0.available) + " a month" }, "plan.available"); Divider()
                    plan("Buffer", settings.map { shortDollars($0.buffer) }, "plan.buffer")
                }
                section("Cost targets") { rows(LifeField.costs) }
                section("Home") { rows(LifeField.home) }
                section("Automatic spending") {
                    NavigationLink { WalletSetupPage() } label: { StatRow(name: "Wallet setup", value: "") }
                        .buttonStyle(.plain).accessibilityLabel("Wallet setup")
                }
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("Financial stats")
        .sheet(item: $editing) { LifeEditor(field: $0).environmentObject(store) }
        .navigationDestination(isPresented: $planning) { MonthlyPlanPage() }
    }

    private func section<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelHeading(title)
            VStack(spacing: 0) { rows() }.padding(.horizontal, 14).metalPanel()
        }
    }
    private func plan(_ name: String, _ value: String?, _ id: String) -> some View {
        Button { planning = true } label: { StatRow(name: name, value: value ?? "Add", tint: value == nil ? RPGTheme.muted : fpTint) }
            .buttonStyle(.plain).accessibilityIdentifier(id)
    }
    private func rows(_ fields: [LifeField]) -> some View {
        ForEach(fields) { field in
            if field.id != fields.first?.id { Divider() }
            let value = store.state.life?[field.key]
            Button { editing = field } label: {
                StatRow(name: field.name, value: value.map { field.money ? shortDollars($0) + " a month" : "\($0)" } ?? "Add",
                        tint: value == nil ? RPGTheme.muted : fpTint)
            }.buttonStyle(.plain).accessibilityIdentifier("life." + field.key)
        }
    }
}

private struct LifeEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let field: LifeField
    @State private var text = ""
    @State private var failure: String?
    @FocusState private var typing: Bool

    private var hint: String {
        field.money ? "Dollars a month. Leave it empty to clear it." : "A whole number. Leave it empty to clear it."
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(field.name, text: $text).focused($typing)
                        .keyboardType(field.money ? .decimalPad : .numberPad).accessibilityIdentifier("lifeValue")
                } footer: {
                    if let failure { Text(failure).foregroundStyle(RPGTheme.damage) } else { Text(hint) }
                }.listRowBackground(RPGTheme.panel)
            }
            .rpgPage().navigationTitle(field.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .onAppear {
                text = store.state.life?[field.key].map {
                    field.money ? (Decimal($0) / 100).formatted(.number.grouping(.never)) : String($0)
                } ?? ""
                typing = true
            }
        }.presentationDetents([.medium])
    }

    private func save() {
        let value = field.money ? (Double(text) == 0 ? 0 : cents(text)) : Int(text).flatMap { (0...99_999_999_999).contains($0) ? $0 : nil }
        guard text.isEmpty || value != nil else { failure = hint; return }
        if store.change({ state in
            var life = state.life ?? [:]
            life[field.key] = value
            state.life = life
        }) { dismiss() } else { failure = store.error }
    }
}

// MARK: - Monthly plan

/// What comes in, what is already promised, and how much going over hurts.
private struct MonthlyPlanPage: View {
    private enum Part: String, CaseIterable, Identifiable {
        case allowance = "Allowance", luxury = "Luxury subscriptions", buffer = "Buffer"
        var id: Self { self }
        var step: Int { self == .allowance ? 2_500 : self == .luxury ? 500 : 1_000 }
    }

    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = MonthlyFinances.Settings(allowance: 60_000, buffer: 10_000, luxury: 0)
    @State private var loaded = false
    @State private var typing: Part?
    @State private var text = ""
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 2) {
                        Text(shortDollars(draft.available)).font(.system(size: 44, weight: .bold)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .contentTransition(.numericText()).accessibilityIdentifier("planAvailable")
                        Text("to spend each month").font(.subheadline).foregroundStyle(RPGTheme.muted)
                    }.padding(.top, 6)
                    VStack(spacing: 0) {
                        ForEach(Part.allCases) { part in
                            if part != Part.allCases.first { Divider() }
                            stepper(part)
                        }
                    }.padding(.horizontal, 14).metalPanel()
                    VStack(spacing: 6) {
                        DetailLine("Over budget by \(shortDollars(draft.buffer / 2))", "−25 FP", tint: RPGTheme.damage)
                        DetailLine("Over budget by \(shortDollars(draft.buffer))", "−50 FP", tint: RPGTheme.damage)
                    }.padding(16).metalPanel()
                    Text(outcome).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("planOutcome")
                    if let failure {
                        Text(failure).font(.footnote).foregroundStyle(RPGTheme.damage).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.padding(18).frame(maxWidth: 460).frame(maxWidth: .infinity)
            }
            ConfirmBar(title: "Save plan", ready: loaded && draft.valid, identifier: "savePlan", action: save) {}
        }
        .foregroundStyle(RPGTheme.ink)
        .rpgPage().pageTitle("Monthly plan")
        .onAppear {
            guard !loaded else { return }
            if let settings = store.state.finances?.settings { draft = settings }
            loaded = true
        }
        .alert(typing?.rawValue ?? "", isPresented: Binding(get: { typing != nil }, set: { if !$0 { typing = nil } }), presenting: typing) { part in
            TextField(shortDollars(value(part)), text: $text).keyboardType(.decimalPad)
            Button("Cancel", role: .cancel) {}
            Button("Set") {
                if text.isEmpty { return }
                if let value = Double(text) == 0 ? 0 : cents(text) { set(part, value) }
                else { failure = "Enter a dollar amount with up to two decimal places." }
            }
        }
    }

    private func value(_ part: Part) -> Int {
        switch part {
        case .allowance: draft.allowance
        case .luxury: draft.luxury
        case .buffer: draft.buffer
        }
    }
    private func range(_ part: Part) -> ClosedRange<Int> {
        switch part {
        case .allowance: draft.luxury...MonthlyFinances.limit
        case .luxury: 0...draft.allowance
        case .buffer: 100...MonthlyFinances.limit
        }
    }
    private func set(_ part: Part, _ amount: Int) {
        let range = range(part), kept = min(range.upperBound, max(range.lowerBound, amount))
        failure = kept == amount ? nil : part == .buffer ? "The buffer is at least $1." : "Subscriptions can’t be more than your allowance."
        switch part {
        case .allowance: draft.allowance = kept
        case .luxury: draft.luxury = kept
        case .buffer: draft.buffer = kept
        }
    }

    private func stepper(_ part: Part) -> some View {
        let name = part.rawValue, value = value(part), range = range(part)
        return HStack(spacing: 0) {
            Text(name).font(.body.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading)
            StepButton(symbol: "minus", label: "Lower \(name.lowercased())", disabled: value <= range.lowerBound) {
                set(part, max(range.lowerBound, value - part.step))
            }.accessibilityIdentifier("less." + name)
            // Big amounts are quicker to type.
            Button {
                text = ""
                typing = part
            } label: {
                Text(shortDollars(value)).font(.body.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: 84).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(name).accessibilityValue(shortDollars(value)).accessibilityHint("Type an amount")
            .accessibilityIdentifier("amount." + name)
            StepButton(symbol: "plus", label: "Raise \(name.lowercased())", disabled: value >= range.upperBound) {
                set(part, min(range.upperBound, value + part.step))
            }.accessibilityIdentifier("more." + name)
        }.frame(minHeight: 62)
    }

    private var outcome: String {
        guard let plan = store.state.finances?.with(draft) else {
            return "Subscriptions come off your allowance once a month. Spending past what is left costs FP."
        }
        let month = monthName(plan.month, .wide), spent = shortDollars(plan.spent)
        return plan.remaining < 0
            ? "You have spent \(spent) in \(month), so you would be \(shortDollars(-plan.remaining)) over, at \(plan.fp) FP."
            : "You have spent \(spent) in \(month), so you would have \(shortDollars(plan.remaining)) left."
    }

    private func save() {
        let saved = store.change { state in
            if state.finances == nil {
                state.finances = MonthlyFinances(settings: draft, fp: state.reading(.financial).hp)
            } else {
                state.finances?.settings = draft
            }
        }
        if saved { dismiss() } else { failure = store.error }
    }
}

// MARK: - History

private struct FinancialHistoryPage: View {
    @EnvironmentObject private var store: RPGStore
    @State private var chosen = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Picker("Chart", selection: $chosen) {
                    ForEach(["FP", "Daily", "Monthly"].indices, id: \.self) { Text(["FP", "Daily", "Monthly"][$0]).tag($0) }
                }.pickerStyle(.segmented).accessibilityIdentifier("historyChart")
                if let plan = store.state.finances { chart(plan) }
                VStack(alignment: .leading, spacing: 8) {
                    PanelHeading("Days")
                    let days = days
                    if days.isEmpty {
                        Text("Nothing logged yet.").font(.subheadline).foregroundStyle(RPGTheme.muted)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(days, id: \.day) { entry in
                                if entry.day != days.first?.day { Divider() }
                                NavigationLink { SpendingDayPage(day: entry.day) } label: { row(entry.day, entry.expenses) }
                                    .buttonStyle(.plain).accessibilityIdentifier("historyDay")
                            }
                        }.padding(.horizontal, 14).metalPanel()
                    }
                }
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("History")
    }

    private var days: [(day: Date, expenses: [Expense])] {
        Dictionary(grouping: store.state.finances?.expenses ?? []) { Calendar.current.startOfDay(for: Rules.date($0.at)) }
            .map { (day: $0.key, expenses: $0.value) }.sorted { $0.day > $1.day }
    }

    private func chart(_ plan: MonthlyFinances) -> some View {
        let caption: String, graph: DayChart
        // This month so far closes the last twelve.
        let results = (plan.months ?? []) + [MonthResult(month: plan.month, spent: plan.spent, available: plan.settings.available, fp: plan.fp)]
        let year = (0..<12).map { slot in results.first { $0.month == plan.month - 11 + slot } }
        let ends = (first: monthName(plan.month - 11), last: monthName(plan.month))
        switch chosen {
        case 0:
            caption = "FP at the end of each month"
            graph = DayChart(values: year.map { $0.map { Double($0.fp) } }, range: 0...100, ticks: [0, 50, 100], tint: fpTint, ends: ends)
        case 1:
            caption = "Spent each day, in dollars"
            let calendar = Calendar.current, today = calendar.startOfDay(for: Date())
            let totals = Dictionary(uniqueKeysWithValues: days.map { ($0.day, $0.expenses.reduce(0) { $0 + $1.cents }) })
            // A correction can lower a day below zero, which has no bar.
            let values = (0..<Fitness.days).reversed().map { back -> Double in
                Double(max(0, calendar.date(byAdding: .day, value: -back, to: today).flatMap { totals[$0] } ?? 0)) / 100
            }
            let top = Self.top(values.max() ?? 0)
            graph = DayChart(values: values.map { $0 > 0 ? $0 : nil }, range: 0...top, ticks: [0, top / 2, top], bars: true, tint: fpTint)
        default:
            caption = "Spent each month, in dollars"
            let limit = Double(plan.settings.available) / 100
            let top = Self.top(max(limit, year.compactMap { $0 }.map { Double($0.spent) / 100 }.max() ?? 0) * 1.15)
            graph = DayChart(values: year.map { $0.flatMap { $0.spent > 0 ? Double($0.spent) / 100 : nil } }, range: 0...top,
                             ticks: limit > 0 ? [0, limit, top] : [0, top], bars: true, goal: limit > 0 ? limit : nil, tint: fpTint, ends: ends,
                             over: Set(year.indices.filter { slot in year[slot].map { $0.spent > $0.available } ?? false }))
        }
        return VStack(alignment: .leading, spacing: 12) {
            Text(caption).font(.subheadline.weight(.semibold))
            if graph.values.contains(where: { $0 != nil }) {
                graph.frame(height: 180).accessibilityLabel(caption)
            } else {
                Text(chosen == 1 ? "Nothing spent in the last \(Fitness.days) days." : "Nothing spent yet.")
                    .font(.subheadline).foregroundStyle(RPGTheme.muted).frame(maxWidth: .infinity, minHeight: 80)
            }
        }.padding(16).metalPanel()
    }

    /// The next round number, with an even half.
    private static func top(_ value: Double) -> Double {
        guard value > 20 else { return 20 }
        let unit = pow(10, floor(log10(value)))
        return ([1, 2, 4, 6, 8, 10].first { $0 * unit >= value } ?? 10) * unit
    }

    private func row(_ day: Date, _ expenses: [Expense]) -> some View {
        let purchases = expenses.filter(\.purchase).count, late = expenses.filter { $0.quest != nil }.count
        var parts: [String] = []
        if purchases > 0 { parts.append("\(purchases) expense\(purchases == 1 ? "" : "s")") }
        if late > 0 { parts.append(late == 1 ? "late quest" : "\(late) late quests") }
        if expenses.contains(where: { $0.correction == true }) { parts.append("total fixed") }
        let summary = parts.joined(separator: ", ")
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(dayTitle(day)).font(.body.weight(.medium))
                Text(summary.prefix(1).uppercased() + summary.dropFirst()).font(.footnote).foregroundStyle(RPGTheme.muted)
            }
            Spacer(minLength: 4)
            Text(signedDollars(expenses.reduce(0) { $0 + $1.cents })).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(fpTint)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(RPGTheme.muted).accessibilityHidden(true)
        }.multilineTextAlignment(.leading).padding(.vertical, 8).frame(minHeight: 58).contentShape(Rectangle())
    }
}

/// What was spent on one day. Purchases from this month can be deleted, which gives the money back.
private struct SpendingDayPage: View {
    @EnvironmentObject private var store: RPGStore
    let day: Date

    var body: some View {
        let plan = store.state.finances
        let expenses = plan?.expenses(on: day) ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if expenses.isEmpty { EmptyDay() }
                LoggedPanel(title: "Spent", entries: expenses.filter(\.purchase)) { expense in
                    LoggedRow(title: time(expense), value: shortDollars(expense.cents), tint: fpTint,
                              delete: plan?.removable(expense) == true ? { store.change { $0.finances?.remove(expense.id) } } : nil)
                }
                LoggedPanel(title: "Late quests", entries: expenses.filter { $0.quest != nil }) { expense in
                    LoggedRow(title: expense.quest ?? "", value: "−" + shortDollars(expense.cents), tint: RPGTheme.damage)
                }
                LoggedPanel(title: "Total fixed", entries: expenses.filter { $0.correction == true }) { expense in
                    LoggedRow(title: time(expense), value: (expense.cents > 0 ? "+" : "") + signedDollars(expense.cents), tint: fpTint)
                }
                if plan?.month != MonthlyFinances.monthIndex(day, .current) && !expenses.isEmpty {
                    Text("This month is over, so its spending can’t change.").font(.footnote).foregroundStyle(RPGTheme.muted)
                }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(RPGTheme.ink)
        }.rpgPage().pageTitle(dayTitle(day))
    }

    private func time(_ expense: Expense) -> String { Rules.date(expense.at).formatted(date: .omitted, time: .shortened) }
}

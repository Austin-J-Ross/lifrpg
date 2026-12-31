import SwiftUI

struct WalletInstructions: View {
    var body: some View {
        Text("Set up your allowance under Financial first.")
        Text("In Shortcuts, create a Transaction automation for the cards you use in USD. Choose Run Immediately, then add LifeRPG’s Record Expense action.")
        Text("Set Amount to Shortcut Input, tap the variable and choose Amount. Use only one automation per card.")
        Text("Check your total after the first tap. Add missed purchases manually. Exclude subscriptions already deducted from the allowance.")
    }
}

private enum MoneyEditor: String, Identifiable {
    case settings = "Monthly allowance"
    case expense = "Record expense"
    case correction = "Correct spending"
    var id: Self { self }
}

struct FinanceSections: View {
    @EnvironmentObject private var store: RPGStore
    @State private var editor: MoneyEditor?
    private var finances: MonthlyFinances? { store.state.finances }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(Date.now.formatted(.dateTime.month(.wide)).uppercased())
                            .font(.caption.bold()).tracking(1.5).foregroundStyle(RPGTheme.gold)
                        if let plan = finances {
                            Text(dollars(abs(plan.remaining)) + (plan.remaining < 0 ? " over budget" : " left"))
                                .font(.system(size: 30, weight: .semibold, design: .rounded))
                                .minimumScaleFactor(0.62).lineLimit(1)
                                .foregroundStyle(plan.remaining < 0 ? RPGTheme.damage : RPGTheme.ink)
                        } else {
                            Text("Monthly allowance").font(.title3.bold())
                        }
                    }
                    Spacer(minLength: 0)
                    score
                }
                if let plan = finances {
                    VStack(spacing: 5) {
                        ProgressView(value: min(1, Double(plan.spent) / Double(max(1, plan.settings.available))))
                            .tint(plan.remaining < 0 ? RPGTheme.damage : Domain.financial.meterColor)
                            .accessibilityLabel("Allowance spent")
                        Button { editor = .correction } label: {
                            HStack {
                                Text("\(dollars(plan.spent)) spent of \(dollars(plan.settings.available))")
                                    .font(.subheadline.monospacedDigit()).foregroundStyle(RPGTheme.muted)
                                Spacer()
                                Image(systemName: "pencil").foregroundStyle(RPGTheme.gold)
                            }.frame(minHeight: 40).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("correctTotal")
                            .accessibilityLabel("Correct total")
                            .accessibilityValue("\(dollars(plan.spent)) spent of \(dollars(plan.settings.available))")
                    }
                    if let late = plan.lateQuests, late > 0 {
                        Divider()
                        StatRow(name: "Late quests", value: "−" + shortDollars(late), icon: "dollarsign",
                                tint: RPGTheme.damage, showsChevron: false)
                            .accessibilityElement(children: .combine).accessibilityIdentifier("lateQuests")
                    }
                } else {
                    Text("Choose what you can spend each month to start tracking FP.")
                        .font(.subheadline).foregroundStyle(RPGTheme.muted)
                }
                Button { editor = finances == nil ? .settings : .expense } label: {
                    Label(finances == nil ? "Set up allowance" : "Record expense", systemImage: "plus")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.borderedProminent).tint(RPGTheme.gold).foregroundStyle(RPGTheme.paper)
                .accessibilityIdentifier(finances == nil ? "setupAllowance" : "recordExpense")
            }.padding(.vertical, 10)
            .sheet(item: $editor) { mode in
                FinanceEditor(mode: mode, plan: finances)
            }
        }.listRowBackground(RPGTheme.panel)
        Section {
            if finances != nil {
                Button { editor = .settings } label: {
                    HStack {
                        Label("Edit allowance", systemImage: "slider.horizontal.3")
                            .foregroundStyle(RPGTheme.ink, RPGTheme.gold)
                        Spacer()
                        Image(systemName: "pencil").foregroundStyle(RPGTheme.gold)
                    }
                }
            }
            NavigationLink { RewardBudgetView() } label: {
                Label("Reward budget", systemImage: "wallet.pass")
            }
            NavigationLink {
                List { WalletInstructions().listRowBackground(RPGTheme.panel) }
                    .rpgPage().navigationTitle("Wallet setup").navigationBarTitleDisplayMode(.inline)
            } label: {
                Label("Wallet setup", systemImage: "creditcard")
            }
        }.listRowBackground(RPGTheme.panel)
    }

    private var score: some View {
        let fp = store.state.reading(.financial).hp
        return ZStack {
            Circle().stroke(Domain.financial.meterColor.opacity(0.16), lineWidth: 4)
            Circle().trim(from: 0, to: Double(fp) / 100)
                .stroke(Domain.financial.meterColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(fp)").font(.title3.bold().monospacedDigit())
                Text("FP").font(.caption2.bold()).foregroundStyle(RPGTheme.muted)
            }
        }.frame(width: 62, height: 62).padding(2)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(fp) / 100 FP")
    }
}

private struct FinanceEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let mode: MoneyEditor
    let plan: MonthlyFinances?
    @State private var allowance = ""
    @State private var buffer = ""
    @State private var luxury = ""
    @State private var amount = ""
    @State private var error: String?

    init(mode: MoneyEditor, plan: MonthlyFinances?) {
        self.mode = mode
        self.plan = plan
        func number(_ value: Int) -> String {
            (Decimal(value) / 100).formatted(.number.grouping(.never))
        }
        if let plan {
            _allowance = State(initialValue: number(plan.settings.allowance))
            _buffer = State(initialValue: number(plan.settings.buffer))
            _luxury = State(initialValue: number(plan.settings.luxury))
        }
    }

    private func field(_ label: String, _ value: Binding<String>) -> some View {
        HStack {
            Text(label)
            Spacer(minLength: 4)
            HStack(spacing: 3) {
                Text("$").foregroundStyle(RPGTheme.muted)
                TextField("0.00", text: value).keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing).frame(maxWidth: 140)
                    .accessibilityLabel(label).accessibilityIdentifier(label)
            }
        }
    }

    private func value(_ input: String) -> Int? {
        ["0", "0.0", "0.00", "0,0", "0,00"].contains(input) ? 0 : cents(input)
    }

    private var settings: MonthlyFinances.Settings? {
        guard let a = value(allowance), let b = cents(buffer),
              let l = value(luxury.isEmpty ? "0" : luxury), l <= a else { return nil }
        return .init(allowance: a, buffer: b, luxury: l)
    }

    var body: some View {
        NavigationStack {
            Form {
                if mode == .settings {
                    Section {
                        field("Allowance", $allowance)
                        field("Buffer", $buffer)
                        field("Luxury subscriptions", $luxury)
                        if let settings {
                            LabeledContent("Available each month", value: dollars(settings.available))
                                .foregroundStyle(RPGTheme.gold)
                        }
                    } footer: {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Subscriptions reduce the allowance once. Changes apply to this entire month.")
                            Text("Each buffer over budget costs 50 FP. On the first, unused allowance restores FP at the same rate, up to 100.")
                            if value(buffer) == 0 { Text("Enter a buffer above zero.").foregroundStyle(RPGTheme.damage) }
                            if let a = value(allowance), let l = value(luxury), l > a {
                                Text("Subscriptions cannot exceed your allowance.").foregroundStyle(RPGTheme.damage)
                            }
                        }
                    }
                } else {
                    Section {
                        if let plan { LabeledContent("Spent this month", value: dollars(plan.spent)) }
                        field(mode == .expense ? "Amount" : "New total", $amount)
                    } footer: {
                        Text(mode == .expense ? "Add a USD purchase. Skip anything already recorded by Wallet." :
                            "Replace this month’s total to fix missed purchases, duplicates or refunds. FP will be recalculated.")
                    }
                }
                if let error { Text(error).foregroundStyle(RPGTheme.damage) }
            }
            .rpgPage().navigationTitle(mode.rawValue).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .accessibilityIdentifier("saveFinance")
                        .disabled(mode == .settings ? settings == nil :
                            (mode == .expense ? cents(amount) == nil : value(amount) == nil))
                }
            }
        }.tint(RPGTheme.gold)
    }

    private func save() {
        do {
            switch mode {
            case .settings:
                guard let settings else { return }
                guard store.change({ state in
                    if state.finances == nil {
                        state.finances = MonthlyFinances(settings: settings, fp: state.reading(.financial).hp)
                    } else {
                        state.finances?.settings = settings
                    }
                }) else { error = store.error; return }
            case .expense:
                guard let amount = cents(amount) else { return }
                try store.recordExpense(cents: amount)
            case .correction:
                guard let amount = value(amount) else { return }
                guard try store.change({ state in
                    guard let plan, state.finances == plan else {
                        throw SaveError.invalid("Spending changed. Reopen this form to check the latest total.")
                    }
                    try state.finances?.correctTotal(amount)
                }) else { error = store.error; return }
            }
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

import SwiftUI

private extension RPGStore {
    var rewardBudget: RewardBudget {
        state.chest.budget(fp: state.reading(.financial).hp)
    }

    @discardableResult
    func changeChest(_ update: (inout RewardChest) -> Void) -> Bool {
        change { state in
            var chest = state.chest
            update(&chest)
            state.rewardChest = chest
            state.rewardTable = nil
        }
    }
}

private func amountText(_ amount: Int, money: Bool) -> String {
    money ? (Decimal(amount) / 100).formatted(.number.grouping(.never)) : String(amount)
}

private func rewardAmount(_ text: String, money: Bool) -> Int? {
    if money { return cents(text) }
    guard let count = Int(text), (1...999_999).contains(count) else { return nil }
    return count
}

struct RewardBudgetView: View {
    @EnvironmentObject private var store: RPGStore
    @State private var draft = ""
    @Environment(\.dismiss) private var dismiss
    private var value: Int? {
        if ["0", "0.0", "0.00", "0,0", "0,00"].contains(draft) { return 0 }
        return cents(draft)
    }

    var body: some View {
        let budget = store.rewardBudget
        Form {
            Section {
                HStack {
                    Text("Monthly target")
                    Spacer()
                    Text("$").foregroundStyle(RPGTheme.muted)
                    TextField("Monthly target", text: $draft).keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing).frame(maxWidth: 130)
                }
                if value == nil { Text("Enter a dollar amount with up to two decimal places.").foregroundStyle(RPGTheme.damage) }
            } header: { Text("Monetary rewards") }
              footer: { Text("Your target applies to every month since January, including this month. Set it to $0 to pause monetary rewards.") }
            Section {
                let accrued = (value ?? budget.monthly) * budget.month
                LabeledContent("Cumulative target", value: dollars(accrued))
                LabeledContent("Earned this year", value: dollars(budget.earned))
                ProgressView(value: min(1, Double(budget.earned) / Double(max(1, accrued)))).tint(RPGTheme.gold)
                LabeledContent("Remaining", value: dollars(max(0, accrued - budget.earned)))
                Label("\(budget.fp) FP · 74 required", systemImage: budget.fp >= RewardBudget.threshold ? "checkmark.circle" : "lock.fill")
                    .foregroundStyle(budget.fp >= RewardBudget.threshold ? RPGTheme.ink : RPGTheme.gold)
            } header: { Text("Year to date") }
              footer: { Text("Only rewards that fit within the remaining budget can drop. Spending never refills the budget. Each January starts a new budget and you keep your rewards.") }
            Button("Save target") {
                if let value, store.changeChest({ $0.monthlyCents = value }) { dismiss() }
            }.disabled(value == nil)
            if let error = store.error { Text(error).foregroundStyle(RPGTheme.damage) }
        }
        .rpgPage().navigationTitle("Reward budget").navigationBarTitleDisplayMode(.inline)
        .onAppear { draft = amountText(store.state.chest.monthlyCents, money: true) }
    }
}

private struct RewardGlyph: View {
    var type: RewardCategory
    var body: some View {
        let tint = type.money ? RPGTheme.gold : RPGTheme.xp
        Image(systemName: type.symbol).font(.body.weight(.medium))
            .foregroundStyle(tint).frame(width: 36, height: 36)
            .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}

struct RewardsView: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @State private var table: Bool
    @State private var tier = PresentTier.common
    @State private var editing: RewardDrop?
    @State private var redeeming: RewardCategory?
    @State private var hidden = false
    let startOnTable: Bool

    init(startOnTable: Bool = false) {
        self.startOnTable = startOnTable
        _table = State(initialValue: startOnTable)
    }

    private var chest: RewardChest { store.state.chest }

    var body: some View {
        List {
            Picker("Rewards", selection: $table) {
                Text("Treasure chest").tag(false)
                Text("Reward table").tag(true)
            }.pickerStyle(.segmented).listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            if table { rewardTable } else { inventory }
        }
        .rpgPage().navigationTitle("Rewards").navigationBarTitleDisplayMode(.inline).tint(RPGTheme.gold)
        .toolbar {
            if startOnTable {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
            ToolbarItemGroup(placement: .primaryAction) {
                NavigationLink { RewardBudgetView() } label: {
                    Image(systemName: "wallet.pass")
                }.accessibilityLabel("Reward budget")
                NavigationLink { RewardHistory(hidden: hidden) } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }.accessibilityLabel("Reward history")
            }
        }
        .sheet(item: $editing) { RewardEditor(drop: $0, chest: chest) }
        .sheet(item: $redeeming) { RedemptionView(type: $0) }
    }

    @ViewBuilder private var inventory: some View {
        let balances = chest.balances
        let warning = store.rewardBudget.pause
        if let warning, chest.categories.contains(where: \.money) {
            Label(warning, systemImage: "lock.fill").font(.subheadline).foregroundStyle(RPGTheme.gold)
                .listRowBackground(RPGTheme.panel)
        }
        ForEach([true, false], id: \.self) { monetary in
            let types = chest.categories.filter { $0.money == monetary && balances[$0.id, default: 0] > 0 }
            Section {
                if types.isEmpty {
                    Text(monetary ? "No allowances earned yet" : "No saved rewards yet")
                        .foregroundStyle(RPGTheme.muted).font(.subheadline)
                }
                ForEach(types) { type in
                    let amount = balances[type.id, default: 0]
                    HStack {
                        RewardGlyph(type: type)
                        Text(type.name)
                        Spacer()
                        Text(monetary && hidden ? "••••" : type.formatted(amount)).monospacedDigit()
                        Button("Use") { redeeming = type }
                            .buttonStyle(.bordered).accessibilityLabel("Use \(type.name)")
                    }.padding(.vertical, 3)
                }
            } header: {
                HStack {
                    Text(monetary ? "Allowances" : "Saved rewards")
                    Spacer()
                    if monetary && !types.isEmpty {
                        Button { hidden.toggle() } label: {
                            Image(systemName: hidden ? "eye.slash" : "eye").frame(width: 44, height: 44)
                        }.accessibilityLabel(hidden ? "Show amounts" : "Hide amounts")
                    }
                }
            }.listRowBackground(RPGTheme.panel)
        }
    }

    @ViewBuilder private var rewardTable: some View {
        let budget = store.rewardBudget
        GiftButtons(tier: tier) { tier = $0 }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        Section {
            ForEach(chest.drops.filter { $0.tier == tier }) { drop in
                if let type = chest.category(drop.categoryID) {
                    Button { editing = drop } label: {
                        HStack(spacing: 10) {
                            RewardGlyph(type: type)
                            VStack(alignment: .leading) {
                                Text(type.name).foregroundStyle(RPGTheme.ink)
                                if type.money && drop.amount > budget.available {
                                    Label(budget.fp < RewardBudget.threshold ? "Needs 74 FP" : "Outside budget", systemImage: "lock.fill")
                                        .font(.caption).foregroundStyle(RPGTheme.muted)
                                }
                            }
                            Spacer()
                            Text(type.formatted(drop.amount)).monospacedDigit().foregroundStyle(RPGTheme.ink)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(RPGTheme.muted)
                        }.padding(.vertical, 3)
                    }
                }
            }
            Button("Add reward", systemImage: "plus") {
                editing = RewardDrop(tier: tier, categoryID: "", amount: 1)
            }
        } header: { Text("\(tier.rawValue) rewards") }
          footer: { Text("Eligible rewards in this tier have equal odds. Keep one nonmonetary reward available at all times.") }
            .listRowBackground(RPGTheme.panel)
        Section("Odds for a \(tier.rawValue) present") {
            ForEach(PresentTier.allCases.indices, id: \.self) { i in
                if tier.weights[i] > 0 {
                    let option = PresentTier.allCases[i]
                    LabeledContent {
                        Text((Double(tier.weights[i])/10000).formatted(.percent.precision(.fractionLength(0...2))))
                    } label: {
                        Label(option.rawValue, systemImage: option.symbol).foregroundStyle(option.color)
                    }
                }
            }
        }.listRowBackground(RPGTheme.panel)
    }
}

private struct RedemptionView: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let type: RewardCategory
    @State private var draft = ""
    @State private var error: String?

    var body: some View {
        let balance = store.state.chest.balances[type.id, default: 0]
        let amount = rewardAmount(draft, money: type.money) ?? 0
        NavigationStack {
            Form {
                Section {
                    HStack {
                        RewardGlyph(type: type)
                        Text(type.name).font(.headline)
                        Spacer()
                        Text(type.formatted(balance)).monospacedDigit()
                    }
                    HStack {
                        TextField(type.money ? "Amount ($)" : "Quantity", text: $draft)
                            .keyboardType(type.money ? .decimalPad : .numberPad)
                        Button("All") { draft = amountText(balance, money: type.money) }.buttonStyle(.borderless)
                    }
                    if !draft.isEmpty && (amount == 0 || amount > balance) {
                        Text("Enter a positive amount up to \(type.formatted(balance)).").foregroundStyle(RPGTheme.damage)
                    } else {
                        LabeledContent("Remaining", value: type.formatted(balance - amount))
                    }
                }
                Button("Use reward") {
                    var used = false
                    let saved = store.changeChest { used = $0.use(type.id, amount: amount) }
                    if saved && used { dismiss() } else { error = store.error ?? "Check your balance." }
                }.disabled(amount == 0 || amount > balance)
                if let error { Text(error).foregroundStyle(RPGTheme.damage) }
            }.rpgPage().navigationTitle("Use reward").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }.tint(RPGTheme.gold).presentationDetents([.medium, .large])
    }
}

private struct RewardHistory: View {
    @EnvironmentObject private var store: RPGStore
    let hidden: Bool
    var body: some View {
        let chest = store.state.chest
        List {
            if chest.entries.isEmpty { Text("No rewards earned yet.").foregroundStyle(RPGTheme.muted) }
            ForEach(chest.entries.reversed()) { entry in
                if let type = chest.category(entry.categoryID) {
                    HStack {
                        RewardGlyph(type: type)
                        VStack(alignment: .leading) {
                            Text(type.name)
                            Text((entry.tier?.rawValue ?? "Used") + " · " + Rules.date(entry.at).formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(RPGTheme.muted)
                        }
                        Spacer()
                        Text((entry.amount > 0 ? "+" : "−") + (hidden && type.money ? "••••" : type.formatted(abs(entry.amount))))
                            .foregroundStyle(entry.amount > 0 ? Domain.physical.meterColor : RPGTheme.damage)
                    }
                }
            }.listRowBackground(RPGTheme.panel)
            if let last = chest.entries.last, last.amount < 0 {
                Button("Undo last use") {
                    store.changeChest { if $0.entries.last?.id == last.id { $0.entries.removeLast() } }
                }
            }
        }.rpgPage().navigationTitle("Reward history").navigationBarTitleDisplayMode(.inline)
    }
}


private struct RewardEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let drop: RewardDrop
    @State private var money: Bool
    @State private var destination: String
    @State private var name = ""
    @State private var symbol: String
    @State private var amount: String
    @State private var error: String?
    @State private var removing = false

    init(drop: RewardDrop, chest: RewardChest) {
        self.drop = drop
        let type = chest.category(drop.categoryID)
        _money = State(initialValue: type?.money ?? false)
        _destination = State(initialValue: drop.categoryID)
        _symbol = State(initialValue: type?.symbol ?? "ticket.fill")
        _amount = State(initialValue: amountText(drop.amount, money: type?.money ?? false))
    }

    private var chest: RewardChest { store.state.chest }
    private var new: Bool { drop.categoryID.isEmpty }
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var value: Int? { rewardAmount(amount, money: money) }
    private var existing: RewardCategory? { chest.category(destination) }
    private var canRemove: Bool { chest.hasFallback(drop.tier, excluding: drop.id) }
    private var duplicate: Bool {
        destination.isEmpty && chest.categories.contains { $0.money == money && $0.name.lowercased() == clean.lowercased() }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Reward type", selection: $money) {
                        Text("Saved item").tag(false)
                        Text("Allowance").tag(true)
                    }.pickerStyle(.segmented).onChange(of: money) { _, isMoney in
                        destination = ""
                        amount = isMoney ? "5" : "1"
                        symbol = isMoney ? "dollarsign.circle.fill" : "ticket.fill"
                    }
                    Picker("Goes into", selection: $destination) {
                        Text("Create new").tag("")
                        ForEach(chest.categories.filter { $0.money == money }) { type in
                            Label(type.name, systemImage: type.symbol).tag(type.id)
                        }
                    }.onChange(of: destination) { _, id in
                        if let type = chest.category(id) { symbol = type.symbol }
                    }
                    if destination.isEmpty {
                        TextField("Reward name", text: $name)
                        if duplicate { Text("Choose this existing name under Goes into.").foregroundStyle(RPGTheme.damage) }
                        if clean.count > 90 { Text("Use 90 characters or fewer.").foregroundStyle(RPGTheme.damage) }
                    }
                    NavigationLink {
                        RewardIconPicker(symbol: $symbol)
                    } label: {
                        HStack {
                            Text("Reward icon")
                            Spacer()
                            Image(systemName: symbol).foregroundStyle(drop.tier.color).font(.title2)
                        }
                    }.accessibilityLabel("Reward icon")
                } header: {
                    Label(drop.tier.rawValue, systemImage: drop.tier.symbol).foregroundStyle(drop.tier.color)
                } footer: {
                    if let existing, existing.symbol != symbol {
                        Text("This changes the icon for \(existing.name) across all tiers and in your chest.")
                    }
                }
                Section {
                    HStack {
                        Text(money ? "Amount per drop ($)" : "Quantity per drop")
                        TextField("Drop value", text: $amount)
                            .keyboardType(money ? .decimalPad : .numberPad).multilineTextAlignment(.trailing)
                    }
                    if let value {
                        if let existing {
                            let balance = chest.balances[existing.id, default: 0]
                            LabeledContent("After one drop", value: existing.formatted(balance + value))
                        }
                        if money && !canRemove {
                            Text("Add another saved item to this tier first. Every tier needs a nonmonetary reward.").foregroundStyle(RPGTheme.damage)
                        } else if money && store.rewardBudget.available < value {
                            Text(store.rewardBudget.pause ?? "This reward is paused until it fits in the remaining budget.")
                                .font(.footnote).foregroundStyle(RPGTheme.gold)
                        }
                    } else {
                        Text(money ? "Enter a positive amount with up to two decimals." : "Enter a positive whole number up to 999,999.")
                            .foregroundStyle(RPGTheme.damage)
                    }
                }
                if !new && canRemove {
                    Button("Remove from table", role: .destructive) { removing = true }
                        .confirmationDialog("Remove this drop? Your chest balance will stay the same.", isPresented: $removing, titleVisibility: .visible) {
                            Button("Remove drop", role: .destructive) {
                                if store.changeChest({ $0.drops.removeAll { $0.id == drop.id } }) { dismiss() }
                                else { error = store.error }
                            }
                        }
                }
                if let error { Text(error).foregroundStyle(RPGTheme.damage) }
            }.rpgPage().navigationTitle(new ? "New reward" : "Edit reward").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: save)
                            .disabled(value == nil || duplicate || (money && !canRemove) ||
                                      (destination.isEmpty && !(1...90).contains(clean.count)))
                    }
                }
        }.tint(RPGTheme.gold)
    }

    private func save() {
        guard let value else { return }
        let type = existing ?? RewardCategory(name: clean, money: money, symbol: symbol)
        if chest.drops.contains(where: { $0.id != drop.id && $0.tier == drop.tier && $0.categoryID == type.id && $0.amount == value }) {
            error = "This reward and amount already appear in this tier."
            return
        }
        let saved = store.changeChest { chest in
            if let i = chest.categories.firstIndex(where: { $0.id == type.id }) { chest.categories[i].symbol = symbol }
            else { chest.categories.append(type) }
            let next = RewardDrop(id: drop.id, tier: drop.tier, categoryID: type.id, amount: value)
            if let i = chest.drops.firstIndex(where: { $0.id == drop.id }) { chest.drops[i] = next }
            else { chest.drops.append(next) }
        }
        if saved { dismiss() } else { error = store.error }
    }
}

private struct RewardIconPicker: View {
    @Binding var symbol: String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private static let library = [
        ("paintpalette.fill", "Art", "paint drawing supplies crafts hobby"),
        ("guitars.fill", "Guitar", "music instrument practice hobby"),
        ("cup.and.saucer.fill", "Coffee", "tea cafe drink break treats"),
        ("gamecontroller.fill", "Gaming", "video games controller console fun"),
        ("book.fill", "Book", "books reading study library"),
        ("diamond.fill", "Gem", "jewelry luxury diamond"),
        ("dollarsign.circle.fill", "Money", "cash coins spending allowance budget"),
        ("birthday.cake.fill", "Cake", "dessert sweet treat food snack"),
        ("film.fill", "Movie", "cinema film video shows entertainment"),
        ("headphones", "Headphones", "music audio podcast listening"),
        ("airplane", "Plane", "flight vacation holiday travel"),
        ("dumbbell.fill", "Weights", "gym fitness exercise training sports"),
        ("ticket.fill", "Ticket", "pass concert event movie theater"),
        ("music.note", "Music note", "songs instrument band concert"),
        ("camera.fill", "Camera", "photo photography hobbies"),
        ("fork.knife", "Dining", "meal restaurant dinner lunch food"),
        ("bag.fill", "Shopping", "clothes luxury retail buy bag"),
        ("bicycle", "Bicycle", "bike cycling sports outdoors exercise"),
        ("tent.fill", "Camping", "travel hiking outdoors nature"),
        ("carrot.fill", "Snack", "treats food vegetables"),
        ("banknote.fill", "Banknote", "savings cash money finance allowance"),
        ("tshirt.fill", "Shirt", "clothes fashion shopping"),
        ("laptopcomputer", "Laptop", "tech computer games electronics"),
        ("leaf.fill", "Leaf", "gardening nature plants"),
        ("wallet.pass.fill", "Wallet", "money allowance spending"),
        ("paintbrush.fill", "Brush", "art paint craft"),
        ("tv.fill", "TV", "film series shows streaming movie"),
        ("crown.fill", "Crown", "luxury royal legendary"),
        ("car.fill", "Car", "drive travel vehicle"),
        ("tree.fill", "Forest", "park hiking outdoors nature"),
        ("moon.fill", "Moon", "sleep rest nap break"),
        ("heart.fill", "Heart", "romance love date health"),
        ("star.fill", "Star", "favorite special"),
        ("trophy.fill", "Trophy", "sports prize achievement"),
        ("headphones.circle.fill", "Audio", "audiobook podcast"),
        ("pawprint.fill", "Pets", "dog cat animal")
    ]

    private var matches: [(String, String, String)] {
        let words = query.lowercased().split(separator: " ")
        return Self.library.filter { item in
            let keywords = "\(item.0) \(item.1) \(item.2)".lowercased()
            return words.allSatisfy { keywords.contains($0) }
        }
    }

    var body: some View {
        ScrollView {
            if matches.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 8)], spacing: 8) {
                    ForEach(matches, id: \.0) { icon, label, _ in
                        Button {
                            symbol = icon
                            dismiss()
                        } label: {
                            VStack(spacing: 7) {
                                Image(systemName: icon).font(.title2).frame(height: 28)
                                Text(label).font(.caption2).lineLimit(1).minimumScaleFactor(0.72)
                            }.frame(maxWidth: .infinity, minHeight: 72)
                                .foregroundStyle(symbol == icon ? RPGTheme.gold : RPGTheme.ink)
                                .background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 12))
                                .overlay {
                                    if symbol == icon {
                                        RoundedRectangle(cornerRadius: 12).strokeBorder(RPGTheme.gold)
                                    }
                                }
                        }.buttonStyle(.plain).accessibilityLabel(label)
                            .accessibilityAddTraits(symbol == icon ? .isSelected : [])
                    }
                }.padding()
            }
        }.rpgPage().navigationTitle("Reward icon").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search icons")
    }
}

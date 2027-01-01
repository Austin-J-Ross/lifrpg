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
    money ? cents(text) : Int(text)
}

private extension View {
    // Number keyboards have no return key, so this adds a button above them.
    func keyboardDone(_ typing: FocusState<Bool>.Binding) -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { typing.wrappedValue = false }.bold()
            }
        }
    }
}

struct RewardBudgetView: View {
    @EnvironmentObject private var store: RPGStore
    @State private var draft = ""
    @FocusState private var typing: Bool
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
                    TextField("Monthly target", text: $draft).keyboardType(.decimalPad).focused($typing)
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
              footer: { Text("Only money and wishlist items that fit within the remaining budget can drop. Spending never refills the budget. Each January starts a new budget and you keep your rewards.") }
            if let error = store.error { Text(error).foregroundStyle(RPGTheme.damage) }
        }
        .rpgPage().navigationTitle("Reward budget").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Save target", action: save).disabled(value == nil) }
        }
        .keyboardDone($typing)
        .onAppear { draft = amountText(store.state.chest.monthlyCents, money: true) }
    }

    private func save() {
        guard let value else { return }
        typing = false
        if store.changeChest({ $0.monthlyCents = value }) { dismiss() }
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
    private enum Page: String, CaseIterable {
        case chest = "Treasure chest", wishlist = "Wishlist", table = "Reward table"
    }

    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @State private var page: Page
    @State private var tier = PresentTier.common
    @State private var editing: RewardCategory?
    @State private var wishing: WishlistItem?
    @State private var redeeming: RewardCategory?
    @State private var hidden = false
    let startOnTable: Bool

    init(startOnTable: Bool = false) {
        self.startOnTable = startOnTable
        _page = State(initialValue: startOnTable ? .table : .chest)
    }

    private var chest: RewardChest { store.state.chest }

    var body: some View {
        List {
            Picker("Rewards", selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            switch page {
            case .chest: inventory
            case .wishlist: wishlist
            case .table: rewardTable
            }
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
        .sheet(item: $editing) { BucketEditor(bucket: $0) }
        .sheet(item: $wishing) { WishlistEditor(item: $0) }
        .sheet(item: $redeeming) { RedemptionView(type: $0) }
    }

    @ViewBuilder private var inventory: some View {
        let balances = chest.balances
        let warning = store.rewardBudget.pause
        if let warning {
            Label(warning, systemImage: "lock.fill").font(.subheadline).foregroundStyle(RPGTheme.gold)
                .listRowBackground(RPGTheme.panel)
        }
        ForEach([RewardKind.money, .time, .treat, .item], id: \.self) { kind in
            let monetary = kind == .money
            let types = chest.categories.filter { $0.kind == kind && balances[$0.id, default: 0] > 0 }
            Section {
                if types.isEmpty {
                    Text(kind == .money ? "No money earned yet" : kind == .time ? "No time earned yet" : kind == .treat ? "No treats won yet" : "No items won yet")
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
                    Text(kind == .money ? "Money" : kind == .time ? "Time" : kind == .treat ? "Treats" : "Items")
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

    @ViewBuilder private var wishlist: some View {
        Section {
            if chest.wishlist.isEmpty {
                Text("Add things you want but might not buy for yourself.")
                    .foregroundStyle(RPGTheme.muted).font(.subheadline)
            }
            ForEach(chest.wishlist.sorted { $0.cents < $1.cents }) { item in
                Button { wishing = item } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading) {
                            Text(item.name).foregroundStyle(RPGTheme.ink)
                            wishlistHint(item)
                        }
                        Spacer()
                        if item.cents > 0 { Text(dollars(item.cents)).monospacedDigit().foregroundStyle(RPGTheme.ink) }
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(RPGTheme.muted)
                    }.padding(.vertical, 3)
                }.swipeActions {
                    Button("Remove", role: .destructive) { store.changeChest { $0.wishlist.removeAll { $0.id == item.id } } }
                }
            }
            Button("Add item", systemImage: "plus") { wishing = WishlistItem(name: "", cents: 0) }
        } header: { Text("Wishlist") }
          footer: { Text("A loot box can win an item when its money roll covers the cost without being more than double. Swipe left to remove an item. Won items move to your treasure chest.") }
            .listRowBackground(RPGTheme.panel)
    }

    @ViewBuilder private func wishlistHint(_ item: WishlistItem) -> some View {
        let best = PresentTier.allCases.max { chest.chance(of: item, in: $0) < chest.chance(of: item, in: $1) } ?? .common
        if item.cents == 0 {
            Label("Add a cost to make this winnable", systemImage: "exclamationmark.circle")
                .font(.caption).foregroundStyle(RPGTheme.gold)
        } else if chest.chance(of: item, in: best) < 0.01 {
            Label("Outside your money rolls. Change the range in Reward table.", systemImage: "lock.fill")
                .font(.caption).foregroundStyle(RPGTheme.gold)
        } else {
            Label("Best chance from \(best.rawValue)", systemImage: best.symbol)
                .font(.caption).foregroundStyle(best.color)
        }
    }

    @ViewBuilder private var rewardTable: some View {
        let budget = store.rewardBudget
        GiftButtons(tier: tier) { tier = $0 }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        Section {
            LabeledContent("Money", value: "around \(dollars(Int(chest.moneyRange.average(tier).rounded())))")
            LabeledContent("Time", value: "around \(duration(Int(chest.timeRange.average(tier).rounded())))")
            NavigationLink("Change ranges") { RewardRangeView() }
        } header: { Text("\(tier.rawValue) rolls") }
          footer: { Text("Each reward rolls money first. If the roll matches a wishlist item, that item has the same odds as money and time. When money is paused, you win time or a treat.") }
            .listRowBackground(RPGTheme.panel)
        ForEach([RewardKind.money, .time], id: \.self) { kind in
            Section {
                ForEach(chest.buckets(kind)) { type in
                    row(type)
                }
                Button(kind == .money ? "Add money bucket" : "Add time bucket", systemImage: "plus") {
                    editing = RewardCategory(name: "", money: kind == .money,
                                             symbol: kind == .money ? "dollarsign.circle.fill" : "hourglass",
                                             time: kind == .time ? true : nil)
                }
                if kind == .money, let pause = budget.pause {
                    Label(pause, systemImage: "lock.fill").font(.footnote).foregroundStyle(RPGTheme.gold)
                }
            } header: { Text(kind == .money ? "Money buckets" : "Time buckets") }
              footer: { Text(kind == .money ? "Each money reward adds to one of these at random. Swipe left to remove one. You keep its balance."
                                : "Each time reward adds to one of these at random. If nothing else can be won, you still get time.") }
                .listRowBackground(RPGTheme.panel)
        }
        treatSection
        Section {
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
        } header: { Text("Odds for \(tier == .uncommon || tier == .epic ? "an" : "a") \(tier.rawValue) loot box") }
          footer: { Text("Every loot box gives one reward with these odds.") }
            .listRowBackground(RPGTheme.panel)
        Section {
            LabeledContent("Chance of each bonus", value: tier.bonusChance.formatted(.percent.precision(.fractionLength(0))))
            ForEach(PresentTier.allCases.indices, id: \.self) { i in
                if tier.bonusWeights[i] > 0 {
                    let option = PresentTier.allCases[i]
                    LabeledContent {
                        Text("\(tier.bonusWeights[i])%")
                    } label: {
                        Label(option.rawValue + " bonus", systemImage: option.symbol).foregroundStyle(option.color)
                    }
                }
            }
        } header: { Text("Bonus odds") }
          footer: { Text("Each box has \(PresentTier.bonusRolls) separate chances at a bonus. Common bonuses are mostly treats. Rare and better bonuses are time, money or a wishlist item. If a bonus can't be given, you get time instead.") }
            .listRowBackground(RPGTheme.panel)
    }

    private func row(_ type: RewardCategory) -> some View {
        Button { editing = type } label: {
            HStack(spacing: 10) {
                RewardGlyph(type: type)
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.name).foregroundStyle(RPGTheme.ink)
                    if type.kind == .treat {
                        Text(type.daily.map { "Up to \($0) a day" } ?? "No daily limit")
                            .font(.caption).foregroundStyle(RPGTheme.muted)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(RPGTheme.muted)
            }.padding(.vertical, 3)
        }.swipeActions {
            Button("Remove", role: .destructive) { store.changeChest { $0.retire(type.id) } }
        }
    }

    private var treatSection: some View {
        Section {
            ForEach(chest.buckets(.treat)) { row($0) }
            Button("Add treat", systemImage: "plus") {
                editing = RewardCategory(name: "", money: false, symbol: "birthday.cake.fill", treat: true)
            }
        } header: { Text("Treats") }
          footer: { Text("Small things you enjoy, like a piece of candy. Common and Uncommon rewards can be treats, and any loot box can add one as a bonus. Treats don't use your reward budget.") }
            .listRowBackground(RPGTheme.panel)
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
                        TextField(type.money ? "Amount ($)" : type.kind == .time ? "Minutes" : "Quantity", text: $draft)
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
                            Text((entry.tier?.rawValue ?? "Used") + (entry.bonus == true ? " bonus" : "") + " · " + Rules.date(entry.at).formatted(date: .abbreviated, time: .shortened))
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


private struct RewardRangeView: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @State private var moneyMin = ""
    @State private var moneyMax = ""
    @State private var timeMin = ""
    @State private var timeMax = ""
    @State private var moneySpread = ""
    @State private var timeSpread = ""
    @FocusState private var typing: Bool

    private func range(_ low: String, _ high: String, money: Bool) -> RewardRange? {
        guard let low = rewardAmount(low, money: money), let high = rewardAmount(high, money: money),
              low >= 1, low <= high, high <= (money ? RewardChest.amountLimit : RewardChest.timeLimit) else { return nil }
        return RewardRange(min: low, max: high)
    }

    private func spread(_ text: String, money: Bool) -> Int? {
        guard let value = rewardAmount(text, money: money),
              (1...(money ? RewardChest.amountLimit : RewardChest.timeLimit)).contains(value) else { return nil }
        return value
    }

    var body: some View {
        let money = range(moneyMin, moneyMax, money: true)
        let time = range(timeMin, timeMax, money: false)
        let near = spread(moneySpread, money: true), nearTime = spread(timeSpread, money: false)
        Form {
            section("Money", unit: "$", low: $moneyMin, high: $moneyMax, spread: $moneySpread, range: money, near: near,
                    problem: "Enter two dollar amounts, with the maximum at least as large as the minimum.", format: dollars)
            section("Time", unit: "min", low: $timeMin, high: $timeMax, spread: $timeSpread, range: time, near: nearTime,
                    problem: "Enter whole minutes from 1 to \(RewardChest.timeLimit), with the maximum at least as large as the minimum.", format: duration)
            Section {
                if let error = store.error { Text(error).foregroundStyle(RPGTheme.damage) }
            } footer: { Text("Rolls follow a bell curve that peaks at these amounts. 97% of rolls land within the distance you set, up or down. Results never go below the minimum or above the maximum.") }
        }
        .rpgPage().navigationTitle("Reward ranges").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    typing = false
                    if let money, let time, let near, let nearTime, store.changeChest({
                        $0.moneyRange = money
                        $0.timeRange = time
                        $0.moneySpread = near
                        $0.timeSpread = nearTime
                    }) { dismiss() }
                }.disabled(money == nil || time == nil || near == nil || nearTime == nil)
            }
        }
        .keyboardDone($typing)
        .onAppear {
            let chest = store.state.chest
            moneyMin = amountText(chest.moneyRange.min, money: true)
            moneyMax = amountText(chest.moneyRange.max, money: true)
            timeMin = amountText(chest.timeRange.min, money: false)
            timeMax = amountText(chest.timeRange.max, money: false)
            moneySpread = amountText(chest.moneySpread, money: true)
            timeSpread = amountText(chest.timeSpread, money: false)
        }
    }

    private func section(_ title: String, unit: String, low: Binding<String>, high: Binding<String>, spread: Binding<String>,
                         range: RewardRange?, near: Int?, problem: String, format: @escaping (Int) -> String) -> some View {
        Section(title) {
            field("Minimum (\(unit))", id: "\(title) minimum", text: low, money: unit == "$")
            field("Maximum (\(unit))", id: "\(title) maximum", text: high, money: unit == "$")
            field("97% land within (\(unit))", id: "\(title) spread", text: spread, money: unit == "$")
            if near == nil {
                Text(unit == "$" ? "Enter how far rolls can land, in dollars." : "Enter how far rolls can land, in whole minutes.")
                    .foregroundStyle(RPGTheme.damage)
            }
            if let range {
                ForEach(PresentTier.allCases, id: \.self) { tier in
                    LabeledContent {
                        Text(format(Int(range.average(tier).rounded()))).monospacedDigit()
                    } label: {
                        Label(tier.rawValue, systemImage: tier.symbol).foregroundStyle(tier.color)
                    }
                }
            } else {
                Text(problem).foregroundStyle(RPGTheme.damage)
            }
        }.listRowBackground(RPGTheme.panel)
    }

    private func field(_ label: String, id: String, text: Binding<String>, money: Bool) -> some View {
        HStack {
            Text(label)
            TextField(id, text: text).keyboardType(money ? .decimalPad : .numberPad).multilineTextAlignment(.trailing)
                .focused($typing)
        }
    }
}

private struct WishlistEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let item: WishlistItem
    @State private var name: String
    @State private var cost: String
    @FocusState private var typing: Bool
    @State private var error: String?

    init(item: WishlistItem) {
        self.item = item
        _name = State(initialValue: item.name)
        _cost = State(initialValue: item.cents > 0 ? amountText(item.cents, money: true) : "")
    }

    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var value: Int? { cents(cost) }
    private var new: Bool { !store.state.chest.wishlist.contains { $0.id == item.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Item name", text: $name)
                    if clean.count > 90 { Text("Use 90 characters or fewer.").foregroundStyle(RPGTheme.damage) }
                    HStack {
                        Text("Cost ($)")
                        TextField("Item cost", text: $cost).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            .focused($typing)
                    }
                    if !cost.isEmpty && value == nil {
                        Text("Enter a positive amount with up to two decimals.").foregroundStyle(RPGTheme.damage)
                    }
                }
                if !new {
                    Button("Remove from wishlist", role: .destructive) {
                        if store.changeChest({ $0.wishlist.removeAll { $0.id == item.id } }) { dismiss() } else { error = store.error }
                    }
                }
                if let error { Text(error).foregroundStyle(RPGTheme.damage) }
            }.rpgPage().navigationTitle(new ? "New wishlist item" : "Edit wishlist item").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: save).disabled(value == nil || !(1...90).contains(clean.count))
                    }
                }
                .keyboardDone($typing)
        }.tint(RPGTheme.gold).presentationDetents([.medium, .large])
    }

    private func save() {
        guard let value else { return }
        let next = WishlistItem(id: item.id, name: clean, cents: value)
        let saved = store.changeChest { chest in
            if let i = chest.wishlist.firstIndex(where: { $0.id == item.id }) { chest.wishlist[i] = next }
            else { chest.wishlist.append(next) }
        }
        if saved { dismiss() } else { error = store.error }
    }
}

private struct BucketEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let bucket: RewardCategory
    @State private var name: String
    @State private var symbol: String
    @State private var daily: Int // Zero means no limit.
    @State private var error: String?

    init(bucket: RewardCategory) {
        self.bucket = bucket
        _name = State(initialValue: bucket.name)
        _symbol = State(initialValue: bucket.symbol)
        _daily = State(initialValue: bucket.daily ?? 0)
    }

    private var chest: RewardChest { store.state.chest }
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var treat: Bool { bucket.kind == .treat }
    private var new: Bool { chest.category(bucket.id) == nil }
    private var duplicate: Bool {
        chest.buckets(bucket.kind).contains { $0.id != bucket.id && $0.name.lowercased() == clean.lowercased() }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(treat ? "Treat name" : "Bucket name", text: $name)
                    if duplicate { Text("You already have a \(treat ? "treat" : "bucket") with this name.").foregroundStyle(RPGTheme.damage) }
                    if clean.count > 90 { Text("Use 90 characters or fewer.").foregroundStyle(RPGTheme.damage) }
                    NavigationLink {
                        RewardIconPicker(symbol: $symbol)
                    } label: {
                        HStack {
                            Text("Reward icon")
                            Spacer()
                            Image(systemName: symbol).foregroundStyle(RPGTheme.gold).font(.title2)
                        }
                    }.accessibilityLabel("Reward icon")
                    if !new {
                        LabeledContent("Balance", value: bucket.formatted(chest.balances[bucket.id, default: 0]))
                    }
                }
                if treat {
                    Section {
                        Stepper(daily == 0 ? "No daily limit" : "Up to \(daily) a day", value: $daily, in: 0...RewardChest.dailyLimit)
                            .accessibilityIdentifier("dailyLimit")
                    } footer: { Text("Loot boxes stop giving this treat for the day once you have won this many.") }
                }
                if !new {
                    Section {
                        Button("Remove from table", role: .destructive) {
                            if store.changeChest({ $0.retire(bucket.id) }) { dismiss() } else { error = store.error }
                        }
                    } footer: { Text("You keep the balance. Add a \(treat ? "treat" : "bucket") with the same name to bring it back.") }
                }
                if let error { Text(error).foregroundStyle(RPGTheme.damage) }
            }.rpgPage().navigationTitle(treat ? "Treat" : bucket.money ? "Money bucket" : "Time bucket").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: save).disabled(duplicate || !(1...90).contains(clean.count))
                    }
                }
        }.tint(RPGTheme.gold)
    }

    private func save() {
        let limit = daily == 0 ? nil : daily
        let saved = store.changeChest { chest in
            // Adding a removed bucket again brings back its balance.
            let index = chest.categories.firstIndex { $0.id == bucket.id } ?? chest.categories.firstIndex {
                $0.kind == bucket.kind && $0.retired == true && $0.name.lowercased() == clean.lowercased()
            }
            if let index {
                chest.categories[index].name = clean
                chest.categories[index].symbol = symbol
                chest.categories[index].daily = limit
                chest.categories[index].retired = nil
            } else {
                var next = bucket
                next.name = clean
                next.symbol = symbol
                next.daily = limit
                chest.categories.append(next)
            }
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
        ("hourglass", "Hourglass", "time free break rest"),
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

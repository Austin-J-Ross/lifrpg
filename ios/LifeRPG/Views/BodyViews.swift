import SwiftUI

private func change(_ amount: Int) -> String { amount == 0 ? "0" : amount > 0 ? "+\(amount)" : "−\(-amount)" }

/// The ringed question mark or i that opens more detail.
struct RoundMark: View {
    let symbol: String
    let active: Bool
    let size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .font(.footnote.bold())
            .foregroundStyle(active ? RPGTheme.gold : RPGTheme.muted)
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(active ? RPGTheme.gold : RPGTheme.muted.opacity(0.5)))
            .frame(width: max(44, size), height: max(44, size))
            .contentShape(Rectangle())
    }
}

/// A square minus or plus, drawn small with a full size tap area.
struct StepButton: View {
    let symbol: String
    let label: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.subheadline.bold()).foregroundStyle(RPGTheme.gold)
                .frame(width: 30, height: 30)
                .background(RPGTheme.slate, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(RPGTheme.muted.opacity(0.45)))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(disabled).opacity(disabled ? 0.35 : 1)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}

/// The gold button at the foot of a logging sheet, with room above it.
struct ConfirmBar<Above: View>: View {
    let title: String
    let ready: Bool
    let identifier: String
    let action: () -> Void
    @ViewBuilder var above: Above

    var body: some View {
        VStack(spacing: 10) {
            above
            Button(action: action) {
                Text(title).font(.headline).foregroundStyle(ready ? .black : RPGTheme.muted)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(ready ? AnyShapeStyle(RPGTheme.gold) : AnyShapeStyle(RPGTheme.slate),
                                in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain).disabled(!ready).accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
        .frame(maxWidth: 460).frame(maxWidth: .infinity)
        .background(RPGTheme.paper)
    }
}

// MARK: - Food

/// Build a meal on the plate: a slider, a minus and a plus for each food.
struct MealSheet: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var meal = Meal(at: Rules.millis())
    @State private var at = Date()
    @State private var showingEstimates = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 6) {
                        if let failure {
                            Text(failure).foregroundStyle(RPGTheme.damage).padding(12).metalPanel()
                        }
                        calories
                        // Always this size, because the food is drawn to scale.
                        HStack(spacing: 0) {
                            PlateView(meal: meal).frame(width: PlateView.size.width, height: PlateView.size.height)
                            Spacer(minLength: 0)
                            WaterGlasses(halfCups: meal.halfCups)
                        }
                        (Text(Calendar.current.isDateInToday(at) ? "Today with this meal: " : "That day with this meal: ")
                            + Text(dayCalories.formatted()).bold().foregroundColor(RPGTheme.ink)
                            + Text(" of \(store.state.caloriePlan.target.formatted()) calories"))
                            .font(.subheadline).monospacedDigit().foregroundStyle(RPGTheme.muted)
                            .padding(.bottom, 4).accessibilityIdentifier("dayCalories")
                        if showingEstimates { estimates } else { sliders }
                        DatePicker("Eaten", selection: $at, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                            .padding(.horizontal, 14).padding(.vertical, 6).metalPanel().padding(.top, 6)
                    }.padding(.horizontal, 18).padding(.bottom, 12).frame(maxWidth: 460).frame(maxWidth: .infinity)
                }
                ConfirmBar(title: "Add meal", ready: meal.hasFood || meal.halfCups > 0, identifier: "saveMeal", action: save) {}
            }
            .rpgPage().navigationTitle("Add a meal").navigationBarTitleDisplayMode(.inline)
            .foregroundStyle(RPGTheme.ink)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private var dayCalories: Int { store.state.meals(on: at).reduce(meal.calories) { $0 + $1.calories } }

    private var calories: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(meal.calories.formatted()).font(.largeTitle.bold().monospacedDigit())
                .contentTransition(.numericText())
                .accessibilityIdentifier("mealCalories")
            Text("calories").foregroundStyle(RPGTheme.muted)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showingEstimates.toggle() }
            } label: { RoundMark(symbol: "info", active: showingEstimates, size: 28) }
                .buttonStyle(.plain)
                .accessibilityLabel(showingEstimates ? "Hide the estimates" : "Show the estimates")
                .accessibilityIdentifier("mealEstimates")
        }.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var sliders: some View {
        VStack(spacing: typeSize.isAccessibilitySize ? 8 : 0) {
            ForEach(Food.allCases) { food in
                row(food.name, shown: "\(meal[food]) g", value: meal[food], end: food.sliderEnd, step: Meal.step,
                    most: Meal.most, tint: food.color, by: "5 grams") { meal[food] = $0 }
            }
            row("Water", shown: Meal.cups(meal.halfCups), value: meal.halfCups, end: Meal.waterSliderEnd, step: 1,
                most: Meal.mostWater, tint: Domain.mental.meterColor, by: "Half a cup") { meal.halfCups = $0 }
        }.padding(.horizontal, 14).padding(.vertical, 4).metalPanel()
    }

    /// The slider stops at a normal serving; the plus button carries on.
    @ViewBuilder private func row(_ name: String, shown: String, value: Int, end: Int, step: Int, most: Int,
                                  tint: Color, by amount: String, set: @escaping (Int) -> Void) -> some View {
        let slider = Slider(value: Binding(get: { Double(min(end, value)) }, set: { moved in
            // Past the end the handle rests there, and that isn't a move.
            let steps = Int((moved / Double(step)).rounded()) * step
            if steps != min(end, value) { set(steps) }
        }), in: 0...Double(end))
            .tint(tint).accessibilityLabel(name).accessibilityValue(shown)
            .accessibilityIdentifier("slider." + name)
        let buttons = HStack(spacing: 0) {
            StepButton(symbol: "minus", label: "\(amount) less \(name.lowercased())", disabled: value <= 0) {
                set(max(0, value - step))
            }.accessibilityIdentifier("less." + name)
            Text(shown).font(.subheadline.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                .frame(minWidth: 58).padding(.horizontal, -4)
                .accessibilityIdentifier("amount." + name)
            StepButton(symbol: "plus", label: "\(amount) more \(name.lowercased())", disabled: value >= most) {
                set(min(most, value + step))
            }.accessibilityIdentifier("more." + name)
        }
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                HStack { Text(name).font(.headline); Spacer(); buttons }
                slider
            }
        } else {
            HStack(spacing: 6) {
                Text(name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(width: 48, alignment: .leading)
                slider
                buttons.padding(.trailing, -7)
            }.frame(height: 47)
        }
    }

    private var estimates: some View {
        let targets = store.state.foodTargets
        let eaten = store.state.meals(on: at)
        return VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 26), GridItem(.flexible())], spacing: 5) {
                fact("Protein", meal.total(\.protein)); fact("Carbs", meal.total(\.carbs))
                fact("Fat", meal.total(\.fat)); fact("Fibre", meal.total(\.fibre))
                fact("Sugar", meal.total(\.sugar)); fact("Food weight", Double(meal.weight))
            }
            Divider()
            Text("That day, with this meal").font(.subheadline.bold()).foregroundStyle(RPGTheme.gold)
            ForEach([Food.green, .fruit, .meat, .bread, .sweet]) { food in
                let total = eaten.reduce(meal[food]) { $0 + $1[food] }, target = targets[food] ?? 1
                HStack(spacing: 10) {
                    Text(food.name).frame(width: 48, alignment: .leading)
                    ShareBar(share: Double(total) / Double(target), tint: food.color)
                    Text("\(total) of \(food.isCeiling ? "up to " : "")\(target) g").monospacedDigit()
                        .foregroundStyle(food.isCeiling && total > target ? RPGTheme.damage : RPGTheme.muted)
                        .frame(minWidth: 112, alignment: .trailing)
                }.font(.footnote)
                .accessibilityElement(children: .combine)
            }
            Text("Rough estimates from one typical food each: chicken, broccoli, apple, white bread, chocolate chip cookie."
                 + (store.state.measures.complete ? "" : " Fill in age, sex, height and weight under Stats to make the targets yours."))
                .font(.footnote).foregroundStyle(RPGTheme.muted)
        }
        .padding(16).metalPanel()
        .accessibilityElement(children: .contain).accessibilityIdentifier("mealFacts")
    }

    private func fact(_ name: String, _ grams: Double) -> some View {
        HStack {
            Text(name).foregroundStyle(RPGTheme.muted)
            Spacer(minLength: 4)
            Text("\(Int(grams.rounded())) g").bold().monospacedDigit()
        }.font(.footnote).accessibilityElement(children: .combine)
    }

    private func save() {
        meal.at = Rules.millis(at)
        do {
            if try store.change({ try $0.recordMeal(meal) }) { dismiss() } else { failure = store.error }
        } catch { failure = error.localizedDescription }
    }
}

private struct ShareBar: View {
    let share: Double
    let tint: Color
    var body: some View {
        GeometryReader { area in
            Capsule().fill(.black.opacity(0.65))
                .overlay(alignment: .leading) {
                    Capsule().fill(tint).frame(width: area.size.width * min(1, max(0, share)))
                }
        }.frame(height: 6).accessibilityHidden(true)
    }
}

// MARK: - Exercise

struct WorkoutSheet: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var kind = Workout.Kind.walk
    @State private var minutes = 30
    @State private var effort = 5
    @State private var at = Date()
    @State private var countsAsPractice = true
    @State private var failure: String?
    @State private var prize: (reward: QuestReward, tier: PresentTier)?
    @State private var revealed = false

    private static let symbols: [Workout.Kind: String] = [
        .walk: "figure.walk", .run: "figure.run", .lift: "dumbbell.fill",
        .ride: "bicycle", .swim: "figure.pool.swim", .other: "plus",
    ]
    private var entry: Workout { Workout(at: Rules.millis(at), kind: kind, minutes: minutes, effort: effort) }
    private var practice: Practice? {
        Calendar.current.isDateInToday(at) ? store.state.practice(for: kind) : nil
    }

    var body: some View {
        NavigationStack {
            Group {
                if let prize { reveal(prize.reward, prize.tier) } else { form }
            }
            .rpgPage().navigationTitle("Exercise").navigationBarTitleDisplayMode(.inline)
            .foregroundStyle(RPGTheme.ink)
            .toolbar {
                if prize == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
            }
        }
    }

    private var form: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let failure {
                        Text(failure).foregroundStyle(RPGTheme.damage).padding(12).metalPanel()
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(Workout.Kind.allCases) { choice in tile(choice) }
                    }
                    length
                    hardness
                    DatePicker("Done", selection: $at, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                        .padding(.horizontal, 14).padding(.vertical, 6).metalPanel()
                    if let practice {
                        Toggle("Also log \(practice.name) practice", isOn: $countsAsPractice).tint(RPGTheme.gold)
                            .padding(.horizontal, 14).padding(.vertical, 8).metalPanel()
                            .accessibilityIdentifier("countsAsPractice")
                    }
                }.padding(18).frame(maxWidth: 460).frame(maxWidth: .infinity)
            }
            ConfirmBar(title: "Log \(kind == .other ? "exercise" : kind.rawValue) · \(minutes) min", ready: true,
                       identifier: "saveExercise", action: save) { outcome }
        }
    }

    private func tile(_ choice: Workout.Kind) -> some View {
        let picked = kind == choice
        return Button { kind = choice } label: {
            VStack(spacing: 8) {
                Image(systemName: Self.symbols[choice] ?? "plus").font(.title2).frame(height: 28)
                    .foregroundStyle(picked ? RPGTheme.gold : Domain.physical.meterColor)
                Text(choice.name).font(.subheadline.weight(.semibold)).foregroundStyle(RPGTheme.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 82)
            .background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(picked ? RPGTheme.gold : RPGTheme.muted.opacity(0.35), lineWidth: picked ? 2 : 1))
        }
        .buttonStyle(.plain).accessibilityIdentifier("exercise." + choice.rawValue)
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    private var length: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Text("How many minutes?").font(.headline)
                Spacer()
                StepButton(symbol: "minus", label: "5 minutes less", disabled: minutes <= 5) { minutes = max(5, minutes - 5) }
                Text("\(minutes)").font(.headline.monospacedDigit()).frame(minWidth: 36)
                    .accessibilityIdentifier("exerciseMinutes")
                StepButton(symbol: "plus", label: "5 minutes more", disabled: minutes >= Workout.longest) {
                    minutes = min(Workout.longest, minutes + 5)
                }
            }
            HStack(spacing: 8) {
                ForEach([20, 30, 45, 60, 90], id: \.self) { choice in
                    let picked = minutes == choice
                    Button { minutes = choice } label: {
                        Text("\(choice)").font(.subheadline.bold().monospacedDigit())
                            .foregroundStyle(picked ? RPGTheme.gold : RPGTheme.ink)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(picked ? RPGTheme.gold : RPGTheme.muted.opacity(0.35), lineWidth: picked ? 2 : 1))
                    }
                    .buttonStyle(.plain).accessibilityLabel("\(choice) minutes")
                    .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
    }

    /// Ten rising bars. Each is its own button, so the page still scrolls.
    private var hardness: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack { Text("How hard was it?").font(.headline); Spacer(); effortText }
                VStack(alignment: .leading, spacing: 2) { Text("How hard was it?").font(.headline); effortText }
            }
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(1...10, id: \.self) { step in
                    Button { effort = step } label: {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(step == effort ? AnyShapeStyle(RPGTheme.gold.gradient)
                                  : step < effort ? AnyShapeStyle(Domain.physical.meterColor.gradient) : AnyShapeStyle(RPGTheme.slate))
                            .frame(height: 10 + CGFloat(step) * 3.6)
                            .frame(maxWidth: .infinity, minHeight: 50, alignment: .bottom).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Effort \(step) of 10").accessibilityValue(Workout.describe(step))
                    .accessibilityIdentifier("effort.\(step)")
                    .accessibilityAddTraits(step == effort ? [.isButton, .isSelected] : .isButton)
                }
            }
            HStack { Text("Barely moved"); Spacer(); Text("All out") }.font(.caption).foregroundStyle(RPGTheme.muted)
        }
    }
    private var effortText: some View {
        Text(Workout.describe(effort)).font(.subheadline).foregroundStyle(RPGTheme.gold)
            .accessibilityIdentifier("effortText")
    }

    /// Where HP lands if this is logged.
    @ViewBuilder private var outcome: some View {
        let before = store.state.physicalReading()
        let after = {
            var state = store.state
            try? state.recordWorkout(entry)
            return state.physicalReading()
        }()
        PointsBar(domain: .physical, points: after.points)
        HStack {
            Text("Average: \(Int(after.weeklyMinutes.rounded())) min a week").foregroundStyle(RPGTheme.muted)
                .accessibilityIdentifier("weeklyMinutes")
            Spacer()
            if store.state.tracksPhysical {
                Text("\(change(after.points - before.points)) HP").bold().foregroundStyle(Domain.physical.meterColor)
            }
        }.font(.subheadline)
    }

    private func reveal(_ reward: QuestReward, _ tier: PresentTier) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("Practice logged").font(.title2.bold())
                RewardReveal(reward: reward, tier: tier, finished: $revealed)
                Button(revealed ? "Done" : "Skip") {
                    if revealed { dismiss() } else { revealed = true }
                }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
            }.multilineTextAlignment(.center).padding().frame(maxWidth: 460).frame(maxWidth: .infinity)
        }
    }

    private func save() {
        let practice = countsAsPractice ? practice : nil
        do {
            var logged = false
            let saved = try store.change { state in
                try state.recordWorkout(entry)
                if let practice {
                    logged = state.logPractice(practice.id, hundredths: max(1, Int((Double(minutes) / 0.6).rounded())),
                                               expectedCount: practice.sessions.count)
                }
            }
            guard saved else { failure = store.error; return }
            // A practice opens its loot box, so show what was in it.
            if logged, let practice, let reward = store.state.practices.first(where: { $0.id == practice.id })?.sessions.last?.reward {
                revealed = reduceMotion
                prize = (reward, practice.tier)
                store.playSound()
            } else { dismiss() }
        } catch { failure = error.localizedDescription }
    }
}

// MARK: - Hurt or sick

/// One injury or illness: how bad it is, where, and when.
struct AilmentRow: View {
    let problem: Ailment

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(problem.name).font(.body.weight(.medium)).foregroundStyle(RPGTheme.ink)
                Text("\(problem.part?.rawValue ?? "Illness") · \(problem.span)").font(.footnote).foregroundStyle(RPGTheme.muted)
            }
            Spacer(minLength: 4)
            Text(problem.level.name(sick: problem.sick)).font(.subheadline.weight(.semibold))
                .foregroundStyle(problem.until == nil ? RPGTheme.damage : RPGTheme.muted)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(RPGTheme.muted).accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading).padding(.vertical, 8).frame(minHeight: 58).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension Ailment {
    /// "Since Dec 3", or "Dec 3 to Dec 9". The year shows when it isn't this one.
    var span: String {
        func day(_ at: Double) -> String {
            let date = Rules.date(at)
            let short = Date.FormatStyle().month(.abbreviated).day()
            return date.formatted(Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year) ? short : short.year())
        }
        guard let until else { return "Since " + day(from) }
        return day(from) == day(until) ? day(from) : "\(day(from)) to \(day(until))"
    }
}

/// The body, what hurts now and before, and a button for being ill. A record
/// to look back on, which leaves HP alone.
struct AilmentPage: View {
    @EnvironmentObject private var store: RPGStore
    @State private var opened: Problem?

    /// What the sheet is about: a place, an illness, or something logged.
    private struct Problem: Identifiable {
        var part: BodyPart?
        var logged: Ailment?
        var id: String { logged?.id ?? part?.rawValue ?? "sick" }
    }

    var body: some View {
        let active = store.state.ailments(), past = store.state.pastAilments()
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(spacing: 8) {
                    BodyMap(aching: Set(active.compactMap(\.part))) { opened = Problem(part: $0) }
                    Text("Tap where it hurts").font(.subheadline).foregroundStyle(RPGTheme.muted)
                }.padding(16).frame(maxWidth: .infinity).metalPanel()
                record("Right now", active, id: "ailment")
                Button { opened = Problem() } label: { GhostLabel("I’m sick") }
                    .buttonStyle(.plain).accessibilityIdentifier("logSick")
                record("Before", past, id: "pastAilment")
                Text("A record to look back on, for you or a doctor. It doesn’t change HP.")
                    .font(.footnote).foregroundStyle(RPGTheme.muted)
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("Hurt or sick")
        .sheet(item: $opened) { problem in
            AilmentSheet(part: problem.part, logged: problem.logged).environmentObject(store)
        }
    }

    @ViewBuilder private func record(_ title: String, _ problems: [Ailment], id: String) -> some View {
        if !problems.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                PanelHeading(title)
                VStack(spacing: 0) {
                    ForEach(problems) { problem in
                        if problem.id != problems.first?.id { Divider() }
                        Button { opened = Problem(logged: problem) } label: { AilmentRow(problem: problem) }
                            .buttonStyle(.plain).accessibilityIdentifier(id)
                    }
                }.padding(.horizontal, 14).metalPanel()
            }
        }
    }
}

/// How bad one injury or illness is. The same sheet adds and changes it.
private struct AilmentSheet: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let logged: Ailment?
    private let part: BodyPart?
    @State private var name: String
    @State private var level: Ailment.Level
    @State private var since: Date
    @State private var until: Date
    @State private var note: String
    @State private var failure: String?

    init(part: BodyPart?, logged: Ailment?) {
        self.logged = logged
        self.part = logged.map(\.part) ?? part
        _name = State(initialValue: logged?.name ?? "")
        _level = State(initialValue: logged?.level ?? .limits)
        _since = State(initialValue: logged.map { Rules.date($0.from) } ?? Date())
        _until = State(initialValue: logged?.until.map { Rules.date($0) } ?? Date())
        _note = State(initialValue: logged?.note ?? "")
    }

    private var over: Bool { logged?.until != nil }
    private var words: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var sick: Bool { part == nil }
    private var suggestion: String { part.map { "Sore \($0.rawValue.lowercased())" } ?? "Cold" }
    private var title: String {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? suggestion : typed
    }
    private func entry(_ level: Ailment.Level) -> Ailment {
        var entry = logged ?? Ailment(name: title, part: part, level: level, from: Rules.millis(since))
        entry.name = title; entry.level = level; entry.from = Rules.millis(since)
        entry.note = words.isEmpty ? nil : words
        if over { entry.until = max(entry.from, Rules.millis(until)) }
        return entry
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let failure {
                            Text(failure).foregroundStyle(RPGTheme.damage).padding(12).metalPanel()
                        }
                        if logged != nil {
                            Button(action: over ? reopen : heal) { GhostLabel(over ? "I still have it" : "It’s better") }.buttonStyle(.plain)
                                .accessibilityIdentifier(over ? "ailmentStill" : "ailmentBetter")
                        }
                        TextField(suggestion, text: $name).padding(12).metalPanel()
                            .accessibilityLabel("Name").accessibilityIdentifier("ailmentName")
                        VStack(spacing: 8) { ForEach(Ailment.Level.allCases) { option($0) } }
                        VStack(spacing: 0) {
                            DatePicker("Since", selection: $since, in: ...Date(), displayedComponents: .date).padding(.vertical, 6)
                            if over {
                                Divider()
                                DatePicker("Until", selection: $until, in: min(since, Date())...Date(), displayedComponents: .date).padding(.vertical, 6)
                            }
                        }.padding(.horizontal, 14).metalPanel()
                        TextField("Notes for your doctor", text: $note, axis: .vertical).lineLimit(3...8).padding(12).metalPanel()
                            .accessibilityLabel("Notes").accessibilityIdentifier("ailmentNote")
                        if words.count > 500 { Text("Use 500 characters or fewer.").font(.footnote).foregroundStyle(RPGTheme.damage) }
                    }.padding(18).frame(maxWidth: 460).frame(maxWidth: .infinity)
                }
                ConfirmBar(title: logged == nil ? "Add \(title == suggestion ? title.lowercased() : title)" : "Save", ready: title.count <= 40 && words.count <= 500,
                           identifier: "saveAilment", action: save) { EmptyView() }
            }
            .rpgPage().navigationTitle(part?.rawValue ?? "Sick").navigationBarTitleDisplayMode(.inline)
            .foregroundStyle(RPGTheme.ink)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func option(_ choice: Ailment.Level) -> some View {
        let picked = level == choice
        return Button { level = choice } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(choice.name(sick: sick)).font(.body.weight(.semibold))
                        .foregroundStyle(picked ? RPGTheme.gold : RPGTheme.ink)
                    Text(choice.meaning(sick: sick)).font(.footnote).foregroundStyle(RPGTheme.muted)
                }
                Spacer()
            }
            .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 58)
            .background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(picked ? RPGTheme.gold : RPGTheme.muted.opacity(0.35), lineWidth: picked ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("ailmentLevel.\(choice.rawValue)")
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    private func heal() {
        guard let logged else { return }
        if store.change({ $0.endAilment(logged.id) }) { dismiss() } else { failure = store.error }
    }
    private func reopen() {
        guard var open = logged else { return }
        open.until = nil
        do { if try store.change({ try $0.updateAilment(open) }) { dismiss() } else { failure = store.error } }
        catch { failure = error.localizedDescription }
    }
    private func save() {
        do {
            let saved = try store.change {
                if logged == nil { try $0.recordAilment(entry(level)) } else { try $0.updateAilment(entry(level)) }
            }
            if saved { dismiss() } else { failure = store.error }
        } catch { failure = error.localizedDescription }
    }
}

private struct BodyMap: View {
    let aching: Set<BodyPart>
    let pick: (BodyPart) -> Void

    var body: some View {
        ZStack {
            // The torso goes first, so that the arms keep their wider tap areas.
            ForEach([BodyPart.torso, .head, .rightArm, .leftArm, .rightLeg, .leftLeg]) { choice in
                let hurts = aching.contains(choice)
                Button { pick(choice) } label: {
                    BodyShape(part: choice).fill(hurts ? RPGTheme.damage : RPGTheme.slate)
                        .overlay(BodyShape(part: choice).stroke(hurts ? RPGTheme.ink : RPGTheme.muted.opacity(0.6), lineWidth: 1.5))
                        .contentShape(BodyShape(part: choice, reach: 16))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.rawValue).accessibilityValue(hurts ? "Hurts" : "")
                .accessibilityIdentifier("body." + choice.rawValue)
            }
        }.frame(width: 150, height: 262)
    }
}

/// The body faces you, so its right side is on your left.
private struct BodyShape: Shape {
    let part: BodyPart
    var reach: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        var path = Path()
        switch part {
        case .head:
            path.addEllipse(in: CGRect(x: 56, y: 5, width: 38, height: 38))
        case .torso:
            path.move(to: at(51, 50)); path.addQuadCurve(to: at(99, 50), control: at(75, 42))
            path.addLine(to: at(95, 132)); path.addQuadCurve(to: at(55, 132), control: at(75, 140))
        case .rightArm, .leftArm:
            path.move(to: at(46, 52)); path.addQuadCurve(to: at(32, 74), control: at(35, 56))
            path.addLine(to: at(22, 128)); path.addQuadCurve(to: at(35, 130), control: at(28, 135))
            path.addLine(to: at(48, 84))
        case .rightLeg, .leftLeg:
            path.move(to: at(55, 138)); path.addQuadCurve(to: at(73, 141), control: at(64, 142))
            path.addLine(to: at(70, 196)); path.addLine(to: at(67, 252))
            path.addQuadCurve(to: at(52, 252), control: at(58, 257)); path.addLine(to: at(51, 196))
        }
        path.closeSubpath()
        if part == .leftArm || part == .leftLeg {
            path = path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 150, ty: 0))
        }
        if reach > 0 { path.addPath(path.strokedPath(StrokeStyle(lineWidth: reach, lineJoin: .round))) }
        return path
    }
}

// MARK: - What it takes

/// The two questions behind a full bar.
struct FullHealthView: View {
    @EnvironmentObject private var store: RPGStore

    var body: some View {
        let reading = store.state.physicalReading(), targets = store.state.foodTargets
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Two things, over \(Fitness.days) days.")
                panel("Move \(Fitness.weeklyMinutes) minutes a week", icon: "dumbbell",
                      value: "\(Int(reading.weeklyMinutes.rounded())) min") {
                    ShareBar(share: reading.weeklyMinutes / Double(Fitness.weeklyMinutes), tint: Domain.physical.meterColor)
                    note("At a pace that feels moderately hard. Hard minutes count double.")
                }
                panel("Eat to your targets", icon: "fork.knife",
                      value: reading.food.map { "\(Int($0.rounded()))/100" } ?? "Not logged") {
                    note(store.state.measures.complete ? "A day’s total, for your body and weight goal:"
                         : "A day’s total for an average adult. Fill in age, sex, height and weight under Stats to make it yours:")
                    ForEach([Food.green, .fruit, .meat, .bread, .sweet]) { food in
                        HStack {
                            Text(food.name)
                            Spacer()
                            Text("\(food.isCeiling ? "up to " : "")\(targets[food] ?? 0) g").monospacedDigit()
                        }.font(.subheadline).accessibilityElement(children: .combine)
                    }
                }
                note("Water and calories are shown but don’t move HP.")
                note("80 and up is Strong, 50 to 79 is Steady, below 50 is Run down. Nobody needs to live at 100.")
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("What 100 HP takes")
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(RPGTheme.muted)
    }
    private func panel<Content: View>(_ title: String, icon: String, value: String, tint: Color = Domain.physical.meterColor,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(tint).frame(width: 22).accessibilityHidden(true)
                Text(title).font(.headline)
                Spacer(minLength: 4)
                Text(value).font(.subheadline.bold().monospacedDigit()).foregroundStyle(tint)
            }
            content()
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).metalPanel()
    }
}

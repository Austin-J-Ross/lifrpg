import SwiftUI

enum BodyEntry: String, Identifiable {
    case meal, workout, ailment
    var id: String { rawValue }
}

enum BodyScreen: String, Identifiable {
    case graph, full, history
    var id: String { rawValue }
}

private func change(_ amount: Int) -> String { amount == 0 ? "0" : amount > 0 ? "+\(amount)" : "−\(-amount)" }

// MARK: - The Physical page

/// The top of the Physical page: the HP bar once something is logged, and the
/// things you can log.
struct PhysicalPointsSection: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var adding: BodyEntry?
    @State private var opening: BodyScreen?
    @State private var showingDetail = false
    @ScaledMetric(relativeTo: .footnote) private var ring = 28

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 18) {
                if store.state.tracksPhysical { meter(store.state.physicalReading()) }
                logging
            }
            .padding(.vertical, 4)
            .foregroundStyle(RPGTheme.ink)
            .sheet(item: $adding) { entry in
                switch entry {
                case .meal: MealSheet().environmentObject(store)
                case .workout: WorkoutSheet().environmentObject(store)
                case .ailment: AilmentSheet().environmentObject(store)
                }
            }
            .navigationDestination(item: $opening) { screen in
                switch screen {
                case .graph: PhysicalGraph()
                case .full: FullHealthView()
                case .history: BodyHistory()
                }
            }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 18))
        .listRowSeparator(.hidden)
    }

    private func meter(_ reading: PhysicalReading) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PointsBar(domain: .physical, points: reading.points, locked: reading.lock)
                .accessibilityIdentifier("physicalPoints")
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    Text(reading.state.rawValue).font(.subheadline.bold()).foregroundStyle(RPGTheme.gold)
                    Text(reading.advice).font(.subheadline).foregroundStyle(RPGTheme.muted)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showingDetail.toggle() }
                } label: { RoundMark(symbol: "questionmark", active: showingDetail, size: ring) }
                .buttonStyle(.plain)
                .accessibilityLabel(showingDetail ? "Hide what makes this number" : "What makes this number")
                .accessibilityIdentifier("physicalDetail")
            }
            if showingDetail { detail(reading) }
        }.padding(16).metalPanel()
    }

    private func detail(_ reading: PhysicalReading) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            VStack(alignment: .leading, spacing: 3) {
                breakdown("Food", reading.food.map { "\(Int($0.rounded()))" } ?? "Not logged")
                breakdown("Exercise", reading.exercise.map { "\(Int($0.rounded()))" } ?? "Not logged")
                if reading.food != nil && reading.exercise != nil {
                    breakdown("The two averaged", "\(Int(reading.base.rounded()))")
                }
                if reading.lock > 0 {
                    breakdown(problems + ", until it clears", change(-reading.lockedPoints), tint: RPGTheme.damage)
                }
            }
            Text("Covers your last \(Fitness.days) days."
                 + (reading.lock > 0 ? " The striped end is locked by what hurts." : "")
                 + " HP is a rough guide, not a measurement. Quests and daily healing don’t change it.")
                .font(.footnote).foregroundStyle(RPGTheme.muted)
            Divider()
            VStack(spacing: 0) {
                Button { opening = .full } label: {
                    StatRow(name: "What 100 HP takes", value: "", icon: "star", tint: Domain.physical.meterColor)
                }.buttonStyle(.plain).accessibilityIdentifier("fullHealth")
                Divider()
                Button { opening = .history } label: {
                    StatRow(name: "History", value: "", icon: "list.bullet", tint: Domain.physical.meterColor)
                }.buttonStyle(.plain).accessibilityIdentifier("bodyHistory")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("physicalBreakdown")
    }

    private func breakdown(_ name: String, _ value: String, tint: Color = RPGTheme.muted) -> some View {
        HStack { Text(name); Spacer(); Text(value).monospacedDigit() }.font(.subheadline).foregroundStyle(tint)
    }

    private var logging: some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelHeading("Today")
            VStack(spacing: 0) {
                Button { adding = .meal } label: {
                    StatRow(name: "Food", value: meals, icon: "fork.knife", tint: RPGTheme.gold)
                }.buttonStyle(.plain).accessibilityIdentifier("logMeal")
                Divider()
                Button { adding = .workout } label: {
                    StatRow(name: "Exercise", value: exercise, icon: "dumbbell", tint: Domain.physical.meterColor)
                }.buttonStyle(.plain).accessibilityIdentifier("logExercise")
                Divider()
                Button { adding = .ailment } label: {
                    StatRow(name: "Hurt or sick", value: problems, icon: "bandage",
                            tint: store.state.ailments().isEmpty ? Domain.physical.meterColor : RPGTheme.damage)
                }.buttonStyle(.plain).accessibilityIdentifier("logAilment")
                Divider()
                Button { opening = .graph } label: {
                    StatRow(name: "Food, exercise and HP", value: "\(Fitness.days) days", icon: "chart.xyaxis.line",
                            tint: Domain.physical.meterColor)
                }.buttonStyle(.plain).accessibilityIdentifier("physicalGraph")
            }.padding(.horizontal, 14).metalPanel()
            if !store.state.tracksPhysical {
                Text("After the first entry, HP comes from what you eat and how much you move. Quests and daily healing stop changing it.")
                    .font(.footnote).foregroundStyle(RPGTheme.muted)
            }
        }
    }

    private var meals: String {
        let count = store.state.meals().filter(\.hasFood).count
        return count == 0 ? "None today" : count == 1 ? "1 meal today" : "\(count) meals today"
    }
    private var exercise: String {
        let reading = store.state.physicalReading()
        return reading.exercise == nil ? "None yet" : "\(Int(reading.weeklyMinutes.rounded())) min a week"
    }
    private var problems: String {
        let active = store.state.ailments()
        return active.isEmpty ? "All good" : active.count == 1 ? active[0].name : "\(active.count) things"
    }
}

/// The ringed question mark or i that opens more detail.
private struct RoundMark: View {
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
private struct StepButton: View {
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
private struct ConfirmBar<Above: View>: View {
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
        .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 6)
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
                        Text("6 inch plate, food drawn to scale").font(.caption).foregroundStyle(RPGTheme.muted)
                            .padding(.bottom, 4)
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
                        .foregroundStyle(RPGTheme.muted).frame(minWidth: 112, alignment: .trailing)
                }.font(.footnote)
                .accessibilityElement(children: .combine)
            }
            Text("Rough estimates from one typical food each: chicken, broccoli, apple, white bread, chocolate chip cookie."
                 + (store.state.measures.complete ? "" : " Fill in age, sex, height and weight under General to make the targets yours."))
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
        PointsBar(domain: .physical, points: after.points, locked: after.lock)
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

struct AilmentSheet: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @State private var sick = false
    @State private var part = BodyPart.rightLeg
    @State private var name = ""
    @State private var level = Ailment.Level.limits
    @State private var since = Date()
    @State private var failure: String?

    private var suggestion: String { sick ? "Cold" : "Sore \(part.rawValue.lowercased())" }
    private var title: String {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? suggestion : typed
    }
    private func entry(_ level: Ailment.Level) -> Ailment {
        Ailment(name: title, part: sick ? nil : part, level: level, from: Rules.millis(since))
    }
    /// The reading with this problem added.
    private func after(_ level: Ailment.Level) -> PhysicalReading {
        var state = store.state
        state.body.ailments.append(entry(level))
        return state.physicalReading()
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let failure {
                            Text(failure).foregroundStyle(RPGTheme.damage).padding(12).metalPanel()
                        }
                        current
                        Picker("Hurt or sick", selection: $sick) {
                            Text("Hurt").tag(false); Text("Sick").tag(true)
                        }.pickerStyle(.segmented).accessibilityIdentifier("ailmentKind")
                        if sick { naming } else {
                            HStack(alignment: .center, spacing: 18) {
                                BodyMap(part: $part)
                                VStack(alignment: .leading, spacing: 16) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Tap where it hurts").font(.footnote).foregroundStyle(RPGTheme.muted)
                                        Text(part.rawValue).font(.title3.bold()).accessibilityIdentifier("hurtPart")
                                    }
                                    naming
                                }
                            }
                        }
                        VStack(spacing: 8) { ForEach(Ailment.Level.allCases) { option($0) } }
                        DatePicker("Since", selection: $since, in: ...Date(), displayedComponents: .date)
                            .padding(.horizontal, 14).padding(.vertical, 6).metalPanel()
                    }.padding(18).frame(maxWidth: 460).frame(maxWidth: .infinity)
                }
                ConfirmBar(title: "Add \(title)", ready: title.count <= 40, identifier: "saveAilment", action: save) {
                    let next = after(level)
                    PointsBar(domain: .physical, points: next.points, locked: next.lock)
                    Text("Rest days won’t count as missed exercise.").font(.subheadline).foregroundStyle(RPGTheme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .rpgPage().navigationTitle("Hurt or sick").navigationBarTitleDisplayMode(.inline)
            .foregroundStyle(RPGTheme.ink)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    /// What is wrong already, and the button that clears it.
    @ViewBuilder private var current: some View {
        let active = store.state.ailments()
        if !active.isEmpty {
            VStack(spacing: 0) {
                ForEach(active) { problem in
                    if problem.id != active.first?.id { Divider() }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(problem.name).font(.body.weight(.medium))
                            Text("\(problem.level.name(sick: problem.sick)) · since \(Rules.date(problem.from).formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption).foregroundStyle(RPGTheme.muted)
                        }
                        Spacer()
                        Button("It’s better") { store.change { $0.endAilment(problem.id) } }
                            .buttonStyle(.bordered).tint(Domain.physical.meterColor)
                            .accessibilityLabel("\(problem.name) is better")
                            .accessibilityIdentifier("ailmentBetter")
                    }.padding(.vertical, 8).frame(minHeight: 46)
                }
            }.padding(.horizontal, 14).metalPanel()
        }
    }

    private var naming: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Name it").font(.footnote).foregroundStyle(RPGTheme.muted)
            TextField(suggestion, text: $name).padding(12).metalPanel().accessibilityIdentifier("ailmentName")
        }
    }

    private func option(_ choice: Ailment.Level) -> some View {
        let picked = level == choice
        let cost = after(choice).points - store.state.physicalReading().points
        return Button { level = choice } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(choice.name(sick: sick)).font(.body.weight(.semibold))
                        .foregroundStyle(picked ? RPGTheme.gold : RPGTheme.ink)
                    Text(choice.meaning(sick: sick)).font(.footnote).foregroundStyle(RPGTheme.muted)
                }
                Spacer()
                Text(change(cost)).font(.headline.monospacedDigit()).foregroundStyle(RPGTheme.damage)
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

    private func save() {
        do {
            if try store.change({ try $0.recordAilment(entry(level)) }) { dismiss() } else { failure = store.error }
        } catch { failure = error.localizedDescription }
    }
}

private struct BodyMap: View {
    @Binding var part: BodyPart

    var body: some View {
        ZStack {
            // The torso goes first, so that the arms keep their wider tap areas.
            ForEach([BodyPart.torso, .head, .rightArm, .leftArm, .rightLeg, .leftLeg]) { choice in
                let picked = part == choice
                Button { part = choice } label: {
                    BodyShape(part: choice).fill(picked ? RPGTheme.damage : RPGTheme.slate)
                        .overlay(BodyShape(part: choice).stroke(picked ? RPGTheme.ink : RPGTheme.muted.opacity(0.6), lineWidth: 1.5))
                        .contentShape(BodyShape(part: choice, reach: 16))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.rawValue).accessibilityIdentifier("body." + choice.rawValue)
                .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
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
        default: break
        }
        path.closeSubpath()
        if part == .leftArm || part == .leftLeg {
            path = path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 150, ty: 0))
        }
        if reach > 0 { path.addPath(path.strokedPath(StrokeStyle(lineWidth: reach, lineJoin: .round))) }
        return path
    }
}

// MARK: - What it takes, the graph and the history

/// The three questions behind a full bar.
struct FullHealthView: View {
    @EnvironmentObject private var store: RPGStore

    var body: some View {
        let reading = store.state.physicalReading(), targets = store.state.foodTargets
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Keep all three up for \(Fitness.days) days.")
                panel("Move \(Fitness.weeklyMinutes) minutes a week", icon: "dumbbell",
                      value: "\(Int(reading.weeklyMinutes.rounded()))") {
                    ShareBar(share: reading.weeklyMinutes / Double(Fitness.weeklyMinutes), tint: Domain.physical.meterColor)
                    note("At a pace that feels moderately hard. Hard minutes count double.")
                }
                panel("Nothing hurt or sick", icon: "bandage",
                      value: store.state.ailments().first?.name ?? "All good",
                      tint: store.state.ailments().isEmpty ? Domain.physical.meterColor : RPGTheme.damage) {
                    note("It unlocks as soon as you mark it better.")
                }
                panel("Eat to your targets", icon: "fork.knife",
                      value: reading.food.map { "\(Int($0.rounded()))/100" } ?? "Not logged") {
                    note(store.state.measures.complete ? "A day’s total, for your age, sex, height and weight:"
                         : "A day’s total for an average adult. Fill in age, sex, height and weight under General to make it yours:")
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
        .rpgPage().navigationTitle("What 100 HP takes").navigationBarTitleDisplayMode(.inline)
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

/// HP over the last four weeks, with the exercise and food behind it.
struct PhysicalGraph: View {
    @EnvironmentObject private var store: RPGStore

    var body: some View {
        let reading = store.state.physicalReading()
        let curve = store.state.physicalCurve(), weeks = store.state.exerciseByWeek()
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                section("HP", note: store.state.tracksPhysical ? "\(reading.points) today" : "") {
                    if curve.count > 1 {
                        HPCurve(points: curve).frame(height: 130).accessibilityIdentifier("hpCurve")
                    } else { empty("The line starts on the second day you log something.") }
                }
                section("Exercise", note: reading.exercise == nil ? "" : "\(Int(reading.weeklyMinutes.rounded())) min a week") {
                    if reading.exercise == nil { empty("No exercise logged yet.") } else {
                        ExerciseBars(weeks: weeks).frame(height: 130).accessibilityIdentifier("exerciseBars")
                        if !store.state.ailments().isEmpty { empty("Rest days while hurt or sick are left out of the average.") }
                    }
                }
                section("Food", note: reading.food.map { "\(Int($0.rounded())) of 100" } ?? "") {
                    if reading.food == nil { empty("No meals logged in the last \(Fitness.days) days.") }
                    ForEach([Food.green, .fruit, .bread, .meat, .sweet]) { food in
                        if let share = reading.foods[food] {
                            HStack(spacing: 10) {
                                Text(food == .bread ? "Easy on bread" : food == .sweet ? "Easy on sweets" : food.name)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                ShareBar(share: share, tint: Domain.physical.meterColor).frame(width: 130)
                                Text("\(Int((share * 100).rounded()))").bold().monospacedDigit().frame(width: 32, alignment: .trailing)
                            }.font(.subheadline).frame(minHeight: 24).accessibilityElement(children: .combine)
                        }
                    }
                }
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().navigationTitle("Last \(Fitness.days) days").navigationBarTitleDisplayMode(.inline)
    }

    private func empty(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(RPGTheme.muted)
    }
    private func section<Content: View>(_ title: String, note: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                PanelHeading(title)
                Spacer()
                Text(note).font(.subheadline.weight(.semibold)).foregroundStyle(Domain.physical.meterColor)
            }
            VStack(alignment: .leading, spacing: 8) { content() }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).metalPanel()
        }
    }
}

private struct HPCurve: View {
    let points: [(day: Date, points: Int)]

    var body: some View {
        Canvas { context, size in
            let left = 30.0, bottom = 22.0
            let width = size.width - left, height = size.height - bottom
            func y(_ hp: Double) -> CGFloat { 4 + (height - 8) * (1 - hp / 100) }
            func x(_ index: Int) -> CGFloat { left + width * CGFloat(index) / CGFloat(max(1, points.count - 1)) }
            for line in [Fitness.strongThreshold, Fitness.steadyThreshold] {
                var path = Path()
                path.move(to: CGPoint(x: left, y: y(Double(line))))
                path.addLine(to: CGPoint(x: size.width, y: y(Double(line))))
                context.stroke(path, with: .color(RPGTheme.muted.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                context.draw(Text("\(line)").font(.caption2).foregroundStyle(RPGTheme.muted),
                             at: CGPoint(x: left - 6, y: y(Double(line))), anchor: .trailing)
            }
            var curve = Path()
            for (index, point) in points.enumerated() {
                let spot = CGPoint(x: x(index), y: y(Double(point.points)))
                if index == 0 { curve.move(to: spot) } else { curve.addLine(to: spot) }
            }
            context.stroke(curve, with: .color(Domain.physical.meterColor), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            if let first = points.first {
                context.draw(Text(first.day.formatted(.dateTime.day().month())).font(.caption2).foregroundStyle(RPGTheme.muted),
                             at: CGPoint(x: left, y: size.height - 8), anchor: .leading)
            }
            context.draw(Text("Today").font(.caption2).foregroundStyle(RPGTheme.muted),
                         at: CGPoint(x: size.width, y: size.height - 8), anchor: .trailing)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("HP by day")
        .accessibilityValue("From \(points.first?.points ?? 0) to \(points.last?.points ?? 0) HP")
    }
}

private struct ExerciseBars: View {
    let weeks: [(start: Date, minutes: Int)]

    var body: some View {
        let goal = Fitness.weeklyMinutes
        let top = Double(max(goal, weeks.map(\.minutes).max() ?? 0)) * 1.15
        Canvas { context, size in
            let left = 30.0, bottom = 22.0
            let width = size.width - left, height = size.height - bottom
            func y(_ minutes: Double) -> CGFloat { height * (1 - minutes / top) }
            var line = Path()
            line.move(to: CGPoint(x: left, y: y(Double(goal)))); line.addLine(to: CGPoint(x: size.width, y: y(Double(goal))))
            context.stroke(line, with: .color(RPGTheme.muted.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            context.draw(Text("\(goal)").font(.caption2).foregroundStyle(RPGTheme.muted),
                         at: CGPoint(x: left - 6, y: y(Double(goal))), anchor: .trailing)
            for (index, week) in weeks.enumerated() {
                let middle = left + width * (Double(index) + 0.5) / Double(max(1, weeks.count))
                let high = max(2, height - y(Double(week.minutes)))
                context.fill(Path(roundedRect: CGRect(x: middle - 18, y: height - high, width: 36, height: high), cornerRadius: 3),
                             with: .color(Domain.physical.meterColor))
                context.draw(Text("\(week.minutes)").font(.caption2).foregroundStyle(RPGTheme.ink),
                             at: CGPoint(x: middle, y: height - high - 8))
                context.draw(Text(week.start.formatted(.dateTime.day().month())).font(.caption2).foregroundStyle(RPGTheme.muted),
                             at: CGPoint(x: middle, y: size.height - 8))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Minutes of exercise by week")
        .accessibilityValue(weeks.map { "\($0.minutes)" }.joined(separator: ", "))
    }
}

/// Everything logged, newest first. Swipe to delete a mistake.
struct BodyHistory: View {
    @EnvironmentObject private var store: RPGStore

    var body: some View {
        let log = store.state.body
        let meals = log.meals.sorted { $0.at > $1.at }
        let workouts = log.workouts.sorted { $0.at > $1.at }
        let ailments = log.ailments.sorted { $0.from > $1.from }
        List {
            Section("Food") {
                if meals.isEmpty { Text("No meals yet").foregroundStyle(RPGTheme.muted) }
                ForEach(meals) { meal in
                    row(date(meal.at), "\(meal.calories.formatted()) calories",
                        (Food.allCases.filter { meal[$0] > 0 }.map { "\($0.name) \(meal[$0]) g" }
                            + (meal.halfCups > 0 ? ["Water \(Meal.cups(meal.halfCups))"] : [])).joined(separator: " · "))
                }.onDelete { rows in
                    let ids = Set(rows.map { meals[$0].id })
                    store.change { $0.body.meals.removeAll { ids.contains($0.id) } }
                }
            }.listRowBackground(RPGTheme.panel)
            Section("Exercise") {
                if workouts.isEmpty { Text("No exercise yet").foregroundStyle(RPGTheme.muted) }
                ForEach(workouts) { workout in
                    row(date(workout.at), "\(workout.kind.name) \(workout.minutes) min", Workout.describe(workout.effort))
                }.onDelete { rows in
                    let ids = Set(rows.map { workouts[$0].id })
                    store.change { $0.body.workouts.removeAll { ids.contains($0.id) } }
                }
            }.listRowBackground(RPGTheme.panel)
            Section("Hurt or sick") {
                if ailments.isEmpty { Text("Nothing yet").foregroundStyle(RPGTheme.muted) }
                ForEach(ailments) { problem in
                    row(problem.name, problem.level.name(sick: problem.sick),
                        "\(day(problem.from)) to \(problem.until.map(day) ?? "now")")
                }.onDelete { rows in
                    let ids = Set(rows.map { ailments[$0].id })
                    store.change { $0.body.ailments.removeAll { ids.contains($0.id) } }
                }
            }.listRowBackground(RPGTheme.panel)
        }.rpgPage().navigationTitle("History").navigationBarTitleDisplayMode(.inline)
    }

    private func date(_ at: Double) -> String { Rules.date(at).formatted(date: .abbreviated, time: .shortened) }
    private func day(_ at: Double) -> String { Rules.date(at).formatted(date: .abbreviated, time: .omitted) }
    private func row(_ title: String, _ value: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(value).font(.subheadline).foregroundStyle(Domain.physical.meterColor)
            }
            Text(note).font(.subheadline).foregroundStyle(RPGTheme.muted)
        }.accessibilityElement(children: .combine)
    }
}

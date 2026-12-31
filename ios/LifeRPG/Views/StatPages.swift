import SwiftUI

/// One stat you type in yourself.
struct StatField: Identifiable {
    let key, name: String
    var hint = ""
    var id: String { key }

    static let about = [StatField(key: "age", name: "Age", hint: "In years"),
                        StatField(key: "sex", name: "Sex", hint: "The calorie equations come in a version for each"),
                        StatField(key: "height", name: "Height", hint: "Like 5 ft 10 in, or 178 cm")]
    static let abilities = [StatField(key: "legStrength", name: "Leg strength", hint: "Your best squat for 5 reps"),
                            StatField(key: "armStrength", name: "Arm strength", hint: "Push-ups in one go"),
                            StatField(key: "coreStrength", name: "Core strength", hint: "How long you hold a plank"),
                            StatField(key: "speed", name: "Speed", hint: "Your time over 100 m"),
                            StatField(key: "endurance", name: "Endurance", hint: "Your time over 5 km"),
                            StatField(key: "flexibility", name: "Flexibility", hint: "How far you sit and reach"),
                            StatField(key: "sight", name: "Sight", hint: "Like 20/20"),
                            StatField(key: "hearing", name: "Hearing")]
    static let mind = [StatField(key: "focus", name: "Focus", hint: "How long you stay on one thing"),
                       StatField(key: "acuity", name: "Acuity"),
                       StatField(key: "delayedRecall", name: "Delayed recall", hint: "Like 7 of 10 words after 20 minutes"),
                       StatField(key: "readingSpeed", name: "Reading speed", hint: "In words a minute"),
                       StatField(key: "readingHours", name: "Reading", hint: "Hours a week")]
    static let personality = [StatField(key: "extroversion", name: "Extroversion"),
                              StatField(key: "emotionalStability", name: "Emotional stability"),
                              StatField(key: "agreeableness", name: "Agreeableness"),
                              StatField(key: "conscientiousness", name: "Conscientiousness"),
                              StatField(key: "intellect", name: "Imagination")]
}

/// A heading over a panel of rows, each opening its own editor.
private struct StatPanel: View {
    let title: String
    let fields: [StatField]
    let domain: Domain
    let value: (String) -> String
    let edit: (StatField) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelHeading(title)
            VStack(spacing: 0) {
                ForEach(fields) { field in
                    if field.id != fields.first?.id { Divider() }
                    let shown = value(field.key)
                    Button { edit(field) } label: {
                        StatRow(name: field.name, value: shown.isEmpty ? "Add" : shown,
                                tint: shown.isEmpty ? RPGTheme.muted : domain.meterColor)
                    }.buttonStyle(.plain).accessibilityIdentifier("stat." + field.key)
                }
            }.padding(.horizontal, 14).metalPanel()
        }
    }
}

private struct StatEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let field: StatField
    let domain: Domain
    @State private var text = ""
    @State private var failure: String?
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if field.key == "sex" {
                        Picker("Sex", selection: $text) {
                            Text("Not set").tag(""); Text("Female").tag("Female"); Text("Male").tag("Male")
                            if !["", "Female", "Male"].contains(text) { Text(text).tag(text) }
                        }
                    } else {
                        TextField(field.name, text: $text).focused($typing)
                            .keyboardType(field.key == "age" ? .numberPad : .default)
                            .accessibilityIdentifier("statValue")
                    }
                } footer: {
                    if let failure { Text(failure).foregroundStyle(RPGTheme.damage) } else { Text(field.hint) }
                }.listRowBackground(RPGTheme.panel)
            }
            .rpgPage().navigationTitle(field.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .onAppear {
                text = (domain == .physical ? store.state.physical?.stats[field.key] : store.state.mental?.stats[field.key]) ?? ""
                typing = field.key != "sex"
            }
        }.presentationDetents([.medium])
    }

    private func save() {
        guard let value = StatUnits.stored(text, for: field.key, metric: store.state.physical?.metric == true) else {
            failure = field.hint.isEmpty ? "Use up to 80 characters." : field.hint + ", up to 80 characters."
            return
        }
        let saved = store.change { state in
            if domain == .physical {
                var profile = state.physical ?? PhysicalProfile()
                profile.stats[field.key] = value.isEmpty ? nil : value
                state.physical = profile
            } else {
                var profile = state.mental ?? MentalProfile()
                profile.stats[field.key] = value.isEmpty ? nil : value
                state.mental = profile
            }
        }
        if saved { dismiss() } else { failure = store.error }
    }
}

struct PhysicalStatsPage: View {
    @EnvironmentObject private var store: RPGStore
    @State private var editing: StatField?
    @State private var openingGoal = false

    private var stats: [String: String] { store.state.physical?.stats ?? [:] }
    private var metric: Bool { store.state.physical?.metric == true }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                StatPanel(title: "About you", fields: StatField.about, domain: .physical, value: shown) { editing = $0 }
                VStack(alignment: .leading, spacing: 8) {
                    PanelHeading("Weight goal")
                    VStack(spacing: 0) {
                        goal("Weight now", weight("weight"), "goal.weight"); Divider()
                        goal("Target weight", weight("targetWeight"), "goal.target"); Divider()
                        goal("Pace", pace, "goal.pace"); Divider()
                        goal("Calories", store.state.caloriePlan.target.formatted() + " a day", "goal.calories")
                    }.padding(.horizontal, 14).metalPanel()
                    Text("These set your calories and food targets.").font(.footnote).foregroundStyle(RPGTheme.muted)
                }
                StatPanel(title: "Abilities", fields: StatField.abilities, domain: .physical, value: shown) { editing = $0 }
                Picker("Units", selection: Binding(get: { metric ? "metric" : "imperial" }, set: { units in
                    store.change { state in
                        var profile = state.physical ?? PhysicalProfile()
                        profile.units = units
                        state.physical = profile
                    }
                })) { Text("Pounds and feet").tag("imperial"); Text("Kilos and centimetres").tag("metric") }
                    .pickerStyle(.segmented).accessibilityIdentifier("units")
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("Physical stats")
        .sheet(item: $editing) { StatEditor(field: $0, domain: .physical).environmentObject(store) }
        .navigationDestination(isPresented: $openingGoal) { WeightGoalPage() }
    }

    private func shown(_ key: String) -> String {
        let value = stats[key] ?? ""
        return key == "height" ? StatUnits.display(value, height: true, metric: metric) : value
    }
    private func weight(_ key: String) -> String { StatUnits.display(stats[key] ?? "", height: false, metric: metric) }
    private var pace: String {
        let plan = store.state.caloriePlan
        guard plan.gap != 0 else { return weight("weight").isEmpty || weight("targetWeight").isEmpty ? "" : "At target" }
        let pace = stats["weightPace"] ?? CaloriePlan.usual
        guard let kilos = StatUnits.kilograms(pace), kilos > 0 else { return "None" }
        return (plan.gap < 0 ? "Lose " : "Gain ") + StatUnits.display(pace, height: false, metric: metric) + " a week"
    }
    private func goal(_ name: String, _ value: String, _ id: String) -> some View {
        Button { openingGoal = true } label: {
            StatRow(name: name, value: value.isEmpty ? "Add" : value,
                    tint: value.isEmpty ? RPGTheme.muted : Domain.physical.meterColor)
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }
}

struct MentalStatsPage: View {
    @EnvironmentObject private var store: RPGStore
    @State private var editing: StatField?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                StatPanel(title: "Mind", fields: StatField.mind, domain: .mental, value: shown) { editing = $0 }
                StatPanel(title: "Personality", fields: StatField.personality, domain: .mental, value: shown) { editing = $0 }
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("Mental stats")
        .sheet(item: $editing) { StatEditor(field: $0, domain: .mental).environmentObject(store) }
    }
    private func shown(_ key: String) -> String { store.state.mental?.stats[key] ?? "" }
}

/// Your weight, where you want it, how fast, and the calories that follow.
struct WeightGoalPage: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @State private var now = 0.0
    @State private var target = 0.0
    @State private var pace = 0.0
    @State private var loaded = false

    private var metric: Bool { store.state.physical?.metric == true }
    private var unit: String { metric ? "kg" : "lb" }
    private var weights: ClosedRange<Double> { metric ? 30...300 : 66...660 }
    private var fastest: Double { metric ? 0.75 : CaloriePlan.fastest }
    private var draft: [String: String] {
        ["weight": text(now), "targetWeight": text(target), "weightPace": text(pace)]
    }
    private var plan: CaloriePlan {
        CaloriePlan(stats: stats, exercise: store.state.exerciseCalories())
    }
    private var stats: [String: String] { (store.state.physical?.stats ?? [:]).merging(draft) { $1 } }

    var body: some View {
        let plan = plan
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 2) {
                        Text(plan.target.formatted()).font(.system(size: 44, weight: .bold)).monospacedDigit()
                            .contentTransition(.numericText()).accessibilityIdentifier("goalCalories")
                        Text("calories a day").font(.subheadline).foregroundStyle(RPGTheme.muted)
                    }.padding(.top, 6)
                    VStack(spacing: 0) {
                        stepper("Weight now", text(now), $now, step: metric ? 0.5 : 1, in: weights, id: "now"); Divider()
                        stepper("Target", text(target), $target, step: metric ? 0.5 : 1, in: weights, id: "target"); Divider()
                        stepper("Pace", text(pace) + " a week", $pace, step: metric ? 0.25 : 0.5, in: 0...fastest, id: "pace")
                    }.padding(.horizontal, 14).metalPanel()
                    VStack(spacing: 8) {
                        // Moving is what is left, so that the lines add up.
                        let rest = CaloriePlan.shown(plan.rest), exercise = CaloriePlan.shown(plan.exercise)
                        line("Your body at rest", rest.formatted())
                        line("Everyday moving", "+" + (CaloriePlan.shown(plan.keep) - rest - exercise).formatted())
                        line("Exercise you log, on average", exercise == 0 ? "0" : "+" + exercise.formatted())
                        Divider()
                        line("To stay at your weight", CaloriePlan.shown(plan.keep).formatted())
                        if plan.gap != 0 && pace > 0 {
                            line(plan.gap < 0 ? "To lose weight" : "To gain weight", change(plan))
                        }
                    }.padding(16).metalPanel()
                    Text(outcome(plan)).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("goalOutcome")
                    if !BodyMeasures(stats: stats).complete {
                        Text("Check your age, sex and height under Stats. One is missing or can’t be read, so an average stands in for it.")
                            .font(.footnote).foregroundStyle(RPGTheme.muted).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.padding(18).frame(maxWidth: 460).frame(maxWidth: .infinity)
            }
            ConfirmBar(title: "Save goal", ready: loaded, identifier: "saveGoal", action: save) {}
        }
        .foregroundStyle(RPGTheme.ink)
        .rpgPage().pageTitle("Weight goal")
        .onAppear(perform: load)
    }

    private func stepper(_ name: String, _ shown: String, _ value: Binding<Double>, step: Double,
                         in range: ClosedRange<Double>, id: String) -> some View {
        HStack(spacing: 0) {
            Text(name).font(.body.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading)
            StepButton(symbol: "minus", label: "Lower \(name.lowercased())", disabled: value.wrappedValue <= range.lowerBound) {
                value.wrappedValue = max(range.lowerBound, value.wrappedValue - step)
            }.accessibilityIdentifier("less." + id)
            Text(shown).font(.body.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 112).accessibilityIdentifier("amount." + id)
            StepButton(symbol: "plus", label: "Raise \(name.lowercased())", disabled: value.wrappedValue >= range.upperBound) {
                value.wrappedValue = min(range.upperBound, value.wrappedValue + step)
            }.accessibilityIdentifier("more." + id)
        }.frame(minHeight: 62)
    }
    private func line(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).foregroundStyle(RPGTheme.muted)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit()
        }.font(.subheadline).accessibilityElement(children: .combine)
    }

    private func text(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).locale(Locale(identifier: "en_US_POSIX")).precision(.fractionLength(0...2))) + " " + unit
    }
    private func change(_ plan: CaloriePlan) -> String {
        // From the two rounded figures, so that the lines add up.
        let gap = plan.target - CaloriePlan.shown(plan.keep)
        return gap == 0 ? "0" : gap > 0 ? "+\(gap.formatted())" : "−\((-gap).formatted())"
    }
    private func outcome(_ plan: CaloriePlan) -> String {
        guard plan.gap != 0 else { return "You are at your target." }
        guard pace > 0 else { return "Set a pace to move toward your target." }
        let day = plan.weeks.flatMap { Calendar.current.date(byAdding: .day, value: $0 * 7, to: Date()) }?
            .formatted(date: .abbreviated, time: .omitted)
        if plan.held {
            return "Held at \(plan.target.formatted()) calories, the least this suggests."
                + (day.map { " That is slower: about \($0)." } ?? "")
        }
        return "You would reach \(text(target)) around \(day ?? "then")."
    }

    private func load() {
        guard !loaded else { return }
        let stats = store.state.physical?.stats ?? [:]
        func read(_ key: String) -> Double? {
            StatUnits.kilograms(stats[key] ?? (key == "weightPace" ? CaloriePlan.usual : "")).map { kilos in
                ((metric ? kilos : kilos / StatUnits.poundInKilograms) * 10).rounded() / 10
            }
        }
        now = min(weights.upperBound, max(weights.lowerBound, read("weight") ?? (metric ? 75 : 165)))
        target = min(weights.upperBound, max(weights.lowerBound, read("targetWeight") ?? now))
        // On the steps of the unit in use, whichever it was saved in.
        let step = metric ? 0.25 : 0.5
        pace = min(fastest, max(0, ((read("weightPace") ?? 0) / step).rounded() * step))
        loaded = true
    }
    private func save() {
        let saved = store.change { state in
            var profile = state.physical ?? PhysicalProfile()
            for (key, value) in draft { profile.stats[key] = value.isEmpty ? nil : value }
            state.physical = profile
        }
        if saved { dismiss() }
    }
}

import SwiftUI

private func dayTitle(_ day: Date) -> String {
    let calendar = Calendar.current
    if calendar.isDateInToday(day) { return "Today" }
    if calendar.isDateInYesterday(day) { return "Yesterday" }
    return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
}
private func count(_ number: Int, _ word: String) -> String { "\(number) \(word)\(number == 1 ? "" : "s")" }

/// One chart at a time over the last 28 days, and the days behind it.
struct HistoryPage: View {
    @EnvironmentObject private var store: RPGStore
    let domain: Domain
    @State private var chosen = 0

    private var names: [String] { domain == .physical ? ["HP", "Food", "Exercise"] : ["MP", "Sleep", "Mood"] }

    var body: some View {
        // Worked out once here, because each day runs the whole model.
        let points = Dictionary(uniqueKeysWithValues: domain == .physical
            ? store.state.physicalCurve().map { ($0.day, $0.points) } : store.state.mentalByDay().map { ($0.day, $0.points) })
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Picker("Chart", selection: $chosen) {
                    ForEach(names.indices, id: \.self) { Text(names[$0]).tag($0) }
                }.pickerStyle(.segmented).accessibilityIdentifier("historyChart")
                chart(points)
                VStack(alignment: .leading, spacing: 8) {
                    PanelHeading("Days")
                    let days = loggedDays
                    if days.isEmpty {
                        Text("Nothing logged yet.").font(.subheadline).foregroundStyle(RPGTheme.muted)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(days, id: \.self) { day in
                                if day != days.first { Divider() }
                                NavigationLink {
                                    if domain == .physical { PhysicalDayPage(day: day) } else { MentalDayPage(day: day) }
                                } label: { row(day, points) }
                                .buttonStyle(.plain).accessibilityIdentifier("historyDay")
                            }
                        }.padding(.horizontal, 14).metalPanel()
                    }
                }
            }.padding(18).foregroundStyle(RPGTheme.ink)
        }
        .rpgPage().pageTitle("History")
    }

    // MARK: The chart

    private var span: [Date] {
        let calendar = Calendar.current, today = calendar.startOfDay(for: Date())
        return (0..<Fitness.days).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
    }

    private func chart(_ points: [Date: Int]) -> some View {
        let state = store.state, tint = domain.meterColor
        let caption: String, graph: DayChart
        switch (domain, chosen) {
        case (.physical, 0):
            caption = "HP, last \(Fitness.days) days"
            graph = DayChart(values: span.map { points[$0].map(Double.init) }, range: 0...100, ticks: [0, 50, 100], tint: tint)
        case (.physical, 1):
            caption = "Food score each day"
            graph = DayChart(values: span.map { state.foodScore(on: $0) }, range: 0...100, ticks: [0, 50, 100], bars: true, tint: tint)
        case (.physical, _):
            caption = "Minutes of exercise each day"
            let minutes = span.map { day in Double(state.workouts(on: day).reduce(0) { $0 + $1.minutes }) }
            let top = max(60, ((minutes.max() ?? 0) / 30).rounded(.up) * 30)
            graph = DayChart(values: minutes.map { $0 > 0 ? $0 : nil }, range: 0...top, ticks: [0, top / 2, top], bars: true, tint: tint)
        case (_, 0):
            caption = "MP at noon, last \(Fitness.days) days"
            graph = DayChart(values: span.map { points[$0].map(Double.init) }, range: 0...100, ticks: [0, 50, 100], tint: tint)
        case (_, 1):
            caption = "Hours of sleep each night"
            let hours = span.map { day in Double(state.sleep(on: day).filter { !$0.isNap }.reduce(0) { $0 + $1.minutes }) / 60 }
            let top = max(10, (hours.max() ?? 0).rounded(.up))
            graph = DayChart(values: hours.map { $0 > 0 ? $0 : nil }, range: 0...top, ticks: [0, 8, top], bars: true, goal: 8, tint: tint)
        default:
            caption = "Mood at check-in, 1 to 9"
            graph = DayChart(values: span.map { day in
                let moods = state.checkIns(on: day).map(\.feeling)
                return moods.isEmpty ? nil : Double(moods.reduce(0, +)) / Double(moods.count)
            }, range: 1...9, ticks: [1, 5, 9], tint: tint)
        }
        return VStack(alignment: .leading, spacing: 12) {
            Text(caption).font(.subheadline.weight(.semibold))
            if graph.values.contains(where: { $0 != nil }) {
                graph.frame(height: 180).accessibilityLabel(caption)
            } else {
                Text("Nothing logged in the last \(Fitness.days) days.").font(.subheadline).foregroundStyle(RPGTheme.muted)
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
        }.padding(16).metalPanel()
    }

    // MARK: The days

    private var loggedDays: [Date] {
        let state = store.state, log = state.checkInLog, calendar = Calendar.current
        let moments = domain == .physical
            ? state.body.meals.map(\.at) + state.body.workouts.map(\.at) + state.body.ailments.map(\.from)
            : log.entries.map(\.at) + log.caffeine.map(\.at) + log.sleep.map(\.end)
        return Set(moments.map { calendar.startOfDay(for: Rules.date($0)) }).sorted(by: >)
    }

    private func row(_ day: Date, _ points: [Date: Int]) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(dayTitle(day)).font(.body.weight(.medium))
                Text(summary(day)).font(.footnote).foregroundStyle(RPGTheme.muted)
            }
            Spacer(minLength: 4)
            if let points = points[day] {
                Text("\(points) \(domain.points)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(domain.meterColor)
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(RPGTheme.muted).accessibilityHidden(true)
        }.multilineTextAlignment(.leading).padding(.vertical, 8).frame(minHeight: 58).contentShape(Rectangle())
    }

    private func summary(_ day: Date) -> String {
        let state = store.state
        var parts: [String] = []
        if domain == .physical {
            let meals = state.meals(on: day).filter(\.hasFood).count
            if meals > 0 { parts.append(count(meals, "meal")) }
            parts += state.workouts(on: day).map { "\($0.minutes) min \($0.kind == .other ? "exercise" : $0.kind.rawValue)" }
            parts += state.ailments(on: day).map(\.name)
        } else {
            let night = state.sleep(on: day).filter { !$0.isNap }.reduce(0) { $0 + $1.minutes }
            if night > 0 { parts.append(Rules.spell(minutes: night) + " sleep") }
            let naps = state.sleep(on: day).filter(\.isNap).reduce(0) { $0 + $1.minutes }
            if naps > 0 { parts.append(Rules.spell(minutes: naps) + " nap") }
            let checks = state.checkIns(on: day).count
            if checks > 0 { parts.append(count(checks, "check-in")) }
            let caffeine = state.caffeine(on: day).reduce(0) { $0 + $1.milligrams }
            if caffeine > 0 { parts.append("\(caffeine) mg caffeine") }
        }
        return parts.isEmpty ? "Water" : parts.joined(separator: ", ")
    }
}

/// One value a day, ending today, as a line or as bars.
private struct DayChart: View {
    let values: [Double?]
    let range: ClosedRange<Double>
    let ticks: [Double]
    var bars = false
    var goal: Double?
    let tint: Color

    var body: some View {
        Canvas { context, size in
            let left = 30.0, bottom = 22.0, top = 6.0
            let width = size.width - left, height = size.height - bottom - top
            let slot = width / Double(max(1, values.count))
            func y(_ value: Double) -> CGFloat {
                top + height * (1 - (min(range.upperBound, max(range.lowerBound, value)) - range.lowerBound) / (range.upperBound - range.lowerBound))
            }
            func x(_ index: Int) -> CGFloat { left + slot * (Double(index) + 0.5) }
            for tick in ticks {
                var line = Path()
                line.move(to: CGPoint(x: left, y: y(tick))); line.addLine(to: CGPoint(x: size.width, y: y(tick)))
                let aim = tick == goal
                context.stroke(line, with: .color(aim ? RPGTheme.gold.opacity(0.7) : RPGTheme.muted.opacity(0.25)),
                               style: StrokeStyle(lineWidth: 1, dash: aim ? [4, 4] : []))
                context.draw(Text("\(Int(tick))").font(.caption2).foregroundStyle(RPGTheme.muted),
                             at: CGPoint(x: left - 6, y: y(tick)), anchor: .trailing)
            }
            if bars {
                for (index, value) in values.enumerated() {
                    guard let value else { continue }
                    let high = max(2, y(range.lowerBound) - y(value))
                    context.fill(Path(roundedRect: CGRect(x: x(index) - slot * 0.32, y: y(range.lowerBound) - high,
                                                          width: slot * 0.64, height: high), cornerRadius: 2), with: .color(tint))
                }
            } else {
                var line = Path(), started = false, last: CGPoint?
                for (index, value) in values.enumerated() {
                    guard let value else { continue }
                    let spot = CGPoint(x: x(index), y: y(value))
                    if started { line.addLine(to: spot) } else { line.move(to: spot); started = true }
                    last = spot
                }
                context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let last {
                    context.fill(Path(ellipseIn: CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)), with: .color(tint))
                }
            }
            let start = Calendar.current.date(byAdding: .day, value: 1 - values.count, to: Date()) ?? Date()
            context.draw(Text(start.formatted(.dateTime.month(.abbreviated).day())).font(.caption2).foregroundStyle(RPGTheme.muted),
                         at: CGPoint(x: left, y: size.height - 7), anchor: .leading)
            context.draw(Text("Today").font(.caption2).foregroundStyle(RPGTheme.muted),
                         at: CGPoint(x: size.width, y: size.height - 7), anchor: .trailing)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(summary)
        .accessibilityIdentifier("dayChart")
    }

    private var summary: String {
        let known = values.compactMap { $0 }
        guard let low = known.min(), let high = known.max(), let last = known.last else { return "Nothing logged" }
        return "\(known.count) days, from \(Int(low.rounded())) to \(Int(high.rounded())), latest \(Int(last.rounded()))"
    }
}

// MARK: - One day

private struct LoggedRow: View {
    let title, value: String
    var note = ""
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.body.weight(.medium))
                Spacer()
                Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(tint)
            }
            if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(RPGTheme.muted) }
        }.accessibilityElement(children: .combine)
    }
}

private func time(_ at: Double) -> String { Rules.date(at).formatted(date: .omitted, time: .shortened) }

/// What was logged on one day. Swipe to delete a mistake.
private struct PhysicalDayPage: View {
    @EnvironmentObject private var store: RPGStore
    let day: Date

    var body: some View {
        let meals = store.state.meals(on: day), workouts = store.state.workouts(on: day), ailments = store.state.ailments(on: day)
        List {
            if !meals.isEmpty {
                Section("Food") {
                    ForEach(meals) { meal in
                        LoggedRow(title: time(meal.at), value: "\(meal.calories.formatted()) calories",
                                  note: (Food.allCases.filter { meal[$0] > 0 }.map { "\($0.name) \(meal[$0]) g" }
                                      + (meal.halfCups > 0 ? ["Water \(Meal.cups(meal.halfCups))"] : [])).joined(separator: ", "),
                                  tint: Domain.physical.meterColor)
                    }.onDelete { rows in
                        let ids = Set(rows.map { meals[$0].id })
                        store.change { $0.body.meals.removeAll { ids.contains($0.id) } }
                    }
                }.listRowBackground(RPGTheme.panel)
            }
            if !workouts.isEmpty {
                Section("Exercise") {
                    ForEach(workouts) { workout in
                        LoggedRow(title: time(workout.at), value: "\(workout.kind.name) \(workout.minutes) min",
                                  note: Workout.describe(workout.effort), tint: Domain.physical.meterColor)
                    }.onDelete { rows in
                        let ids = Set(rows.map { workouts[$0].id })
                        store.change { $0.body.workouts.removeAll { ids.contains($0.id) } }
                    }
                }.listRowBackground(RPGTheme.panel)
            }
            if !ailments.isEmpty {
                Section("Hurt or sick") {
                    ForEach(ailments) { problem in
                        LoggedRow(title: problem.name, value: problem.level.name(sick: problem.sick),
                                  note: ([date(problem.from) + " to " + (problem.until.map(date) ?? "now")] + [problem.note].compactMap { $0 })
                                      .joined(separator: ". "),
                                  tint: RPGTheme.damage)
                    }.onDelete { rows in
                        let ids = Set(rows.map { ailments[$0].id })
                        store.change { $0.body.ailments.removeAll { ids.contains($0.id) } }
                    }
                }.listRowBackground(RPGTheme.panel)
            }
            Footer(empty: meals.isEmpty && workouts.isEmpty && ailments.isEmpty)
        }.foregroundStyle(RPGTheme.ink).rpgPage().pageTitle(dayTitle(day))
    }
    private func date(_ at: Double) -> String { Rules.date(at).formatted(date: .abbreviated, time: .omitted) }
}

private struct Footer: View {
    let empty: Bool
    var body: some View {
        Text(empty ? "Nothing logged on this day." : "Swipe a row left to delete it.")
            .font(.footnote).foregroundStyle(RPGTheme.muted).listRowBackground(Color.clear)
    }
}

/// MP through one day, with what was logged on it. Swipe to delete a mistake.
private struct MentalDayPage: View {
    @EnvironmentObject private var store: RPGStore
    let day: Date

    var body: some View {
        let state = store.state, weights = state.checkInLog.mood
        let sleep = state.sleep(on: day), drinks = state.caffeine(on: day), entries = state.checkIns(on: day)
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("MP through the day").font(.subheadline.weight(.semibold))
                    MPCurve(points: state.mentalCurve(for: day), reported: state.reportedAgainstModel(for: day))
                        .frame(height: 170).accessibilityIdentifier("mpCurve")
                    if !entries.isEmpty {
                        Text("Gold dots are how awake you said you were.").font(.footnote).foregroundStyle(RPGTheme.muted)
                    }
                    if !drinks.isEmpty {
                        Text("MP from caffeine").font(.subheadline.weight(.semibold))
                        CaffeineCurve(points: state.caffeineCurve(for: day), drinks: drinks)
                            .frame(height: 96).accessibilityIdentifier("caffeineCurve")
                    }
                }.padding(.vertical, 6)
                if !entries.isEmpty, let gap = state.modelGap() {
                    LoggedRow(title: "You against the model", value: gap.gap == 0 ? "No difference" : gap.gap > 0 ? "+\(gap.gap)" : "−\(-gap.gap)",
                              note: "On average, over your last \(gap.count) check-ins", tint: Domain.mental.meterColor)
                        .accessibilityIdentifier("modelGap")
                }
            }.listRowBackground(RPGTheme.panel)
            if !sleep.isEmpty {
                Section("Sleep") {
                    ForEach(sleep) { night in
                        LoggedRow(title: night.isNap ? "Nap" : "Night", value: Rules.spell(minutes: night.minutes),
                                  note: "\(time(night.start)) to \(time(night.end))", tint: Domain.mental.meterColor)
                    }.onDelete { rows in
                        let ids = Set(rows.map { sleep[$0].id })
                        store.change { $0.checkInLog.sleep.removeAll { ids.contains($0.id) } }
                    }
                }.listRowBackground(RPGTheme.panel)
            }
            if !entries.isEmpty {
                Section("Check-ins") {
                    ForEach(entries) { entry in
                        let mood = CheckIn.moodPoints(entry.feeling, weights) + CheckIn.alertPoints(entry.alertness, weights)
                        LoggedRow(title: time(entry.at), value: mood < 0 ? "−\(-mood) MP" : mood > 0 ? "+\(mood) MP" : "0 MP",
                                  note: entry.summary, tint: Domain.mental.meterColor)
                    }.onDelete { rows in
                        let ids = Set(rows.map { entries[$0].id })
                        store.change { $0.checkInLog.entries.removeAll { ids.contains($0.id) } }
                    }
                }.listRowBackground(RPGTheme.panel)
            }
            if !drinks.isEmpty {
                Section("Caffeine") {
                    ForEach(drinks) { dose in
                        LoggedRow(title: dose.drink, value: "\(dose.milligrams) mg", note: time(dose.at), tint: Domain.mental.meterColor)
                    }.onDelete { rows in
                        let ids = Set(rows.map { drinks[$0].id })
                        store.change { $0.checkInLog.caffeine.removeAll { ids.contains($0.id) } }
                    }
                }.listRowBackground(RPGTheme.panel)
            }
            Footer(empty: sleep.isEmpty && entries.isEmpty && drinks.isEmpty)
        }.foregroundStyle(RPGTheme.ink).rpgPage().pageTitle(dayTitle(day))
    }
}

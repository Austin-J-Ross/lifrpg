import SwiftUI
import Charts

extension ClassReading {
    var display: String { value.formatted(.number.precision(.fractionLength(0...6))) }
}

extension ClassMetric {
    var trimmed: Self {
        var result = self
        result.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        result.unit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }
}

private struct ReadingDraft: Identifiable {
    let id = UUID()
    var metric: ClassMetric?
    var reading: ClassReading?
}

struct ClassProgressView: View {
    @EnvironmentObject private var store: RPGStore
    let entry: CharacterClass
    @Binding var newPractice: Bool
    @State private var selected: String?
    @State private var draft: ReadingDraft?

    private var current: ClassMetric? {
        entry.metrics.first { $0.id == selected } ?? entry.latestMetric
    }

    var body: some View {
        let progress = ClassProgress(classID: entry.id, practices: store.state.practices)
        VStack(alignment: .leading, spacing: 16) {
            practicePanel(progress)
            if let metric = current {
                let readings = metric.readings.sorted { $0.at < $1.at }
                metricPanel(metric, readings: readings, progress: progress)
                if !readings.isEmpty {
                    history(metric, readings: readings, progress: progress)
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Measurements").font(.headline)
                    Text("See how your results change with practice. Track Elo, words per minute, pages or a score of your own.")
                        .font(.subheadline).foregroundStyle(RPGTheme.muted)
                    Button("Log measurement", systemImage: "plus") { draft = ReadingDraft() }
                        .frame(minHeight: 44).accessibilityIdentifier("logMeasurement")
                }.progressPanel()
            }
        }.sheet(item: $draft) { draft in
            ReadingEditor(entry: entry, progress: progress, draft: draft) { selected = $0 }
        }
    }

    private func practicePanel(_ progress: ClassProgress) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Purposeful practice").font(.headline)
                Spacer()
                Button("New practice", systemImage: "plus") { newPractice = true }
                    .labelStyle(.iconOnly).frame(width: 44, height: 44)
            }
            if progress.days.isEmpty {
                Text("Your first completed practice starts the hours chart.")
                    .font(.subheadline).foregroundStyle(RPGTheme.muted)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(hours(progress.total)) h").font(.title.bold()).foregroundStyle(RPGTheme.xp)
                    Spacer()
                    Text(progress.sessions.count == 1 ? "1 session" : "\(progress.sessions.count) sessions")
                        .font(.subheadline).foregroundStyle(RPGTheme.muted)
                }
                PracticeChart(days: progress.days)
            }
        }.progressPanel()
    }

    private func metricPanel(_ metric: ClassMetric, readings: [ClassReading], progress: ClassProgress) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Menu {
                    ForEach(entry.metrics) { option in
                        Button {
                            selected = option.id
                        } label: {
                            if option.id == metric.id { Label(option.name, systemImage: "checkmark") }
                            else { Text(option.name) }
                        }
                    }
                    Divider()
                    Button("New measurement", systemImage: "plus") { draft = ReadingDraft() }
                } label: {
                    HStack(spacing: 6) {
                        Text(metric.name).font(.headline).foregroundStyle(RPGTheme.ink)
                        Image(systemName: "chevron.down").font(.caption)
                    }.multilineTextAlignment(.leading).frame(minHeight: 44)
                }.accessibilityIdentifier("chooseMetric")
                Spacer()
                Button("Log", systemImage: "plus") { draft = ReadingDraft(metric: metric) }
                    .font(.subheadline.bold()).frame(minHeight: 44).accessibilityIdentifier("logMeasurement")
            }
            if let last = readings.last {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(last.display) \(metric.unit)").font(.title2.bold()).foregroundStyle(RPGTheme.gold)
                    Spacer()
                    Text(Rules.date(last.at), format: .dateTime.month().day().year())
                        .font(.footnote).foregroundStyle(RPGTheme.muted)
                }
                MeasurementChart(readings: readings, unit: metric.unit, progress: progress)
                Text("Hours of practice").font(.caption).foregroundStyle(RPGTheme.muted)
                    .frame(maxWidth: .infinity)
            } else {
                Text("Log your first result in \(metric.unit) to set a baseline.")
                    .font(.subheadline).foregroundStyle(RPGTheme.muted)
            }
        }.progressPanel()
    }

    private func history(_ metric: ClassMetric, readings: [ClassReading], progress: ClassProgress) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            Text("Measurement history").font(.headline).padding(.bottom, 6)
            ForEach(readings.reversed()) { reading in
                Button {
                    draft = ReadingDraft(metric: metric, reading: reading)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(reading.display) \(metric.unit)").font(.subheadline.bold())
                            Text(Rules.date(reading.at), format: .dateTime.month().day().year().hour().minute())
                                .font(.caption).foregroundStyle(RPGTheme.muted)
                        }
                        Spacer()
                        Text("\(hours(progress.total(at: reading.at))) h").foregroundStyle(RPGTheme.xp)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(RPGTheme.muted)
                    }.padding(.vertical, 10).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("reading." + reading.id)
                Divider()
            }
        }.padding(.horizontal, 4)
    }
}

private extension View {
    func progressPanel() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 16)
            .background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct PracticeChart: View {
    let days: [ClassProgress.Point]
    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let start = Calendar.current.date(byAdding: .day, value: -1, to: days.first?.date ?? today) ?? today
        let end = max(days.last?.date ?? today, today)
        let points = [ClassProgress.Point(date: start, total: 0)] + days
            + (days.last?.date == end ? [] : [ClassProgress.Point(date: end, total: days.last?.total ?? 0)])
        let calendar = Calendar.current
        let span = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        let count = min(3, max(1, span))
        let ticks = (0...count).compactMap { calendar.date(byAdding: .day, value: $0 * span / count, to: start) }
        Chart(points) { point in
            let time = PlottableValue.value("Date", point.date)
            let value = PlottableValue.value("Hours", Double(point.total) / 100)
            AreaMark(x: time, y: value).interpolationMethod(.stepEnd)
                .foregroundStyle(LinearGradient(colors: [RPGTheme.xp.opacity(0.29), RPGTheme.xp.opacity(0.01)],
                                                startPoint: .top, endPoint: .bottom))
            LineMark(x: time, y: value).interpolationMethod(.stepEnd).foregroundStyle(RPGTheme.xp)
        }
        .chartXScale(domain: start...end)
        .chartXAxis {
            AxisMarks(values: ticks) { tick in
                let anchor: UnitPoint = tick.index == 0 ? .topLeading : (tick.index == count ? .topTrailing : .top)
                AxisValueLabel(anchor: anchor) {
                    if let date = tick.as(Date.self) {
                        Text(date, format: span > 365 ? .dateTime.month(.abbreviated).year(.twoDigits) : .dateTime.month(.abbreviated).day())
                    }
                }
            }
        }
        .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) }
        .frame(height: 110)
        .accessibilityLabel("Cumulative practice hours over time")
    }
}

private struct MeasurementChart: View {
    let readings: [ClassReading]
    let unit: String
    let progress: ClassProgress
    var body: some View {
        let low = readings.map(\.value).min() ?? 0
        let high = readings.map(\.value).max() ?? 0
        let margin = high > low ? (high - low) * 0.15 : max(abs(low) * 0.05, 1)
        let maximum = max(1, Double(progress.total) / 100)
        Chart(readings) { reading in
            let x = PlottableValue.value("Practice hours", Double(progress.total(at: reading.at)) / 100)
            let y = PlottableValue.value(unit, reading.value)
            LineMark(x: x, y: y).foregroundStyle(RPGTheme.gold)
            PointMark(x: x, y: y).foregroundStyle(RPGTheme.gold).symbolSize(32)
        }
        .chartXScale(domain: 0...maximum, range: .plotDimension(padding: 5))
        .chartYScale(domain: (low - margin)...(high + margin))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { tick in
                AxisGridLine()
                let x = tick.as(Double.self) ?? 0
                AxisValueLabel(anchor: x == 0 ? .topLeading : (x > maximum * 0.9 ? .topTrailing : .top))
            }
        }
        .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) }
        .frame(height: 110)
        .accessibilityLabel("\(unit) by practice hours")
    }
}


private struct ReadingEditor: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let entry: CharacterClass
    let progress: ClassProgress
    let draft: ReadingDraft
    let saved: (String) -> Void
    @State private var metric: ClassMetric
    @State private var value: String
    @State private var date: Date
    @State private var deleting = false
    @State private var error: String?

    init(entry: CharacterClass, progress: ClassProgress, draft: ReadingDraft, saved: @escaping (String) -> Void) {
        self.entry = entry
        self.progress = progress
        self.draft = draft
        self.saved = saved
        _metric = State(initialValue: draft.metric ?? ClassMetric(name: "", unit: ""))
        _date = State(initialValue: draft.reading.map { Rules.date($0.at) } ?? Date())
        _value = State(initialValue: draft.reading.map { String($0.value).replacingOccurrences(of: ".", with: Locale.current.decimalSeparator ?? ".") } ?? "")
    }

    private var number: Double? {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
        guard let n = Double(clean), n.isFinite, abs(n) <= 1e15 else { return nil }
        return n
    }

    private var duplicate: Bool {
        draft.metric == nil && entry.metrics.contains { $0.name.lowercased() == metric.trimmed.name.lowercased() }
    }

    var body: some View {
        NavigationStack {
            Form {
                if draft.metric == nil {
                    Section("Measurement") {
                        TextField("Measurement name", text: $metric.name)
                        TextField("Unit", text: $metric.unit)
                        Text("For example, Rapid rating in Elo, reading speed in WPM, or manuscript length in pages.")
                            .font(.footnote).foregroundStyle(RPGTheme.muted)
                        if duplicate { Text("Choose a different name for this measurement.").foregroundStyle(RPGTheme.damage) }
                    }
                }
                Section {
                    HStack {
                        TextField("Value", text: $value).keyboardType(.numbersAndPunctuation)
                        Text(metric.unit).foregroundStyle(RPGTheme.gold)
                    }
                    DatePicker("Measured", selection: $date, in: Date(timeIntervalSince1970: 0)...Date())
                    LabeledContent("Practice at this time", value: "\(hours(progress.total(at: Rules.millis(date)))) h")
                        .foregroundStyle(RPGTheme.xp)
                } header: { Text(draft.metric?.name ?? "Result") }
                  footer: { Text("Logging a measurement does not add practice hours or XP.") }
                if draft.reading != nil {
                    Button("Delete reading", role: .destructive) { deleting = true }
                }
                if let error { Text(error).foregroundStyle(RPGTheme.damage) }
            }.rpgPage().navigationTitle(draft.reading == nil ? "Log measurement" : "Edit measurement")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { save() }.accessibilityIdentifier("saveReading")
                            .disabled(!metric.valid || duplicate || number == nil)
                    }
                }
                .confirmationDialog("Delete this reading?", isPresented: $deleting, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) { save(remove: true) }
                }
        }.tint(RPGTheme.gold)
    }

    private func save(remove: Bool = false) {
        guard remove || number != nil else { return }
        var changed = false
        let success = store.change { state in
            guard let i = state.classes.firstIndex(where: { $0.id == entry.id }) else { return }
            var list = state.classes[i].metrics
            if draft.metric == nil { list.append(metric.trimmed) }
            guard let j = list.firstIndex(where: { $0.id == metric.id }) else { return }
            if let old = draft.reading {
                guard let index = list[j].readings.firstIndex(where: { $0.id == old.id }) else { return }
                list[j].readings.remove(at: index)
            }
            if !remove, let number {
                list[j].readings.append(ClassReading(id: draft.reading?.id ?? UUID().uuidString,
                                                     at: Rules.millis(date), value: number))
            }
            state.classes[i].metrics = list
            changed = true
        }
        if success && changed { saved(metric.id); dismiss() }
        else { error = store.error ?? "Reopen this class and try again." }
    }
}

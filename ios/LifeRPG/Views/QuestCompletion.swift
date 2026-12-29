import SwiftUI

struct QuestCompletion: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    let quest: Quest
    @State private var restored: Int?
    @State private var award: SkillAward?
    @State private var start = Date()
    @State private var finished = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var habit: Bool { quest.kind == .habit }
    private var skill: Skill? {
        store.state.classes.first { $0.id == quest.classId }?.skills.first { $0.id == quest.skillId }
    }

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Image(systemName: award == nil && restored == nil ? (quest.kind ?? .quest).symbol : "checkmark.seal.fill")
                        Text(award == nil && restored == nil ? (habit ? "Complete habit?" : "Complete quest?") :
                                (habit ? "Habit complete" : "Quest complete"))
                            .font(.custom("Georgia", size: 25, relativeTo: .title2))
                            .accessibilityAddTraits(.isHeader)
                    }.foregroundStyle(RPGTheme.gold)
                    Text(quest.title).font(.headline).foregroundStyle(RPGTheme.ink)
                    if let domain = quest.healingDomain, let size = quest.size {
                        let hp = store.state.reading(domain).hp
                        if let restored {
                            Text("\(domain.rawValue) · +\(restored) \(domain.points)").font(.title2.bold()).foregroundStyle(.green)
                            ProgressView(value: Double(hp), total: 100).tint(.green)
                            Text("\(hp)/100 \(domain.points)")
                            Button("Done") { dismiss() }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                        } else {
                            Text("\(domain.rawValue) · \(hp) → \(min(100, hp + size.healingHP)) \(domain.points)")
                            Button("Confirm completion") {
                                var gain: Int?
                                if store.change({ state in
                                    guard state.quests.contains(where: { $0.id == quest.id && $0.active }) else { return }
                                    let before = state.reading(domain).hp
                                    Rules.complete(quest.id, in: &state)
                                    gain = state.reading(domain).hp - before
                                }), let gain {
                                    restored = gain
                                    store.playSound()
                                } else { dismiss() }
                            }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                            Button("Cancel", role: .cancel) { dismiss() }
                        }
                    } else if let award {
                        SkillAwardView(award: award, start: start, finished: finished)
                        Button { dismiss() } label: {
                            Text("Done").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                    } else {
                        Text("Earn \(quest.xp) XP for \(skill?.name ?? "the linked skill").")
                            .foregroundStyle(RPGTheme.muted)
                        Button(action: complete) {
                            Text("Confirm completion").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                        Button("Cancel", role: .cancel) { dismiss() }.frame(maxWidth: .infinity)
                    }
                }
                .controlSize(.large).padding(20).metalPanel()
                .frame(maxWidth: 460).padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: screen.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color.black.opacity(0.72), ignoresSafeAreaEdges: .all)
        .presentationBackground(.clear)
        .overlayPreferenceValue(MeterBounds.self) { anchor in
            if let anchor, let award, !reduceMotion, !finished {
                GeometryReader { proxy in
                    FireTrail(award: award, start: start, meter: proxy[anchor])
                }
                .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .task(id: award != nil) {
            guard let award else { return }
            do {
                try await Task.sleep(for: .seconds(FireTrail.arrival + award.duration))
                finished = true
            } catch { return }
        }
    }

    private func complete() {
        guard award == nil, let before = skill,
              store.state.quests.contains(where: { $0.id == quest.id && $0.active }) else {
            dismiss()
            return
        }
        guard store.change({ Rules.complete(quest.id, in: &$0) }), let after = skill else {
            dismiss()
            return
        }
        start = Date()
        award = SkillAward(before: before, after: after)
        store.playSound()
    }
}

struct SkillAward {
    struct Stage {
        let level: Int
        let start, end, target: Int
    }

    let name: String
    let gained: Int
    let before: (level: Int, xp: Int, next: Int)
    let after: (level: Int, xp: Int, next: Int)
    let stages: [Stage]

    init(before: Skill, after: Skill) {
        name = after.name
        gained = after.xp - before.xp
        self.before = Rules.skillProgress(before.xp)
        self.after = Rules.skillProgress(after.xp)
        var progress = self.before
        var total = before.xp
        var fills: [Stage] = []
        // Bound the playback time even for unusually large imported rewards.
        while progress.level < self.after.level && fills.count < 3 {
            fills.append(Stage(level: progress.level, start: progress.xp, end: progress.next, target: progress.next))
            total += progress.next - progress.xp
            progress = Rules.skillProgress(total)
        }
        fills.append(Stage(level: self.after.level, start: fills.isEmpty ? self.before.xp : 0,
                           end: self.after.xp, target: self.after.next))
        stages = fills
    }

    static let totalTime = 1.0
    static let arrival = 0.45
    var duration: Double { Self.totalTime - Self.arrival }
    var stageTime: Double { duration / Double(stages.count) }

    struct Frame {
        let level, xp, target: Int
        let charging: Bool
        let burst: Double
        let levelUp: Bool
        var fraction: Double { Double(xp) / Double(target) }
    }

    func frame(at elapsed: Double) -> Frame {
        let time = min(duration, max(0, elapsed))
        let index = min(stages.count - 1, Int(time / stageTime))
        let stage = stages[index]
        let phase = (time - Double(index) * stageTime) / stageTime
        let t = min(1, phase / 0.64)
        let moving = stage.end > stage.start
        let xp = t == 1 ? stage.end : stage.start + Int(Double(stage.end - stage.start) * t * (2 - t))
        let impact = moving && t == 1 && time < duration
        return Frame(level: stage.level, xp: xp, target: stage.target, charging: moving && t < 1,
                     burst: impact ? min(1, (phase - 0.64) / 0.36) : 1,
                     levelUp: index > 0 || (impact && stage.end == stage.target))
    }
}

private struct SkillAwardView: View {
    let award: SkillAward
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let start: Date
    let finished: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion || finished)) { clock in
            let elapsed = reduceMotion || finished ? award.duration : clock.date.timeIntervalSince(start) - FireTrail.arrival
            let frame = award.frame(at: elapsed)
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Text(award.name).font(.headline)
                    Spacer()
                    Text("+\(award.gained) XP").font(.headline.bold()).foregroundStyle(RPGTheme.xp)
                        .scaleEffect(1 + 0.15 * sin(.pi * frame.burst))
                }
                HStack {
                    Text(award.before.level == frame.level ? "Level \(frame.level)" : "Level \(award.before.level) → \(frame.level)")
                        .foregroundStyle(RPGTheme.gold)
                    Spacer()
                    Text("\(frame.xp) / \(frame.target) XP").monospacedDigit()
                }.font(.subheadline)
                ExperienceMeter(frame: frame)
                    .frame(height: 18)
                    .anchorPreference(key: MeterBounds.self, value: .bounds) { $0 }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(award.name) experience")
                    .accessibilityValue("Level \(award.after.level), \(award.after.xp) of \(award.after.next) XP")
                    .accessibilityIdentifier("skillExperience")
                HStack {
                    if frame.levelUp {
                        Label("LEVEL UP", systemImage: "sparkles")
                            .font(.caption.bold()).tracking(1).foregroundStyle(RPGTheme.gold)
                            .scaleEffect(1 + 0.22 * sin(.pi * frame.burst))
                            .transition(.identity)
                    }
                    Spacer(minLength: 0)
                    Text("\(frame.target - frame.xp) XP to next level")
                        .font(.caption).foregroundStyle(RPGTheme.muted)
                }
            }
            .padding(16).metalPanel()
            .shadow(color: RPGTheme.gold.opacity(0.55 * (1 - frame.burst)), radius: 14)
            .sensoryFeedback(.success, trigger: frame.levelUp)
        }
    }
}

private struct ExperienceMeter: View {
    let frame: SkillAward.Frame

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let edge = width * frame.fraction
            let glow = 1 - frame.burst
            ZStack(alignment: .leading) {
                Capsule().fill(RPGTheme.paper)
                LinearGradient(colors: [.orange, RPGTheme.gold, Color(red: 1, green: 0.97, blue: 0.74)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: edge)
                HStack(spacing: 0) {
                    ForEach(0..<9) { _ in
                        Spacer()
                        Rectangle().fill(.black.opacity(0.25)).frame(width: 1)
                    }
                    Spacer()
                }
                if frame.charging {
                    Rectangle().fill(.white).frame(width: 3)
                        .shadow(color: .white, radius: 6).offset(x: edge - 3)
                }
                Capsule().fill(.white.opacity(0.68 * glow)).frame(width: edge)
            }
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(RPGTheme.gold.opacity(0.6)))
            .shadow(color: .orange.opacity(frame.charging ? 0.6 : glow), radius: 7)
        }
    }
}

private struct MeterBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

// Draw in screen coordinates so the fire can travel beyond the reward card.
private struct FireTrail: View {
    static let arrival = SkillAward.arrival
    static let trailTime = arrival * 0.42
    let award: SkillAward
    let start: Date
    let meter: CGRect

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { clock in
            let time = max(0, clock.date.timeIntervalSince(start))
            Canvas { context, size in
                context.blendMode = .plusLighter
                let frame = award.frame(at: time - Self.arrival)
                let destination = CGPoint(x: meter.minX + meter.width * frame.fraction, y: meter.midY)
                if time < Self.arrival + Self.trailTime {
                    streak(&context, time: time, width: size.width)
                }
                if time >= Self.arrival && frame.charging {
                    glow(&context, at: destination, radius: 42, strength: 0.85)
                    sparks(&context, at: destination, time: time, moving: true)
                }
                if frame.burst < 1 {
                    glow(&context, at: destination, radius: 122, strength: 1 - frame.burst)
                    sparks(&context, at: destination, time: frame.burst, moving: false)
                }
            }
        }
    }

    // Two joined curves sweep above the card and hook back into the current XP.
    private func point(_ time: Double, width: Double) -> CGPoint {
        let u = time / Self.arrival
        if u >= 1 {
            let progress = award.frame(at: time - Self.arrival)
            return CGPoint(x: meter.minX + meter.width * progress.fraction, y: meter.midY)
        }
        let y = meter.midY
        let target = meter.minX + meter.width * award.frame(at: 0).fraction
        let top = max(55, y * 0.29)
        if u < 0.52 {
            let t = u / 0.52
            return CGPoint(x: width * (-0.14 + 1.04 * sin(t * .pi / 2)),
                           y: top + (y * 0.74 - top) * pow(1 - t, 2) + 56 * t * t)
        }
        let t = (u - 0.52) / 0.48
        let s = 1 - t
        let x = width * 0.90
        return CGPoint(x: x * s * s * (1 + 2 * t) + (target - 110) * 3 * s * t * t + target * t * t * t,
                       y: (top + 56) * s * s * s + (top + 140) * 3 * s * s * t + y * t * t * (3 - 2 * t))
    }

    private func streak(_ context: inout GraphicsContext, time: Double, width: Double) {
        let fade = min(1, (Self.arrival + Self.trailTime - time) / Self.trailTime)
        let head = point(time, width: width)
        let samples = (0...48).map { point(time - Double($0) * Self.trailTime / 48, width: width) }
        let fire: [Color] = [Color(red: 1, green: 0.07, blue: 0), .orange, .yellow, .white]
        for i in stride(from: 42, through: 0, by: -3) {
            glow(&context, at: samples[i], radius: 68, strength: 0.28 * fade * (1 - Double(i) / 48))
        }
        flames(&context, samples: samples, time: time, fade: fade)
        for layer in 0..<12 {
            var ribbon = Path()
            var lower: [CGPoint] = []
            let seed = Double(layer) * 4.73
            let main = layer < 4
            let radius = main ? [36.0, 21, 11, 5][layer] : 4.8
            for i in 0..<samples.count {
                let t = Double(i) / 48
                let p = samples[i]
                let next = samples[min(48, i + 1)]
                let previous = samples[max(0, i - 1)]
                let dx = next.x - previous.x, dy = next.y - previous.y
                let length = max(0.01, hypot(dx, dy))
                let wave = sin(t * 11 + seed - time * 12) + 0.45 * sin(t * 31 - time * 20 + seed)
                let offset = wave * sin(t * .pi) * (main ? 5 : 17 + Double(layer))
                let thickness = radius * (1 - t) * (1 + 0.22 * sin(t * 28 + seed - time * 35))
                let a = CGPoint(x: p.x - dy / length * (offset + thickness), y: p.y + dx / length * (offset + thickness))
                if i == 0 { ribbon.move(to: a) } else { ribbon.addLine(to: a) }
                lower.append(CGPoint(x: p.x - dy / length * (offset - thickness), y: p.y + dx / length * (offset - thickness)))
            }
            for p in lower.reversed() { ribbon.addLine(to: p) }
            ribbon.closeSubpath()
            let color = main ? fire[layer] : fire[layer % 2]
            let alpha = main ? [0.24, 0.52, 0.73, 0.92][layer] : 0.55
            context.fill(ribbon, with: .color(color.opacity(alpha * fade)))
        }
        for i in 0..<118 {
            let seed = Double(i) * 0.618034
            let age = (time * 1.7 + seed).truncatingRemainder(dividingBy: 1)
            let source = point(time - age * Self.arrival * 0.55, width: width)
            let x = source.x + sin(seed * 19) * age * 55
            let y = source.y + cos(seed * 33) * age * 105 - 76 * age * age
            let r = (1 - age) * 4.4
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r * 1.6)),
                         with: .color(fire[i % 3].opacity(fade * (1 - age))))
        }
        glow(&context, at: head, radius: 118, strength: fade)
    }

    // Each flame rises from an earlier point on the trail. The base follows
    // the moving draft while the tip curls upward and cools from yellow to red.
    private func flames(_ context: inout GraphicsContext, samples: [CGPoint], time: Double, fade: Double) {
        var flame = context
        flame.blendMode = .normal
        for i in stride(from: 46, through: 0, by: -1) {
            let seed = Double(i) * 2.39996
            let age = Double(i) / 48
            let heat = 1 - age
            let pulse = sin(time * 13 + seed)
            let p = samples[i]
            let base = CGPoint(x: p.x + sin(seed) * 14 * heat, y: p.y + cos(seed) * 19 * heat)
            let length = (50 + 21 * pulse + 18 * sin(seed * 5)) * sqrt(heat)
            let radius = (12 + 7 * cos(seed * 3)) * sqrt(heat)
            let curl = cos(time * 8 + seed) * 24 * heat
            let drift = (samples[min(48, i + 5)].x - p.x) * 0.65
            let tip = CGPoint(x: base.x + drift + curl, y: base.y - length)
            var path = Path()
            path.move(to: CGPoint(x: base.x - radius, y: base.y))
            path.addCurve(to: tip,
                          control1: CGPoint(x: base.x - radius * 1.7, y: base.y - length * 0.35),
                          control2: CGPoint(x: tip.x + curl - radius, y: tip.y + length * 0.34))
            path.addCurve(to: CGPoint(x: base.x + radius, y: base.y),
                          control1: CGPoint(x: tip.x + curl, y: tip.y + length * 0.42),
                          control2: CGPoint(x: base.x + radius * 1.6, y: base.y - length * 0.4))
            path.closeSubpath()
            let colors = Gradient(colors: [.yellow, Color(red: 1, green: 0.38, blue: 0),
                                           Color(red: 1, green: 0.08, blue: 0).opacity(0.12)])
            flame.opacity = 0.88 * fade * sqrt(heat)
            flame.fill(path, with: .linearGradient(colors, startPoint: base, endPoint: tip))
        }
    }

    private func glow(_ context: inout GraphicsContext, at p: CGPoint, radius: Double, strength: Double) {
        let rect = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
        let gradient = Gradient(stops: [
            .init(color: .white.opacity(strength), location: 0),
            .init(color: .yellow.opacity(strength), location: 0.08),
            .init(color: .orange.opacity(0.78 * strength), location: 0.18),
            .init(color: .red.opacity(0.30 * strength), location: 0.48),
            .init(color: .clear, location: 1)
        ])
        context.fill(Path(ellipseIn: rect), with: .radialGradient(gradient, center: p, startRadius: 0, endRadius: radius))
    }

    private func sparks(_ context: inout GraphicsContext, at p: CGPoint, time: Double, moving: Bool) {
        for i in 0..<(moving ? 24 : 62) {
            let angle = Double(i) * 2.4
            let age = moving ? (time * 3 + angle).truncatingRemainder(dividingBy: 1) : time
            let speed = Double(44 + (i * 31) % 176) * (moving ? 0.28 : 1)
            let vx = (cos(angle) - (moving ? 0.8 : 0)) * speed
            let vy = sin(angle) * speed
            let x = p.x + vx * age
            let y = p.y + vy * age + (moving ? -12 : 65) * age * age
            var spark = Path()
            spark.move(to: CGPoint(x: x, y: y))
            spark.addLine(to: CGPoint(x: x + vx * 0.09, y: y + vy * 0.09))
            let color: Color = i.isMultiple(of: 3) ? .yellow : .orange
            context.stroke(spark, with: .color(color.opacity(1 - age * age)),
                           style: StrokeStyle(lineWidth: i.isMultiple(of: 4) ? 3 : 1.5, lineCap: .round))
        }
    }
}

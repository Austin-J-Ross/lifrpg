import SwiftUI

struct QuestCompletion: View {
    @EnvironmentObject private var store: RPGStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let quest: Quest
    @State private var reward: QuestReward?
    @State private var restored: Int?
    @State private var finished = false
    @State private var failure: String?

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                VStack(spacing: 14) {
                    Text(quest.title).font(.title2.bold())
                    if let reward {
                        if let restored, let domain = quest.healingDomain {
                            Text("\(domain.rawValue) · +\(restored) \(domain.points)").font(.headline).foregroundStyle(domain.meterColor)
                            ProgressView(value: Double(store.state.reading(domain).hp), total: 100).tint(domain.meterColor)
                        }
                        RewardReveal(reward: reward, tier: quest.present.tier, finished: $finished)
                        if finished, quest.healingDomain == .mental, store.state.tracksMental {
                            CheckInButton(title: "Check in now").buttonStyle(.bordered)
                        }
                        Button(finished ? "Done" : "Skip") {
                            if finished { dismiss() } else { finished = true }
                        }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                    } else if !quest.ready {
                        Text("Collect all items before completing this quest.")
                        Button("Back") { dismiss() }
                    } else {
                        effect
                        let tier = quest.present.tier
                        Label("\(tier.rawValue) loot box", systemImage: tier.symbol).foregroundStyle(tier.color)
                        Button("Confirm completion", action: complete)
                            .buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
                        Button("Cancel") { dismiss() }
                        if let message = failure ?? store.error { Text(message).foregroundStyle(RPGTheme.damage) }
                    }
                }.multilineTextAlignment(.center).padding().frame(maxWidth: 460)
                    .frame(maxWidth: .infinity, minHeight: screen.size.height)
            }.scrollBounceBehavior(.basedOnSize)
        }.rpgPage().tint(RPGTheme.gold)
    }

    @ViewBuilder private var effect: some View {
        if let job = store.state.quests.first(where: { $0.id == quest.id })?.maintenance,
           let asset = store.state.asset(job.assetID) {
            Label("\(asset.name) · \(job.stat.rawValue)", systemImage: "hammer.fill").foregroundStyle(RPGTheme.maintenance)
            Text(job.mode == .improve ? "Apply this improvement to the asset." :
                 quest.fetch != nil ? "Finish this maintenance quest." : job.applied ? "Existing damage will remain." : "Clear the risk of damage from this quest.")
        } else if let domain = quest.healingDomain, let size = quest.size, domain != .financial {
            let hp = store.state.reading(domain).hp
            if store.state.questDomains.contains(domain) {
                Text("\(domain.rawValue) · \(hp) → \(min(100, hp + size.healingHP)) \(domain.points)")
            } else { Text(domain == .physical ? "HP comes from food, exercise and what hurts, so this won't change it."
                            : "Check in afterward to see if it helped your MP.") }
        }
    }

    private func complete() {
        var gain: Int?
        var earned: QuestReward?
        let saved = store.change { state in
            guard let i = state.quests.firstIndex(where: { $0.id == quest.id && $0.active && $0.ready }) else { return }
            let before = quest.healingDomain.map { state.reading($0).hp }
            Rules.complete(quest.id, in: &state)
            earned = state.quests[i].reward
            if let before, let domain = quest.healingDomain, state.questDomains.contains(domain) { gain = state.reading(domain).hp - before }
        }
        guard saved, let earned else {
            failure = store.error ?? "Couldn't complete this quest. Check its requirements and reward table."
            return
        }
        restored = gain
        reward = earned
        finished = reduceMotion
        store.playSound()
    }
}

struct SkillAward {
    struct Stage {
        let level: Int
        let start, end, target: Int
    }

    // Like the practice log, animation values are hundredths of an hour.
    let gained: Int
    let before: PracticeProgress
    let after: PracticeProgress
    let stages: [Stage]

    init(total: Int, gained: Int) {
        self.gained = gained
        before = PracticeProgress(total: total - gained)
        after = PracticeProgress(total: total)
        var fills: [Stage] = []
        for level in before.level...after.level {
            let base = PracticeProgress.thresholds[level] * 100
            let cap = PracticeProgress.thresholds.last! * 100
            let target = level == PracticeProgress.thresholds.count - 1 ? cap : PracticeProgress.thresholds[level + 1] * 100
            fills.append(Stage(level: level, start: min(target, max(base, before.total)),
                               end: min(target, total), target: target))
        }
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
        var fraction: Double {
            let base = PracticeProgress.thresholds[level] * 100
            return target == base ? 1 : Double(xp - base) / Double(target - base)
        }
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

struct PracticeAwardView: View {
    let award: SkillAward
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var finished = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion || finished)) { clock in
            let elapsed = reduceMotion || finished ? award.duration : clock.date.timeIntervalSince(start) - FireTrail.arrival
            let frame = award.frame(at: elapsed)
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Text("Practice XP").font(.headline)
                    Spacer()
                    Text("+\(hours(award.gained)) h").font(.headline.bold()).foregroundStyle(RPGTheme.xp)
                        .scaleEffect(1 + 0.15 * sin(.pi * frame.burst))
                }
                HStack {
                    Text(award.before.level == frame.level ? "Level \(frame.level)" : "Level \(award.before.level) → \(frame.level)")
                        .foregroundStyle(RPGTheme.gold)
                    Spacer()
                    Text(frame.level == 20 ? "Max" : "\(hours(frame.xp)) / \(hours(frame.target)) h").monospacedDigit()
                }.font(.subheadline)
                ExperienceMeter(frame: frame)
                    .frame(height: 18)
                    .anchorPreference(key: MeterBounds.self, value: .bounds) { $0 }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Practice experience")
                    .accessibilityValue("Level \(award.after.level), \(hours(award.after.total)) hours")
                    .accessibilityIdentifier("skillExperience")
                HStack {
                    if frame.levelUp {
                        Label("LEVEL UP", systemImage: "sparkles")
                            .font(.caption.bold()).tracking(1).foregroundStyle(RPGTheme.gold)
                            .scaleEffect(1 + 0.22 * sin(.pi * frame.burst))
                            .transition(.identity)
                    }
                    Spacer(minLength: 0)
                    if frame.level < 20 {
                        Text("\(hours(frame.target - frame.xp)) h to next level")
                            .font(.caption).foregroundStyle(RPGTheme.muted)
                    }
                }
            }
            .shadow(color: RPGTheme.gold.opacity(0.55 * (1 - frame.burst)), radius: 14)
            .sensoryFeedback(.success, trigger: frame.levelUp)
        }
        .overlayPreferenceValue(MeterBounds.self) { anchor in
            if let anchor, !reduceMotion, !finished {
                GeometryReader { proxy in
                    FireTrail(award: award, start: start, meter: proxy[anchor])
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .task {
            guard !reduceMotion else { return }
            do {
                try await Task.sleep(for: .seconds(SkillAward.totalTime))
                finished = true
            } catch { return }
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

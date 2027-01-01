import Foundation

/// The five foods a meal is made of. Each stands for one typical food, with
/// US food composition figures per 100 grams.
enum Food: String, Codable, CaseIterable, Identifiable {
    case meat, green, fruit, bread, sweet
    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    struct Facts { let calories, protein, fat, carbs, fibre, sugar: Double }
    var facts: Facts {
        switch self {
        case .meat: Facts(calories: 165, protein: 31, fat: 3.6, carbs: 0, fibre: 0, sugar: 0) // Roast chicken breast.
        case .green: Facts(calories: 35, protein: 2.4, fat: 0.4, carbs: 7.2, fibre: 3.3, sugar: 1.4) // Cooked broccoli.
        case .fruit: Facts(calories: 52, protein: 0.3, fat: 0.2, carbs: 13.8, fibre: 2.4, sugar: 10.4) // Apple.
        case .bread: Facts(calories: 266, protein: 8.9, fat: 3.3, carbs: 49.4, fibre: 2.7, sugar: 0) // White bread.
        case .sweet: Facts(calories: 492, protein: 5.1, fat: 24.7, carbs: 65.4, fibre: 2, sugar: 33) // Chocolate chip cookie.
        }
    }
    /// Where the slider ends. The plus button carries on past it.
    var sliderEnd: Int { self == .bread || self == .sweet ? 150 : 300 }
    /// Bread and sweet are kept under their target, the others reach it.
    var isCeiling: Bool { self == .bread || self == .sweet }
}

struct Meal: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var at: Double
    /// Grams by food.
    private(set) var grams: [String: Int] = [:]
    /// Water in half cups, so that it stays a whole number.
    var halfCups = 0

    static let step = 5, most = 2000
    static let waterSliderEnd = 8, mostWater = 40

    init(at: Double, meat: Int = 0, green: Int = 0, fruit: Int = 0, bread: Int = 0, sweet: Int = 0, halfCups: Int = 0) {
        self.at = at
        self.halfCups = halfCups
        self[.meat] = meat; self[.green] = green; self[.fruit] = fruit; self[.bread] = bread; self[.sweet] = sweet
    }

    subscript(food: Food) -> Int {
        get { grams[food.rawValue] ?? 0 }
        set {
            let amount = min(Self.most, max(0, newValue))
            grams[food.rawValue] = amount == 0 ? nil : amount
        }
    }
    var weight: Int { grams.values.reduce(0, +) }
    var hasFood: Bool { weight > 0 }

    func total(_ fact: KeyPath<Food.Facts, Double>) -> Double {
        Food.allCases.reduce(0) { $0 + $1.facts[keyPath: fact] * Double(self[$1]) / 100 }
    }
    var calories: Int { Int(total(\.calories).rounded()) }

    static func cups(_ halves: Int) -> String {
        let whole = halves / 2
        let number = halves % 2 == 0 ? "\(whole)" : whole == 0 ? "½" : "\(whole)½"
        return number + (halves == 1 || halves == 2 ? " cup" : " cups")
    }

    var valid: Bool {
        !id.isEmpty && Rules.plausible(at) && (0...Self.mostWater).contains(halfCups)
            && (hasFood || halfCups > 0)
            && grams.allSatisfy { Food(rawValue: $0.key) != nil && (1...Self.most).contains($0.value) }
    }
}

struct Workout: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case walk, run, lift, ride, swim, other
        var id: String { rawValue }
        var name: String { rawValue.capitalized }
        /// Words in a practice's name that mean it is this exercise.
        var words: [String] {
            switch self {
            case .walk: ["walk", "hik"]
            case .run: ["run", "jog"]
            case .lift: ["lift", "strength", "weight", "gym"]
            case .ride: ["ride", "riding", "cycl", "bik"]
            case .swim: ["swim"]
            case .other: []
            }
        }
    }
    var id = UUID().uuidString
    var at: Double
    var kind: Kind
    var minutes: Int
    /// 1 is barely moving, 10 is all out, judged against your own fitness.
    var effort: Int

    static let longest = 600
    /// 5 and 6 are moderate and count once. 7 and up are vigorous and count
    /// twice. Anything easier doesn't count.
    static func multiplier(_ effort: Int) -> Int { effort < 5 ? 0 : effort < 7 ? 1 : 2 }
    static func describe(_ effort: Int) -> String {
        ["Barely moved", "Very easy", "Easy", "Light", "Moderate", "Moderate", "Hard", "Hard", "Very hard", "All out"][effort - 1]
            + " · " + ["doesn’t count", "counts once", "counts double"][multiplier(effort)]
    }
    var credited: Int { minutes * Self.multiplier(effort) }
    var valid: Bool {
        !id.isEmpty && Rules.plausible(at) && (1...Self.longest).contains(minutes) && (1...10).contains(effort)
    }
}

/// Where it hurts. Right is the body's own right side.
enum BodyPart: String, Codable, CaseIterable, Identifiable {
    case head = "Head", neck = "Neck", chest = "Chest", belly = "Belly"
    case upperBack = "Upper back", lowerBack = "Lower back"
    case rightShoulder = "Right shoulder", rightUpperArm = "Right upper arm", rightElbow = "Right elbow"
    case rightForearm = "Right forearm", rightWrist = "Right wrist", rightHand = "Right hand"
    case rightHip = "Right hip", rightGlute = "Right glute", rightThigh = "Right thigh"
    case rightHamstring = "Right hamstring", rightKnee = "Right knee", rightShin = "Right shin"
    case rightCalf = "Right calf", rightAnkle = "Right ankle", rightFoot = "Right foot"
    case leftShoulder = "Left shoulder", leftUpperArm = "Left upper arm", leftElbow = "Left elbow"
    case leftForearm = "Left forearm", leftWrist = "Left wrist", leftHand = "Left hand"
    case leftHip = "Left hip", leftGlute = "Left glute", leftThigh = "Left thigh"
    case leftHamstring = "Left hamstring", leftKnee = "Left knee", leftShin = "Left shin"
    case leftCalf = "Left calf", leftAnkle = "Left ankle", leftFoot = "Left foot"
    // Organs, inside the chest and belly.
    case heart = "Heart", lungs = "Lungs", liver = "Liver"
    case stomach = "Stomach", intestines = "Intestines", bladder = "Bladder"
    // Saves can hold these too. They open and tint what they cover, but can't be picked.
    case torso = "Torso", rightArm = "Right arm", leftArm = "Left arm", rightLeg = "Right leg", leftLeg = "Left leg"
    case eyes = "Eyes", nose = "Nose", mouth = "Mouth", groin = "Groin", buttocks = "Buttocks"

    var id: String { rawValue }

    /// Groups for the menu of parts.
    static let regions: [BodyPart] = [.torso, .rightArm, .leftArm, .rightLeg, .leftLeg]
    static let organs: [BodyPart] = [.heart, .lungs, .liver, .stomach, .intestines, .bladder]
    /// The parts of the 3D body, which are the ones to pick from.
    static let precise = allCases.filter { $0.pieces == [$0] }

    /// The parts of the 3D body that this one covers.
    var pieces: [BodyPart] {
        switch self {
        case .torso: [.chest, .belly, .upperBack, .lowerBack]
        case .rightArm: [.rightShoulder, .rightUpperArm, .rightElbow, .rightForearm, .rightWrist, .rightHand]
        case .leftArm: [.leftShoulder, .leftUpperArm, .leftElbow, .leftForearm, .leftWrist, .leftHand]
        case .rightLeg: [.rightHip, .rightGlute, .rightThigh, .rightHamstring, .rightKnee, .rightShin, .rightCalf, .rightAnkle, .rightFoot]
        case .leftLeg: [.leftHip, .leftGlute, .leftThigh, .leftHamstring, .leftKnee, .leftShin, .leftCalf, .leftAnkle, .leftFoot]
        case .eyes, .nose, .mouth: [.head]
        case .groin: [.rightHip, .leftHip]
        case .buttocks: [.rightGlute, .leftGlute]
        default: [self]
        }
    }
    var atBack: Bool {
        switch self {
        case .upperBack, .lowerBack, .rightGlute, .leftGlute, .rightHamstring, .leftHamstring, .rightCalf, .leftCalf: true
        default: false
        }
    }
}

/// An injury, or an illness when it has no body part. It is a status effect
/// kept as a record, for you and a doctor. It never moves HP.
struct Ailment: Codable, Equatable, Identifiable {
    enum Level: Int, Codable, CaseIterable, Identifiable {
        case nags = 1, limits, stops
        var id: Int { rawValue }
        func name(sick: Bool) -> String {
            switch self {
            case .nags: sick ? "Under the weather" : "Nags me"
            case .limits: sick ? "Slows me down" : "Limits me"
            case .stops: sick ? "In bed" : "Stops me"
            }
        }
        func meaning(sick: Bool) -> String {
            switch self {
            case .nags: sick ? "I can carry on as normal" : "I can train around it"
            case .limits: "Some things are off the table"
            case .stops: "No training until it’s better"
            }
        }
    }
    var id = UUID().uuidString
    var name: String
    var part: BodyPart?
    var level: Level
    var from: Double
    var until: Double?
    /// What was written about it, when that is more than the name.
    var note: String? = nil

    var sick: Bool { part == nil }
    func active(at moment: Double) -> Bool { from <= moment && until.map { $0 > moment } ?? true }
    var valid: Bool {
        !id.isEmpty && (1...40).contains(name.count) && Rules.plausible(from) && (note?.count ?? 0) <= 500
            && until.map { Rules.plausible($0) && $0 >= from } ?? true
    }
}

struct BodyLog: Codable, Equatable {
    var meals: [Meal] = []
    var workouts: [Workout] = []
    var ailments: [Ailment] = []

    enum CodingKeys: String, CodingKey { case meals, workouts, ailments }
    init() {}
    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        meals = try fields.decodeIfPresent([Meal].self, forKey: .meals) ?? []
        workouts = try fields.decodeIfPresent([Workout].self, forKey: .workouts) ?? []
        ailments = try fields.decodeIfPresent([Ailment].self, forKey: .ailments) ?? []
    }
    var isEmpty: Bool { meals.isEmpty && workouts.isEmpty && ailments.isEmpty }
}

/// The published parts behind HP.
enum Fitness {
    static let days = 28
    static let steadyThreshold = 50, strongThreshold = 80
    static let weeklyMinutes = 150

    /// The activity part of Life's Essential 8, with straight lines drawn
    /// between its steps so that one minute never moves HP by several points.
    static let activity: [(minutes: Double, points: Double)] = [(0, 0), (30, 40), (60, 60), (90, 80), (120, 90), (150, 100)]
    static func exerciseScore(weekly minutes: Double) -> Double {
        for (low, high) in zip(activity, activity.dropFirst()) where minutes <= high.minutes {
            return low.points + (high.points - low.points) * max(0, minutes - low.minutes) / (high.minutes - low.minutes)
        }
        return 100
    }

    /// Healthy Eating Index 2020, the 45 points that five foods can show.
    /// Amounts are per 1,000 calories, and sugar is a share of energy.
    static func foodPoints(_ grams: [Food: Double], calories: Double) -> [Food: (points: Double, of: Double)] {
        let k = calories / 1000
        func share(_ value: Double, from zero: Double, to full: Double) -> Double {
            min(1, max(0, (value - zero) / (full - zero)))
        }
        let fruit = (grams[.fruit] ?? 0) / 125 / k // Cups.
        let green = (grams[.green] ?? 0) / 156 / k // Cups.
        let meat = (grams[.meat] ?? 0) / 28.35 / k // Ounces.
        let bread = (grams[.bread] ?? 0) / 28 / k // Ounce equivalents.
        let sugar = (grams[.sweet] ?? 0) * 0.33 * 4 / calories * 100
        return [
            .fruit: (5 * share(fruit, from: 0, to: 0.8) + 5 * share(fruit, from: 0, to: 0.4), 10),
            .green: (5 * share(green, from: 0, to: 1.1) + 5 * share(green, from: 0, to: 0.2), 10),
            .meat: (5 * share(meat, from: 0, to: 2.5), 5),
            .bread: (10 * share(bread, from: 4.3, to: 1.8), 10),
            .sweet: (10 * share(sugar, from: 26, to: 6.5), 10),
        ]
    }

    /// One figure for a mix of food, 0 to 100.
    static func foodScore(_ marks: [Food: (points: Double, of: Double)]) -> Double {
        100 * marks.values.reduce(0) { $0 + $1.points } / marks.values.reduce(0) { $0 + $1.of }
    }

    /// Calories a day at complete rest: Mifflin and St Jeor (1990). It comes in
    /// a version for men and one for women, so the two are averaged when
    /// neither is given.
    static func restingCalories(_ body: BodyMeasures) -> Double {
        let base = 10 * body.weight + 6.25 * body.height - 5 * body.age
        return max(800, base + (body.male.map { $0 ? 5.0 : -161.0 } ?? -78))
    }
    /// What a day of sitting, standing and pottering about multiplies that by.
    /// Exercise is added from what you log.
    static let everyday = 1.2
    /// Calories that one workout adds to the everyday ones, from typical MET
    /// values for light, moderate and hard exercise.
    static func calories(_ workout: Workout, weight: Double) -> Double {
        let met = [2.5, 4, 6.5][Workout.multiplier(workout.effort)]
        return (met - everyday) * weight * Double(workout.minutes) / 60
    }

    /// Grams a day that earn full marks, to the nearest 5.
    static func targets(calories: Double) -> [Food: Int] {
        let k = calories / 1000
        return [Food.meat: 2.5 * k * 28.35, .green: 1.1 * k * 156, .fruit: 0.8 * k * 125,
                .bread: 1.8 * k * 28, .sweet: 0.065 * calories / 4 / 0.33]
            .mapValues { Int(($0 / 5).rounded()) * 5 }
    }
}

/// What the targets need to know about you, read from the General stats.
struct BodyMeasures: Equatable {
    var age = 35.0, height = 170.0, weight = 75.0
    var male: Bool?
    /// False while any of the four still has its stand-in value.
    var complete = false

    init() {}
    init(stats: [String: String]) {
        func number(_ key: String) -> Double? {
            (stats[key] ?? "").replacingOccurrences(of: ",", with: ".")
                .split(whereSeparator: { !$0.isNumber && $0 != "." }).first.flatMap { Double($0) }
        }
        let years = number("age").flatMap { (1...120).contains($0) ? $0 : nil }
        let tall = StatUnits.centimetres(stats["height"] ?? "").flatMap { (90...250).contains($0) ? $0 : nil }
        let heavy = StatUnits.kilograms(stats["weight"] ?? "").flatMap { (25...350).contains($0) ? $0 : nil }
        // The equations are for adults.
        age = max(19, years ?? age); height = tall ?? height; weight = heavy ?? weight
        switch (stats["sex"] ?? "").trimmingCharacters(in: .whitespaces).lowercased().first {
        case "m": male = true
        case "f", "w": male = false
        default: male = nil
        }
        complete = years != nil && tall != nil && heavy != nil && male != nil
    }
}

/// The calories a day that take you from your weight to your target weight.
///
/// A pound of body weight is taken as 3,500 calories, so each pound a week is
/// 500 a day. That overestimates a long diet, because a lighter body needs
/// less; the plan catches up whenever the weight is updated.
struct CaloriePlan: Equatable {
    static let perPound = 500.0
    /// Pounds a week.
    static let fastest = 2.0
    /// The pace until you choose one, so that a target always does something.
    static let usual = "1 lb"

    /// What your body uses lying still.
    var rest: Double
    /// What the exercise you log adds to a day, on average.
    var exercise: Double
    /// What holds your weight steady.
    var keep: Double
    /// What to eat, never below the floor when losing.
    var calories: Double
    /// True when the floor makes the loss slower than the pace asked for.
    var held = false
    /// Weeks to the target, or nil when there is no target or no pace.
    var weeks: Int?
    /// Pounds from here to the target. Negative is a loss.
    var gap = 0.0

    init(stats: [String: String], exercise: Double = 0) {
        let body = BodyMeasures(stats: stats)
        rest = Fitness.restingCalories(body)
        self.exercise = exercise
        keep = rest * Fitness.everyday + exercise
        calories = keep
        guard let weight = StatUnits.kilograms(stats["weight"] ?? ""), (25...350).contains(weight),
              let target = StatUnits.kilograms(stats["targetWeight"] ?? ""), (25...350).contains(target) else { return }
        gap = (target - weight) / StatUnits.poundInKilograms
        // Less than a tenth of a pound is there.
        guard abs(gap) >= 0.1 else { gap = 0; return }
        let pace = min(Self.fastest, max(0, (StatUnits.kilograms(stats["weightPace"] ?? Self.usual) ?? 0) / StatUnits.poundInKilograms))
        guard pace > 0 else { return }
        if gap < 0 {
            // Nobody is asked to eat more than they need just to reach the floor.
            let floor = min(keep, body.male.map { $0 ? 1500 : 1200 } ?? 1350)
            let wanted = keep - pace * Self.perPound
            held = wanted < floor
            calories = max(floor, wanted)
        } else {
            calories = keep + pace * Self.perPound
        }
        let weekly = abs(calories - keep) / Self.perPound
        if weekly > 0.01 { weeks = Int((abs(gap) / weekly - 0.001).rounded(.up)) }
    }

    /// Calories as they are shown, to the nearest 10.
    static func shown(_ calories: Double) -> Int { Int((calories / 10).rounded()) * 10 }
    var target: Int { Self.shown(calories) }
}

enum StatUnits {
    static let poundInKilograms = 0.45359237
    private static func captures(_ pattern: String, in value: String) -> [String]? {
        let input = value.lowercased().trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: input).map { String(input[$0]) } ?? "" }
    }
    static func centimetres(_ value: String) -> Double? {
        if let m = captures(#"^(\d+(?:\.\d+)?)\s*(ft|feet|'|′)\s*(?:(\d+(?:\.\d+)?)\s*(?:in|inches?|["″])?)?$"#, in: value),
           let feet = Double(m[1]) { return (feet * 12 + (Double(m[3]) ?? 0)) * 2.54 }
        guard let m = captures(#"^(\d+(?:\.\d+)?)\s*(cm|m|in|inches?|["″])?$"#, in: value), let n = Double(m[1]) else { return nil }
        return n * (m[2] == "m" ? 100 : ["in", "inch", "inches", "\"", "″"].contains(m[2]) ? 2.54 : 1)
    }
    static func kilograms(_ value: String) -> Double? {
        guard let m = captures(#"^(\d+(?:\.\d+)?)\s*(kg|lbs?|pounds?)?$"#, in: value), let n = Double(m[1]) else { return nil }
        return m[2].isEmpty || m[2] == "kg" ? n : n * 0.45359237
    }
    /// What to save for a typed stat, or nil when it can't be read. A bare
    /// number takes the unit in use.
    static func stored(_ text: String, for key: String, metric: Bool) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count <= 80, !value.isEmpty else { return value.isEmpty ? "" : nil }
        switch key {
        case "age": return Int(value).flatMap { (0...150).contains($0) ? String($0) : nil }
        case "height":
            let bare = Double(value.replacingOccurrences(of: ",", with: ".")) != nil
            let full = bare ? value + (metric ? " cm" : " in") : value
            // "5.10" would be 5.1 inches, and the calories would ignore it.
            return centimetres(full).map { (90...250).contains($0) } == true ? full : nil
        default: return value
        }
    }
    static func display(_ value: String, height: Bool, metric: Bool) -> String {
        func format(_ n: Double) -> String { n.formatted(.number.precision(.fractionLength(0...1))) }
        if height {
            guard let cm = centimetres(value) else { return value }
            if metric { return format(cm) + " cm" }
            let inches = (cm / 2.54 * 10).rounded() / 10
            return "\(Int(inches / 12)) ft \(format(inches.truncatingRemainder(dividingBy: 12))) in"
        }
        guard let kg = kilograms(value) else { return value }
        return metric ? format(kg) + " kg" : format(kg / 0.45359237) + " lb"
    }
}

enum PhysicalState: String {
    case strong = "Strong", steady = "Steady", rundown = "Run down"
    init(points: Int) {
        self = points >= Fitness.strongThreshold ? .strong : points >= Fitness.steadyThreshold ? .steady : .rundown
    }
}

/// Everything behind one HP number.
struct PhysicalReading {
    /// 0 to 100, or nil when nothing of its kind has been logged.
    var food: Double?
    var exercise: Double?
    var weeklyMinutes: Double
    /// Each food's share of its marks, 0 to 1.
    var foods: [Food: Double]

    /// The two halves averaged.
    var base: Double {
        let halves = [food, exercise].compactMap { $0 }
        return halves.isEmpty ? 100 : halves.reduce(0, +) / Double(halves.count)
    }
    var points: Int { max(DomainReading.floor, Int(base.rounded())) }
    var state: PhysicalState { PhysicalState(points: points) }

    /// The one thing that would raise HP most.
    var advice: String {
        if base > 97 { return "Keep doing this." }
        guard food != nil || exercise != nil else { return "Log a meal or some exercise to start." }
        var gains: [(String, Double)] = []
        if let exercise { gains.append(("More exercise would raise it most.", 100 - exercise)) }
        for food in Food.allCases {
            guard let share = foods[food] else { continue }
            let marks = (food == .meat ? 5.0 : 10.0) / 45 * 100
            let words = food.isCeiling ? "Less \(food.rawValue == "sweet" ? "sweet food" : "bread")"
                : food == .meat ? "More meat" : food == .green ? "More greens" : "More fruit"
            gains.append((words + " would raise it most.", marks * (1 - share)))
        }
        return gains.max { $0.1 < $1.1 }?.0 ?? ""
    }
}

extension AppState {
    var body: BodyLog {
        get { bodyLog ?? BodyLog() }
        set { bodyLog = newValue }
    }
    /// From the first meal or workout on, HP comes from the model.
    var tracksPhysical: Bool { !body.meals.isEmpty || !body.workouts.isEmpty }
    var measures: BodyMeasures { BodyMeasures(stats: physical?.stats ?? [:]) }
    var caloriePlan: CaloriePlan { caloriePlan() }
    func caloriePlan(at date: Date = Date(), calendar: Calendar = .current) -> CaloriePlan {
        CaloriePlan(stats: physical?.stats ?? [:], exercise: exerciseCalories(at: date, calendar: calendar))
    }
    /// Calories a day from the exercise of the last 28 days, on average.
    func exerciseCalories(at date: Date = Date(), calendar: Calendar = .current) -> Double {
        let now = Rules.millis(date), days = exerciseDays(at: date, calendar: calendar), weight = measures.weight
        let first = calendar.date(byAdding: .day, value: 1 - Fitness.days, to: calendar.startOfDay(for: date)) ?? date
        return body.workouts.filter { $0.at >= Rules.millis(first) && $0.at <= now }
            .reduce(0) { $0 + Fitness.calories($1, weight: weight) } / Double(days)
    }
    /// How many days exercise is averaged over: since the first workout, up to
    /// 28. The first week counts as a whole week, so that one session on the
    /// first day doesn't read as one every day.
    private func exerciseDays(at date: Date, calendar: Calendar) -> Int {
        let now = Rules.millis(date), today = calendar.startOfDay(for: date)
        guard let started = body.workouts.map(\.at).filter({ $0 <= now }).min() else { return 7 }
        let since = calendar.startOfDay(for: Rules.date(started))
        return min(Fitness.days, max(7, (calendar.dateComponents([.day], from: since, to: today).day ?? 0) + 1))
    }
    var foodTargets: [Food: Int] { Fitness.targets(calories: caloriePlan.calories) }

    // MARK: - The model

    func physicalReading(at date: Date = Date(), calendar: Calendar = .current) -> PhysicalReading {
        let now = Rules.millis(date)
        let today = calendar.startOfDay(for: date)
        let first = calendar.date(byAdding: .day, value: 1 - Fitness.days, to: today) ?? today
        let from = Rules.millis(first)

        // Food: amounts added up over the days you logged, against the
        // calories you are meant to eat on them. Today is judged on what you have eaten so far,
        // so breakfast alone doesn't count as a day without greens.
        let need = caloriePlan(at: date, calendar: calendar).calories
        var grams: [Food: Double] = [:], eaten: [Date: Double] = [:]
        for meal in body.meals where meal.hasFood && meal.at >= from && meal.at <= now {
            for food in Food.allCases { grams[food, default: 0] += Double(meal[food]) }
            eaten[calendar.startOfDay(for: Rules.date(meal.at)), default: 0] += meal.total(\.calories)
        }
        let calories = eaten.reduce(0.0) { $0 + ($1.key == today ? min(need, $1.value) : need) }
        var foods: [Food: Double] = [:], food: Double?
        if calories > 0 {
            let marks = Fitness.foodPoints(grams, calories: calories)
            foods = marks.mapValues { $0.points / $0.of }
            food = Fitness.foodScore(marks)
        }

        // Exercise: a weekly average since you started logging it.
        var weekly = 0.0, exercise: Double?
        if body.workouts.contains(where: { $0.at <= now }) {
            var minutes: [Date: Int] = [:]
            for workout in body.workouts where workout.at >= from && workout.at <= now {
                minutes[calendar.startOfDay(for: Rules.date(workout.at)), default: 0] += workout.credited
            }
            weekly = Double(minutes.values.reduce(0, +)) / Double(exerciseDays(at: date, calendar: calendar)) * 7
            exercise = Fitness.exerciseScore(weekly: weekly)
        }
        return PhysicalReading(food: food, exercise: exercise, weeklyMinutes: weekly, foods: foods)
    }

    /// HP at the end of each of the last 28 days, and now. Days before the
    /// first entry are left out.
    func physicalCurve(at date: Date = Date(), calendar: Calendar = .current) -> [(day: Date, points: Int)] {
        let entries = body.meals.map(\.at) + body.workouts.map(\.at)
        guard let started = entries.min() else { return [] }
        let today = calendar.startOfDay(for: date)
        return (0..<Fitness.days).reversed().compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today),
                  let next = calendar.date(byAdding: .day, value: 1, to: day), Rules.millis(next) > started else { return nil }
            // One second before midnight, so the day still counts as today.
            let moment = back == 0 ? date : next.addingTimeInterval(-1)
            return (day: day, points: physicalReading(at: moment, calendar: calendar).points)
        }
    }

    /// Credited minutes in each of the last four weeks, oldest first, named by
    /// the day each week starts on.
    func exerciseByWeek(at date: Date = Date(), calendar: Calendar = .current) -> [(start: Date, minutes: Int)] {
        let today = calendar.startOfDay(for: date)
        return (0..<Fitness.days / 7).reversed().compactMap { back in
            guard let start = calendar.date(byAdding: .day, value: -7 * back - 6, to: today),
                  let end = calendar.date(byAdding: .day, value: 7, to: start) else { return nil }
            let range = Rules.millis(start)..<Rules.millis(end)
            return (start: start, minutes: body.workouts.filter { range.contains($0.at) }.reduce(0) { $0 + $1.credited })
        }
    }

    /// How the food of one day scores by itself, or nil when none was logged.
    func foodScore(on day: Date, now: Date = Date(), calendar: Calendar = .current) -> Double? {
        let meals = meals(on: day, calendar: calendar).filter(\.hasFood)
        guard !meals.isEmpty else { return nil }
        let need = caloriePlan.calories, eaten = meals.reduce(0) { $0 + $1.total(\.calories) }
        var grams: [Food: Double] = [:]
        for meal in meals { for food in Food.allCases { grams[food, default: 0] += Double(meal[food]) } }
        let calories = calendar.isDate(day, inSameDayAs: now) ? min(need, eaten) : need
        return Fitness.foodScore(Fitness.foodPoints(grams, calories: calories))
    }
    func workouts(on day: Date = Date(), calendar: Calendar = .current) -> [Workout] {
        body.workouts.filter { calendar.isDate(Rules.date($0.at), inSameDayAs: day) }.sorted { $0.at < $1.at }
    }
    /// What hurt at any time on that day.
    func ailments(on day: Date, calendar: Calendar = .current) -> [Ailment] {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        return body.ailments.filter { $0.from < Rules.millis(end) && ($0.until ?? .infinity) >= Rules.millis(start) }
            .sorted { $0.from > $1.from }
    }

    func meals(on day: Date = Date(), calendar: Calendar = .current) -> [Meal] {
        body.meals.filter { calendar.isDate(Rules.date($0.at), inSameDayAs: day) }.sorted { $0.at < $1.at }
    }
    func ailments(at date: Date = Date()) -> [Ailment] {
        body.ailments.filter { $0.active(at: Rules.millis(date)) }.sorted { $0.from > $1.from }
    }

    /// What has cleared up, newest first.
    func pastAilments(at date: Date = Date()) -> [Ailment] {
        body.ailments.filter { $0.until.map { $0 <= Rules.millis(date) } ?? false }.sorted { $0.from > $1.from }
    }

    // MARK: - Recording

    mutating func recordMeal(_ meal: Meal) throws {
        guard meal.valid else { throw SaveError.invalid("Add some food or water first.") }
        body.meals.append(meal)
    }

    mutating func recordWorkout(_ workout: Workout) throws {
        guard workout.valid else { throw SaveError.invalid("Invalid exercise.") }
        body.workouts.append(workout)
    }

    mutating func recordAilment(_ ailment: Ailment) throws {
        guard ailment.valid else { throw SaveError.invalid("Give it a name of up to 40 characters.") }
        body.ailments.append(ailment)
    }

    /// Changes an injury or illness that is already logged.
    mutating func updateAilment(_ ailment: Ailment) throws {
        guard ailment.valid else { throw SaveError.invalid("Give it a name of up to 40 characters.") }
        guard let index = body.ailments.firstIndex(where: { $0.id == ailment.id }) else { return }
        body.ailments[index] = ailment
    }

    /// Aches from the old body map and status log become injuries once, with
    /// their place, words and dates. The old entries stay in the save.
    /// Returns whether anything changed.
    mutating func moveOldAches() -> Bool {
        guard let old = physical, old.movedAches != true, !old.statuses.isEmpty else { return false }
        physical?.movedAches = true
        let known = Set(body.ailments.map(\.id) + body.meals.map(\.id) + body.workouts.map(\.id))
        for status in old.statuses where !known.contains(status.id) {
            let place = String((status.detail ?? status.section).prefix(40))
            let words = status.message.trimmingCharacters(in: .whitespacesAndNewlines)
            let short = !words.isEmpty && words.count <= 40
            let level: Ailment.Level = status.severity == "Severe" ? .stops : status.severity == "Moderate" ? .limits : .nags
            var ache = Ailment(name: short ? words : place, part: BodyPart(rawValue: place) ?? .torso, level: level,
                               from: status.at, until: status.resolvedAt.map { max(status.at, $0) })
            ache.id = status.id
            ache.note = short ? (ache.part?.rawValue == place ? nil : place) : words.isEmpty ? nil : String(words.prefix(500))
            if ache.valid { body.ailments.append(ache) }
        }
        return true
    }

    mutating func endAilment(_ id: String, at date: Date = Date()) {
        guard let index = body.ailments.firstIndex(where: { $0.id == id }) else { return }
        body.ailments[index].until = max(body.ailments[index].from, Rules.millis(date))
    }

    /// The practice an exercise could also count towards today.
    func practice(for kind: Workout.Kind, at date: Date = Date()) -> Practice? {
        practices.first { practice in
            practice.scheduled(date) && kind.words.contains { practice.name.localizedCaseInsensitiveContains($0) }
        }
    }

    func validateBody() throws {
        guard let log = bodyLog else { return }
        let ids = log.meals.map(\.id) + log.workouts.map(\.id) + log.ailments.map(\.id)
        guard log.meals.allSatisfy(\.valid), log.workouts.allSatisfy(\.valid), log.ailments.allSatisfy(\.valid),
              Set(ids).count == ids.count else {
            throw SaveError.invalid("Invalid meals, exercise or injuries.")
        }
    }
}

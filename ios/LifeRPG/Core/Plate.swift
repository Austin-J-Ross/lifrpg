import Foundation

/// Where each piece of a meal sits on a 6 inch plate.
///
/// Grams become pieces of realistic size, in millimetres from the middle of
/// the plate. Every food gets a slice of the plate in proportion to the room it
/// takes, then the pieces push each other apart and rest on what is below them.
enum Plate {
    /// One piece: grams, length, width and height in mm, and how tightly it
    /// heaps. The heights are estimates.
    struct Piece { let grams, length, width, height, pack: Double }
    static func piece(_ food: Food) -> Piece {
        switch food {
        case .bread: Piece(grams: 14, length: 90, width: 45, height: 12, pack: 0.42)
        case .meat: Piece(grams: 170, length: 122, width: 79, height: 20, pack: 0.8)
        case .sweet: Piece(grams: 13, length: 59, width: 59, height: 10, pack: 0.62)
        case .fruit: Piece(grams: 17, length: 62, width: 31, height: 13, pack: 0.66)
        case .green: Piece(grams: 12, length: 35, width: 35, height: 24, pack: 0.8)
        }
    }

    struct Placed {
        let food: Food
        /// Size against a whole piece.
        let scale: Double
        let radius, spin, homeX, homeY: Double
        var x, y: Double
        var height = 0.0
        /// How far it is lifted by what is under it.
        var lift = 0.0
    }

    // The drawing: 1.68 points to a mm, seen from about 40 degrees up.
    static let scale = 1.68, tilt = 0.64, rise = 0.77
    static let middleX = 127.7, middleY = 150.0
    private static let rim = 74.0
    private static let mostPieces = 45.0
    /// Bread goes down first and florets go on top.
    private static let bottomUp: [Food] = [.bread, .meat, .sweet, .fruit, .green]

    static func layout(_ meal: Meal) -> [Placed] {
        var room: [Food: Double] = [:]
        for food in Food.allCases {
            let size = piece(food)
            room[food] = Double(meal[food]) / size.grams * size.length * size.width * 0.78 * (food == .meat ? 1 : size.pack)
        }
        let total = room.values.reduce(0, +)
        guard total > 0 else { return [] }

        var pieces: [Placed] = []
        var turn = -0.2
        for (order, food) in [Food.meat, .fruit, .sweet, .green, .bread].enumerated() where meal[food] > 0 {
            let size = piece(food), grams = Double(meal[food])
            let count = min(mostPieces, max(1, (grams / size.grams).rounded()))
            let scale = min(1.25, sqrt(grams / (count * size.grams)))
            let share = room[food]! / total, half = Double.pi * share, angle = turn + half
            turn += 2 * half
            let distance = share > 0.98 ? 0 : 46 * sin(half) / half
            let homeX = cos(angle) * distance, homeY = sin(angle) * distance
            let radius = sqrt(size.length * size.width) / 2 * scale, facing = angle * 180 / .pi
            for index in 0..<Int(count) {
                let i = Double(index), around = i * 2.4 + Double(order), out = radius * 0.7 * sqrt(i)
                let spin: Double = switch food {
                case .bread: facing + 90 + Double(index % 3 - 1) * 9
                case .meat: facing + 72 + i * 25
                default: Double((index * 137 + order * 40) % 360)
                }
                pieces.append(Placed(food: food, scale: scale, radius: radius, spin: spin, homeX: homeX, homeY: homeY,
                                     x: homeX + cos(around) * out, y: homeY + sin(around) * out))
            }
        }
        // Fewer rounds for a big heap: it is dense enough to settle early.
        for _ in 0..<(pieces.count > 60 ? 40 : 90) { settle(&pieces) }
        stack(&pieces)
        let ordered = pieces.enumerated().sorted { a, b in
            let first = a.element.y + a.element.lift * 3, second = b.element.y + b.element.lift * 3
            return first == second ? a.offset < b.offset : first < second
        }
        return ordered.map(\.element)
    }

    private static func settle(_ pieces: inout [Placed]) {
        for i in pieces.indices {
            pieces[i].x += (pieces[i].homeX - pieces[i].x) * 0.05
            pieces[i].y += (pieces[i].homeY - pieces[i].y) * 0.05
        }
        for i in pieces.indices {
            for j in pieces.indices.dropFirst(i + 1) {
                let a = pieces[i], b = pieces[j]
                let want = (a.radius + b.radius) * (a.food == b.food ? piece(a.food).pack : 0.86)
                let dx = b.x - a.x, dy = b.y - a.y
                let gap = max(0.01, (dx * dx + dy * dy).squareRoot())
                guard gap < want else { continue }
                // The bigger piece moves less.
                let push = (want - gap) / gap * 0.5
                let mine = b.radius * b.radius / (a.radius * a.radius + b.radius * b.radius)
                pieces[i].x -= dx * push * mine; pieces[i].y -= dy * push * mine
                pieces[j].x += dx * push * (1 - mine); pieces[j].y += dy * push * (1 - mine)
            }
        }
        for i in pieces.indices {
            let reach = pieces[i].food == .fruit ? 27 : pieces[i].food == .bread ? 40 * pieces[i].scale : 0
            let limit = max(0, rim - max(pieces[i].radius * 0.92, reach))
            let away = (pieces[i].x * pieces[i].x + pieces[i].y * pieces[i].y).squareRoot()
            if away > limit { pieces[i].x *= limit / away; pieces[i].y *= limit / away }
        }
    }

    /// Rests each piece on whatever is already under it.
    private static func stack(_ pieces: inout [Placed]) {
        pieces = bottomUp.flatMap { food in pieces.filter { $0.food == food } }
        for i in pieces.indices {
            let food = pieces[i].food
            pieces[i].height = piece(food).height * (food == .meat ? pieces[i].scale.squareRoot() : pieces[i].scale)
            for j in 0..<i {
                let a = pieces[i], b = pieces[j]
                let gap = ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot() / (a.radius + b.radius)
                guard gap < 0.74 else { continue }
                let sink = b.food == .green ? 0.25 : food == .meat ? 0.5 : 0.75
                pieces[i].lift = max(a.lift, b.lift + b.height * sink * min(1, (0.74 - gap) * 3))
            }
            pieces[i].lift = min(pieces[i].lift, 45)
        }
        // A very tall heap is squashed just enough to stay inside the drawing.
        let fit = pieces.filter { $0.lift > 0 }.map { max(0, top($0, lifted: false) - 6) / ($0.lift * scale * rise) }.min() ?? 1
        for i in pieces.indices { pieces[i].lift *= min(1, fit) }
    }

    /// How high up the drawing a piece reaches, from the top edge.
    static func top(_ piece: Placed, lifted: Bool = true) -> Double {
        let ground = middleY + piece.y * scale * tilt - (lifted ? piece.lift * scale * rise : 0)
        return piece.food == .green ? ground - Self.piece(.green).length * piece.scale * scale * 0.92
            : ground - piece.height * scale * rise - piece.radius * scale * tilt
    }
}

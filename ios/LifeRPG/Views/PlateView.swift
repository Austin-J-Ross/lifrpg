import SwiftUI

extension Food {
    var color: Color {
        switch self {
        case .meat: Color(red: 0.85, green: 0.51, blue: 0.36)
        case .green: Color(red: 0.44, green: 0.72, blue: 0.40)
        case .fruit: Color(red: 0.91, green: 0.38, blue: 0.42)
        case .bread: Color(red: 0.87, green: 0.68, blue: 0.43)
        case .sweet: Color(red: 0.73, green: 0.54, blue: 0.85)
        }
    }
    fileprivate var picture: String { "Food" + name }
    /// The colours of a cut side: near the top, then in shade.
    fileprivate var sides: (light: Color, dark: Color) {
        func color(_ red: Double, _ green: Double, _ blue: Double) -> Color {
            Color(.sRGB, red: red / 255, green: green / 255, blue: blue / 255)
        }
        return switch self {
        case .meat: (color(181, 108, 53), color(116, 64, 27))
        case .sweet: (color(188, 130, 66), color(128, 80, 31))
        case .bread: (color(201, 138, 72), color(142, 85, 37))
        case .fruit: (color(210, 59, 70), color(143, 26, 40))
        case .green: (.clear, .clear)
        }
    }
}

/// A 6 inch plate seen at an angle, with the meal drawn on it to scale.
struct PlateView: View {
    let meal: Meal
    static let size = CGSize(width: 255, height: 246)
    /// Heaps and the plate's shadow reach a little past the plate.
    private static let margin = 18.0

    var body: some View {
        let pieces = Plate.layout(meal)
        Canvas { context, _ in
            context.translateBy(x: Self.margin, y: Self.margin)
            context.draw(Image("Plate"), in: CGRect(x: -10, y: 50, width: 300, height: 210))
            var tops: [Food: GraphicsContext.ResolvedImage] = [:]
            var stamps: [Food: GraphicsContext.ResolvedImage] = [:]
            for food in Food.allCases where meal[food] > 0 {
                tops[food] = context.resolve(Image(food.picture))
                stamps[food] = context.resolve(Image(food.picture).renderingMode(.template))
            }
            for (index, piece) in pieces.enumerated() {
                guard let top = tops[piece.food], var stamp = stamps[piece.food] else { continue }
                let size = Plate.piece(piece.food)
                let width = size.length * piece.scale * Plate.scale, depth = size.width * piece.scale * Plate.scale
                let x = Plate.middleX + piece.x * Plate.scale
                let ground = Plate.middleY + (piece.y * Plate.tilt - piece.lift * Plate.rise) * Plate.scale
                if piece.food == .green {
                    // Florets stand up, so they are drawn from the side.
                    let height = width * 40 / 35
                    let lean = Double((index * 53 + Int(piece.homeX.rounded()) + 340) % 34 - 17)
                    func floret(_ image: GraphicsContext.ResolvedImage, dx: Double = 0, dy: Double = 0, opacity: Double = 1) {
                        var layer = context
                        layer.opacity = opacity
                        layer.translateBy(x: x + dx, y: ground - width * 0.92 + height / 2 + dy)
                        layer.rotate(by: .degrees(lean))
                        layer.scaleBy(x: index.isMultiple(of: 2) ? 1 : -1, y: 1)
                        layer.draw(image, in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
                    }
                    stamp.shading = .color(.black)
                    floret(stamp, dx: 1, dy: 2, opacity: 0.16)
                    floret(stamp, dx: 1.5, dy: 4, opacity: 0.12)
                    floret(top)
                    continue
                }
                let tall = piece.height * Plate.scale * Plate.rise
                func slab(_ image: GraphicsContext.ResolvedImage, at drop: Double, dx: Double = 0, opacity: Double = 1) {
                    var layer = context
                    layer.opacity = opacity
                    layer.translateBy(x: x + dx, y: ground - tall + drop)
                    layer.scaleBy(x: 1, y: Plate.tilt)
                    layer.rotate(by: .degrees(piece.spin))
                    layer.draw(image, in: CGRect(x: -width / 2, y: -depth / 2, width: width, height: depth))
                }
                stamp.shading = .color(.black)
                slab(stamp, at: tall + 5, dx: 1.5, opacity: 0.12)
                slab(stamp, at: tall + 2.5, dx: 1, opacity: 0.18)
                // The side is the outline repeated from the plate up to the top.
                for drop in stride(from: tall, to: 0, by: -1.25) {
                    stamp.shading = .color(drop > tall * 0.45 ? piece.food.sides.dark : piece.food.sides.light)
                    slab(stamp, at: drop)
                }
                slab(top, at: 0)
            }
        }
        .frame(width: Self.size.width + 2 * Self.margin, height: Self.size.height + 2 * Self.margin)
        .padding(-Self.margin)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The meal on a 6 inch plate, drawn to scale")
        .accessibilityIdentifier("mealPlate")
    }
}

/// One glass to a cup, filled to the half. Six is as many as fit.
struct WaterGlasses: View {
    let halfCups: Int

    var body: some View {
        let count = min(6, max(1, (halfCups + 1) / 2))
        VStack(spacing: 8) {
            ForEach(0..<(count + 1) / 2, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(row * 2..<min(count, row * 2 + 2), id: \.self) { glass in
                        let left = halfCups - glass * 2
                        Image(left >= 2 ? "GlassFull" : left == 1 ? "GlassHalf" : "GlassEmpty")
                            .resizable().frame(width: 40, height: 62)
                    }
                }
            }
        }
        .frame(width: 84)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Water").accessibilityValue(Meal.cups(halfCups))
    }
}

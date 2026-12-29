import SwiftUI

private extension Color {
    init(rgb: Int) {
        self.init(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

// Each palette stores the base, lit plane and shadow of one material.
private struct Palette {
    let name: String
    let base, light, shade: Int

    init(_ name: String, _ base: Int, _ light: Int, _ shade: Int) {
        self.name = name
        self.base = base
        self.light = light
        self.shade = shade
    }

    // Keep saved palette indices stable while displaying shades from light to dark.
    static let skinOrder = [0, 7, 8, 1, 9, 10, 2, 11, 12, 3, 4, 13, 14, 5, 6]
    static let skin = [
        Palette("Porcelain", 0xffd9c4, 0xffecda, 0xc28b80), Palette("Peach", 0xf5bc98, 0xffdbb4, 0xc78466),
        Palette("Honey", 0xe8a173, 0xfac495, 0x9e5e45), Palette("Bronze", 0xbd774b, 0xe6a569, 0x824635),
        Palette("Chestnut", 0x94553e, 0xc67c57, 0x643731), Palette("Umber", 0x66392f, 0x995941, 0x412632),
        Palette("Ebony", 0x472933, 0x794538, 0x2e1c2b),
        Palette("Light neutral", 0xf3d6be, 0xffe9d5, 0xc39780),
        Palette("Light golden", 0xf1ce99, 0xffe4bc, 0xbe895f),
        Palette("Light olive", 0xdcc196, 0xf2d9ae, 0xa7805e),
        Palette("Medium neutral", 0xd8aa87, 0xf1c7a7, 0xa1735c),
        Palette("Medium golden", 0xd19b5c, 0xeebd78, 0x965f39),
        Palette("Medium olive", 0xb7905d, 0xdab47a, 0x7b5938),
        Palette("Deep golden", 0x925c32, 0xbf854b, 0x603b29),
        Palette("Deep olive", 0x785438, 0xa5784c, 0x4d3225)
    ]
    static let hair = [
        Palette("Midnight", 0x273d52, 0x455d70, 0x152234), Palette("Black", 0x252331, 0x484552, 0x141321),
        Palette("Walnut", 0x5d3932, 0x92604b, 0x38242a), Palette("Copper", 0x9e4430, 0xda7243, 0x5e2c29),
        Palette("Wheat", 0xd3974e, 0xf9cf7c, 0x855135), Palette("Frost", 0xadbccb, 0xedf2ff, 0x64778d),
        Palette("Plum", 0x694481, 0xb16ebb, 0x372753)
    ]
    static let cloth = [
        Palette("Pine", 0x397072, 0x56928b, 0x26364c), Palette("Ocean", 0x275d91, 0x549ed1, 0x202f52),
        Palette("Crimson", 0x9b3246, 0xd85f60, 0x402739), Palette("Gold", 0xdbb36c, 0xfbd273, 0x916236),
        Palette("Orchid", 0x694886, 0xa87bc8, 0x332748), Palette("Ash", 0x627183, 0xa6b5c0, 0x252936),
        Palette("Slate", 0x26364c, 0x41526b, 0x182437), Palette("Pearl", 0xcbd6df, 0xf5f5ef, 0x8897a2)
    ]
    static let irises = [
        Palette("Brown", 0x86472a, 0xe39c4f, 0x482b22), Palette("Hazel", 0x999044, 0xe4c763, 0x494023),
        Palette("Green", 0x368d68, 0x70e3a6, 0x124333), Palette("Blue", 0x377cc6, 0x73d6ff, 0x153962),
        Palette("Gray", 0x758998, 0xc9e7f4, 0x3b4756), Palette("Violet", 0x8857cf, 0xdaafff, 0x453765)
    ]
    static let sky = [
        Palette("Dusk", 0x506076, 0xe2bd71, 0x354355), Palette("Moonrise", 0x253663, 0xb8daff, 0x172442),
        Palette("Dawn", 0xc87560, 0xffdc93, 0x713e51), Palette("Mist", 0x477874, 0xaeddb9, 0x1d474c),
        Palette("Twilight", 0x6b507f, 0xffacac, 0x423461)
    ]
}

private extension Array where Element == Palette {
    func color(_ index: Int) -> Palette { self[indices.contains(index) ? index : 0] }
}

private enum DetailColors {
    static let swatches: [(name: String, rgb: Int)] = [
        ("Ink", 0x291e29), ("Slate", 0x536580), ("Silver", 0xb5c6dc), ("White", 0xfff5ec),
        ("Rose", 0xf189a3), ("Red", 0xcf334a), ("Rust", 0xa54e48), ("Copper", 0xe47d37),
        ("Gold", 0xffda76), ("Green", 0x73ba72), ("Teal", 0x279c99), ("Ice", 0x6bd9fd),
        ("Blue", 0x3657c4), ("Purple", 0x8e57ca), ("Magenta", 0xd84ea3)
    ]

    static func index(_ item: Avatar.Detail, on avatar: Avatar) -> Int {
        if let saved = avatar.pigment(item), swatches.indices.contains(saved) { return saved }
        switch item {
        case .plain, .glasses: return 0
        case .scar: return 6
        case .earring: return 8
        }
    }
}

struct FacetedPortrait: View {
    let avatar: Avatar

    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 100, y: size.height / 100)
            let skin = Palette.skin.color(avatar.skin), hair = Palette.hair.color(avatar.hair)
            let sky = Palette.sky.color(avatar.sky), iris = Palette.irises.color(avatar.eyes)
            let main = Palette.cloth.color(avatar.dyes.main)
            let cloth = Palette.cloth.color(avatar.dyes.secondary)
            let trim = Palette.cloth.color(avatar.dyes.trim)
            func plane(_ rgb: Int, _ points: CGFloat..., stroke: CGFloat = 0) {
                var path = Path()
                path.move(to: CGPoint(x: points[0], y: points[1]))
                for i in stride(from: 2, to: points.count, by: 2) {
                    path.addLine(to: CGPoint(x: points[i], y: points[i+1]))
                }
                let paint = GraphicsContext.Shading.color(Color(rgb: rgb))
                if stroke > 0 { ctx.stroke(path, with: paint, lineWidth: stroke) }
                else { ctx.fill(path, with: paint) }
            }
            plane(sky.base, 0,0, 100,0, 100,100, 0,100)
            ctx.fill(Path(ellipseIn: CGRect(x: 38, y: 0, width: 60, height: 60)), with: .color(Color(rgb: sky.light)))
            // Keep the skyline in the margins so the face stays legible at HUD size.
            let distant = sky.shade
            let near = 0x152135
            plane(distant, 0,42, 16,28, 44,55, 100,30, 100,100, 0,100)
            switch avatar.scene {
            case .peaks: break
            case .castle:
                func tower(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat) {
                    plane(near, x-width,y, x+width,y, x+width,73, x-width,73)
                    plane(distant, x,y, x+width,y, x+width,70, x,70)
                    plane(near, x-width-2,y, x,y-16, x+width+2,y)
                    plane(sky.light, x-3,y+5, x-2,y+3, x-1,y+5, x-1,y+10, x-3,y+10)
                }
                tower(9, 26, 6)
                tower(21, 37, 5)
                tower(95, 22, 6)
                tower(83, 38, 4)
                plane(near, 0,54, 0,45, 30,45, 30,70, 0,70)
                for x in stride(from: CGFloat(0), to: 100, by: 6) {
                    plane(near, x,42, x+3,42, x+3,46, x,46)
                }
                plane(near, 78,45, 100,45, 100,75, 78,75)
                plane(0xb54946, 9,12, 9,4, 21,7, 10,9)
            case .forest:
                func pine(_ x: CGFloat, _ y: CGFloat, _ color: Int) {
                    for level in 0..<4 {
                        let h = y + CGFloat(level) * 10
                        let w = CGFloat(6 + 2 * level)
                        plane(color, x,h, x+w,h+19, x,h+16, x-w,h+19)
                    }
                    plane(color, x-1,y+38, x+1,y+38, x+1,80, x-1,80)
                }
                pine(16, 9, distant)
                pine(84, 25, distant)
                pine(3, 18, near)
                pine(94, 6, near)
                pine(82, 42, near)
            case .city:
                func building(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ color: Int) {
                    plane(color, x,y, x+width,y, x+width,80, x,80)
                    for row in 0..<5 {
                        let h = y + 4 + CGFloat(row) * 6
                        let offset: CGFloat = row.isMultiple(of: 2) ? 2 : width - 4
                        plane(sky.light, x+offset,h, x+offset+2,h, x+offset+2,h+3, x+offset,h+3)
                    }
                }
                building(10, 17, 12, distant)
                building(80, 30, 10, distant)
                building(0, 26, 13, near)
                building(89, 16, 11, near)
                building(79, 48, 12, near)
                plane(near, 92,16, 94,3, 96,16)
                plane(distant, 13,17, 13,12, 19,12, 19,17)
            }
            plane(main.shade, 0,100, 0,91, 30,70, 48,54, 81,71, 100,92, 100,100)
            plane(skin.shade, 30,70, 40,58, 40,46, 65,53, 60,74, 43,85)

            let jaw: CGFloat = avatar.jaw == .soft ? 56 : avatar.jaw == .broad ? 44 : 53
            let jawHeight: CGFloat = avatar.jaw == .soft ? 62 : avatar.jaw == .broad ? 69 : 66
            let chin: CGFloat = avatar.chin == .pointed ? 63 : avatar.chin == .square ? 71 : 68
            let tip: CGFloat = avatar.chin == .pointed ? 73 : avatar.chin == .round ? 66 : 69
            let corner: CGFloat = avatar.chin == .square ? 52 : avatar.chin == .pointed ? 62 : 57
            plane(skin.base, 28,35, 40,18, 62,16, 72,24, 74,45, 73,55, chin,tip-1,
                  corner,tip, jaw,jawHeight, 39,56, 30,49)
            plane(skin.light, 57,25, 69,30, 69,47, 73,53, chin-1,tip-4, 58,62, 54,52, 60,42)
            let baseTransform = ctx.transform
            func scale(_ feature: Avatar.Feature, aroundX x: CGFloat, y: CGFloat) {
                let factor = CGFloat(avatar.size(feature)) / 100
                ctx.translateBy(x: x, y: y)
                ctx.scaleBy(x: factor, y: factor)
                ctx.translateBy(x: -x, y: -y)
            }
            scale(.nose, aroundX: 72, y: 47)
            switch avatar.nose {
            case .straight: plane(skin.light, 69,46, 74,45, 79,52, 72,54)
            case .button: plane(skin.light, 69,47, 76,48, 76,51, 72,53)
            case .curved: plane(skin.light, 69,46, 74,42, 80,49, 79,55, 72,53)
            case .wide: plane(skin.light, 69,45, 74,44, 82,51, 79,54, 69,54)
            }
            plane(skin.shade, 69,53, 74,53, 71,54)
            ctx.transform = baseTransform
            let beard = avatar.hair == 0 ? 0x482e32 : hair.shade
            switch avatar.beard {
            case .full, .short:
                let length: CGFloat = avatar.beard == .full ? 3 : 0
                plane(beard, 41,45, 51,54-length, 60,60-length, 73,59-length, chin,tip,
                      corner,tip+length, jaw,jawHeight+length, 39,57)
            case .goatee:
                plane(beard, 56,59, 64,56, 73,57, chin,tip, corner,tip+2, 55,66)
            case .none, .mustache:
                plane(skin.shade, 43,52, jaw,jawHeight-3, corner,tip-2, chin,tip-1, corner,tip, jaw,jawHeight, 39,56)
                if avatar.beard == .mustache { plane(beard, 56,61, 63,55, 73,56, 73,59, 64,58) }
            }
            let ink = 0x291e29
            let covered = avatar.beard != .none && avatar.beard != .mustache
            plane(covered ? skin.base : ink, 62,avatar.expression == .bright ? 58 : 60, 71,60, 67,62)
            switch avatar.cut {
            case .swept:
                plane(hair.shade, 12,67, 18,45, 27,21, 48,6, 73,11, 85,26, 73,22, 62,28, 52,30, 40,48, 32,45, 38,59, 31,73)
                plane(hair.base, 12,68, 21,28, 36,11, 56,5, 78,12, 86,25, 66,16, 47,22)
                plane(hair.light, 20,50, 34,19, 60,9, 73,13, 49,13, 30,30)
            case .crop:
                plane(hair.shade, 33,56, 22,32, 32,13, 75,10, 77,22, 49,28, 42,48, 32,43)
                plane(hair.base, 22,35, 26,15, 42,6, 64,8, 82,3, 74,19, 48,22)
                plane(hair.light, 28,24, 40,10, 71,11, 43,15)
            case .waves:
                plane(hair.shade, 21,60, 12,43, 17,26, 42,11, 76,15, 79,29, 65,26, 55,35, 46,33, 41,47, 33,45, 40,57, 29,67)
                plane(hair.base, 13,45, 8,32, 17,22, 23,12, 34,11, 44,3, 55,6, 69,3, 83,13, 81,24, 63,18, 51,26, 36,23, 28,38)
                plane(hair.light, 16,31, 26,15, 38,15, 46,7, 57,10, 44,13, 39,20, 30,19)
            case .long:
                plane(hair.shade, 7,79, 22,26, 45,6, 69,12, 80,32, 61,20, 46,45, 42,70, 21,87)
                plane(hair.base, 8,76, 18,25, 38,8, 54,4, 75,13, 83,30, 62,15, 39,42, 30,68)
                plane(hair.light, 14,61, 23,28, 44,10, 61,10, 45,15, 27,35)
            case .buzzed:
                plane(hair.shade, 32,53, 25,36, 28,24, 41,13, 59,10, 70,17, 73,23, 52,26, 46,32, 44,47, 37,42)
                plane(hair.base, 25,36, 28,23, 41,12, 59,10, 70,17, 73,22, 52,23, 38,31, 30,43)
                plane(hair.light, 29,25, 41,13, 59,11, 66,16, 47,17)
                plane(hair.light, 33,34, 45,28, 42,37, 36,41, 31,40)
            case .bun:
                plane(hair.shade, 18,35, 7,26, 6,14, 16,4, 29,5, 37,14, 35,29)
                plane(hair.base, 7,23, 8,13, 17,5, 29,6, 33,13, 16,17)
                plane(hair.light, 10,16, 17,7, 27,8, 18,10)
                plane(trim.base, 17,29, 32,11, stroke: 3)
                plane(hair.shade, 32,60, 16,30, 29,13, 54,7, 70,12, 76,24, 60,19, 45,30, 42,45, 34,42)
                plane(hair.base, 17,30, 30,13, 54,7, 70,12, 74,20, 59,15, 31,36)
                plane(hair.light, 22,27, 37,13, 57,10, 40,17)
            case .bob:
                plane(hair.shade, 10,62, 17,24, 34,9, 59,6, 76,17, 80,33, 72,32, 66,26, 65,33, 48,32, 44,64, 23,67)
                plane(hair.base, 11,60, 17,24, 34,9, 59,6, 75,17, 79,30, 59,20, 45,25, 31,61)
                plane(hair.light, 19,43, 23,24, 37,12, 62,10, 39,17)
            case .shaved, .horseshoe, .mohawk:
                plane(skin.base, 28,35, 32,23, 45,14, 61,13, 72,24, 54,32)
                plane(skin.light, 43,20, 59,15, 68,22, 57,19)
                if avatar.cut == .horseshoe {
                    plane(hair.shade, 31,59, 23,38, 29,23, 39,26, 48,34, 43,47, 35,42)
                    plane(hair.base, 23,38, 27,23, 32,20, 37,28, 47,34, 35,36, 29,49)
                    plane(hair.light, 26,35, 30,23, 35,30, 43,33, 32,32)
                } else if avatar.cut == .mohawk {
                    plane(hair.shade, 22,54, 21,36, 12,22, 27,23, 19,8, 38,14, 40,2, 54,9, 68,1, 76,10, 71,23, 59,15, 41,19, 31,34)
                    plane(hair.base, 21,31, 13,23, 32,25, 20,9, 41,16, 41,3, 55,12, 68,2, 75,10, 51,13, 37,19)
                    plane(hair.light, 45,7, 54,12, 69,3, 66,9, 52,13)
                }
            }
            scale(.ear, aroundX: 41, y: 48)
            switch avatar.ear {
            case .small: plane(skin.base, 33,45, 41,47, 41,54, 37,52)
            case .round: plane(skin.base, 30,45, 33,41, 39,42, 43,48, 41,55, 35,54)
            case .pointed: plane(skin.base, 22,35, 43,46, 41,55, 36,53)
            case .large: plane(skin.base, 27,41, 34,39, 42,46, 41,57, 34,55, 29,49)
            }
            plane(skin.shade, avatar.ear == .small ? 35 : 32,45, 40,48, 40,52)
            ctx.transform = baseTransform
            func pigment(_ item: Avatar.Detail) -> Int {
                DetailColors.swatches[DetailColors.index(item, on: avatar)].rgb
            }
            let details = avatar.details
            if details.contains(.scar) {
                plane(pigment(.scar), 67,32, 56,55, 60,43)
            }
            let lift: CGFloat = avatar.expression == .bright ? -3 : avatar.expression == .calm ? -1 : 0
            switch avatar.brow {
            case .angled: plane(ink, 54,39+lift, 69,36+lift, 69,39+lift, 56,41+lift)
            case .flat: plane(ink, 54,37+lift, 69,37+lift, 69,40+lift, 55,40+lift)
            case .arched: plane(ink, 51,40+lift, 59,34+lift, 69,37+lift, 69,40+lift, 59,37+lift)
            case .thick: plane(ink, 51,37+lift, 59,34+lift, 69,35+lift, 69,40+lift, 55,41+lift)
            }
            scale(.eye, aroundX: 62, y: 45)
            let top: CGFloat = avatar.expression == .bright ? 41 : avatar.expression == .calm ? 42 : 43
            plane(0xffebcf, 55,top+2, 65,top, 69,46, 63,49, 59,48)
            plane(iris.base, 60,top, 66,top, 67,46, 65,49, 61,48, 60,46)
            plane(iris.light, 61,46, 66,46, 65,49, 62,48)
            plane(ink, 62,top, 65,top, 65,46, 63,47, 62,46)
            plane(ink, 54,top+2, 62,top-1, 68,top-1, 69,top+1, 62,top+1)
            plane(0xffffff, 61,top+1, 63,top+1, 62,top+3)
            ctx.transform = baseTransform
            if details.contains(.glasses) {
                let frame = pigment(.glasses)
                plane(frame, 39,41, 53,41, 72,40, 71,52, 56,53, 53,41, stroke: 1.7)
                plane(frame, 71,43, 76,42, stroke: 1.7)
            }
            if details.contains(.earring) {
                let x = 41 - 2 * CGFloat(avatar.size(.ear)) / 100
                let y = 48 + 4 * CGFloat(avatar.size(.ear)) / 100
                plane(pigment(.earring), x,y-2, x+3,y+4, x,y+10, x-3,y+4)
            }
            switch avatar.outfit {
            case .armor:
                plane(cloth.base, 0,85, 18,60, 51,77, 79,69, 69,86, 48,97)
                plane(cloth.light, 8,68, 21,56, 49,72, 80,68, 56,81, 28,78)
                plane(main.base, 0,100, 0,85, 20,72, 60,100)
                plane(main.base, 72,100, 79,74, 100,85, 100,100)
                plane(trim.base, 0,90, 21,76, 55,100, stroke: 3)
                plane(trim.base, 77,84, 83,77, 100,87, stroke: 3)
                plane(trim.light, 47,85, 53,91, 47,97, 41,91)
            case .hoodie:
                plane(main.base, 0,100, 0,85, 20,67, 53,80, 78,70, 100,86, 100,100)
                plane(main.light, 0,85, 9,60, 27,54, 49,78, 68,72, 83,70, 72,91, 48,88)
                plane(cloth.base, 9,60, 25,59, 47,75, 76,70, 54,85, 31,79)
                plane(main.shade, 11,70, 48,87, 69,89, 38,92)
                plane(trim.base, 39,84, 36,100, stroke: 3)
                plane(trim.base, 64,85, 68,100, stroke: 3)
            case .tee:
                plane(main.base, 0,100, 0,88, 30,67, 43,76, 57,76, 65,69, 100,87, 100,100)
                plane(cloth.base, 0,88, 21,74, 29,100, 0,100)
                plane(cloth.base, 85,80, 100,87, 100,100, 79,100)
                plane(trim.base, 27,68, 40,78, 55,79, 66,71, stroke: 5)
                plane(trim.base, 68,86, 73,91, 68,96, 63,91)
            case .sweater:
                plane(main.base, 0,100, 0,88, 31,67, 65,70, 100,87, 100,100)
                plane(cloth.base, 27,60, 44,69, 67,70, 66,80, 45,84, 29,77)
                for x in stride(from: CGFloat(32), through: 62, by: 5) {
                    plane(cloth.light, x,69, x+1,78, stroke: 1.3)
                }
                plane(cloth.base, 0,92, 45,100, 98,90, 100,100, 0,100)
                plane(trim.base, 4,86, 45,96, 94,85, stroke: 3)
            }
        }.aspectRatio(1, contentMode: .fit)
    }
}

struct PortraitStudio: View {
    @Environment(\.dismiss) private var dismiss
    @State private var avatar: Avatar
    @State private var tab = Tab.face
    private let initial: Avatar
    private let action: String
    private let save: (Avatar) -> Bool

    private enum Tab: String, CaseIterable { case face = "Face", eyes = "Eyes", hair = "Hair", outfit = "Outfit", style = "Style" }

    init(avatar: Avatar, action: String = "Save", save: @escaping (Avatar) -> Bool) {
        _avatar = State(initialValue: avatar)
        initial = avatar
        self.action = action
        self.save = save
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 16) {
                let size = min(228, geometry.size.height * 0.31, geometry.size.width * 0.58)
                HStack(spacing: 12) {
                    Button { avatar = initial } label: {
                        Image(systemName: "arrow.counterclockwise").frame(width: 44, height: 44)
                    }.accessibilityLabel("Revert portrait").disabled(avatar == initial)
                    FacetedPortrait(avatar: avatar).frame(width: size, height: size)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(RPGTheme.gold, lineWidth: 1.5))
                    Button(action: shuffle) {
                        Image(systemName: "dice").frame(width: 44, height: 44)
                    }.accessibilityLabel("Randomize portrait")
                }.font(.title2)
                Picker("Portrait options", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch tab {
                        case .face:
                            colors("Skin tone", Palette.skin, $avatar.skin, displayOrder: Palette.skinOrder)
                            options("Face shape", \.jaw)
                            options("Chin", \.chin)
                            options("Nose", \.nose)
                            sizeSlider(.nose)
                            options("Ears", \.ear)
                            sizeSlider(.ear)
                        case .eyes:
                            colors("Eye color", Palette.irises, $avatar.eyes)
                            sizeSlider(.eye)
                            options("Eyebrows", \.brow)
                            options("Expression", \.expression)
                        case .hair:
                            colors("Hair color", Palette.hair, $avatar.hair)
                            options("Hairstyle", \.cut)
                            options("Facial hair", \.beard)
                        case .outfit:
                            options("Outfit", \.outfit)
                            colors("Main", Palette.cloth, $avatar.dyes.main)
                            colors("Secondary", Palette.cloth, $avatar.dyes.secondary)
                            colors("Trim", Palette.cloth, $avatar.dyes.trim)
                        case .style:
                            detailControls
                            options("Background", \.scene)
                            colors("Sky", Palette.sky, $avatar.sky)
                        }
                    }.padding(16).background(RPGTheme.panel, in: RoundedRectangle(cornerRadius: 16))
                }.id(tab)
            }.padding(.horizontal, 16).padding(.top, 10)
        }
        .rpgPage().tint(RPGTheme.gold)
        .navigationTitle("Portrait creator").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(action) { if save(avatar) { dismiss() } }
            }
        }
    }

    private func sizeSlider(_ feature: Avatar.Feature) -> some View {
        let title = feature.rawValue.capitalized + " size"
        let value = avatar.size(feature)
        return VStack(spacing: 0) {
            HStack {
                Text(title).font(.subheadline.bold())
                Spacer()
                Button("\(value)%") { avatar.resize(feature, to: 100) }
                    .monospacedDigit().accessibilityLabel("Reset \(title.lowercased())")
            }
            Slider(value: Binding(get: { Double(avatar.size(feature)) },
                                  set: { avatar.resize(feature, to: Int($0.rounded())) }),
                   in: 70...135, step: 1)
                .accessibilityLabel(title).accessibilityValue("\(value)%")
        }
    }

    private func toggle(_ item: Avatar.Detail) {
        if item == .plain { avatar.details = [] }
        else if avatar.details.contains(item) { avatar.details.remove(item) }
        else { avatar.details.insert(item) }
    }

    private var detailControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Details").font(.headline)
            HStack(spacing: 8) {
                ForEach(Avatar.Detail.allCases, id: \.self) { item in
                    let selected = item == .plain ? avatar.details.isEmpty : avatar.details.contains(item)
                    Button { toggle(item) } label: {
                        VStack(spacing: 5) {
                            FacetedPortrait(avatar: preview(\.details, item == .plain ? [] : [item]))
                                .scaleEffect(1.65, anchor: UnitPoint(x: 0.56, y: 0.49))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? RPGTheme.gold : .clear, lineWidth: 3))
                                .overlay(alignment: .bottomTrailing) {
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                                            .foregroundStyle(.black, RPGTheme.gold).padding(3)
                                    }
                                }
                            Text(item.rawValue.capitalized).font(.caption.bold())
                                .foregroundStyle(selected ? RPGTheme.gold : RPGTheme.muted)
                        }
                    }
                    .accessibilityLabel(item.rawValue.capitalized)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            ForEach(Avatar.Detail.allCases.filter { avatar.details.contains($0) }, id: \.self) { item in
                colorSlider(item)
            }
        }
    }

    private func colorSlider(_ item: Avatar.Detail) -> some View {
        let title = item.rawValue.capitalized + " color"
        let swatches = DetailColors.swatches
        let current = swatches[DetailColors.index(item, on: avatar)]
        return VStack(spacing: 3) {
            HStack {
                Text(title).font(.subheadline.bold())
                Spacer()
                Circle().fill(Color(rgb: current.rgb)).frame(width: 15, height: 15)
                    .overlay(Circle().stroke(.white.opacity(0.5)))
                Text(current.name).font(.subheadline).foregroundStyle(RPGTheme.muted)
            }
            Slider(value: Binding(get: { Double(DetailColors.index(item, on: avatar)) },
                                  set: { avatar.recolor(item, to: Int($0.rounded())) }),
                   in: 0...Double(swatches.count - 1), step: 1)
                .tint(Color(rgb: current.rgb))
                .accessibilityLabel(title).accessibilityValue(current.name)
            HStack(spacing: 1) {
                ForEach(swatches.indices, id: \.self) { i in
                    Rectangle().fill(Color(rgb: swatches[i].rgb))
                }
            }.frame(height: 5).clipShape(Capsule()).padding(.horizontal, 5)
        }
    }

    private var zoom: CGFloat {
        switch tab {
        case .face: 1.85
        case .eyes: 2.5
        case .outfit: 1.5
        default: 1
        }
    }

    private var focus: UnitPoint {
        switch tab {
        case .outfit: .bottom
        case .eyes: UnitPoint(x: 0.68, y: 0.39)
        default: UnitPoint(x: 0.56, y: 0.52)
        }
    }

    private func options<T>(_ title: String, _ key: WritableKeyPath<Avatar, T>) -> some View
        where T: RawRepresentable & CaseIterable & Hashable, T.RawValue == String {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            let columns = min(5, T.allCases.count)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 10) {
                ForEach(Array(T.allCases), id: \.self) { value in
                    let selected = avatar[keyPath: key] == value
                    Button { avatar[keyPath: key] = value } label: {
                        VStack(spacing: 5) {
                            FacetedPortrait(avatar: preview(key, value))
                                .scaleEffect(zoom, anchor: focus)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? RPGTheme.gold : .clear, lineWidth: 3))
                            Text(value.rawValue == "T-shirt" ? value.rawValue : value.rawValue.capitalized).font(.caption.bold()).minimumScaleFactor(0.7)
                                .foregroundStyle(selected ? RPGTheme.gold : RPGTheme.muted)
                        }.frame(maxWidth: .infinity)
                    }.accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.frame(maxWidth: 350)
        }
    }

    private func preview<T>(_ key: WritableKeyPath<Avatar, T>, _ value: T) -> Avatar {
        var result = avatar
        result[keyPath: key] = value
        return result
    }

    private func colors(_ title: String, _ palette: [Palette], _ index: Binding<Int>, displayOrder: [Int]? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(palette.color(index.wrappedValue).name).font(.subheadline).foregroundStyle(RPGTheme.muted)
            }
            let order = displayOrder ?? Array(palette.indices)
            let columns = order.count > 8 ? 5 : order.count
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 4) {
                ForEach(order, id: \.self) { i in
                    let selected = i == index.wrappedValue
                    Button { index.wrappedValue = i } label: {
                        Circle().fill(Color(rgb: palette[i].base)).padding(4)
                            .overlay(Circle().strokeBorder(selected ? RPGTheme.gold : .white.opacity(0.18),
                                                           lineWidth: selected ? 2 : 1))
                            .frame(maxWidth: 42, maxHeight: 42).frame(maxWidth: .infinity, minHeight: 44)
                    }.accessibilityLabel(palette[i].name).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private func shuffle() {
        avatar.jaw = Avatar.Jaw.allCases.randomElement()!
        avatar.expression = Avatar.Expression.allCases.randomElement()!
        avatar.cut = Avatar.Cut.allCases.randomElement()!
        avatar.beard = Avatar.Beard.allCases.randomElement()!
        avatar.details = Set(Avatar.Detail.allCases.filter { $0 != .plain && Bool.random() })
        avatar.nose = Avatar.Nose.allCases.randomElement()!
        avatar.ear = Avatar.Ear.allCases.randomElement()!
        avatar.brow = Avatar.Brow.allCases.randomElement()!
        avatar.chin = Avatar.Chin.allCases.randomElement()!
        avatar.skin = Palette.skin.indices.randomElement()!
        avatar.hair = Palette.hair.indices.randomElement()!
        avatar.scene = Avatar.Scene.allCases.randomElement()!
        avatar.sky = Palette.sky.indices.randomElement()!
        avatar.eyes = Palette.irises.indices.randomElement()!
        avatar.outfit = Avatar.Outfit.allCases.randomElement()!
        let colors = Palette.cloth.indices.shuffled()
        avatar.dyes = Avatar.Dyes(main: colors[0], secondary: colors[1], trim: colors[2])
    }
}

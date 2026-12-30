import Foundation
import CoreGraphics
import CoreText

enum GiftDesign: String, CaseIterable {
    case ribbon = "Ribbon burst", astral = "Starfall", phoenix = "Phoenix"

    static func random(excluding previous: GiftDesign? = nil) -> GiftDesign {
        allCases.filter { $0 != previous }.randomElement() ?? .ribbon
    }
}

// Fixed examples for playback. No rolls, inventory writes or progression changes.
enum GiftSample: String, CaseIterable {
    case ordinary = "Common", uncommon = "Uncommon", rare = "Rare"
    case five = "Epic", ten = "Legendary", surprise = "Surprise"

    // The wrapping represents the earned present, independently of the drop.
    var wrap: (face: Int, edge: Int, shade: Int, lid: Int, top: Int, halo: Int) {
        switch self {
        case .ordinary, .surprise: (0x97a8bf, 0xe1eeff, 0x51637f, 0xb9cce3, 0xe8f2ff, 0xcad6e8)
        case .uncommon: (0x308460, 0x81d6a1, 0x123f36, 0x49a776, 0x91e5af, 0x83dfa5)
        case .rare: (0x2064b7, 0x65bdff, 0x12376d, 0x368aeb, 0x86cfff, 0x70bbff)
        case .five: (0x7538b7, 0xc58cff, 0x391b6c, 0x9853d6, 0xd29aff, 0xc895ff)
        case .ten: (0xcb7311, 0xffbe33, 0x80400a, 0xf29c15, 0xffdf73, 0xffbd37)
        }
    }

    var header: String {
        switch self {
        case .ordinary, .uncommon, .rare, .surprise: "QUEST COMPLETE"
        case .five: "ORGANIZED   ·   RANK V"
        case .ten: "ORGANIZED   ·   RANK X"
        }
    }
    var tier: String { self == .surprise ? "LEGENDARY" : rawValue.uppercased() }
    var prize: String {
        switch self {
        case .ordinary: "Coffee break"
        case .uncommon: "Reading time"
        case .rare: "Dinner out"
        case .five: "Movie night"
        case .ten: "A new game"
        case .surprise: "$100 hobby fund"
        }
    }
    var accent: Int { self == .surprise ? 0xffbd37 : wrap.halo }
    var opening: Double {
        switch self {
        case .ordinary: 0.74
        case .uncommon: 0.82
        case .rare: 0.94
        case .five: 1.04
        case .ten: 1.24
        case .surprise: 1.66
        }
    }
}

private func unit(_ n: CGFloat) -> CGFloat { min(1, max(0, n)) }
private func ease(_ n: CGFloat) -> CGFloat { 1 - pow(1 - unit(n), 3) }
private func rgb(_ v: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255,
            blue: CGFloat(v & 255) / 255, alpha: unit(alpha))
}

struct PresentArt {
    let c: CGContext
    let design: GiftDesign
    let sample: GiftSample
    var wrapping: GiftSample? = nil
    var rewardIcon: CGImage? = nil
    var astral: Bool { design == .astral }
    var accent: Int { sample.accent }
    var gold: Int { 0xffc451 }
    var white: Int { 0xfff3bf }

    private func group(_ x: CGFloat = 0, _ y: CGFloat = 0, angle: CGFloat = 0,
                       scale: CGFloat = 1, alpha: CGFloat = 1, _ draw: () -> Void) {
        guard scale > 0, alpha > 0 else { return }
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: angle)
        c.scaleBy(x: scale, y: scale)
        if alpha < 1 { c.setAlpha(alpha); c.beginTransparencyLayer(auxiliaryInfo: nil) }
        draw()
        if alpha < 1 { c.endTransparencyLayer() }
        c.restoreGState()
    }

    private func shape(_ points: [CGFloat], _ color: Int, width: CGFloat = 0, alpha: CGFloat = 1) {
        c.beginPath()
        c.move(to: CGPoint(x: points[0], y: points[1]))
        for i in stride(from: 2, to: points.count, by: 2) {
            c.addLine(to: CGPoint(x: points[i], y: points[i+1]))
        }
        if width > 0 {
            c.setStrokeColor(rgb(color, alpha)); c.setLineWidth(width); c.strokePath()
        } else {
            c.setFillColor(rgb(color, alpha)); c.fillPath()
        }
    }

    private func ring(_ radius: CGFloat, _ color: Int, width: CGFloat = 1, alpha: CGFloat = 1) {
        c.setLineWidth(width)
        c.setStrokeColor(rgb(color, alpha))
        c.strokeEllipse(in: CGRect(x: -radius, y: -radius, width: 2*radius, height: 2*radius))
    }

    private func glow(_ radius: CGFloat, _ color: Int, _ opacity: CGFloat) {
        guard radius > 0, opacity > 0 else { return }
        let colors = [rgb(color, opacity), rgb(color, opacity * 0.34), rgb(color, 0)] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.44, 1]) else { return }
        c.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
    }

    private func sparkle(_ radius: CGFloat, _ color: Int) {
        let k = radius * 0.18
        shape([0,-radius,k,-k,radius*0.72,0,k,k,0,radius,-k,k,-radius*0.72,0,-k,-k], color)
    }

    private func text(_ message: String, y: CGFloat, font: String, size: CGFloat, tracking: CGFloat, color: Int) {
        let attributes = [
            kCTFontAttributeName: CTFontCreateWithName(font as CFString, size, nil),
            kCTForegroundColorAttributeName: rgb(color),
            kCTKernAttributeName: tracking
        ] as CFDictionary
        let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, message as CFString, attributes))
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        group(0, y) {
            c.scaleBy(x: 1, y: -1)
            c.textMatrix = .identity
            c.textPosition = CGPoint(x: -(w - tracking)/2, y: 0)
            CTLineDraw(line, c)
        }
    }

    private func box() {
        let face = (wrapping ?? sample).wrap.face
        let light = (wrapping ?? sample).wrap.edge
        let shadow = (wrapping ?? sample).wrap.shade
        shape([-76,-32, 24,-16, 76,-36, 74,49, 24,74, -74,57], shadow)
        shape([-76,-32, 24,-16, 24,74, -74,57], face)
        shape([-74,57, -75,-19, 21,0], light, alpha: 0.33)
        shape([24,74, 24,-16, 76,-36, 74,49, 24,74, -74,57, -76,-32], light, width: 1.6)
        shape([-76,-31, -28,-53, 76,-36, 24,-13], 0x090e20)
        shape([-76,-31, -28,-53, 76,-36, 24,-13, -76,-31], gold, width: 2)
        shape([-69,51, -70,-21, 18,-6, 18,65, -69,51], gold, width: 1, alpha: 0.78)
        shape([31,-9, 70,-24, 68,45, 31,63, 31,-9], gold, width: 1, alpha: 0.55)
        for i in 0..<2 {
            group(i == 0 ? -74 : 24, i == 0 ? 57 : 74) {
                c.scaleBy(x: i == 0 ? 1 : -1, y: 1)
                shape([0,0, 0,-19, 6,-13, 6,-6, 15,-5, 20,i == 0 ? 3 : -3], gold)
            }
        }
        if design == .phoenix {
            shape([-73,4, -25,21, 23,19, 73,-4, 73,4, 23,29, -25,31, -73,13], 0x9c4819)
            shape([-73,4, -25,21, 23,19, 73,-4], gold, width: 4)
            group(-25, 21) {
                shape([-26,-20, 0,-16, 26,-20, 21,9, 0,32, -21,9], gold)
                shape([-21,-15, 0,-11, 21,-15, 17,7, 0,26, -17,7], 0x251935)
                shape([0,20, -12,8, -13,-5, -6,1, 1,-18, 6,2, 13,-5, 11,8], 0xff7a30)
                shape([0,17, -7,7, 0,-6, 6,7], white)
            }
        } else if astral {
            shape([-74,-27, -24,4, 23,-10, 23,2, -24,23, -74,-14], 0xc58136)
            shape([-74,56, -24,21, 24,72, 24,62, -24,10, -74,47], gold)
            group(-24, 17) {
                shape([0,-27, 23,0, 0,27, -23,0], gold)
                shape([0,-22, 18,0, 0,22, -18,0], shadow)
                sparkle(16, white)
            }
        } else {
            shape([-37,-24, -15,-20, -15,67, -37,63], 0xe59a29)
            shape([-34,-22, -24,-20, -24,65, -34,63], gold)
            shape([-37,-22, -37,63, -15,67], white, width: 1.4)
            shape([44,-21, 55,-26, 55,58, 44,64], 0xac6120)
            shape([44,-21, 48,-23, 48,61, 44,64], gold)
            group(-26, 17) {
                ring(15, 0x93511b, width: 5)
                c.setFillColor(rgb(0x10192b)); c.fillEllipse(in: CGRect(x: -14, y: -14, width: 28, height: 28))
                ring(14, white, width: 2)
                sparkle(11, gold)
            }
        }
    }

    private func wings(_ spread: CGFloat) {
        for side: CGFloat in [-1, 1] {
            group(0, -37) {
                c.scaleBy(x: side, y: 1)
                group(angle: -0.28 * spread, scale: 1 + spread * 0.85) {
                    for i in (0..<4).reversed() {
                        let row = CGFloat(i)
                        group(0, row*3, angle: row * 0.14, scale: 1 - row * 0.09) {
                            shape([0,0, 28,-14, 55,-26, 88,-58, 80,-28, 62,-11, 35,-2], 0x973b18)
                            shape([0,0, 28,-14, 55,-26, 88,-58, 75,-33, 58,-17], gold)
                            shape([2,-2, 55,-26, 88,-58, 59,-22], white)
                        }
                    }
                }
            }
        }
    }

    private func lid() {
        shape([-81,-42, -28,-65, 81,-47, 81,-26, 24,-1, -81,-19], (wrapping ?? sample).wrap.shade)
        shape([-81,-42, -28,-65, 81,-47, 24,-22], (wrapping ?? sample).wrap.top)
        shape([-81,-42, 24,-22, 24,-1, -81,-19], (wrapping ?? sample).wrap.lid)
        shape([-81,-42, 24,-22, 81,-47, 81,-26, 24,-1, -81,-19, -81,-42, -28,-65, 81,-47], gold, width: 2)
        shape([-39,-12, -39,-34, 14,-58, 37,-54, -14,-30, -14,-8], gold)
        shape([-39,-34, 14,-58, 21,-57, -32,-33, -32,-11, -39,-12], white)
        shape([-61,-51, 43,-31, 43,-9, 56,-15, 56,-36, -47,-57], 0xce7621)
        shape([-61,-51, 43,-31, 56,-36, -47,-57], white)
        if design == .phoenix {
            shape([-16,-43, -31,-69, -12,-63, 0,-94, 13,-63, 29,-68, 14,-43, 0,-30], gold)
            shape([0,-84, 12,-51, 0,-35, -12,-51], 0xc94018)
            shape([0,-84, 0,-45, -12,-51], 0xff8834)
            shape([0,-68, 7,-51, 0,-42, -6,-51], white)
        } else if astral {
            group(0,-55) {
                shape([-37,4, -42,-25, -14,-11, 0,-42, 13,-11, 41,-25, 33,4, 0,13], gold)
                shape([-36,-17, -14,-6, 0,-30, 14,-6, 35,-17, 27,0, 0,9, -30,0], 0x753e20)
                shape([0,-33, 13,-9, 0,9, -13,-9], 0xa99bff)
                shape([0,-33, 0,-5, -13,-9], 0xffebff)
                shape([0,-5, 13,-9, 0,9], 0x5b3abd)
            }
        } else {
            group(-3,-50) {
                for side: CGFloat in [-1,1] {
                    group(angle: side * -0.09) {
                        c.scaleBy(x: side, y: 1)
                        shape([0,4, 24,-30, 43,-33, 55,-17, 46,0, 25,7], 0xb86019)
                        shape([4,0, 24,-30, 43,-33, 54,-18, 36,-21], gold)
                        shape([5,0, 36,-21, 52,-18, 41,-9], 0x71381d)
                        shape([1,1, 42,-10, 55,-17, 46,0, 25,7], 0xffda67)
                        shape([3,2, 37,9, 53,25, 35,19, 30,28], 0xf6af34)
                        shape([9,-5, 26,-29, 43,-32], white, width: 2)
                    }
                }
                shape([-12,-9, 2,-15, 14,-8, 11,7, -6,9], gold)
                shape([-12,-9, 2,-15, 14,-8, -3,-5, -6,9], white)
            }
        }
    }


    private func drawCracks(_ charge: CGFloat) {
        c.saveGState()
        defer { c.restoreGState() }
        glow(122, gold, 0.46*charge)
        c.setShadow(offset: .zero, blur: 9, color: rgb(gold))
        let cracks: [[CGFloat]] = [
            [-27,10,-43,-3,-39,-14,-55,-20,-49,-39],
            [-23,16,3,6,-2,-4,17,-11,10,-28,33,-46],
            [-27,22,-47,30,-44,39,-61,46,-61,58],
            [-24,22,-12,35,-18,45,4,52,0,69],
            [27,27,42,17,41,6,56,-3,53,-19,70,-27]
        ]
        for (i,points) in cracks.enumerated() {
            let n = Int(unit(charge*1.6-CGFloat(i)*0.14)*CGFloat(points.count/2))*2
            if n >= 4 {
                let path = Array(points.prefix(n))
                shape(path, 0xb3650b, width: 2+charge*4, alpha: charge)
                shape(path, 0xfffaac, width: 1+charge*2.5)
            }
        }
        glow(61, white, 0.44*charge)
    }

    func wrapped() {
        if design == .phoenix { wings(0) }
        box()
        lid()
        if sample == .surprise { drawCracks(1) }
    }

    private func medal() {
        glow(100, accent, 0.36)
        let dark = 0x111626
        if sample != .ordinary {
            for side: CGFloat in [-1,1] {
                group {
                    c.scaleBy(x: side, y: 1)
                    for i in 0..<4 {
                        let j = CGFloat(i)
                        group(42, j*11-7, angle: -0.23+j*0.09, scale: 1-j*0.13) {
                            shape([0,-7, 35,-11, 71,-28, 57,-8, 28,5, 0,8], accent)
                            shape([0,-7, 35,-11, 71,-28, 32,-4], white)
                            shape([4,5, 34,-5, 57,-8, 28,5, 0,8], dark, alpha: 0.4)
                        }
                    }
                }
            }
        }
        let radius: CGFloat = 54
        c.setFillColor(rgb(dark))
        c.fillEllipse(in: CGRect(x: -radius,y: -radius,width: radius*2,height: radius*2))
        ring(53, accent, width: 4)
        ring(46, accent, alpha: 0.7)
        for i in 0..<32 {
            group(angle: CGFloat(i) * .pi/16) {
                shape([-1,-49, 0,-52, 1,-49], white)
            }
        }
        glow(45, accent, 0.28)
        if let icon = rewardIcon {
            let scale = 54 / CGFloat(max(icon.width, icon.height))
            let w = CGFloat(icon.width) * scale, h = CGFloat(icon.height) * scale
            c.saveGState()
            c.scaleBy(x: 1, y: -1)
            c.draw(icon, in: CGRect(x: -w/2, y: -h/2, width: w, height: h))
            c.restoreGState()
            return
        }
        switch sample {
        case .ordinary:
            shape([-23,-7, 17,-7, 14,14, 6,20, -12,20, -20,14], accent)
            shape([17,-4, 27,-4, 27,6, 15,12], accent, width: 4)
            shape([-27,24, 23,24], accent, width: 3)
            for x: CGFloat in [-12,0,12] { shape([x,-13,x-3,-19,x+1,-25,x,-31], white, width: 2) }
        case .uncommon:
            for side: CGFloat in [-1,1] {
                group {
                    c.scaleBy(x: side,y: 1)
                    shape([2,-15, 13,-21, 29,-22, 29,16, 14,17, 2,23], accent)
                    shape([7,-6, 15,-10, 24,-11], dark, width: 2)
                    shape([7,3, 15,-1, 24,-2], dark, width: 2)
                }
            }
        case .rare:
            shape([-29,10, -27,0, -20,-12, -9,-18, 9,-18, 20,-12, 27,0, 29,10], accent)
            shape([-33,15, 33,15, 23,21, -23,21], accent)
            shape([-19,1, -15,-7, -9,-11], white, width: 3)
            group(0,-24) { ring(3,accent,width: 4) }
        case .five:
            shape([-27,-8, 27,-8, 27,22, -27,22], accent)
            shape([-27,-14, -27,-23, 26,-31, 27,-22], accent)
            for x: CGFloat in [-20,-7,6,19] { shape([x,-14-(x+27)*0.15, x-6,-23-(x+27)*0.15], dark, width: 4) }
            shape([-5,-2, 10,7, -5,16], dark)
        case .ten:
            shape([-35,15, -28,-14, -17,-21, -7,-18, 7,-18, 17,-21, 28,-14, 35,15, 29,23, 22,21, 12,10, -12,10, -22,21, -29,23], accent)
            shape([-24,-4, -9,-4], dark, width: 5)
            shape([-16,-11, -16,3], dark, width: 5)
            for i: CGFloat in [-1,1] { group(16+i*5,-4-i*4) { ring(2, dark, width: 3) } }
        case .surprise:
            for i in 0..<5 {
                group(angle: CGFloat(i) * .pi * 0.4) {
                    shape([0,0,-11,-15,0,-39], white)
                    shape([0,0,0,-39,11,-15], accent)
                }
            }
        }
    }

    private func particles(_ t: CGFloat) {
        let count = sample == .ordinary ? 24 : 72
        for i in 0..<count {
            let age = t - CGFloat((i*17)%13) * 0.009
            let life = 0.59 + CGFloat(i%11) * 0.077
            guard age >= 0 && age < life else { continue }
            let angle = CGFloat(i) * 2.39996
            let speed = 110 + CGFloat(i*37%390)
            let r = speed * age * (1 - 0.32*age)
            let x = cos(angle)*r
            let y = design == .phoenix ? sin(angle)*r - 142*age : sin(angle)*r + 225*age*age - 94*age
            let color = i%3 == 0 ? white : accent
            group(x,y,angle: angle+age*CGFloat(3+i%7),alpha: unit((life-age)*3)) {
                if i%4 == 0 { sparkle(CGFloat(4+i%9), color) }
                else if design == .phoenix {
                    shape([0,10, -4,2, -2,-8, 3,-15, 2,-5, 5,0], i%2 == 0 ? gold : accent)
                    shape([0,7, -1,0, 2,-5, 2,2], white)
                }
                else if astral { shape([0,-10,2,0,0,7,-2,0],color) }
                else {
                    c.scaleBy(x: cos(age*14+angle),y: 1)
                    shape([-3,-6,3,-6,3,6,-3,6],color)
                }
            }
        }
    }

    // Draw in a 360 × 420 area with a downward-positive Y axis.
    func render(time t: CGFloat, still: Bool = false) {
        let burst = CGFloat(sample.opening)
        let u = t - burst
        let special = sample == .surprise
        let charge = special ? unit((t-0.93)/0.67) : unit((u+0.32)/0.32)
        let reveal = ease((u-0.13)/0.53)
        let giftTint = (wrapping ?? sample).wrap.halo
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: 180, y: 195)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        group(alpha: ease(t/0.35)) {
            text(wrapping == nil ? sample.header : "QUEST COMPLETE", y: -150, font: "AvenirNext-DemiBold", size: 12, tracking: 2.5, color: 0xf7e5bf)
            for side: CGFloat in [-1,1] {
                group(side*116, -155) { sparkle(5,gold) }
            }
        }
        glow(169, u < 0 ? giftTint : accent, 0.16 + charge * 0.15)
        if astral || u >= 0 {
            let color = u < 0 ? giftTint : accent
            let r: CGFloat = astral ? 118 : 91
            group(angle: t * 0.34, scale: astral ? ease(t/0.53) : ease(u/0.63)) {
                ring(r,color,alpha: 0.43)
                if astral { ring(r-6,color,alpha: 0.29) }
                for i in 0..<48 {
                    group(angle: CGFloat(i) * .pi/24) {
                        if i%6 == 0 { group(0,-r) { sparkle(8,color) } }
                        else { shape([0,-r,0,-r+3],color,width: 1,alpha: 0.48) }
                    }
                }
            }
        }
        for i in 0..<28 {
            let a = CGFloat(i) * 2.4
            let r = CGFloat(88 + i*13%79)
            let shimmer = (sin(5*t + a) + 1)/2
            group(r*cos(a),r*sin(a)*0.76-9*t+10,alpha: 0.18+shimmer*0.75) {
                sparkle((i%3 == 0 ? 6 : 2)*shimmer+1,u < 0 ? giftTint : accent)
            }
        }
        if !still && u < 0.5 {
            let fall = unit(t/0.31)
            let bounce = max(0, 1-abs(t-0.41)/0.10)
            let shakeEnd: CGFloat = special ? 0.84 : burst
            let shake = unit((t-0.46)/0.16)*unit((shakeEnd-t)/0.08)
            let flight = max(0,u)
            let y = design == .phoenix
                ? 14 + 155*(1-ease(fall)) - bounce*9 - charge*12
                : 14-183*(1-fall*fall)-bounce*13-charge*(astral ? 15 : 4)
            let turn = sin(t*48)*0.085*shake
            group(shake*sin(t*67)*3, y, angle: turn, scale: 0.97+0.07*charge, alpha: ease(t/0.13)) {
                if design == .phoenix {
                    group(0, -flight*166, alpha: unit(1-flight/0.5)) {
                        wings(0.27*charge + 0.73*ease(flight/0.31))
                    }
                }
                group(0, 430*flight*flight+105*flight, angle: -flight*0.3,
                      scale: 1-unit(flight/0.6), alpha: unit(1-flight/0.42)) { box() }
                let drift: CGFloat = design == .phoenix ? 0 : (astral ? -185 : 235)
                let spin: CGFloat = design == .phoenix ? 0 : (astral ? -3.8 : 5)
                group(flight*drift, -flight*625 + 320*flight*flight,
                      angle: flight*spin, alpha: unit((0.45-flight)/0.24)) { lid() }
                if special && charge > 0 && u < 0 {
                    drawCracks(charge)
                }
            }
        }
        if u >= 0 {
            if !still {
                let flash = unit(1-u/0.57)
                for i in 0..<24 {
                    group(angle: CGFloat(i)*(.pi/12)+0.18*u, scale: ease(u/0.17), alpha: flash) {
                        shape([-4,0, 0,-CGFloat(125+i*53%135), 5,0],i%2 == 0 ? white : accent,alpha: 0.63)
                    }
                }
                glow(191,accent,flash)
                glow(100,0xfff8df,unit(1-u/0.32))
                particles(u)
            }
            let pop = sin(.pi*unit((u-0.28)/0.35))*0.13
            group(0, (1-reveal)*44, angle: -0.38*(1-reveal),scale: reveal+pop) { medal() }
            group(0, 14*(1-reveal),alpha: ease((u-0.32)/0.36)) {
                text(sample.tier,y: 137,font: "AvenirNext-Bold",size: 14,tracking: 3.4,color: accent)
                if wrapping == nil { text(sample.prize,y: 174,font: "Georgia-Bold",size: 26,tracking: 0,color: 0xfffaf0) }
            }
        }
    }
}

#if DEBUG
#if os(iOS)
import SwiftUI

struct PresentPreview: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var design = GiftDesign.random()
    @State private var sample: GiftSample = ProcessInfo.processInfo.arguments.contains("--preview-surprise") ? .surprise : .ordinary
    @State private var start = Date()
    @State private var finished = false
    @State private var impact = 0

    private func play() {
        // Choose once per reveal, independently of the selected reward.
        design = GiftDesign.random(excluding: design)
        finished = false
        start = .now
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Reward preview").font(.headline)
                Spacer()
                Button("Done") { dismiss() }.frame(minHeight: 44)
            }
            Text("Reward level").font(.subheadline.weight(.medium)).foregroundStyle(RPGTheme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 3) {
                ForEach(GiftSample.allCases.filter { $0 != .surprise }, id: \.self) { tier in
                    Button {
                        sample = tier
                        play()
                    } label: {
                        VStack(spacing: 3) {
                            Canvas { context, size in
                                context.withCGContext { cg in
                                    let scale = min(size.width/178, size.height/180)
                                    cg.translateBy(x: size.width/2, y: size.height/2 + 8*scale)
                                    cg.scaleBy(x: scale, y: scale)
                                    PresentArt(c: cg, design: design, sample: tier).wrapped()
                                }
                            }.frame(height: 48)
                            Text(tier.rawValue).font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.65)
                                .foregroundStyle(Color(cgColor: rgb(tier.accent)))
                        }
                        .padding(.vertical,6)
                        .background(sample == tier ? RPGTheme.slate : .clear, in: RoundedRectangle(cornerRadius: 10))
                    }.accessibilityAddTraits(sample == tier ? .isSelected : [])
                }
            }
            if sample == .surprise {
                Text("Common present · Surprise Legendary").font(.subheadline).foregroundStyle(RPGTheme.gold)
            }
            Spacer(minLength: 0)
            TimelineView(.animation(minimumInterval: 1/60, paused: finished || reduceMotion)) { frame in
                Canvas { context, size in
                    let scale = min(size.width/360, size.height/420)
                    let elapsed = max(0,frame.date.timeIntervalSince(start))
                    let time = finished || reduceMotion ? sample.opening+1.3 : elapsed
                    context.withCGContext { cg in
                        cg.translateBy(x: (size.width-scale*360)/2, y: (size.height-scale*420)/2)
                        cg.scaleBy(x: scale, y: scale)
                        PresentArt(c: cg, design: design, sample: sample).render(time: time, still: reduceMotion)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(sample.header). \(sample.tier) reward. \(sample.prize)")
            .allowsHitTesting(false)
            Spacer(minLength: 0)
            Button {
                if finished || reduceMotion { play() } else { finished = true }
            } label: {
                let replay = finished || reduceMotion
                Label(replay ? "Replay" : "Skip", systemImage: replay ? "arrow.clockwise" : "forward.end.fill")
                    .frame(maxWidth: .infinity, minHeight: 44).font(.headline)
            }.buttonStyle(.borderedProminent).foregroundStyle(RPGTheme.paper)
            Text("Preview only · No rewards are spent or earned.")
                .font(.footnote).foregroundStyle(RPGTheme.muted)
        }
        .padding(.horizontal, 16).padding(.bottom, 12)
        .background(RPGTheme.paper.opacity(0.95).ignoresSafeArea())
        .presentationBackground(.clear)
        .preferredColorScheme(.dark).tint(RPGTheme.gold)
        .sensoryFeedback(.impact(weight: .heavy), trigger: impact)
        .onChange(of: reduceMotion) { play() }
        .task(id: start) {
            guard !reduceMotion else { return }
            do {
                try await Task.sleep(for: .seconds(sample.opening))
                guard !finished else { return }
                impact += 1
                try await Task.sleep(for: .seconds(1.3))
                finished = true
            } catch { return }
        }
    }
}
#endif
#endif

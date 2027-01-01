import SceneKit
import SwiftUI
import UIKit

/// The sculpted body in body.mesh. scripts/sculpt_body.py makes the file and
/// describes its format.
struct BodyMesh {
    var points: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var shades: [Float] = []
    /// Triangle corners by part.
    var parts: [BodyPart: [UInt16]] = [:]

    static let bundled = Bundle.main.url(forResource: "body", withExtension: "mesh")
        .flatMap { try? Data(contentsOf: $0) }.flatMap { BodyMesh([UInt8]($0)) }

    init?(_ bytes: [UInt8]) {
        var at = 0
        func has(_ count: Int) -> Bool { count >= 0 && at + count <= bytes.count }
        func short() -> UInt16 { defer { at += 2 }; return UInt16(bytes[at]) | UInt16(bytes[at + 1]) << 8 }
        func long() -> Int { let low = Int(short()); return low | Int(short()) << 16 }
        func length() -> Float { Float(Int16(bitPattern: short())) / 10_000 }
        func unit() -> Float { defer { at += 1 }; return Float(Int8(bitPattern: bytes[at])) / 127 }

        guard has(12), bytes[0..<4].elementsEqual("BODY".utf8) else { return nil }
        at = 4
        let count = long(), partCount = long()
        guard has(count * 10) else { return nil }
        points.reserveCapacity(count); normals.reserveCapacity(count); shades.reserveCapacity(count)
        for _ in 0..<count {
            points.append(SIMD3(length(), length(), length()))
            normals.append(SIMD3(unit(), unit(), unit()))
            shades.append(Float(bytes[at]) / 255); at += 1
        }
        for _ in 0..<partCount {
            guard has(1), has(1 + Int(bytes[at]) + 4) else { return nil }
            let end = at + 1 + Int(bytes[at])
            guard let part = BodyPart(rawValue: String(decoding: bytes[(at + 1)..<end], as: UTF8.self)) else { return nil }
            at = end
            let corners = long()
            guard has(corners * 2) else { return nil }
            parts[part] = (0..<corners).map { _ in short() }
        }
    }
}

/// Lets the organs show while the body faces the viewer, by fading the skin of
/// the chest and belly. It runs before every frame, so it follows each turn.
final class OrganWindow: NSObject, SCNSceneRendererDelegate {
    static let skin: Set<BodyPart> = [.chest, .belly]
    let figure = SCNNode()
    var skins: [SCNNode] = [], organs: [SCNNode] = []
    var reduceMotion = false
    /// How much the organs show, from 0 to 1.
    private(set) var shown: CGFloat = -1

    /// All of it up to 30 degrees either way, and nothing from 55.
    static func share(facing: Float, reduceMotion: Bool) -> CGFloat {
        let degrees = CGFloat(acos(max(-1, min(1, facing)))) * 180 / .pi
        if reduceMotion { return degrees < 42 ? 1 : 0 }
        return max(0, min(1, (55 - degrees) / 25))
    }

    func update() {
        let share = Self.share(facing: figure.presentation.simdWorldTransform.columns.2.z, reduceMotion: reduceMotion)
        guard share != shown else { return }
        shown = share
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        for skin in skins {
            // Physically based materials ignore their own transparency.
            skin.opacity = 1 - 0.72 * share
            skin.geometry?.firstMaterial?.writesToDepthBuffer = share == 0
        }
        for organ in organs { organ.isHidden = share == 0 }
        SCNTransaction.commit()
    }

    func renderer(_ renderer: any SCNSceneRenderer, didApplyAnimationsAtTime time: TimeInterval) { update() }
}

/// A body to turn with a sideways drag, zoom with a pinch, and tap where it hurts.
struct Body3D: UIViewRepresentable {
    /// The chosen part, if any. A tap sets it every time, also to the same part.
    @Binding var part: BodyPart?
    /// Parts that hurt already.
    var aches: Set<BodyPart> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> BodySceneView { BodySceneView() }

    func updateUIView(_ view: BodySceneView, context: Context) {
        view.choose = { part = $0 }
        view.reduceMotion = reduceMotion
        view.show(part, aches: aches)
    }
}

final class BodySceneView: SCNView, UIGestureRecognizerDelegate {
    var choose: (BodyPart) -> Void = { _ in }
    var reduceMotion = false { didSet { window3D.reduceMotion = reduceMotion } }

    private let window3D = OrganWindow(), eye = SCNNode()
    private var figure: SCNNode { window3D.figure }
    private var materials: [BodyPart: SCNMaterial] = [:]
    private var part: BodyPart?, aches: Set<BodyPart> = []
    private var shown = false
    /// How far the body is turned, in radians. It heads there with some momentum.
    private var turn: Float = 0
    private var zoom: CGFloat = 1
    private static let middle: Float = 0.9, halfHeight = 0.95

    init() {
        super.init(frame: .zero, options: nil)
        backgroundColor = .clear
        antialiasingMode = .multisampling4X
        scene = SCNScene()
        build()

        let pan = UIPanGestureRecognizer(target: self, action: #selector(turned))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        addGestureRecognizer(pan)
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinched)))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))

        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        accessibilityIdentifier = "body3D"
        accessibilityLabel = "Body"
        accessibilityHint = "Swipe up or down to turn it. Choose a part by name below."
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    private func build() {
        guard let root = scene?.rootNode, let mesh = BodyMesh.bundled else { return }
        let shades: [Float] = mesh.shades.flatMap { [$0, $0, $0, 1] }
        let sources = [
            SCNGeometrySource(vertices: mesh.points.map { SCNVector3($0) }),
            SCNGeometrySource(normals: mesh.normals.map { SCNVector3($0) }),
            SCNGeometrySource(data: shades.withUnsafeBytes { Data($0) }, semantic: .color, vectorCount: mesh.shades.count,
                              usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        ]
        for (part, corners) in mesh.parts {
            let geometry = SCNGeometry(sources: sources, elements: [SCNGeometryElement(indices: corners, primitiveType: .triangles)])
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.isDoubleSided = true // Hides hairline cracks between facets.
            material.roughness.contents = 0.9
            material.metalness.contents = 0
            material.diffuse.contents = Self.plain(part)
            geometry.materials = [material]
            materials[part] = material
            let node = SCNNode(geometry: geometry)
            node.name = part.rawValue
            figure.addChildNode(node)
            if BodyPart.organs.contains(part) { window3D.organs.append(node) }
            if OrganWindow.skin.contains(part) { window3D.skins.append(node) }
        }
        root.addChildNode(figure)
        window3D.update()
        delegate = window3D

        func light(_ type: SCNLight.LightType, _ intensity: CGFloat, pitch: Float = 0, yaw: Float = 0) {
            let node = SCNNode()
            node.light = SCNLight()
            node.light?.type = type
            node.light?.intensity = intensity
            node.eulerAngles = SCNVector3(pitch, yaw, 0)
            root.addChildNode(node)
        }
        // Mostly from one side, so that every facet has its own tone.
        light(.ambient, 230)
        light(.directional, 1250, pitch: -0.75, yaw: -0.7)
        light(.directional, 420, pitch: -0.1, yaw: 1.2)

        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = Self.halfHeight
        camera.zNear = 0.1
        eye.camera = camera
        eye.position = SCNVector3(0, Self.middle, 3)
        root.addChildNode(eye)
        pointOfView = eye
    }

    // MARK: Colours

    private static let slate = UIColor(red: 0.42, green: 0.50, blue: 0.61, alpha: 1)
    private static let pale = UIColor(red: 0.84, green: 0.81, blue: 0.73, alpha: 1)
    private static func plain(_ part: BodyPart) -> UIColor { BodyPart.organs.contains(part) ? pale : slate }
    private static let chosen = UIColor(RPGTheme.gold)
    private static let aching = UIColor(RPGTheme.damage)

    func show(_ part: BodyPart?, aches: Set<BodyPart>) {
        let old = self.part
        guard part != old || aches != self.aches else { return }
        self.part = part; self.aches = aches
        SCNTransaction.begin()
        SCNTransaction.animationDuration = !shown || reduceMotion ? 0 : 0.2
        for (piece, material) in materials {
            material.diffuse.contents = piece == part ? Self.chosen : aches.contains(piece) ? Self.aching : Self.plain(piece)
        }
        SCNTransaction.commit()
        shown = true
        // A part chosen by name may be out of sight.
        guard let part, part != old else { return }
        let side: Float = part.atBack ? .pi : 0
        if cos(turn - side) < (BodyPart.organs.contains(part) ? 0.9 : 0.2) { head(to: side, over: 0.5) }
    }

    // MARK: Turning

    private func head(to angle: Float, over seconds: TimeInterval) {
        figure.removeAllActions()
        // The short way round.
        turn += remainder(angle - turn, 2 * .pi)
        spin(over: seconds)
    }

    private func spin(over seconds: TimeInterval) {
        guard !reduceMotion, seconds > 0 else { figure.eulerAngles.y = turn; return }
        let action = SCNAction.rotateBy(x: 0, y: CGFloat(turn - figure.eulerAngles.y), z: 0, duration: seconds)
        action.timingMode = .easeOut
        figure.runAction(action)
    }

    /// Up and down drags are left to the page.
    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = gesture as? UIPanGestureRecognizer, pan.view === self else { return super.gestureRecognizerShouldBegin(gesture) }
        let speed = pan.velocity(in: self)
        return abs(speed.x) > abs(speed.y) * 1.2
    }

    @objc private func turned(_ pan: UIPanGestureRecognizer) {
        // Once across the panel is a little over half a turn.
        let perPoint = Float(1 / (90 * zoom))
        if pan.state == .began {
            figure.removeAllActions()
            turn = figure.eulerAngles.y
        }
        turn += Float(pan.translation(in: self).x) * perPoint
        pan.setTranslation(.zero, in: self)
        figure.eulerAngles.y = turn
        if pan.state == .ended, !reduceMotion {
            let momentum = Float(pan.velocity(in: self).x) * perPoint * 0.22
            turn += max(-2.5, min(2.5, momentum))
            spin(over: 0.7)
        }
    }

    // MARK: Zooming

    @objc private func pinched(_ pinch: UIPinchGestureRecognizer) {
        guard bounds.height > 0, let camera = eye.camera else { return }
        let point = pinch.location(in: self)
        let x = point.x - bounds.midX, y = bounds.midY - point.y
        func metres() -> CGFloat { 2 * Self.halfHeight / zoom / bounds.height }
        // Whatever is under the fingers stays there.
        let before = metres()
        zoom = min(4, max(1, zoom * pinch.scale))
        pinch.scale = 1
        let moved = before - metres(), spare = Self.halfHeight * (1 - 1 / zoom)
        let across = CGFloat(eye.position.x) + x * moved, up = CGFloat(eye.position.y - Self.middle) + y * moved
        eye.position.x = Float(min(min(spare, 0.35), max(-min(spare, 0.35), across)))
        eye.position.y = Self.middle + Float(min(spare, max(-spare, up)))
        camera.orthographicScale = Self.halfHeight / zoom
    }

    // MARK: Choosing

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        let point = tap.location(in: self)
        // Straight on first, then a finger's width around it for thin wrists and ankles.
        for reach in [0, 8, 16] as [CGFloat] {
            for step in 0..<(reach == 0 ? 1 : 8) {
                let angle = CGFloat(step) * .pi / 4
                let near = CGPoint(x: point.x + reach * cos(angle), y: point.y + reach * sin(angle))
                if let part = hit(near, organs: reach == 0) {
                    UISelectionFeedbackGenerator().selectionChanged()
                    choose(part)
                    return
                }
            }
        }
    }

    /// The part at a point. Organs that show win over the skin in front of them.
    private func hit(_ point: CGPoint, organs: Bool) -> BodyPart? {
        let found = hitTest(point, options: [.searchMode: SCNHitTestSearchMode.all.rawValue, .backFaceCulling: false])
            .sorted { $0.worldCoordinates.z > $1.worldCoordinates.z }
            .compactMap { $0.node.name.flatMap(BodyPart.init(rawValue:)) }
        guard let first = found.first, OrganWindow.skin.contains(first), organs, window3D.shown > 0.3 else { return found.first }
        let next = found.first { !OrganWindow.skin.contains($0) }
        return next.flatMap { BodyPart.organs.contains($0) ? $0 : nil } ?? first
    }

    // MARK: VoiceOver

    override var accessibilityValue: String? {
        get {
            let facing = cos(turn)
            let side = facing > 0.5 ? "front" : facing < -0.5 ? "back" : "side"
            let hurts = BodyPart.precise.filter(aches.contains).map(\.rawValue).joined(separator: ", ")
            return "Seen from the \(side)" + (hurts.isEmpty ? "" : ". Hurts: " + hurts)
        }
        set {}
    }
    override func accessibilityIncrement() { head(to: turn + .pi / 2, over: 0.4) }
    override func accessibilityDecrement() { head(to: turn - .pi / 2, over: 0.4) }
}

import SceneKit
import SwiftUI

/// A charging case opens and a pair of 3D earbuds spin out of it, slow down and settle.
struct SpinningBuds: NSViewRepresentable {
    /// AirPods Pro have silicone tips; the other models don't.
    let hasTips: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> SCNView {
        let view = SharpSceneView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.scene = BudsScene.empty()
        view.setAccessibilityElement(false)
        let hasTips = hasTips, moves = !reduceMotion
        Task { @MainActor [weak view] in
            // Meshing takes a few frames' worth of work, so keep it off the main thread.
            async let bud = Task.detached(priority: .userInitiated) { BudModel.bud(hasTips: hasTips) }.value
            async let chargingCase = Task.detached(priority: .userInitiated) { BudModel.chargingCase() }.value
            let models = await (bud, chargingCase)
            guard let root = view?.scene?.rootNode else { return }
            BudsScene.add(bud: models.0, chargingCase: models.1, to: root, moves: moves)
        }
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {}
}

/// Draws at double resolution even on a standard display, where thin bright edges look jagged.
private final class SharpSceneView: SCNView {
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        layer?.contentsScale = max(2, window?.backingScaleFactor ?? 2)
    }
}

@MainActor
enum BudsScene {
    /// Everything has landed by now, a moment before the card closes.
    nonisolated static let duration: TimeInterval = 3.4
    nonisolated private static let turns: CGFloat = 2
    nonisolated private static let caseScale: CGFloat = 0.57, budScaleInCase: CGFloat = 0.52

    static func empty() -> SCNScene {
        let scene = SCNScene()
        scene.lightingEnvironment.contents = studio
        scene.lightingEnvironment.intensity = 0.36

        let camera = SCNCamera()
        camera.fieldOfView = 20
        let eye = SCNNode()
        eye.camera = camera
        eye.position = SCNVector3(0, 0.9, 9.6)
        eye.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(eye)
        return scene
    }

    /// The case opens, the buds rise out spinning, and the case drops away.
    /// Without motion, just show the buds at rest.
    static func add(bud: [BudModel.Part], chargingCase: (base: [BudModel.Part], lid: [BudModel.Part]), to root: SCNNode, moves: Bool) {
        for side in [CGFloat(-1), 1] {
            let shape = node(for: bud, mirrored: side > 0)
            // Turn around the middle of the bud, not its stem.
            shape.position = SCNVector3(side * 0.18, -0.12, -0.12)
            let spinner = SCNNode()
            spinner.addChildNode(shape)
            let holder = SCNNode()
            holder.addChildNode(spinner)
            root.addChildNode(holder)
            pose(holder, side: side, at: moves ? 0 : duration)
            guard moves else { continue }
            holder.runAction(.customAction(duration: duration) { node, elapsed in pose(node, side: side, at: elapsed) })
        }
        guard moves else { return }

        let lid = SCNNode()
        let hinge = SCNVector3(0, CGFloat(BudModel.caseSeam), CGFloat(BudModel.caseHinge))
        lid.position = hinge
        let cover = node(for: chargingCase.lid)
        cover.position = SCNVector3(0, -hinge.y, -hinge.z)
        lid.addChildNode(cover)
        let box = node(for: chargingCase.base)
        box.addChildNode(lid)
        root.addChildNode(box)
        box.runAction(.sequence([.customAction(duration: 1.7) { node, elapsed in
            let arrive = ease(elapsed, from: 0, to: 0.35), leave = ease(elapsed, from: 1.0, to: 1.6)
            node.position.y = -0.2 - 1.2 * leave
            // Shrink rather than fade: a see-through case would show its insides.
            let scale = caseScale * max(0.01, arrive * (1 - leave))
            node.scale = SCNVector3(scale, scale, scale)
            node.isHidden = arrive == 0 || leave > 0.95
            node.childNodes.last?.eulerAngles.x = -1.9 * ease(elapsed, from: 0.3, to: 0.75)
        }, .removeFromParentNode()]))
    }

    /// Where a bud is at a given moment: in the case, then out, up and slowing to a stop.
    nonisolated static func pose(_ holder: SCNNode, side: CGFloat, at time: TimeInterval) {
        let out = ease(time, from: 0.6, to: 1.45)
        let scale = budScaleInCase + (1 - budScaleInCase) * out
        holder.scale = SCNVector3(scale, scale, scale)
        // Lift clear of the case first, then move apart.
        let apart = ease(time, from: 0.75, to: 1.3)
        holder.position = SCNVector3(side * (0.75 + 0.55 * apart), -0.45 + 0.45 * ease(time, from: 0.6, to: 1.2), 0)
        holder.opacity = time < 0.35 ? 0 : 1
        holder.eulerAngles.z = -side * 0.32 * apart
        holder.childNodes.first?.eulerAngles.y = side * remainingAngle(at: (time - 0.6) / (duration - 0.6))
    }

    /// Fast at first, easing out to exactly zero so the buds land in their resting pose.
    nonisolated static func remainingAngle(at progress: CGFloat) -> CGFloat {
        let left = 1 - min(max(progress, 0), 1)
        return turns * 2 * .pi * left * left * left
    }

    nonisolated private static func ease(_ time: TimeInterval, from start: TimeInterval, to end: TimeInterval) -> CGFloat {
        let t = min(max((time - start) / (end - start), 0), 1)
        return t * t * (3 - 2 * t)
    }

    // MARK: - Geometry

    private static func node(for parts: [BudModel.Part], mirrored: Bool = false) -> SCNNode {
        let node = SCNNode()
        for part in parts { node.addChildNode(SCNNode(geometry: geometry(for: part, mirrored: mirrored))) }
        return node
    }

    private static func geometry(for part: BudModel.Part, mirrored: Bool) -> SCNGeometry {
        let flip = SIMD3<Float>(mirrored ? -1 : 1, 1, 1)
        let vertices = part.mesh.vertices.map { SCNVector3($0 * flip) }
        let normals = part.mesh.normals.map { SCNVector3($0 * flip) }
        // Mirroring reverses the winding, so swap it back to keep faces pointing outward.
        var indices = part.mesh.indices
        if mirrored { for i in stride(from: 0, to: indices.count, by: 3) { indices.swapAt(i, i + 1) } }
        let shades = part.mesh.light.map { SIMD4<Float>($0, $0, $0, 1) }
        let colors = SCNGeometrySource(data: shades.withUnsafeBytes { Data($0) }, semantic: .color, vectorCount: shades.count,
                                       usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4,
                                       dataOffset: 0, dataStride: MemoryLayout<SIMD4<Float>>.stride)
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals), colors],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        geometry.materials = [material(for: part.finish)]
        return geometry
    }

    private static func material(for finish: BudModel.Finish) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        switch finish {
        case .shell:
            material.diffuse.contents = NSColor(red: 0.89, green: 0.89, blue: 0.895, alpha: 1)
            material.roughness.contents = 0.08
            material.clearCoat.contents = 1.0
        case .silicone:
            material.diffuse.contents = NSColor(red: 0.93, green: 0.94, blue: 0.945, alpha: 1)
            material.roughness.contents = 0.42
        case .mesh:
            material.diffuse.contents = NSColor(white: 0.03, alpha: 1)
            material.roughness.contents = 0.6
        case .metal:
            material.diffuse.contents = NSColor(white: 0.82, alpha: 1)
            material.metalness.contents = 1.0
            material.roughness.contents = 0.3
        case .light:
            material.diffuse.contents = NSColor.black
            material.emission.contents = NSColor(red: 0.2, green: 0.95, blue: 0.4, alpha: 1)
        }
        return material
    }

    /// Bright windows in a dim room, wrapped around the scene for reflections. Glossy white
    /// plastic only shows crisp highlights when the windows are far brighter than the room.
    private static var studio: Any? {
        let width = 512, height = 256
        let windows: [(x: ClosedRange<Int>, y: ClosedRange<Int>, light: Float)] = [
            (20...85, 30...130, 9), (96...112, 30...130, 9), (190...245, 24...80, 8), (253...310, 24...80, 8),
            (345...372, 40...170, 11), (440...490, 40...130, 9),
        ]
        var pixels = [SIMD4<Float>](repeating: .one, count: width * height)
        for y in 0..<height { for x in 0..<width {
            let sky = 1 - Float(y) / Float(height)
            let light = windows.first { $0.x.contains(x) && $0.y.contains(y) }?.light ?? 0.32 + 0.55 * sky
            pixels[y * width + x] = SIMD4(light, light, light, 1)
        } }
        let info = CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
              let data = CGDataProvider(data: pixels.withUnsafeBytes { Data($0) } as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 32, bitsPerPixel: 128, bytesPerRow: width * 16,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: data,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

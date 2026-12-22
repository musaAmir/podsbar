import SceneKit
import SwiftUI

/// A pair of 3D earbuds that spin in, slow down and settle facing the viewer.
struct SpinningBuds: NSViewRepresentable {
    /// AirPods Pro have silicone tips; the other models don't.
    let hasTips: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.scene = BudsScene.empty()
        view.setAccessibilityElement(false)
        let hasTips = hasTips, spins = !reduceMotion
        Task { @MainActor [weak view] in
            // Meshing takes a few frames' worth of work, so keep it off the main thread.
            let parts = await Task.detached(priority: .userInitiated) { BudModel.parts(hasTips: hasTips) }.value
            guard let root = view?.scene?.rootNode else { return }
            BudsScene.addBuds(parts, to: root, spins: spins)
        }
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {}
}

@MainActor
enum BudsScene {
    nonisolated static let spinDuration: TimeInterval = 3.2
    nonisolated private static let turns: CGFloat = 2
    /// Where the buds come to rest: turned a little, so both the vents and the tips show.
    nonisolated static let restingAngle: CGFloat = -0.35

    static func empty() -> SCNScene {
        let scene = SCNScene()
        scene.lightingEnvironment.contents = studio
        scene.lightingEnvironment.intensity = 1.3

        let camera = SCNCamera()
        camera.fieldOfView = 20
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        let eye = SCNNode()
        eye.camera = camera
        eye.position = SCNVector3(0, 0.35, 9.8)
        eye.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(eye)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 350
        key.eulerAngles = SCNVector3(-0.9, -0.5, 0)
        scene.rootNode.addChildNode(key)
        return scene
    }

    static func addBuds(_ parts: [BudModel.Part], to root: SCNNode, spins: Bool) {
        for side in [CGFloat(-1), 1] {
            let bud = SCNNode()
            for part in parts { bud.addChildNode(SCNNode(geometry: geometry(for: part, mirrored: side > 0))) }
            let spinner = SCNNode()
            spinner.position = SCNVector3(side * 1.32, 0, 0)
            // Turn around the middle of the bud, not its stem.
            bud.position = SCNVector3(side * 0.28, 0.06, -0.26)
            spinner.addChildNode(bud)
            spinner.eulerAngles.y = side * restingAngle
            root.addChildNode(spinner)
            guard spins else { continue }
            // The first frame can lag the card slightly, so grow in rather than pop in.
            spinner.scale = SCNVector3(0.01, 0.01, 0.01)
            let grow = SCNAction.scale(to: 1, duration: 0.45)
            grow.timingMode = .easeOut
            spinner.runAction(grow)
            // The buds turn in opposite directions, so the pair stays symmetrical.
            spinner.runAction(.customAction(duration: spinDuration) { node, elapsed in
                node.eulerAngles.y = side * (restingAngle + remainingAngle(at: elapsed / spinDuration))
            })
        }
    }

    /// Fast at first, easing out to exactly zero so the buds land in their resting pose.
    nonisolated static func remainingAngle(at progress: CGFloat) -> CGFloat {
        let left = 1 - min(max(progress, 0), 1)
        return turns * 2 * .pi * left * left * left
    }

    private static func geometry(for part: BudModel.Part, mirrored: Bool) -> SCNGeometry {
        let flip = SIMD3<Float>(mirrored ? -1 : 1, 1, 1)
        let vertices = part.mesh.vertices.map { SCNVector3($0 * flip) }
        let normals = part.mesh.normals.map { SCNVector3($0 * flip) }
        // Mirroring reverses the winding, so swap it back to keep faces pointing outward.
        var indices = part.mesh.indices
        if mirrored { for i in stride(from: 0, to: indices.count, by: 3) { indices.swapAt(i, i + 1) } }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        geometry.materials = [material(for: part.finish)]
        return geometry
    }

    private static func material(for finish: BudModel.Finish) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        switch finish {
        case .shell:
            material.diffuse.contents = NSColor(white: 0.93, alpha: 1)
            material.roughness.contents = 0.16
            material.clearCoat.contents = 1.0
        case .silicone:
            material.diffuse.contents = NSColor(white: 0.80, alpha: 1)
            material.roughness.contents = 0.55
        case .mesh:
            material.diffuse.contents = NSColor(white: 0.035, alpha: 1)
            material.roughness.contents = 0.5
        case .metal:
            material.diffuse.contents = NSColor(white: 0.75, alpha: 1)
            material.metalness.contents = 1.0
            material.roughness.contents = 0.2
        }
        return material
    }

    /// Soft boxes on a dim backdrop, wrapped around the scene for reflections.
    private static var studio: NSImage {
        NSImage(size: NSSize(width: 512, height: 256), flipped: false) { rect in
            NSGradient(colors: [NSColor(white: 0.34, alpha: 1), NSColor(white: 0.55, alpha: 1),
                                NSColor(white: 0.9, alpha: 1)])?.draw(in: rect, angle: 90)
            NSColor.white.setFill()
            for box in [NSRect(x: 40, y: 120, width: 60, height: 96), NSRect(x: 215, y: 150, width: 90, height: 60),
                        NSRect(x: 400, y: 110, width: 46, height: 110)] {
                NSBezierPath(roundedRect: box, xRadius: 14, yRadius: 14).fill()
            }
            return true
        }
    }
}

import AppKit
import simd
import XCTest
@testable import PodsBar

@MainActor
final class ConnectionPopupTests: XCTestCase {
    private let size = NSSize(width: 248, height: 210)

    func testCardIsCentredAQuarterOfTheWayUpTheScreen() {
        // A second display to the left, so its origin isn't zero.
        let screen = NSRect(x: -1920, y: 200, width: 1920, height: 1080)
        let frame = ConnectionPopup.frame(for: size, screen: screen, visible: screen)
        XCTAssertEqual(frame.midX, screen.midX, accuracy: 1)
        XCTAssertEqual(frame.midY, 200 + 1080 * 0.25, accuracy: 1)
    }

    func testCardStaysAboveATallDock() {
        let screen = NSRect(x: 0, y: 0, width: 1280, height: 720)
        let visible = NSRect(x: 0, y: 120, width: 1280, height: 575)
        XCTAssertEqual(ConnectionPopup.frame(for: size, screen: screen, visible: visible).minY, 132)
    }

    func testCardOvershootsSlightlyThenSettles() {
        XCTAssertEqual(SpringRise.progress(at: 0), 0, accuracy: 0.001)
        let peak = stride(from: 0.0, through: 0.8, by: 0.01).map(SpringRise.progress).max() ?? 0
        XCTAssertGreaterThan(peak, 1.03)
        XCTAssertLessThan(peak, 1.12)
        XCTAssertEqual(SpringRise.progress(at: 0.8), 1, accuracy: 0.005)
    }

    func testSpinSlowsDownAndLandsExactlyInTheRestingPose() {
        let angles = stride(from: 0.0, through: 1, by: 0.1).map { BudsScene.remainingAngle(at: $0) }
        let steps = zip(angles, angles.dropFirst()).map { $0 - $1 }
        XCTAssertTrue(steps.allSatisfy { $0 > 0 })
        XCTAssertTrue(zip(steps, steps.dropFirst()).allSatisfy { $0 > $1 })
        XCTAssertEqual(BudsScene.remainingAngle(at: 1), 0)
        XCTAssertEqual(BudsScene.remainingAngle(at: 1.5), 0)
    }

    func testOnlyTippedModelsHaveSiliconeTips() {
        for hasTips in [true, false] {
            let parts = BudModel.parts(hasTips: hasTips)
            XCTAssertEqual(parts.contains { $0.finish == .silicone }, hasTips)
            for part in parts {
                XCTAssertFalse(part.mesh.indices.isEmpty)
                XCTAssertTrue(part.mesh.indices.allSatisfy { part.mesh.vertices.indices.contains(Int($0)) })
                XCTAssertTrue(part.mesh.normals.allSatisfy { abs(simd_length($0) - 1) < 0.001 })
            }
        }
    }
}

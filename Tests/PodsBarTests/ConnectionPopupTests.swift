import AppKit
import SceneKit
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

    func testArrivalWithoutADisplayNeverLeavesACardBehind() {
        var hasDisplay = false
        let popup = ConnectionPopup(screen: { hasDisplay ? NSScreen.screens.first : nil })
        defer { popup.close() }
        var buds = PodsDevice(name: "Buds", address: "A", left: 50, right: 60)
        popup.update(devices: [buds], arrivals: [buds])
        XCTAssertNil(popup.panel)

        // The display is back and the battery level changes, but nothing new has connected.
        hasDisplay = true
        buds.left = 49
        popup.update(devices: [buds], arrivals: [])
        XCTAssertNil(popup.panel, "A card without an arrival has no timer to close it")
    }

    func testAnnouncementNamesTheDeviceAndOnlyReportedLevels() {
        let buds = PodsDevice(name: "Buds", address: "A", left: 50, caseLevel: 80)
        let max = PodsDevice(name: "Max", address: "B", single: 31)
        XCTAssertEqual(ConnectionPopup.announcement(for: [buds, max]),
                       "Buds connected, left 50%, case 80%. Max connected, battery 31%")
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

    func testBudsStartInTheCaseAndEndApartAtRest() {
        let holder = SCNNode()
        let spinner = SCNNode()
        holder.addChildNode(spinner)
        BudsScene.pose(holder, side: 1, at: 0)
        XCTAssertEqual(holder.opacity, 0)
        XCTAssertLessThan(holder.scale.x, 1)
        BudsScene.pose(holder, side: 1, at: BudsScene.duration)
        XCTAssertEqual(holder.opacity, 1)
        XCTAssertEqual(holder.scale.x, 1, accuracy: 0.001)
        XCTAssertEqual(holder.position.y, 0, accuracy: 0.001)
        XCTAssertEqual(spinner.eulerAngles.y, 0, accuracy: 0.001)
        // The card closes after four seconds, so the buds must land before that.
        XCTAssertLessThan(BudsScene.duration, 4)
    }

    func testModelsAreCompleteAndOnlyProBudsHaveSiliconeTips() {
        let pro = BudModel.bud(hasTips: true, coarseness: 3), plain = BudModel.bud(hasTips: false, coarseness: 3)
        let chargingCase = BudModel.chargingCase(coarseness: 3)
        XCTAssertTrue(pro.contains { $0.finish == .silicone })
        XCTAssertFalse(plain.contains { $0.finish == .silicone })
        for part in pro + plain + chargingCase.base + chargingCase.lid {
            XCTAssertFalse(part.mesh.indices.isEmpty)
            XCTAssertTrue(part.mesh.indices.allSatisfy { part.mesh.vertices.indices.contains(Int($0)) })
            XCTAssertTrue(part.mesh.normals.allSatisfy { abs(simd_length($0) - 1) < 0.001 })
            XCTAssertEqual(part.mesh.light.count, part.mesh.vertices.count)
        }
    }
}

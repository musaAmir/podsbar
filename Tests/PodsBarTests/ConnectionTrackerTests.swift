import Foundation
import XCTest
@testable import PodsBar

final class ConnectionTrackerTests: XCTestCase {
    private let buds = PodsDevice(name: "Demo", address: "AA-BB", left: 80, right: 40)

    func testStartupAndBatteryChangesAreSilentButReconnectionShowsOnce() {
        var tracker = ConnectionTracker()
        XCTAssertTrue(tracker.arrivals(in: [buds]).isEmpty)
        var partial = buds
        partial.left = nil
        XCTAssertTrue(tracker.arrivals(in: [partial]).isEmpty)
        XCTAssertTrue(tracker.arrivals(in: []).isEmpty)
        XCTAssertEqual(tracker.arrivals(in: [partial]), [partial])
        XCTAssertTrue(tracker.arrivals(in: [buds]).isEmpty)
    }

    func testMissingBatteryReportIsNotADisconnect() throws {
        var tracker = ConnectionTracker()
        let json = #"{"SPBluetoothDataType":[{"device_connected":[{"Demo":{"device_address":"aa:bb"}}]}]}"#
        let pending = try BatteryReader.parse(Data(json.utf8), includeUnreported: true)
        XCTAssertEqual(pending.first?.address, buds.address)
        XCTAssertTrue(tracker.arrivals(in: []).isEmpty)
        XCTAssertTrue(tracker.arrivals(in: pending).isEmpty)
        XCTAssertEqual(tracker.arrivals(in: [buds]), [buds])
        XCTAssertTrue(tracker.arrivals(in: pending).isEmpty)
        XCTAssertTrue(tracker.arrivals(in: [buds]).isEmpty)
    }

    func testReportsOnlyNewDevicesEvenWithSameName() {
        var tracker = ConnectionTracker()
        let other = PodsDevice(name: "Demo", address: "CC-DD", single: 71)
        XCTAssertTrue(tracker.arrivals(in: [buds]).isEmpty)
        XCTAssertEqual(tracker.arrivals(in: [buds, other]), [other])
        XCTAssertTrue(tracker.arrivals(in: []).isEmpty)
        XCTAssertEqual(tracker.arrivals(in: [other, buds]), [other, buds])
    }
}

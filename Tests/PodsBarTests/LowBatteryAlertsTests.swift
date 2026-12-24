import XCTest
@testable import PodsBar

final class LowBatteryAlertsTests: XCTestCase {
    private func buds(_ left: Int?, _ right: Int?) -> [PodsDevice] {
        [PodsDevice(name: "Buds", address: "A", left: left, right: right, caseLevel: 5)]
    }

    func testAlertsOnceAtEachThresholdForThePair() {
        var tracker = LowBatteryTracker()
        XCTAssertTrue(tracker.alerts(for: buds(22, 21)).isEmpty, "The case level is not a reason to alert")
        XCTAssertEqual(tracker.alerts(for: buds(20, 21)),
                       [LowBatteryAlert(address: "A", title: "Buds battery is low", body: "Left bud is at 20%.")])
        XCTAssertTrue(tracker.alerts(for: buds(19, 18)).isEmpty)
        XCTAssertEqual(tracker.alerts(for: buds(12, 9)).map(\.body), ["Right bud is at 9%."])
        XCTAssertTrue(tracker.alerts(for: buds(3, 2)).isEmpty)
    }

    func testStartingBelowTenAlertsOnce() {
        var tracker = LowBatteryTracker()
        XCTAssertEqual(tracker.alerts(for: buds(8, 40)).count, 1)
        XCTAssertTrue(tracker.alerts(for: buds(15, 40)).isEmpty)
    }

    func testMissingReadingsAndReconnectsDoNotRepeatTheAlert() {
        var tracker = LowBatteryTracker()
        XCTAssertEqual(tracker.alerts(for: buds(18, 80)).count, 1)
        XCTAssertTrue(tracker.alerts(for: buds(nil, 80)).isEmpty, "The low bud is out of reach, not charged")
        XCTAssertTrue(tracker.alerts(for: []).isEmpty)
        XCTAssertTrue(tracker.alerts(for: buds(17, 79)).isEmpty)
    }

    func testChargingRearmsTheAlert() {
        var tracker = LowBatteryTracker()
        XCTAssertEqual(tracker.alerts(for: buds(18, 25)).count, 1)
        XCTAssertTrue(tracker.alerts(for: buds(29, 29)).isEmpty)
        XCTAssertTrue(tracker.alerts(for: buds(19, 29)).isEmpty)
        XCTAssertTrue(tracker.alerts(for: buds(30, 30)).isEmpty)
        XCTAssertEqual(tracker.alerts(for: buds(20, 21)).count, 1)
    }

    func testSingleBatteryAndSeveralDevices() {
        var tracker = LowBatteryTracker()
        let devices = [PodsDevice(name: "Max", address: "M", single: 10), PodsDevice(name: "Buds", address: "A", left: 90)]
        XCTAssertEqual(tracker.alerts(for: devices),
                       [LowBatteryAlert(address: "M", title: "Max battery is low", body: "Battery is at 10%.")])
    }

    @MainActor
    func testSettingIsOffByDefaultAndPersists() {
        let suite = "PodsBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let alerts = LowBatteryAlerts(defaults: defaults)
        XCTAssertFalse(alerts.isEnabled)
        alerts.setEnabled(true)
        XCTAssertTrue(LowBatteryAlerts(defaults: defaults).isEnabled)
        alerts.setEnabled(false)
        XCTAssertFalse(LowBatteryAlerts(defaults: defaults).isEnabled)
    }
}

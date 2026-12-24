import AppKit
import UserNotifications

struct LowBatteryAlert: Equatable {
    let address: String
    let title: String
    let body: String
}

/// Decides when a level is worth a notification: once at 20%, once more at 10%.
/// Buds drain together, so one alert covers the pair. The bud that caused it must
/// charge past 30% before the device can alert again.
struct LowBatteryTracker {
    static let thresholds = [10, 20]
    static let rearmLevel = 30

    private struct Sent {
        let cell: String
        var threshold: Int
    }
    private var sent: [String: Sent] = [:]

    mutating func alerts(for devices: [PodsDevice]) -> [LowBatteryAlert] {
        devices.compactMap { device in
            let cells = [("Battery", device.single), ("Left bud", device.left), ("Right bud", device.right)]
                .compactMap { name, level in level.map { (name: name, level: $0) } }
            if let previous = sent[device.address],
               let level = cells.first(where: { $0.name == previous.cell })?.level, level >= Self.rearmLevel {
                sent[device.address] = nil
            }
            guard let lowest = cells.min(by: { $0.level < $1.level }),
                  let threshold = Self.thresholds.first(where: { lowest.level <= $0 }) else { return nil }
            if let previous = sent[device.address], previous.threshold <= threshold { return nil }
            sent[device.address] = Sent(cell: lowest.name, threshold: threshold)
            return LowBatteryAlert(address: device.address, title: "\(device.name) battery is low",
                                   body: "\(lowest.name) is at \(lowest.level)%.")
        }
    }
}

/// Optional notifications. macOS is only asked for permission when the user turns them on.
@MainActor
final class LowBatteryAlerts: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var isEnabled: Bool
    @Published private(set) var isBlocked = false

    private static let key = "lowBatteryAlerts"
    private let defaults: UserDefaults
    private var tracker = LowBatteryTracker()
    // The notification centre traps in a process without an app bundle, such as a test run.
    private lazy var center: UNUserNotificationCenter? = {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return nil }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        return center
    }()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.bool(forKey: Self.key)
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        defaults.set(enabled, forKey: Self.key)
        guard enabled, let center else { isBlocked = false; return }
        Task {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            await refreshPermission()
        }
    }

    /// Permission can change in System Settings while PodsBar runs.
    func refreshPermission() async {
        guard isEnabled, let center else { return }
        let status = await center.notificationSettings().authorizationStatus
        isBlocked = status == .denied
    }

    func update(_ devices: [PodsDevice]) {
        guard isEnabled, let center else { return }
        for alert in tracker.alerts(for: devices) {
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            // One identifier per device, so the 10% alert replaces the 20% one.
            center.add(UNNotificationRequest(identifier: "low-battery-\(alert.address)", content: content, trigger: nil))
        }
    }

    func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }

    /// Show the alert even while the popover makes PodsBar the active app.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}

import AppKit
import SwiftUI

/// The first successful scan is a baseline. Remember connected devices even
/// when macOS temporarily omits all their battery fields.
struct ConnectionTracker {
    private var announced: Set<String>?

    mutating func arrivals(in report: [PodsDevice]) -> [PodsDevice] {
        let connected = Set(report.map(\.address))
        guard var known = announced else {
            announced = connected
            return []
        }
        known.formIntersection(connected)
        let arrivals = report.filter { $0.hasAnyReading && known.insert($0.address).inserted }
        announced = known
        return arrivals
    }
}

@MainActor
final class ConnectionPopup {
    private(set) var panel: NSPanel?
    private var dismissal: Task<Void, Never>?
    private var visible: [PodsDevice] = []

    func update(devices: [PodsDevice], arrivals: [PodsDevice]) {
        let previous = visible
        visible = visible.compactMap { old in devices.first { $0.address == old.address } }
        visible.append(contentsOf: arrivals)
        guard !visible.isEmpty else { close(); return }
        guard visible != previous, let screen = NSScreen.main else { return }

        let panel = self.panel ?? NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                         backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let view = NSHostingView(rootView: ConnectionCard(devices: visible))
        panel.contentView = view
        let size = view.fittingSize
        let frame = screen.visibleFrame
        panel.setFrame(NSRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height - 12,
                              width: size.width, height: size.height).integral, display: true)
        panel.orderFrontRegardless()
        self.panel = panel

        guard !arrivals.isEmpty else { return }
        dismissal?.cancel()
        let deadline = ContinuousClock.now + .seconds(4)
        dismissal = Task { [weak self] in
            do { try await Task.sleep(until: deadline, tolerance: .milliseconds(50)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.close()
        }
    }

    func close() {
        dismissal?.cancel()
        dismissal = nil
        panel?.orderOut(nil)
        panel = nil
        visible = []
    }
}

private struct ConnectionCard: View {
    let devices: [PodsDevice]

    var body: some View {
        VStack(spacing: 12) {
            ForEach(devices) { device in
                HStack(spacing: 12) {
                    Image(systemName: device.isSingleCell ? "headphones" : "airpods")
                        .font(.system(size: 24))
                        .frame(width: 46, height: 46)
                        .background(.primary.opacity(0.08), in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            Text("Connected").foregroundStyle(.secondary)
                        }
                            .font(.caption.weight(.medium))
                        Text(device.name).font(.headline).lineLimit(1)
                        HStack(spacing: 10) {
                            if device.isSingleCell {
                                reading("Battery", device.single)
                            } else {
                                reading("L", device.left)
                                reading("R", device.right)
                                reading("Case", device.caseLevel)
                            }
                        }
                        .font(.subheadline.monospacedDigit())
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(16)
        .frame(width: 300)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.primary.opacity(0.12)))
    }

    private func reading(_ title: String, _ level: Int?) -> some View {
        HStack(spacing: 4) {
            Text(title).foregroundStyle(.secondary)
            Text(level.map { "\($0)%" } ?? "—")
                .foregroundStyle(level.map { $0 <= MenuBarIcon.lowThreshold } == true ? Color.red : Color.primary)
        }
    }
}

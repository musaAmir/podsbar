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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        if reduceTransparency {
            content.background(Color(nsColor: .windowBackgroundColor), in: shape)
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26, *) {
                content
                    .foregroundStyle(.white)
                    .drawingGroup()
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    .background(.black.opacity(0.38), in: shape)
                    .glassEffect(.clear, in: shape)
            } else {
                content.background(.ultraThinMaterial, in: shape)
            }
            #else
            content.background(.ultraThinMaterial, in: shape)
            #endif
        }
    }

    private var content: some View {
        VStack(spacing: 16) {
            ForEach(devices) { device in
                VStack(spacing: 7) {
                    Image(systemName: symbol(for: device))
                        .font(.system(size: 30, weight: .medium))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 8, weight: .heavy))
                                .foregroundStyle(.white)
                                .frame(width: 14, height: 14)
                                .background(Color.green, in: Circle())
                                .offset(x: 6, y: 1)
                        }
                        .accessibilityLabel("Connected")
                    Text(device.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    HStack(spacing: 10) {
                        if device.isSingleCell {
                            reading("Battery", device.single)
                        } else {
                            reading("L", device.left)
                            separator
                            reading("R", device.right)
                            separator
                            reading("Case", device.caseLevel)
                        }
                    }
                    .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .frame(width: 248)
    }

    private func symbol(for device: PodsDevice) -> String {
        let name = device.symbolName
        if NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil { return name }
        if name.hasPrefix("airpods.pro") { return "airpodspro" }
        return device.isSingleCell ? "headphones" : "airpods"
    }

    private var separator: some View {
        Capsule().fill(.primary.opacity(0.25)).frame(width: 1, height: 11)
    }

    private func reading(_ title: String, _ level: Int?) -> some View {
        HStack(spacing: 4) {
            Text(title).opacity(0.8)
            let value = Text(level.map { "\($0)%" } ?? "—").fontWeight(.semibold)
            if let level, level <= MenuBarIcon.lowThreshold {
                value.foregroundStyle(.orange)
            } else {
                value
            }
        }
    }
}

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
    private var rise: SpringRise?
    private let screen: () -> NSScreen?

    init(screen: @escaping () -> NSScreen? = { NSScreen.main }) {
        self.screen = screen
    }

    func update(devices: [PodsDevice], arrivals: [PodsDevice]) {
        let previous = visible
        visible = visible.compactMap { old in devices.first { $0.address == old.address } }
        visible.append(contentsOf: arrivals)
        guard !visible.isEmpty else { close(); return }
        guard visible != previous else { return }
        // Without a display there is no card to close later. Forget the arrival, or the next
        // battery change would open a card that never goes away.
        guard let screen = self.screen() else { close(); return }

        let isNew = self.panel == nil
        let panel = self.panel ?? NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                         backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        // Keep the same view while the card is up, so a battery update doesn't restart the spin.
        let card = ConnectionCard(devices: visible)
        let view = panel.contentView as? NSHostingView<ConnectionCard> ?? NSHostingView(rootView: card)
        view.rootView = card
        panel.contentView = view
        let frame = Self.frame(for: view.fittingSize, screen: screen.frame, visible: screen.visibleFrame)
        self.panel = panel
        if isNew {
            appear(panel, at: frame)
        } else {
            rise?.stop()
            panel.setFrame(frame, display: true)
        }

        guard !arrivals.isEmpty else { return }
        // The card never takes focus, so VoiceOver has to be told about it.
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
            .announcement: Self.announcement(for: arrivals),
            .priority: NSAccessibilityPriorityLevel.medium.rawValue,
        ])
        dismissal?.cancel()
        let deadline = ContinuousClock.now + .seconds(4)
        dismissal = Task { [weak self] in
            do { try await Task.sleep(until: deadline, tolerance: .milliseconds(50)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.close()
        }
    }

    static func announcement(for devices: [PodsDevice]) -> String {
        devices.map { device in
            let levels = device.isSingleCell ? [("battery", device.single)]
                : [("left", device.left), ("right", device.right), ("case", device.caseLevel)]
            let spoken = levels.compactMap { name, level in level.map { "\(name) \($0)%" } }
            return (["\(device.name) connected"] + spoken).joined(separator: ", ")
        }.joined(separator: ". ")
    }

    /// Centred a quarter of the way up the screen, but never over the Dock.
    static func frame(for size: NSSize, screen: NSRect, visible: NSRect) -> NSRect {
        NSRect(x: screen.midX - size.width / 2,
               y: max(screen.minY + screen.height * 0.25 - size.height / 2, visible.minY + 12),
               width: size.width, height: size.height).integral
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Rise into place with a slight overshoot, like a system card.
    private func appear(_ panel: NSPanel, at frame: NSRect) {
        panel.alphaValue = 0
        panel.setFrame(frame, display: true)
        if !reduceMotion { rise = SpringRise(panel, to: frame.origin) }
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            panel.animator().alphaValue = 1
        }
    }

    func close() {
        dismissal?.cancel()
        dismissal = nil
        visible = []
        guard let panel else { return }
        self.panel = nil
        rise?.stop()
        rise = nil
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.28
            panel.animator().alphaValue = 0
        }, completionHandler: { panel.orderOut(nil) })
    }
}

/// Moves a window up on a spring. AppKit's own window animation ignores custom timing.
@MainActor
final class SpringRise: NSObject {
    private static let distance: CGFloat = 56, duration: TimeInterval = 0.8
    private let window: NSWindow
    private let origin: NSPoint
    private var link: CADisplayLink?
    private var start: TimeInterval?

    init(_ window: NSWindow, to origin: NSPoint) {
        self.window = window
        self.origin = origin
        super.init()
        window.setFrameOrigin(NSPoint(x: origin.x, y: origin.y - Self.distance))
        link = window.displayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        let elapsed = link.timestamp - (start ?? link.timestamp)
        if start == nil { start = link.timestamp }
        let left = elapsed < Self.duration ? 1 - Self.progress(at: elapsed) : 0
        window.setFrameOrigin(NSPoint(x: origin.x, y: origin.y - Self.distance * left))
        if left == 0 { stop() }
    }

    /// A lightly damped spring going from 0 to 1.
    nonisolated static func progress(at time: TimeInterval) -> CGFloat {
        let damping = 0.65, frequency = 13.0
        let ringing = frequency * (1 - damping * damping).squareRoot()
        return 1 - exp(-damping * frequency * time)
            * (cos(ringing * time) + damping * frequency / ringing * sin(ringing * time))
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
                    if !device.isSingleCell {
                        SpinningBuds(hasTips: device.symbolName.hasPrefix("airpods.pro"))
                            .frame(width: 216, height: 132)
                    }
                    if #available(macOS 26, *), !reduceTransparency {
                        // The live 3D view can't go through drawingGroup, so only flatten the text.
                        details(for: device)
                            .drawingGroup()
                            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    } else {
                        details(for: device)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .frame(width: 248)
    }

    private func details(for device: PodsDevice) -> some View {
        VStack(spacing: 7) {
            if device.isSingleCell {
                Image(systemName: symbol(for: device))
                    .font(.system(size: 30, weight: .medium))
                    .overlay(alignment: .bottomTrailing) { connectedBadge.offset(x: 6, y: 1) }
            }
            HStack(spacing: 6) {
                Text(device.name)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !device.isSingleCell { connectedBadge }
            }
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

    private var connectedBadge: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 8, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: 14, height: 14)
            .background(Color.green, in: Circle())
            .accessibilityLabel("Connected")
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

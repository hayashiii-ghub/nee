import AppKit
import SwiftUI

enum PillPhase: Equatable {
    case idle
    case recording
    case transcribing
}

final class PillModel: ObservableObject {
    @Published var phase: PillPhase = .idle
    @Published var statusNote: String?
    @Published var level: CGFloat = 0
    @Published var isHovered = false
}

/// The small indicator that stays at the bottom of the screen. Pressing it works like the shortcut.
/// It never takes focus, so the text still lands in the app the person was typing in.
@MainActor
final class Pill {
    /// Room around the capsule for its shadow. Clicks here still count, which makes the small resting pill easier to hit.
    static let margin: CGFloat = 6
    private static let expandedSize = NSSize(width: 48, height: 15)
    private static let bottomGap: CGFloat = 2

    var onPress: () -> Void = {}
    var onRelease: () -> Void = {}

    let model = PillModel()
    private lazy var panel: NSPanel = {
        let panel = Self.makePanel()
        let container = PillContainerView()
        container.onPress = { [weak self] in self?.onPress() }
        container.onRelease = { [weak self] in self?.onRelease() }
        container.onHover = { [weak self] hovered in
            guard let self, model.isHovered != hovered else { return }
            model.isHovered = hovered
            if model.phase == .idle { layout(animated: true) }
        }
        let hosting = PassthroughHostingView(rootView: PillView(model: model))
        hosting.sizingOptions = []
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container
        return panel
    }()
    /// Says what went wrong, above the pill: the pill itself is too small for words. Clicks pass through it.
    private lazy var notePanel: NSPanel = {
        let panel = Self.makePanel()
        panel.ignoresMouseEvents = true
        return panel
    }()
    private var noteDismissal: Task<Void, Never>?

    private static func makePanel() -> NSPanel {
        let panel = PillPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        return panel
    }

    init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout(animated: false) }
        }
    }

    func show(_ phase: PillPhase, note: String? = nil) {
        model.statusNote = note
        if phase == .recording {
            model.level = 0
        }
        model.phase = phase
        layout(animated: panel.isVisible)
        panel.orderFrontRegardless()
        say(note)
    }

    private func say(_ note: String?) {
        noteDismissal?.cancel()
        guard let note, let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else {
            notePanel.orderOut(nil)
            return
        }
        let host = NSHostingView(rootView: NoteView(text: note))
        let size = host.fittingSize
        host.sizingOptions = []
        notePanel.contentView = host
        // Measured from the hovered pill, so the note clears it at either size.
        let y = visible.minY + Self.bottomGap + Self.margin + Self.expandedSize.height
        notePanel.setFrame(NSRect(x: visible.midX - size.width / 2, y: y, width: size.width, height: size.height), display: true)
        notePanel.orderFrontRegardless()
        NSAccessibility.post(element: NSApp!, notification: .announcementRequested, userInfo: [
            .announcement: note,
            .priority: NSAccessibilityPriorityLevel.high.rawValue
        ])
        noteDismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { self?.notePanel.orderOut(nil) }
        }
    }

    func push(level: Float) {
        model.level = CGFloat(min(1, max(0, level)))
    }

    private func layout(animated: Bool) {
        guard let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        let resting = model.phase == .idle && !model.isHovered
        let body = resting ? NSSize(width: 40, height: 12) : Self.expandedSize
        let size = NSSize(width: body.width + 2 * Self.margin, height: body.height + 2 * Self.margin)
        let frame = NSRect(x: visible.midX - size.width / 2, y: visible.minY + Self.bottomGap, width: size.width, height: size.height)
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.setFrame(frame, display: true)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
        }
    }
}

private final class PillPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Takes the mouse itself: the panel is never the key window, and SwiftUI controls wait for one.
private final class PillContainerView: NSView {
    var onPress: () -> Void = {}
    var onRelease: () -> Void = {}
    var onHover: (Bool) -> Void = { _ in }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onPress() }
    override func mouseUp(with event: NSEvent) { onRelease() }
    override func mouseEntered(with event: NSEvent) { onHover(true) }
    override func mouseExited(with event: NSEvent) { onHover(false) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }
}

private final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct PillView: View {
    @ObservedObject var model: PillModel
    @AppStorage(PillTint.storageKey) private var tint = PillSwatch.rose.value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let color = PillTint.color(tint)
        GeometryReader { geometry in
            let size = geometry.size
            Capsule()
                .fill(.clear)
                .glassEffect(.regular, in: Capsule())
                .overlay { Capsule().fill(color.opacity(0.8)) }
                .overlay {
                    if model.phase == .transcribing {
                        ProgressView().controlSize(.mini)
                            .tint(PillTint.mouthColor(tint))
                            .accessibilityLabel("Transcribing")
                    } else {
                        let recording = model.phase == .recording
                        let restGap = 1.5 + (model.isHovered ? size.height * 0.55 * 0.35 : 0)
                        let activeGap = reduceMotion ? 4 : 2.5 + 3 * model.level
                        let gap = recording ? activeGap : restGap
                        Capsule()
                            .fill(PillTint.mouthColor(tint))
                            .overlay { Capsule().stroke(.white.opacity(0.22), lineWidth: 0.4) }
                            .frame(width: size.width * 0.66, height: gap)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.085), value: gap)
                            .accessibilityLabel(recording ? "Recording" : "nee")
                    }
                }
        }
        .padding(Pill.margin)
        .environment(\.controlActiveState, .active)
    }
}

private struct NoteView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .glassEffect(.regular, in: Capsule())
            .padding(Pill.margin)
            .fixedSize()
            .environment(\.controlActiveState, .active)
    }
}

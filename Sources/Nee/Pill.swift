import AppKit
import SwiftUI

extension VoicePhase {
    var label: String {
        switch self {
        case .idle: NeeApplication.displayName
        case .recording: "Recording"
        case .transcribing: "Transcribing"
        case .reading: "Reading aloud"
        case .paused: "Reading paused"
        }
    }

    @MainActor
    func menuBarImage(in bundle: Bundle = .main, pasteShortcut: Bool = false) -> NSImage? {
        let paste = self == .idle && pasteShortcut
        let description = paste ? "\(NeeApplication.displayName) \(VoiceStatus.Notice.copied.text)"
            : self == .idle ? label : "\(NeeApplication.displayName) \(label)"
        let name = switch self {
        case .idle: paste ? "MenuBarCopiedTemplate" : "MenuBarTemplate"
        case .recording: "MenuBarRecordingTemplate"
        case .transcribing: "MenuBarTranscribingTemplate"
        case .reading: "MenuBarReadingTemplate"
        case .paused: "MenuBarPausedTemplate"
        }
        guard let url = bundle.url(forResource: name, withExtension: "svg"),
              let image = NSImage(contentsOf: url) else {
            return NSImage(systemSymbolName: "capsule", accessibilityDescription: description)
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }

    func mouthSize(in size: CGSize, hovered: Bool, level: CGFloat, reduceMotion: Bool) -> CGSize {
        switch self {
        case .idle:
            return CGSize(width: size.width * 0.66, height: hovered ? 1.5 + size.height * 0.1925 : 2.65)
        case .recording, .reading:
            let volume: CGFloat = reduceMotion ? 0.5 : level
            return CGSize(width: size.width * (0.55 - 0.22 * volume),
                          height: size.height * (3.2 + 6 * volume) / 15)
        case .transcribing:
            return CGSize(width: size.width * 0.49, height: size.height * 0.5)
        case .paused:
            return CGSize(width: size.width * 0.43, height: size.height * 0.64)
        }
    }
}

final class PillModel: ObservableObject {
    weak var trial: DictationTrial?
    var tryDictation: () -> Void = {}
    @Published var phase: VoicePhase = .idle
    @Published var level: CGFloat = 0
    @Published var isHovered = false

    func push(level sample: Float) {
        // At 20 Hz, follow the start of a syllable quickly and ease back between syllables.
        let target = CGFloat(min(1, max(0, sample)))
        level += (target - level) * (target > level ? 0.79 : 0.35)
    }
}

/// The small indicator that stays at the bottom of the screen. Pressing it works like the shortcut.
/// It never takes focus, so the text still lands in the app the person was typing in.
@MainActor
final class Pill {
    /// Room around the capsule for its shadow. Clicks here still count, which makes the small resting pill easier to hit.
    static let margin: CGFloat = 6
    static let restingSize = NSSize(width: 40, height: 12)
    static let expandedSize = NSSize(width: 48, height: 15)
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

    func setContextMenu(_ menu: NSMenu) {
        panel.contentView?.menu = menu
    }

    func show(_ status: VoiceStatus) {
        let phase = status.phase
        if model.phase != phase && (phase == .recording || phase == .reading) {
            model.level = 0
        }
        model.phase = phase
        layout(animated: panel.isVisible)
        panel.orderFrontRegardless()
        say(status.notice)
    }

    private func say(_ notice: VoiceStatus.Notice?) {
        noteDismissal?.cancel()
        guard let note = notice?.text, let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else {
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
        // The shared paste hint disappears together with its menu-bar shortcut.
        guard notice != .copied else { return }
        noteDismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { self?.notePanel.orderOut(nil) }
        }
    }

    private func layout(animated: Bool) {
        guard let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        let resting = model.phase == .idle && !model.isHovered
        let body = resting ? Self.restingSize : Self.expandedSize
        let size = NSSize(width: body.width + 2 * Self.margin, height: body.height + 2 * Self.margin)
        let frame = NSRect(x: visible.midX - size.width / 2, y: visible.minY + Self.bottomGap, width: size.width, height: size.height)
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.setFrame(frame, display: true)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = resting ? 0.27 : 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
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
    private var isPressed = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control), let menu {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
            return
        }
        isPressed = true
        onPress()
    }
    override func mouseUp(with event: NSEvent) {
        guard isPressed else { return }
        isPressed = false
        onRelease()
    }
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

struct PillView: View {
    @ObservedObject var model: PillModel
    @AppStorage(PillTint.storageKey) private var tint = PillSwatch.rose.value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let mouth = model.phase.mouthSize(in: size, hovered: model.isHovered,
                                             level: model.level, reduceMotion: reduceMotion)
            Capsule()
                .fill(.clear)
                .glassEffect(.regular, in: Capsule())
                .overlay { Capsule().fill(PillTint.surface(tint)) }
                .overlay { Capsule().strokeBorder(PillTint.rim, lineWidth: 0.6) }
                .overlay {
                    Capsule()
                        .fill(PillTint.mouthColor(tint))
                        .overlay { Capsule().stroke(PillTint.mouthEdge, lineWidth: 0.5) }
                        .overlay {
                            if model.phase == .paused {
                                Image(systemName: "pause.fill")
                                    .font(.system(size: size.height * 0.45, weight: .medium))
                                    .foregroundStyle(PillTint.isDark(tint) ? Color.black : Color.white)
                            } else if model.phase == .transcribing {
                                TranscriptionDots(diameter: size.height * 0.157, reduceMotion: reduceMotion)
                                    .foregroundStyle(PillTint.isDark(tint) ? Color.black : Color.white)
                                    .transition(.opacity)
                            }
                        }
                        .frame(width: mouth.width, height: mouth.height)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.065), value: model.level)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.isHovered)
                        .animation(reduceMotion ? nil : .easeInOut(duration: model.phase == .idle ? 0.27 : 0.17),
                                   value: model.phase)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.phase.label)
        }
        .padding(Pill.margin)
        .environment(\.controlActiveState, .active)
    }
}

private struct TranscriptionDots: View {
    let diameter: CGFloat
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: diameter * 1.25) {
                ForEach(0..<3, id: \.self) { index in
                    let phase = (time - Double(index) * 0.16) * 2 * .pi / 0.89
                    let wave = reduceMotion ? 1 : (1 + cos(phase)) / 2
                    Circle()
                        .frame(width: diameter, height: diameter)
                        .scaleEffect(0.75 + 0.25 * wave)
                        .opacity(0.38 + 0.5 * wave)
                        .offset(y: reduceMotion ? 0 : diameter * (0.12 - 0.34 * wave))
                }
            }
        }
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

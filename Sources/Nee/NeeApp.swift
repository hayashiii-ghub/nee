import AppKit
import AVFoundation

@main
@MainActor
final class NeeApplication: NSObject, NSApplicationDelegate {
    private static let bundleIdentifier = "work.hayashigoto.nee"
    private static let shared = NeeApplication()
    private static var singleInstanceGuard: SingleInstanceGuard?

    private var dictation = Dictation()
    private let recorder = Recorder()
    private let transcriber = Transcriber()
    private let engine = Engine()
    private let pill = Pill()
    private let updates = AppUpdateController()
    private lazy var dashboard = PanelController(
        title: "nee",
        size: NSSize(width: 400, height: 400),
        onClose: { [unowned self] in updates.clearResult() }
    ) { [unowned self] close in
        DashboardView(model: pill.model, engine: engine, shortcut: shortcut, updates: updates, onClose: close)
    }
    private lazy var shortcut = DictationShortcut(
        onDown: { [weak self] in self?.press() },
        onUp: { [weak self] in self?.release() }
    )
    private var statusItem: NSStatusItem?
    private var pressedAt = Date.distantPast
    private var levelTimer: Timer?

    static func main() {
        // A second copy would stop the first one's engine and fight over the shortcut.
        guard let instanceGuard = SingleInstanceGuard(identifier: bundleIdentifier) else { return }
        singleInstanceGuard = instanceGuard

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = shared
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = Self.menuBarImage()
        let menu = NSMenu()
        let openItem = menu.addItem(withTitle: "Settings", action: #selector(openDashboard), keyEquivalent: ",")
        openItem.target = self
        menu.addItem(withTitle: "Quit nee", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item

        // Ask at launch so the first dictation is not lost to the permission dialog.
        AVCaptureDevice.requestAccess(for: .audio) { _ in }

        pill.onPress = { [weak self] in self?.press() }
        pill.onRelease = { [weak self] in self?.release() }
        pill.show(.idle)

        updates.onNeedsAttention = { [weak self] in self?.dashboard.show() }
#if DEBUG
        // Keep development checks off by default without replacing an explicit preference.
        if UserDefaults.standard.object(forKey: "SUEnableAutomaticChecks") == nil {
            updates.updater.automaticallyChecksForUpdates = false
        }
#endif
        updates.start()
        shortcut.start()
        if !engine.start() {
            pill.show(.idle, note: "Speech engine or model not found")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
    }

    @objc private func openDashboard() {
        dashboard.show()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openDashboard()
        return true
    }

    private static func menuBarImage() -> NSImage? {
        guard let url = Bundle.main.url(forResource: "MenuBarTemplate", withExtension: "svg"),
              let image = NSImage(contentsOf: url) else {
            return NSImage(systemSymbolName: "capsule", accessibilityDescription: "nee")
        }
        image.isTemplate = true
        image.accessibilityDescription = "nee"
        return image
    }

    // The shortcut and the pill share these, so a mouse press holds or taps the same way a key press does.
    private func press() {
        pressedAt = Date()
        handle(.keyDown)
    }

    private func release() {
        handle(.keyUp(heldFor: Date().timeIntervalSince(pressedAt)))
    }

    private func handle(_ event: DictationEvent) {
        switch dictation.handle(event) {
        case .startRecording:
            startRecording()
        case .stopAndTranscribe:
            stopAndTranscribe()
        case nil:
            break
        }
    }

    private func startRecording() {
        // Without access the recorder still runs but captures silence, which would look like nothing was heard.
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            pill.show(.idle, note: "Microphone access needed")
            handle(.finished)
            return
        }
        // The engine may have died, or the model arrived after launch. It loads while the person talks.
        if !engine.isRunning { _ = engine.start() }
        do {
            try recorder.start()
        } catch {
            pill.show(.idle, note: "Couldn’t start recording")
            handle(.finished)
            return
        }
        pill.show(.recording)
        levelTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pill.push(level: self.recorder.level)
            }
        }
    }

    private func stopAndTranscribe() {
        levelTimer?.invalidate()
        levelTimer = nil
        let recording = recorder.stop()
        guard engine.isRunning else {
            try? FileManager.default.removeItem(at: recording)
            pill.show(.idle, note: "Speech engine isn’t running")
            handle(.finished)
            return
        }
        pill.show(.transcribing)
        Task {
            // What was said should not stay on disk after it has been turned into text.
            defer { try? FileManager.default.removeItem(at: recording) }
            do {
                let text = try await transcriber.transcribe(recording)
                if text.isEmpty {
                    pill.show(.idle, note: "Didn’t catch that")
                } else {
                    switch Paster.paste(text) {
                    case .sent: pill.show(.idle)
                    case .copied: pill.show(.idle, note: "Copied. Press ⌘V to paste")
                    case .failed: pill.show(.idle, note: "Couldn’t copy the text")
                    }
                }
            } catch {
                pill.show(.idle, note: "Couldn’t transcribe")
            }
            handle(.finished)
        }
    }
}

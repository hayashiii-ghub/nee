import AppKit
import AVFoundation
import Combine

@MainActor
final class MenuBarPreference: ObservableObject {
    private static let key = "showInMenuBar"
    private let defaults: UserDefaults

    @Published var isVisible: Bool {
        didSet { defaults.set(isVisible, forKey: Self.key) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isVisible = defaults.object(forKey: Self.key) as? Bool ?? true
    }
}

@main
@MainActor
final class NeeApplication: NSObject, NSApplicationDelegate {
    nonisolated static let displayName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "nee."
    static let helpURL = URL(string: "https://github.com/hayashiii-ghub/nee#readme")!
    private static let bundleIdentifier = "work.hayashigoto.nee"
    private static let shared = NeeApplication()
    private static var singleInstanceGuard: SingleInstanceGuard?

    private var dictation = Dictation()
    private let recorder = Recorder()
    private let transcriber = Transcriber()
    private let engine = Engine()
    private let pill = Pill()
    private let updates = AppUpdateController()
    private let navigation = SettingsNavigation<DashboardPanel.Details>()
    private let menuBar = MenuBarPreference()
    private lazy var statusMenu = StatusMenu(appName: Self.displayName, helpURL: Self.helpURL) { [weak self] in
        self?.openDashboard()
    }
    private lazy var dashboard = PanelController(
        title: Self.displayName,
        onClose: { [unowned self] in
            navigation.page = nil
            updates.clearResult()
        }
    ) { [unowned self] close in
        DashboardView(model: pill.model, engine: engine, shortcut: shortcut, menuBar: menuBar,
                      updates: updates, navigation: navigation, onClose: close)
    }
    private lazy var shortcut = DictationShortcut(
        onDown: { [weak self] in self?.press() },
        onUp: { [weak self] in self?.release() }
    )
    private var statusItem: NSStatusItem?
    private var menuBarObservation: AnyCancellable?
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
        pill.setContextMenu(statusMenu.menu)
        menuBarObservation = menuBar.$isVisible.removeDuplicates()
            .combineLatest(pill.model.$phase.removeDuplicates())
            .sink { [weak self] visible, phase in
                self?.updateMenuBar(visible: visible, phase: phase)
            }

        pill.onPress = { [weak self] in self?.press() }
        pill.onRelease = { [weak self] in self?.release() }
        pill.show(.idle)

        updates.onNeedsAttention = { [weak self] in
            self?.navigation.page = .about
            self?.dashboard.showForUpdate()
        }
#if DEBUG
        // Keep development checks off by default without replacing an explicit preference.
        if UserDefaults.standard.object(forKey: "SUEnableAutomaticChecks") == nil {
            updates.updater.automaticallyChecksForUpdates = false
        }
#endif
        updates.start()
        shortcut.start()
        let started = engine.start()
        if !started { pill.show(.idle, note: "Speech engine or model not found") }
        let needsSetup = !started || AVCaptureDevice.authorizationStatus(for: .audio) != .authorized
        if !LaunchAtLogin.wasLaunchedAtLogin, navigation.showSetupOnce(.status, needed: needsSetup) {
            openDashboard()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
    }

    private func updateMenuBar(visible: Bool, phase: PillPhase) {
        guard visible else {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.autosaveName = "nee"
            item.button?.target = self
            item.button?.action = #selector(statusItemClicked)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            statusItem = item
        }
        let image = phase.menuBarImage()
        statusItem?.button?.image = image
        statusItem?.button?.toolTip = image?.accessibilityDescription
        statusItem?.button?.setAccessibilityLabel(image?.accessibilityDescription ?? Self.displayName)
    }

    @objc private func statusItemClicked(_ button: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if StatusMenu.isMenuClick(event), let statusItem {
            dashboard.closeMenu()
            statusMenu.show(on: statusItem)
        } else if let anchor = StatusMenu.anchor(for: button, event: event) {
            dashboard.toggleMenu(below: anchor.frame, on: anchor.screen)
        }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        dashboard.closeMenu()
    }

    private func openDashboard() {
        dashboard.show()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openDashboard()
        return true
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
            pill.show(.idle, note: "Open Status to allow microphone access")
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
                self.pill.model.push(level: self.recorder.level)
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

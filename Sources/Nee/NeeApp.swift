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
    private let paster = Paster()
    private let engine = Engine()
    private let reader = ReadAloud()
    private lazy var dictationDownload = ModelDownload(
        active: engine.currentModel,
        canSwitch: { [weak self] in self?.dictation.state == .idle },
        onInstall: { [engine] model in try await engine.switchTo(model) }
    )
    private var readingPort: CFMessagePort?
    private var pendingSelection: Task<Void, Never>?
    private let activity = VoiceActivity()
    private let pill = Pill()
    private let updates = AppUpdateController()
    private let tools = AgentToolsController()
    private let navigation = SettingsNavigation<DashboardPanel.Details>()
    private let menuBar = MenuBarPreference()
    private lazy var statusMenu = StatusMenu(appName: Self.displayName, helpURL: Self.helpURL) { [weak self] in
        self?.openDashboard()
    }
    private lazy var pauseItem = NSMenuItem(title: "Pause Reading", action: #selector(togglePause), keyEquivalent: "")
    private lazy var stopItem = NSMenuItem(title: "Stop Reading", action: #selector(stopReading), keyEquivalent: "")
    private let readingSeparator = NSMenuItem.separator()
    private lazy var dashboard = PanelController(
        title: Self.displayName,
        onClose: { [unowned self] in
            navigation.setupStep = nil
            navigation.page = nil
            updates.clearResult()
        }
    ) { [unowned self] close in
        DashboardView(model: pill.model, activity: activity, engine: engine, shortcut: shortcut, readingShortcut: readingShortcut,
                      reader: reader, dictationDownload: dictationDownload, menuBar: menuBar,
                      updates: updates, tools: tools, navigation: navigation, onClose: close)
    }
    private lazy var shortcut = AppShortcut(.dictate,
        onDown: { [weak self] in self?.press() },
        onUp: { [weak self] in self?.release() }
    )
    private lazy var readingShortcut = AppShortcut(.readSelection, onDown: { [weak self] in
        self?.toggleReading()
    })
    private var statusItem: NSStatusItem?
    private var observations = Set<AnyCancellable>()
    private var pressedAt = Date.distantPast
    private var levelTimer: Timer?

    static func main() {
        if let status = ReadingCommand.runIfRequested(Array(CommandLine.arguments.dropFirst())) { exit(status) }
        if InstallWindow.runIfNeeded(name: "nee.", bundleName: "nee.app",
                                     accent: SettingsStyle.adaptive(light: 0xA95660, dark: 0xF298A6)) { return }
        // A second copy would stop the first one's engine and fight over the shortcut.
        guard let instanceGuard = SingleInstanceGuard(identifier: bundleIdentifier) else { return }
        singleInstanceGuard = instanceGuard

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = shared
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        pauseItem.target = self
        stopItem.target = self
        for item in [readingSeparator, stopItem, pauseItem] {
            item.isHidden = true
            statusMenu.menu.insertItem(item, at: 0)
        }
        pill.setContextMenu(statusMenu.menu)
        activity.$status
            .sink { [weak self] status in self?.pill.show(status) }
            .store(in: &observations)
        menuBar.$isVisible.removeDuplicates()
            .combineLatest(activity.$status.removeDuplicates())
            .sink { [weak self] visible, status in
                self?.updateMenuBar(visible: visible, status: status)
            }
            .store(in: &observations)

        pill.model.tryDictation = { [weak self] in
            self?.handle(.keyDown)
            self?.handle(.keyUp(heldFor: 0))
        }
        pill.onPress = { [weak self] in self?.press() }
        pill.onRelease = { [weak self] in self?.release() }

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
        updates.isIdleForUpdate = { [weak self] in
            guard let self, self.navigation.setupStep == nil else { return false }
            return !self.tools.busy && self.dictation.state == .idle && !self.reader.isReading
                && self.pendingSelection == nil && self.dictationDownload.percent == nil
        }
        updates.start()
        shortcut.start()
        readingShortcut.start()
        reader.refreshVoices()
        reader.canStart = { [weak self] in self?.dictation.state == .idle }
        reader.onStateChange = { [weak self] in self?.showReading($0) }
        reader.onWord = { [weak self] in self?.pill.model.push(level: 0.95) }
        reader.onFailure = { [weak self] in self?.updateActivity(.message($0)) }
        readingPort = ReadingCommand.listen { [weak self] in self?.handleReading($0) ?? "busy" }
        let hasModel = engine.prepare()
        if !hasModel { updateActivity(.message("Open Dictation to set up dictation")) }
        let needsSetup = !hasModel || AVCaptureDevice.authorizationStatus(for: .audio) != .authorized
        if !LaunchAtLogin.wasLaunchedAtLogin, navigation.showSetupOnce(needed: needsSetup) {
            openDashboard()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard updates.allowsTermination() else { return .terminateCancel }
        return tools.workingClient != nil ? .terminateCancel : .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        levelTimer?.invalidate()
        recorder.discard()
        pendingSelection?.cancel()
        if let readingPort { CFMessagePortInvalidate(readingPort) }
        dictationDownload.stopForQuit()
        reader.shutdown()
        engine.stop()
    }

    private func toggleReading() {
        guard dictation.state == .idle else { return }
        if let pendingSelection { pendingSelection.cancel(); return }
        if reader.isReading { reader.stop(); return }
        pendingSelection = Task { [weak self] in
            guard let self else { return }
            defer { pendingSelection = nil }
            do {
                try Task.checkCancellation()
                let text = try await SelectedText.read()
                try Task.checkCancellation()
                _ = reader.speakIfIdle(text)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                updateActivity(.message((error as? SelectedText.Failure)?.rawValue ?? "Couldn’t read selection"))
            }
        }
    }

    private func handleReading(_ command: ReadingCommand) -> String {
        switch command {
        case .speak(let text): return reader.speak(text) ? "reading" : "busy"
        case .speakIfIdle(let text): return pendingSelection == nil && reader.speakIfIdle(text) ? "reading" : "skipped"
        case .pause: reader.pause()
        case .resume: reader.resume()
        case .stop: stopReading()
        case .status: break
        }
        return activity.status.phase.rawValue
    }

    @objc private func togglePause() {
        if reader.isPaused { reader.resume() } else { reader.pause() }
    }

    @objc private func stopReading() {
        pendingSelection?.cancel()
        reader.stop()
    }

    private func updateActivity(_ notice: VoiceStatus.Notice? = nil) {
        activity.update(dictation: dictation.state, reading: reader.state, notice: notice)
    }

    private func showReading(_ state: ReadAloud.State) {
        pauseItem.isHidden = state == .idle || reader.previewVoice != nil
        pauseItem.title = state == .paused ? "Resume Reading" : "Pause Reading"
        stopItem.isHidden = state == .idle
        readingSeparator.isHidden = state == .idle
        // Stopping the reader while starting dictation must not publish an intermediate idle state.
        guard dictation.state == .idle else { return }
        levelTimer?.invalidate()
        levelTimer = nil
        updateActivity()
        guard state == .playing else { return }
        pendingSelection?.cancel()
        levelTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pill.model.push(level: self.reader.playbackLevel)
            }
        }
    }

    private func updateMenuBar(visible: Bool, status: VoiceStatus) {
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
        let image = status.phase.menuBarImage(pasteShortcut: status.showsPasteShortcut)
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
        case nil: break
        }
    }

    private func finishDictation(_ notice: VoiceStatus.Notice? = nil) {
        _ = dictation.handle(.finished)
        destination = nil
        updateActivity(notice)
    }

    private var destination: DictationDestination?

    private func startRecording() {
        // A trial must never paste into another app, even if setup closes during transcription.
        guard let destination = DictationDestination(step: navigation.setupStep, trial: pill.model.trial) else {
            finishDictation()
            return
        }
        self.destination = destination
        if case .trial(let trial) = destination { trial.result = nil }
        pendingSelection?.cancel()
        guard !dictationDownload.switching else {
            finishDictation(.message("Switching speech model…"))
            return
        }
        reader.stop()
        levelTimer?.invalidate()
        levelTimer = nil
        // Without access the recorder still runs but captures silence, which would look like nothing was heard.
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            finishDictation(.message("Open Dictation to allow microphone access"))
            return
        }
        // The engine may have died, or the model arrived after launch. It loads while the person talks.
        guard engine.beginDictation() else {
            finishDictation(.message("Open Dictation to set up dictation"))
            return
        }
        do {
            try recorder.start()
        } catch {
            recorder.discard()
            engine.scheduleIdleStop()
            finishDictation(.message("Couldn’t start recording"))
            return
        }
        updateActivity()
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
            finishDictation(.message("Speech engine isn’t running"))
            return
        }
        updateActivity()
        Task { [destination] in
            // What was said should not stay on disk after it has been turned into text.
            defer { try? FileManager.default.removeItem(at: recording) }
            let notice: VoiceStatus.Notice?
            do {
                let text = try await transcriber.transcribe(recording, replacements: reader.dictionary.dictation)
                if text.isEmpty {
                    notice = .message("Didn’t catch that")
                } else if case .trial(let trial) = destination {
                    trial.result = text
                    notice = nil
                } else if case .input(let pasteTarget) = destination {
                    notice = .delivery(paster.deliver(text, to: pasteTarget))
                } else {
                    notice = nil
                }
            } catch {
                notice = .message("Couldn’t transcribe")
            }
            engine.scheduleIdleStop()
            finishDictation(notice)
        }
    }
}

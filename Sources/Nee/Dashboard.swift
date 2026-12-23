import AppKit
import AVFoundation
import Carbon.HIToolbox
import SwiftUI

@MainActor
struct DashboardView: View {
    let model: PillModel
    let engine: Engine
    let shortcut: AppShortcut
    let readingShortcut: AppShortcut
    let reader: ReadAloud
    let dictationDownload: ModelDownload
    let menuBar: MenuBarPreference
    let updates: AppUpdateController
    let tools: AgentToolsController
    let navigation: SettingsNavigation<DashboardPanel.Details>
    let onClose: () -> Void

    // Only the pill preview needs the model's 20 loudness readings per second.
    @State private var statusNote: String?
    @State private var phase: PillPhase = .idle
    @State private var engineState: Engine.Readiness?
    @State private var editingWord: DictionaryEdit?

    var body: some View {
        // Changing permissions in System Settings doesn't notify nee.
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let status = DictationStatus(
                phase: phase, engine: engineState,
                microphone: AVCaptureDevice.authorizationStatus(for: .audio),
                canPaste: AXIsProcessTrusted()
            )
            DashboardPanel(model: model, status: status, statusNote: statusNote,
                           shortcut: shortcut, readingShortcut: readingShortcut, reader: reader, dictionary: reader.dictionary,
                           dictationDownload: dictationDownload, menuBar: menuBar, updates: updates, tools: tools,
                           navigation: navigation, editingWord: $editingWord, onClose: onClose)
        }
        .task {
            while !Task.isCancelled {
                engineState = await engine.readiness()
                dictationDownload.refresh(active: engine.currentModel)
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .onReceive(model.$statusNote.removeDuplicates()) { statusNote = $0 }
        .onReceive(model.$phase.removeDuplicates()) { phase = $0 }
    }
}

private struct NeeWordmark: View {
    let image: Image

    var body: some View {
        HStack(spacing: 0.7) {
            image.renderingMode(.template)
                .resizable().interpolation(.high).scaledToFit()
                .frame(width: 45, height: 30)
            Circle()
                .fill(Color(red: 0.83, green: 0.42, blue: 0.47))
                .frame(width: 4.5, height: 4.5)
                .offset(y: 3.4)
        }
    }
}

@MainActor
struct DashboardPanel: View {
    let model: PillModel
    let status: DictationStatus
    let statusNote: String?
    @ObservedObject var shortcut: AppShortcut
    @ObservedObject var readingShortcut: AppShortcut
    @ObservedObject var reader: ReadAloud
    @ObservedObject var dictionary: SpeechDictionary
    @ObservedObject var dictationDownload: ModelDownload
    @ObservedObject var menuBar: MenuBarPreference
    @ObservedObject var updates: AppUpdateController
    @ObservedObject var tools: AgentToolsController
    @ObservedObject var navigation: SettingsNavigation<Details>
    @Binding var editingWord: DictionaryEdit?
    let onClose: () -> Void

    enum Details: String, CaseIterable {
        case customize = "Pill & voice"
        case dictionary = "Dictionary"
        case status = "Dictation"
        case shortcut = "Shortcuts"
        case agents = "Integrations"
        case general = "General"
        case about = "Version"
    }

    @State private var readOnly = false
    private let accent = SettingsStyle.adaptive(light: 0xA95660, dark: 0xF298A6)
    private let microphoneSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!

    private static let image = SettingsStyle.resources.url(forResource: "nee-wordmark", withExtension: "svg")
        .flatMap { NSImage(contentsOf: $0) }

    @ViewBuilder private var wordmark: some View {
        if let image = Self.image {
            NeeWordmark(image: Image(nsImage: image))
        } else {
            Text(NeeApplication.displayName).font(SettingsStyle.title)
        }
    }

    var body: some View {
        if let step = navigation.setupStep {
            NeeFirstRun(step: step, status: status, model: model, download: dictationDownload,
                        reader: reader, shortcut: shortcut.binding, readingShortcut: readingShortcut.binding,
                        readOnly: $readOnly, changeStep: { navigation.setupStep = $0 }, accent: accent) { wordmark }
        } else {
            settings
        }
    }

    private var settings: some View {
        let sections: [[Details]] = [[.customize, .dictionary, .status], [.shortcut, .agents], [.general, .about]]
        let back: (() -> Void)? = editingWord == nil ? nil : { closeEditor() }
        // Keep the detail mounted while the first group takes over the settings list.
        return SettingsWorkspace(
            appName: editingWord?.title ?? NeeApplication.displayName,
            sections: editingWord == nil ? sections : [[]],
            selected: $navigation.page, accent: accent,
            onBack: back, onClose: onClose
        ) {
            if let editingWord { Text(editingWord.title).font(SettingsStyle.title) }
            else { wordmark }
        } basics: {
            if let editingWord {
                PronunciationEditor(dictionary: dictionary, original: editingWord.original, close: closeEditor)
                    .id(editingWord)
            }
        } value: { page in
            switch page {
            case .general: EmptyView()
            case .status:
                if let percent = dictationDownload.percent {
                    Text(dictationDownload.waiting ? "Waiting…" : "\(percent)%").monospacedDigit()
                } else if status.phase == .idle && status.canDictate {
                    Text("Ready")
                } else if status.phase == .idle && (status.engine == .modelMissing || status.microphone == .notDetermined) {
                    Text("Set Up").foregroundStyle(.tint)
                } else {
                    Text(status.summary.title)
                }
            case .shortcut:
                shortcutSummary
                if shortcut.error != nil || readingShortcut.error != nil { ShortcutWarning() }
            case .customize:
                HStack(spacing: 5) { pillPreview; Text(reader.voiceName) }.frame(minHeight: 50)
            case .dictionary:
                let count = dictionary.customTerms.count
                if count > 0 { Text(count == 1 ? "1 word" : "\(count) words") }
            case .agents: Text(tools.summary).foregroundStyle(tools.summary == "Connect" ? accent : .secondary)
            case .about: AboutVersion(updates: updates)
            }
        } actions: { page in
            if page == .agents {
                IntegrationRefresh(checking: tools.checking, busy: tools.busy, refresh: tools.refresh)
            }
        } detail: { page in
            switch page {
            case .status: statusSection
            case .shortcut:
                shortcutSettings(shortcut, detail: "Hold to talk, or tap to start and stop.")
                shortcutSettings(readingShortcut, detail: "Press again to stop reading.")
            case .customize:
                PillColorSettings(reader: reader, dictating: status.phase == .recording || status.phase == .transcribing)
                ReadingSettings(reader: reader, shortcut: readingShortcut.binding, status: status)
            case .dictionary: DictionarySettings(dictionary: dictionary, editing: $editingWord)
            case .agents: AgentToolsView(tools: tools)
            case .general:
                GeneralSettings(appName: NeeApplication.displayName, helpURL: NeeApplication.helpURL, menuVisible: $menuBar.isVisible,
                                hiddenHint: "Right-click the pill to open Settings.", isBusy: tools.busy)
            case .about:
                AppVersion(appName: NeeApplication.displayName, updates: updates,
                           releasesURL: URL(string: "https://github.com/hayashiii-ghub/nee/releases")!, isBusy: tools.busy)
            }
        }
        .transformEnvironment(\.configureSettingsWindow) { configure in
            guard let install = configure else { return }
            configure = { configuration in
                install(SettingsWindowConfiguration(showsDetail: configuration.showsDetail,
                    setDetailOnLeft: configuration.setDetailOnLeft, handleKey: { event in
                        guard editingWord != nil else { return configuration.handleKey(event) }
                        // The panel sees arrows and Escape before the text field and its input method.
                        guard event.keyCode == kVK_Escape, !event.isARepeat,
                              (event.window?.firstResponder as? NSTextView)?.hasMarkedText() != true
                        else { return false }
                        closeEditor()
                        return true
                    }))
            }
        }
        .onChange(of: navigation.page) { if navigation.page != .dictionary { closeEditor() } }
        .onDisappear(perform: closeEditor)
        .onAppear { tools.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            tools.refresh()
        }
    }

    private func closeEditor() {
        if editingWord != nil { editingWord = nil }
    }

    private var shortcutSummary: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                shortcutLabel(shortcut, icon: "mic")
                shortcutLabel(readingShortcut, icon: "speaker.wave.2")
            }.fixedSize()
            VStack(alignment: .trailing, spacing: 1) {
                shortcutLabel(shortcut, icon: "mic")
                shortcutLabel(readingShortcut, icon: "speaker.wave.2")
            }.minimumScaleFactor(0.85)
        }
    }

    private func shortcutLabel(_ key: AppShortcut, icon: String) -> some View {
        Label(key.binding.displayString, systemImage: icon)
            .labelStyle(PanelLabelStyle())
            .help("\(key.action.name)  \(key.binding.displayString)")
            .accessibilityLabel("\(key.action.name), \(key.binding.accessibilityString)")
    }

    private var pillPreview: some View {
        PillView(model: model)
            .frame(width: Pill.restingSize.width + 2 * Pill.margin, height: Pill.restingSize.height + 2 * Pill.margin)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var statusSection: some View {
        if status.phase != .idle {
            PreferenceRow(status.summary.title, detail: status.summary.detail) { pillPreview }
        } else if !status.canDictate {
            SetupIntro(title: "Dictate on this Mac", detail: setupDetail)
        }
        PreferenceGroup {
            ModelDownloadRow(download: dictationDownload, status: status)
            PreferenceRow("Microphone") {
                switch status.microphone {
                case .notDetermined:
                    Button("Allow…") { AVCaptureDevice.requestAccess(for: .audio) { _ in } }
                case .denied: statusAction(.microphone)
                default: Text(status.microphoneLabel).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(SettingsLinkStyle())
        }
        PreferenceGroup {
            PreferenceRow("Accessibility", detail: status.canPaste
                          ? "Pastes automatically."
                          : "Copies to clipboard. Allow access to paste and read selections.") {
                if status.canPaste {
                    Text("Allowed").foregroundStyle(.secondary)
                } else {
                    statusAction(.pasting).buttonStyle(SettingsLinkStyle())
                }
            }
        }
        if status.phase == .idle, let statusNote, status.canDictate { SettingsNote(statusNote) }
    }

    private var setupDetail: String {
        if status.engine == .modelMissing {
            if dictationDownload.waiting {
                return "Your download will resume automatically when the connection returns."
            }
            if dictationDownload.savedPercent != nil {
                return "Cancel to choose a different model."
            }
            if dictationDownload.percent != nil {
                return "You can close Settings. The download will continue while nee. is running."
            }
            return "Start with Nano for speed or choose Standard for accuracy. Audio stays on this Mac."
        }
        return status.microphone == .authorized ? status.summary.detail
            : "Speech stays on this Mac. Allow microphone access to dictate."
    }

    @ViewBuilder private func statusAction(_ action: DictationStatus.Action) -> some View {
        switch action {
        case .setup:
            Link("Setup Guide ↗", destination: NeeApplication.helpURL)
        case .microphone:
            Link("Open Settings…", destination: microphoneSettingsURL)
        case .pasting:
            Button("Open Settings…", action: Paster.openPermissionSettings)
        }
    }

    private func shortcutSettings(_ key: AppShortcut, detail: String) -> some View {
        let standard = key.action.standard
        return PreferenceGroup {
            PreferenceRow(key.action.name, detail: detail) {
                ShortcutRecorder(binding: key.binding, isRecording: key.isEditing, actionName: key.action.name,
                                 onBegin: key.beginEditing, onCancel: key.cancelEditing, onRecord: key.apply)
            }
            .frame(minHeight: 46)
            .disabled(status.phase != .idle)
            if key.binding != standard {
                ShortcutResetButton(shortcut: standard.keycaps.joined(), spokenShortcut: standard.accessibilityString) {
                    key.apply(standard)
                }
                .disabled(status.phase != .idle)
            }
            if let error = key.error {
                SettingsNote(error, isWarning: true)
            }
        }
    }
}

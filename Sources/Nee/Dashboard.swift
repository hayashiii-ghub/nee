import AppKit
import AVFoundation
import SwiftUI

@MainActor
struct DashboardView: View {
    let model: PillModel
    let engine: Engine
    let shortcut: AppShortcut
    let readingShortcut: AppShortcut
    let reader: ReadAloud
    let downloads: ModelDownloads
    let menuBar: MenuBarPreference
    let updates: AppUpdateController
    let navigation: SettingsNavigation<DashboardPanel.Details>
    let onClose: () -> Void

    // Only the pill preview needs the model's 20 loudness readings per second.
    @State private var statusNote: String?
    @State private var phase: PillPhase = .idle
    @State private var engineState: Engine.Readiness?
    @StateObject private var tools = AgentToolsController()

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
                           dictationDownload: downloads.dictation, readingDownload: downloads.reading,
                           menuBar: menuBar, updates: updates, tools: tools,
                           navigation: navigation, onClose: onClose)
        }
        .task {
            while !Task.isCancelled {
                engineState = await engine.readiness()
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
                .resizable().scaledToFit()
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
    let readingDownload: ModelDownload
    @ObservedObject var menuBar: MenuBarPreference
    @ObservedObject var updates: AppUpdateController
    @ObservedObject var tools: AgentToolsController
    @ObservedObject var navigation: SettingsNavigation<Details>
    let onClose: () -> Void

    enum Details: String, CaseIterable {
        case status = "Status"
        case shortcut = "Shortcuts"
        case customize = "Customize"
        case dictionary = "Dictionary"
        case agents = "AI Tools"
        case about = "About nee."
    }

    private let microphoneSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!

    private static let image = Bundle.main.url(forResource: "nee-wordmark", withExtension: "svg")
        .flatMap { NSImage(contentsOf: $0) }

    @ViewBuilder private var wordmark: some View {
        if let image = Self.image {
            NeeWordmark(image: Image(nsImage: image))
        } else {
            Text(NeeApplication.displayName).font(SettingsStyle.title)
        }
    }

    var body: some View {
        SettingsWorkspace(
            appName: NeeApplication.displayName, helpURL: NeeApplication.helpURL, pages: Details.allCases,
            selected: $navigation.page,
            accent: SettingsStyle.adaptive(light: 0xA95660, dark: 0xF298A6), onClose: onClose
        ) {
            wordmark
        } basics: {
            PreferenceGroup {
                PreferenceSwitch(menuBar: $menuBar.isVisible, hiddenHint: "Right-click the pill to open Settings.")
                LoginPreference()
            }
        } value: { page in
            switch page {
            case .status:
                if status.phase == .idle && (status.engine == .modelMissing || status.microphone == .notDetermined) {
                    Text("Set Up").foregroundStyle(.tint)
                } else {
                    Text(status.summary.title)
                }
            case .shortcut: shortcutSummary
            case .customize:
                Text(reader.voiceName)
                pillPreview
            case .dictionary:
                let count = dictionary.customTerms.count
                Text(count == 1 ? "1 custom word" : "\(count) custom words")
            case .agents: Text(tools.summary)
            case .about: AboutVersion(updates: updates)
            }
        } actions: { page in
            if page == .agents {
                Button(action: tools.refresh) { Image(systemName: "arrow.clockwise") }
                    .disabled(tools.busy)
                    .accessibilityLabel("Check AI Tools").help("Check AI Tools")
            }
        } detail: { page in
            switch page {
            case .status: statusSection
            case .shortcut:
                shortcutSettings(shortcut, detail: "Hold to talk, or tap to start and stop.")
                shortcutSettings(readingShortcut, detail: "Press again to stop reading.")
            case .customize:
                PillColorSettings()
                ReadingSettings(reader: reader, download: readingDownload, shortcut: readingShortcut.binding, status: status)
            case .dictionary: DictionarySettings(dictionary: dictionary)
            case .agents: AgentToolsView(tools: tools).onAppear { tools.refresh() }
            case .about:
                AppAbout(updates: updates, helpURL: NeeApplication.helpURL,
                         releasesURL: URL(string: "https://github.com/hayashiii-ghub/nee/releases")!) {
                    wordmark
                }
            }
        }
        .onAppear { tools.refresh() }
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
        if status.phase == .idle {
            SetupIntro(title: status.canDictate ? "Ready to dictate" : "Dictate on this Mac",
                       detail: setupDetail)
        } else {
            PreferenceRow(status.summary.title, detail: status.summary.detail) { pillPreview }
        }
        PreferenceGroup {
            switch status.engine {
            case .modelMissing:
                ModelDownloadRow(download: dictationDownload)
            case .unavailable, .stopped:
                PreferenceRow("Speech model", detail: status.engine?.rawValue, isWarning: true) {
                    statusAction(.setup)
                }
            default:
                PreferenceRow("Speech model") {
                    Text(status.engine?.rawValue ?? "Checking…").foregroundStyle(.secondary)
                }
            }
            PreferenceRow("Microphone") {
                switch status.microphone {
                case .notDetermined:
                    Button("Allow…") { AVCaptureDevice.requestAccess(for: .audio) { _ in } }
                case .denied: statusAction(.microphone)
                default: Text(status.microphoneLabel).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.link)
        PreferenceGroup("Optional") {
            PreferenceRow("Accessibility", detail: "Paste and read selections.", compact: true) {
                if status.canPaste {
                    Text("Allowed").foregroundStyle(.secondary)
                } else {
                    statusAction(.pasting).buttonStyle(.link)
                }
            }
        }
        if status.phase == .idle {
            if let statusNote, status.canDictate { SettingsNote(statusNote) }
            Spacer(minLength: 0)
            if status.canDictate {
                SetupFooter(dismiss: { navigation.page = nil })
            } else {
                HStack {
                    Spacer()
                    Button(dictationDownload.percent == nil ? "Not Now" : "Hide") {
                        navigation.page = nil
                    }.buttonStyle(SettingsActionButton())
                }
                .padding(.horizontal, 6)
            }
        }
    }

    private var setupDetail: String {
        if status.canDictate {
            return "Hold \(shortcut.binding.displayString) to talk, or tap to start and stop."
        }
        if status.engine == .modelMissing {
            if dictationDownload.waiting {
                return "Your download will resume automatically when the connection returns."
            }
            if dictationDownload.savedPercent != nil {
                return "Resume your download, or cancel to choose a different model."
            }
            if dictationDownload.percent != nil {
                return "You can close Settings. The download will continue while nee. is running."
            }
            return "We recommend Standard. Choose Lightweight to save space. Audio stays on this Mac."
        }
        return status.microphone == .authorized ? status.summary.detail
            : "Speech stays on this Mac. Allow microphone access to dictate."
    }

    @ViewBuilder private func statusAction(_ action: DictationStatus.Action) -> some View {
        switch action {
        case .setup:
            Link("Setup Guide", destination: NeeApplication.helpURL)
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

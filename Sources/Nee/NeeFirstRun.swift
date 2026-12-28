import AVFoundation
import SwiftUI

final class DictationTrial: ObservableObject {
    @Published var result: String?
}

@MainActor
enum DictationDestination {
    case trial(DictationTrial)
    case input(Paster.Target?)

    init?(step: Int?, trial: DictationTrial?, focused: () -> Paster.Target? = Paster.Target.focused) {
        if let step {
            guard step == 2, let trial else { return nil }
            self = .trial(trial)
        } else {
            guard trial == nil else { return nil }
            self = .input(focused())
        }
    }
}

struct NeeFirstRun<Mark: View>: View {
    let step: Int
    let status: DictationStatus
    var statusNote: String? = nil
    let model: PillModel
    @ObservedObject var download: ModelDownload
    @ObservedObject var reader: ReadAloud
    let shortcut: ShortcutBinding
    let readingShortcut: ShortcutBinding
    @Binding var readOnly: Bool
    let changeStep: (Int?) -> Void
    let accent: Color
    @ViewBuilder var wordmark: () -> Mark
    @StateObject private var trial = DictationTrial()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var downloading: Bool { download.percent != nil || download.savedPercent != nil }
    private var trialBusy: Bool { status.phase == .recording || status.phase == .transcribing }

    private var actionTitle: String {
        if step == 2 { return "Done" }
        if step == 0 && download.savedPercent != nil { return "Resume" }
        if step == 0 && download.error != nil { return "Retry" }
        if step == 0, download.active == nil, !downloading {
            return download.hasFile(download.model) ? "Use" : "Download"
        }
        return "Continue"
    }

    var body: some View {
        FirstRunPanel(step: step, accent: accent, skip: { changeStep(nil) },
                      back: step > 0 ? { changeStep(step - 1) } : nil,
                      actionTitle: actionTitle,
                      canSkip: step != 2,
                      enabled: step != 1 || readOnly || status.microphone == .authorized,
                      busy: trialBusy, next: advance, wordmark: wordmark) {
            switch step {
            case 0: models
            case 1: permissions
            default:
                VStack(spacing: 12) { tryIt }
                    .onAppear { if !readOnly { model.trial = trial } }
                    .onDisappear { if model.trial === trial { model.trial = nil } }
            }
        }
    }

    private func advance() {
        guard !trialBusy else { return }
        if step == 0 {
            readOnly = false
            if download.percent == nil && (download.active == nil || download.savedPercent != nil || download.error != nil) {
                download.start()
            }
        }
        changeStep(step == 2 ? nil : step + 1)
    }

    @ViewBuilder private var models: some View {
        PillColorPreview(hovering: false, reduceMotion: reduceMotion).scaleEffect(1.6).frame(height: 39)
        FirstRunTitle(title: "Dictate on this Mac", detail: "Your voice stays on this Mac.")
        if download.active != nil || downloading || download.error != nil {
            PreferenceGroup { ModelDownloadRow(download: download, status: status, showsStartAction: false) }
        } else {
            PreferenceGroup {
                ForEach(ModelAsset.choices, id: \.self) { choice in
                    SettingsOption(title: choice.name, subtitle: choice.size + (choice == .nano ? " · Faster" : " · More accurate"),
                                recommended: choice == .nano, selected: download.model == choice) {
                        download.model = choice
                    }
                }
            }
        }
        Button {
            readOnly = true
            changeStep(1)
        } label: { Label("Read aloud only", systemImage: "speaker.wave.2") }
            .buttonStyle(SettingsLinkStyle())
            .disabled(trialBusy)
    }

    @ViewBuilder private var progress: some View {
        if downloading || download.error != nil {
            PreferenceGroup { ModelDownloadRow(download: download, status: status) }
        }
    }

    @ViewBuilder private var permissions: some View {
        Image(systemName: readOnly ? "speaker.wave.2" : "mic").font(.title).foregroundStyle(.tint)
        FirstRunTitle(title: readOnly ? "Read selected text" : "Allow voice input",
                      detail: readOnly ? "Voice previews work without Accessibility." : nil)
        PreferenceGroup {
            if !readOnly {
                PreferenceRow("Microphone", detail: "Required", compact: true) {
                    switch status.microphone {
                    case .notDetermined:
                        Button("Allow…") { AVCaptureDevice.requestAccess(for: .audio) { _ in } }
                    case .denied:
                        Link("Open Settings…", destination: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                    default: Text(status.microphoneLabel).foregroundStyle(.secondary)
                    }
                }
            }
            PreferenceRow("Accessibility", detail: readOnly ? "Read selections" : "Optional · Paste and read", compact: true) {
                if status.canPaste { Text("Allowed").foregroundStyle(.secondary) }
                else { Button("Open Settings…", action: Paster.openPermissionSettings) }
            }
        }
        .buttonStyle(SettingsLinkStyle())
        if !readOnly {
            progress
            if !status.canPaste { Text("You can paste copied text with ⌘V.").font(SettingsStyle.note).foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private var tryIt: some View {
        PillView(model: model).frame(width: 64, height: 28).scaleEffect(1.55).frame(height: 50)
        if readOnly {
            FirstRunTitle(title: "Try reading aloud", detail: status.canPaste
                ? "Select text in another app and press \(readingShortcut.displayString). Press again to stop."
                : "Try a voice here. Allow Accessibility to read selections with \(readingShortcut.displayString).")
            Button(reader.isReading ? "Stop" : "Preview \(reader.voiceName)") {
                if reader.isReading { reader.stop() } else { reader.preview() }
            }.buttonStyle(SettingsActionButton())
        } else {
            FirstRunTitle(title: "Try dictation", detail: "Hold \(shortcut.displayString) to talk, or tap the pill to start and stop. Your text appears here.")
            progress
            if status.canDictate || trialBusy {
                PreferenceGroup {
                    Text(trialBusy ? status.summary.title : trial.result ?? statusNote ?? "Sample dictation")
                        .lineLimit(4).settingsCell()
                }
                Button(status.phase == .recording ? "Stop" : trial.result == nil ? "Try dictation" : "Retry",
                       action: model.tryDictation)
                    .buttonStyle(SettingsActionButton()).disabled(status.phase == .transcribing)
            } else if !downloading && download.error == nil {
                Text(status.summary.detail).foregroundStyle(.secondary)
            }
        }
    }
}

import AppKit
import AVFoundation
import SwiftUI

@MainActor
struct DashboardView: View {
    let model: PillModel
    let engine: Engine
    @ObservedObject var shortcut: DictationShortcut
    let updates: AppUpdateController
    let onClose: () -> Void

    // Copied out of the pill's model one value at a time: observing it whole would redraw the panel
    // with every loudness reading while recording.
    @State private var statusNote: String?
    @State private var phase: PillPhase = .idle
    @State private var engineState: Engine.Readiness?

    private let helpURL = URL(string: "https://github.com/hayashiii-ghub/nee#readme")!
    private let microphoneSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!

    var body: some View {
        PanelChrome(title: "nee", onClose: onClose) {
            VStack(alignment: .leading, spacing: 10) {
                status
                settings
                SystemSettingsSection(updates: updates)
            }
        } footer: {
            SettingsFooter(updates: updates, helpURL: helpURL)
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

    private var status: some View {
        // Permissions change in System Settings without telling the app, so they are read again each second.
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let canPaste = AXIsProcessTrusted()
            let microphone = AVCaptureDevice.authorizationStatus(for: .audio)
            SettingsSection("Status") {
                SettingsRow("Dictation") { value(dictationStatus(canPaste: canPaste, microphone: microphone)) }
                SettingsRow("Microphone") {
                    if microphone == .denied {
                        Link("Open Settings", destination: microphoneSettingsURL)
                    } else {
                        value(microphoneStatus(microphone))
                    }
                }
                SettingsRow("Pasting") {
                    if canPaste {
                        value("Allowed")
                    } else {
                        Button("Open Settings", action: Paster.openPermissionSettings)
                            .buttonStyle(.link)
                    }
                }
                if engineState == .modelMissing || engineState == .unavailable || engineState == .stopped {
                    SettingsRow("Speech engine", detail: engineState?.rawValue, isWarning: true) {
                        Link("Setup guide", destination: helpURL)
                    }
                } else {
                    SettingsRow("Speech engine") { value(engineState?.rawValue ?? "Checking…") }
                }
                if phase == .idle, let statusNote {
                    SettingsNote(statusNote)
                }
            }
        }
    }

    private var settings: some View {
        SettingsSection {
            SettingsRow("Pill color") { PillTintControl() }
            SettingsRow("Shortcut") {
                if shortcut.binding != .standard {
                    Button("Reset") { shortcut.apply(.standard) }
                        .buttonStyle(.link)
                        .controlSize(.small)
                        .accessibilityLabel("Restore Default Shortcut")
                }
                ShortcutRecorder(binding: shortcut.binding, isRecording: shortcut.isEditing,
                                 onBegin: shortcut.beginEditing, onCancel: shortcut.cancelEditing,
                                 onRecord: shortcut.apply)
                    .frame(width: 112, height: 24)
            }
            .disabled(phase != .idle)
            if let error = shortcut.error {
                SettingsNote(error, isWarning: true)
            }
        }
    }

    private func value(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
    }

    private func dictationStatus(canPaste: Bool, microphone: AVAuthorizationStatus) -> String {
        if phase == .recording { return "Recording…" }
        if phase == .transcribing { return "Transcribing…" }
        guard engineState == .ready else { return engineState?.rawValue ?? "Checking…" }
        guard microphone == .authorized else { return "Needs microphone access" }
        return canPaste ? "Ready" : "Ready, copies without pasting"
    }

    private func microphoneStatus(_ status: AVAuthorizationStatus) -> String {
        switch status {
        case .authorized: "Allowed"
        case .notDetermined: "Not asked yet"
        case .restricted: "Restricted"
        default: "Not allowed"
        }
    }
}

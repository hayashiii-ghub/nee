import AppKit
import AVFoundation
import SwiftUI

@MainActor
struct DashboardView: View {
    let model: PillModel
    let engine: Engine
    let shortcut: DictationShortcut
    let menuBar: MenuBarPreference
    let updates: AppUpdateController
    let onClose: () -> Void

    // Only the pill preview needs the model's 20 loudness readings per second.
    @State private var statusNote: String?
    @State private var phase: PillPhase = .idle
    @State private var engineState: Engine.Readiness?

    var body: some View {
        // Changing permissions in System Settings doesn't notify nee.
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let status = DictationStatus(
                phase: phase, engine: engineState,
                microphone: AVCaptureDevice.authorizationStatus(for: .audio),
                canPaste: AXIsProcessTrusted()
            )
            DashboardPanel(model: model, status: status, statusNote: statusNote,
                           shortcut: shortcut, menuBar: menuBar, updates: updates, onClose: onClose)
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
        HStack(spacing: 0.5) {
            image.renderingMode(.template)
                .resizable().scaledToFit()
                .frame(width: 34, height: 34)
            Circle()
                .fill(Color(red: 0.83, green: 0.42, blue: 0.47))
                .frame(width: 3.4, height: 3.4)
                .offset(y: 2.55)
        }
    }
}

@MainActor
struct DashboardPanel: View {
    let model: PillModel
    let status: DictationStatus
    let statusNote: String?
    @ObservedObject var shortcut: DictationShortcut
    @ObservedObject var menuBar: MenuBarPreference
    let updates: AppUpdateController
    let onClose: () -> Void

    private enum Details { case status, updates }
    @State private var expanded: Details?
    private let microphoneSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!

    private static let wordmark = Bundle.main.url(forResource: "nee-wordmark", withExtension: "svg")
        .flatMap { NSImage(contentsOf: $0) }
        .map { NeeWordmark(image: Image(nsImage: $0)) }

    var body: some View {
        PanelChrome(title: NeeApplication.displayName, titleIcon: Self.wordmark, onClose: onClose) {
            VStack(spacing: 13) {
                statusSection
                dictationSettings
                SystemSettingsSection(updates: updates, showsUpdates: $expanded.disclosure(.updates), isBusy: false)
                SettingsActions(appName: NeeApplication.displayName, helpURL: NeeApplication.helpURL, isBusy: false)
            }
            .font(.system(size: 14))
            .padding([.horizontal, .bottom], 4)
            .padding(.top, 6)
        } footer: {
            SettingsFooter(updates: updates)
        }
    }

    private var statusSection: some View {
        let summary = status.summary
        return SettingsSection {
            HStack(spacing: 8) {
                statusDisclosure {
                    PillView(model: model)
                        .frame(width: Pill.restingSize.width + 2 * Pill.margin,
                               height: Pill.restingSize.height + 2 * Pill.margin)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(summary.title).fontWeight(.semibold)
                        Text(summary.detail)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if let action = summary.action, expanded != .status {
                    statusAction(action).buttonStyle(.borderedProminent)
                }
            }
            .settingsCell()
            .frame(minHeight: 68)
            if expanded == .status {
                SettingsRow("Microphone") {
                    if status.microphone == .denied {
                        statusAction(.microphone)
                    } else {
                        Text(status.microphoneLabel).foregroundStyle(.secondary)
                    }
                }
                SettingsRow("Pasting") {
                    if status.canPaste {
                        Text("Allowed").foregroundStyle(.secondary)
                    } else {
                        statusAction(.pasting)
                    }
                }
                switch status.engine {
                case .modelMissing, .unavailable, .stopped:
                    SettingsRow("Speech engine", detail: status.engine?.rawValue, isWarning: true) {
                        statusAction(.setup)
                    }
                default:
                    SettingsRow("Speech engine") {
                        Text(status.engine?.rawValue ?? "Checking…").foregroundStyle(.secondary)
                    }
                }
            }
            if status.phase == .idle, let statusNote, expanded == .status || summary.action == nil {
                SettingsNote(statusNote)
            }
        }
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

    private var dictationSettings: some View {
        SettingsSection {
            SettingsRow("Dictation shortcut") {
                ShortcutRecorder(shortcut: shortcut)
            }
            .frame(minHeight: 46)
            .disabled(status.phase != .idle)
            if shortcut.binding != .standard {
                let binding = ShortcutBinding.standard
                ShortcutResetButton(shortcut: binding.modifierSymbols + binding.keyName,
                                    spokenShortcut: binding.accessibilityString) {
                    shortcut.apply(.standard)
                }
                .disabled(status.phase != .idle)
            }
            if let error = shortcut.error {
                SettingsNote(error, isWarning: true)
            }
            SettingsRow("Pill color") { PillTintControl() }
                .frame(minHeight: 46)
            SettingsToggle("Show in menu bar",
                           detail: menuBar.isVisible ? nil : "Right-click the pill to open Settings.",
                           isOn: $menuBar.isVisible)
                .frame(minHeight: 46)
        }
    }

    private func statusDisclosure<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        let isExpanded = expanded == .status
        return Button {
            expanded = isExpanded ? nil : .status
        } label: {
            HStack(spacing: 8) {
                label()
                Spacer(minLength: 0)
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(SettingsStyle.statusSymbol)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
    }
}

import AppKit
import AVFoundation
import SwiftUI

@MainActor
final class Dashboard: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func show(model: PillModel, engine: Engine, shortcut: DictationShortcut) {
        if window == nil {
            let window = DashboardWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 400),
                                         styleMask: [.borderless], backing: .buffered, defer: false)
            window.delegate = self
            window.title = "nee"
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = true
            let view = DashboardView(model: model, engine: engine, shortcut: shortcut,
                                     close: { [weak window] in window?.close() })
            let host = NSHostingView(rootView: view)
            let height = host.fittingSize.height
            host.sizingOptions = []
            window.contentView = host
            let availableHeight = (NSScreen.main?.visibleFrame.height ?? height + 24) - 24
            window.setContentSize(NSSize(width: 400, height: min(height, availableHeight)))
            window.center()
            self.window = window
        }
        let isOpening = window?.isVisible == false
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        if isOpening { window?.makeFirstResponder(nil) }
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}

private final class DashboardWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "w": close(); return true
            case "q": NSApp.terminate(nil); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

private struct DashboardView: View {
    let model: PillModel
    let engine: Engine
    @ObservedObject var shortcut: DictationShortcut
    let close: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var statusNote: String?
    @State private var phase: PillPhase = .idle

    @State private var engineState: Engine.Readiness?
    private let helpURL = URL(string: "https://github.com/hayashiii-ghub/nee#readme")!

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 6) {
                Capsule()
                    .fill(PillTint.color(PillSwatch.rose.value) ?? .primary)
                    .frame(width: 36, height: 12)
                    .overlay {
                        Capsule()
                            .fill(Color(red: 0x45 / 255.0, green: 0x23 / 255.0, blue: 0x27 / 255.0))
                            .frame(width: 24, height: 3)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("nee")
                    .accessibilityAddTraits(.isImage)
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    Text(version).font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
                        .frame(width: 32, height: 32).glassEffect(.regular.interactive())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("閉じる")
            }
            .padding(.leading, 16).padding(.trailing, 10)
            .frame(height: 48)
            .background(WindowDragArea())

            ViewThatFits(in: .vertical) {
                sections.fixedSize(horizontal: false, vertical: true)
                ScrollView { sections }
            }

            Divider()
            HStack {
                Spacer()
                Link(destination: helpURL) {
                    Image(systemName: "questionmark").frame(width: 32, height: 32)
                        .glassEffect(.regular.interactive())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("使い方とモデルの設定")
                .help("使い方とモデルの設定")
                Button { NSApp.terminate(nil) } label: {
                    Text("終了").fontWeight(.medium).frame(width: 68, height: 32)
                        .glassEffect(.regular.interactive())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
            .padding(.horizontal, 10).frame(height: 48)
        }
        .font(.system(size: 13))
        .frame(width: 400)
        .background(scheme == .dark ? Color(white: 0.09) : Color(white: 0.95))
        .clipShape(.rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.1), lineWidth: 0.5).allowsHitTesting(false) }
        .task {
            while !Task.isCancelled {
                engineState = await engine.readiness()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .onReceive(model.$statusNote.removeDuplicates()) { statusNote = $0 }
        .onReceive(model.$phase.removeDuplicates()) { phase = $0 }
    }

    private var sections: some View {
        VStack(spacing: 10) {
            section("状態") {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    VStack(spacing: 0) {
                        let trusted = AXIsProcessTrusted()
                        row("音声入力", value: readinessTitle(trusted: trusted))
                        if AVCaptureDevice.authorizationStatus(for: .audio) == .denied {
                            HStack {
                                Text("マイク")
                                Spacer()
                                Link("許可設定を開く", destination: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                            }
                            .padding(.horizontal, 12).frame(minHeight: 36)
                            Divider().padding(.leading, 12)
                        } else {
                            row("マイク", value: microphoneStatus)
                        }
                        if trusted {
                            row("自動貼り付け", value: "許可済み")
                        } else {
                            HStack {
                                Text("自動貼り付け")
                                Spacer()
                                Button("許可設定を開く", action: Paster.openPermissionSettings)
                                    .buttonStyle(.link)
                            }
                            .padding(.horizontal, 12).frame(minHeight: 36)
                            Divider().padding(.leading, 12)
                        }
                        if engineState == .modelMissing || engineState == .unavailable || engineState == .stopped {
                            HStack {
                                Text(engineState?.rawValue ?? "")
                                Spacer()
                                Link("設定手順を見る", destination: helpURL)
                            }
                            .padding(.horizontal, 12).frame(minHeight: 36)
                        } else {
                            row("音声エンジン", value: engineState?.rawValue ?? "確認中", last: true)
                        }
                    }
                }
                if phase == .idle, let statusNote {
                    Text(statusNote).font(.caption).foregroundStyle(.secondary)
                        .padding(.horizontal, 12).padding(.bottom, 6)
                }
            }
            section("設定") {
                HStack {
                    Text("ピルの色")
                    Spacer()
                    PillTintControl()
                }
                .padding(.horizontal, 12).frame(minHeight: 36)
                Divider().padding(.leading, 12)
                HStack {
                    Text("録音ショートカット")
                    Spacer()
                    if shortcut.binding != .standard {
                        Button("標準に戻す") { shortcut.apply(.standard) }
                            .buttonStyle(.link)
                    }
                    ShortcutRecorder(binding: shortcut.binding, isRecording: shortcut.isEditing,
                                     onBegin: shortcut.beginEditing, onCancel: shortcut.cancelEditing,
                                     onRecord: shortcut.apply)
                        .frame(width: 112, height: 24)
                }
                .disabled(phase == .recording || phase == .transcribing)
                .padding(.horizontal, 12).frame(minHeight: 36)
                if let error = shortcut.error {
                    Text(error).font(.caption).foregroundStyle(.orange)
                        .padding(.horizontal, 12).padding(.bottom, 8)
                }
                Divider().padding(.leading, 12)
                LoginItemControl()
            }
        }
        .padding([.horizontal, .bottom], 10)
    }

    private func readinessTitle(trusted: Bool) -> String {
        if phase == .recording { return "録音中" }
        if phase == .transcribing { return "文字に変換中" }
        guard engineState == .ready else { return engineState?.rawValue ?? "準備状態を確認中" }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return "マイクの許可が必要" }
        return trusted ? "録音・自動貼り付けの準備完了" : "録音できます（貼り付けは要許可）"
    }

    private var microphoneStatus: String {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: "許可済み"
        case .notDetermined: "確認待ち"
        case .restricted: "使用制限あり"
        default: "要許可"
        }
    }

    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 2)
            rows()
        }
        .background(scheme == .dark ? Color(red: 0.137, green: 0.137, blue: 0.141) : .white,
                    in: RoundedRectangle(cornerRadius: 10))
    }

    private func row(_ title: String, value: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(title).fixedSize()
                Spacer(minLength: 0)
                Text(value).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(minHeight: 36)
            .accessibilityElement(children: .combine)
            if !last { Divider().padding(.leading, 12) }
        }
    }
}

private struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

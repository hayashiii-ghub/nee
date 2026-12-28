import AppKit
import AVFoundation
import Carbon.HIToolbox

final class Recorder {
    private var recorder: AVAudioRecorder?
    private let url: URL

    init(directory: URL = FileManager.default.temporaryDirectory) {
        url = directory.appendingPathComponent("nee-recording-\(UUID().uuidString).wav")
    }

    func start() throws {
        // The speech model takes 16 kHz mono, so record that directly and skip a conversion step.
        let recorder = try AVAudioRecorder(url: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ])
        recorder.isMeteringEnabled = true
        guard recorder.record() else {
            discard()
            throw CocoaError(.fileWriteUnknown)
        }
        self.recorder = recorder
    }

    /// Loudness right now, 0 to 1.
    var level: Float {
        guard let recorder else { return 0 }
        recorder.updateMeters()
        return max(0, min(1, (recorder.averagePower(forChannel: 0) + 50) / 50))
    }

    func stop() -> URL {
        recorder?.stop()
        recorder = nil
        return url
    }

    func discard() {
        try? FileManager.default.removeItem(at: stop())
    }
}

/// Sends the recording to a speech engine on this Mac that speaks the OpenAI transcription protocol.
struct Transcriber {
    /// The engine takes a few seconds to load the model after launch; a dictation made in that window waits for it.
    private func waitUntilReady() async throws {
        for _ in 0..<100 {
            if await Engine.isReady() { return }
            try await Task.sleep(for: .milliseconds(300))
        }
        throw URLError(.cannotConnectToHost)
    }

    func transcribe(_ wav: URL, replacements: DictationReplacements) async throws -> String {
        try await waitUntilReady()
        let endpoint = Engine.baseURL.appendingPathComponent("v1/audio/transcriptions")
        let boundary = UUID().uuidString
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\nContent-Type: audio/wav\r\n\r\n".utf8))
        body.append(try Data(contentsOf: wav))
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        let (data, response) = try await URLSession.shared.upload(for: request, from: body)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        struct Reply: Decodable { let text: String }
        let transcript = try JSONDecoder().decode(Reply.self, from: data).text
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return replacements.apply(to: transcript)
    }
}

@MainActor
struct Paster {
    struct Target: Equatable {
        let process: pid_t
        let element: AXUIElement

        static func focused() -> Self? {
            guard AXIsProcessTrusted() else { return nil }
            let system = AXUIElementCreateSystemWide()
            AXUIElementSetMessagingTimeout(system, 0.2)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success,
                  let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            let element = value as! AXUIElement
            var pid: pid_t = 0
            guard AXUIElementGetPid(element, &pid) == .success, pid != getpid(),
                  pid == NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
            return Self(process: pid, element: element)
        }
    }

    enum Result { case sent, copied, failed }

    private let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    static func openPermissionSettings() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private nonisolated static func pasteCommand() -> ((pid_t) -> Void)? {
        guard AXIsProcessTrusted(),
              let source = CGEventSource(stateID: .combinedSessionState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        else { return nil }

        return { process in
            for event in [down, up] {
                event.flags = .maskCommand
                event.postToPid(process)
            }
        }
    }

    func deliver(_ text: String, to target: Target?, current: () -> Target? = Target.focused,
                 sendPaste: ((pid_t) -> Void)? = Paster.pasteCommand()) -> Result {
        guard let target, let sendPaste, target == current() else { return paste(text, sendPaste: nil) }
        return paste(text, ifFocused: { target == current() }) { sendPaste(target.process) }
    }

    func paste(_ text: String, ifFocused: () -> Bool = { true }, sendPaste: (() -> Void)?) -> Result {
        guard let sendPaste else {
            pasteboard.clearContents()
            return pasteboard.setString(text, forType: .string) ? .copied : .failed
        }

        // Ask clipboard managers to skip automatic pastes even though the text stays available for ⌘V.
        let item = NSPasteboardItem()
        guard item.setString(text, forType: .string),
              item.setData(Data(), forType: .init("org.nspasteboard.TransientType")) else { return .failed }

        let change = pasteboard.prepareForNewContents(with: .currentHostOnly)
        guard pasteboard.writeObjects([item]), pasteboard.changeCount == change else { return .failed }
        guard ifFocused() else { return .copied }
        guard pasteboard.changeCount == change else { return .failed }
        sendPaste()
        return .sent
    }
}

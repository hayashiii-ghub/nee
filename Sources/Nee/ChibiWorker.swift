import WebKit

enum ChibiVoice: String, CaseIterable {
    case bright, mio, yamato

    var id: String { "chibi.\(rawValue)" }
    var label: String {
        switch self {
        case .bright: "nee"
        case .mio: "nene"
        case .yamato: "neo"
        }
    }
}

@MainActor
final class ChibiWorker: ReadingWorker {
    nonisolated static let directory = Bundle.main.resourceURL?.appendingPathComponent("Chibi")
    private nonisolated static let binaries = [
        "ttsRelaxed": "chibi_tts_bg.wasm", "ttsSIMD": "chibi_tts_simd.wasm",
        "yomiRelaxed": "chibi_yomi_bg.wasm", "yomiSIMD": "chibi_yomi_simd.wasm",
        "ttsModel": "bright-110240-q4.gguf", "yomiModel": "yomi-int4.gguf"
    ]
    let sampleRate = 24_000.0
    private let folder: URL
    private var runtime: Task<WKWebView, Error>?
    private var request: Task<Void, Never>?

    init?(folder: URL?) {
        guard let folder, (Array(Self.binaries.values) + ["reader.js", "words.tsv"]).allSatisfy({
            FileManager.default.isReadableFile(atPath: folder.appendingPathComponent($0).path)
        }) else { return nil }
        self.folder = folder
    }

    @discardableResult
    func start() -> Task<WKWebView, Error> {
        if let runtime { return runtime }
        let task = Task { [folder] in
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .nonPersistent()
            // WebKit runs the local Wasm modules in a separate process. This view is never displayed.
            config.preferences.inactiveSchedulingPolicy = .none
            let view = WKWebView(frame: .zero, configuration: config)
            let (script, files) = try await Self.load(folder)
            try Task.checkCancellation()
            _ = try await view.callAsyncJavaScript(script + "\nglobalThis.speak = loadSpeaker(files);",
                arguments: ["files": files], contentWorld: .defaultClient)
            return view
        }
        runtime = task
        return task
    }

    private nonisolated static func load(_ folder: URL) async throws -> (String, [String: String]) {
        let script = try String(contentsOf: folder.appendingPathComponent("reader.js"), encoding: .utf8)
        var files = try binaries.mapValues {
            try Data(contentsOf: folder.appendingPathComponent($0), options: .mappedIfSafe).base64EncodedString()
        }
        files["words"] = try String(contentsOf: folder.appendingPathComponent("words.tsv"), encoding: .utf8)
        return (script, files)
    }

    // chibi-runtime rejects an entire request if it contains only separators or punctuation.
    func canRead(_ phrase: String) -> Bool {
        phrase.contains { $0.isLetter || $0.isNumber }
    }

    func synthesize(_ text: String, voice: ChibiVoice,
                    receive: @escaping (Result<Data, Error>) -> Void) {
        cancel()
        let runtime = start()
        request = Task { [weak self] in
            do {
                let view = try await runtime.value
                try Task.checkCancellation()
                let response = try await view.callAsyncJavaScript("return speak(text, voice);",
                    arguments: ["text": text, "voice": voice.rawValue], contentWorld: .defaultClient)
                try Task.checkCancellation()
                guard let base64 = response as? String, let data = Data(base64Encoded: base64),
                      !data.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                self?.request = nil
                receive(.success(data))
            } catch {
                guard !Task.isCancelled else { return }
                self?.request = nil
                self?.runtime = nil
                receive(.failure(error))
            }
        }
    }

    func cancel() {
        request?.cancel()
        request = nil
    }

    func shutdown() {
        cancel()
        runtime?.cancel()
        runtime = nil
    }
}

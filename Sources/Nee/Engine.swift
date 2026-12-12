import Foundation

/// Keeps the bundled speech engine running while the app is open, so the model loads once and each dictation only pays for inference.
final class Engine {
    private static let host = "127.0.0.1"
    private static let port = 8793
    static let baseURL = URL(string: "http://\(host):\(port)")!
    static let modelsDirectory = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("nee/models", isDirectory: true)

    enum Readiness: String {
        case stopped = "Stopped"
        case modelMissing = "No model"
        case loading = "Loading model…"
        case unavailable = "Not responding"
        case ready = "Ready"
    }

    private var process: Process?
    private var launchedAt = Date.distantPast
    private var missingModel = false

    static func isReady() async -> Bool {
        let url = baseURL.appendingPathComponent("health")
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 1)
        struct Health: Decodable { let status: String }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let health = try? JSONDecoder().decode(Health.self, from: data) else { return false }
        return health.status == "ok"
    }

    @MainActor func readiness() async -> Readiness {
        if missingModel { return .modelMissing }
        guard isRunning else { return .stopped }
        if await Self.isReady(), isRunning { return .ready }
        guard isRunning else { return .stopped }
        return Date().timeIntervalSince(launchedAt) < 30 ? .loading : .unavailable
    }

    var isRunning: Bool { process?.isRunning ?? false }

    /// Returns false when the engine or a model file is missing.
    func start() -> Bool {
        let helper = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/crispasr")
        // Whichever model file sits in the folder is used, so switching models is swapping the file.
        let model = (try? FileManager.default.contentsOfDirectory(at: Self.modelsDirectory, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension == "gguf" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .first
        missingModel = model == nil
        guard let model, FileManager.default.isExecutableFile(atPath: helper.path) else { return false }

        // A force-quit skips stop(), leaving an engine that still holds the port and the model's memory.
        let cleanup = Process()
        cleanup.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        cleanup.arguments = ["-f", "^" + NSRegularExpression.escapedPattern(for: helper.path) + " --server "]
        if (try? cleanup.run()) != nil { cleanup.waitUntilExit() }

        let process = Process()
        process.executableURL = helper
        process.arguments = ["--server", "-m", model.path, "--host", Self.host, "--port", String(Self.port)]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return false }
        launchedAt = Date()
        self.process = process
        return true
    }

    func stop() {
        process?.terminate()
        process = nil
    }
}

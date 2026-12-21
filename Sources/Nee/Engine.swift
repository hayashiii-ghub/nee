import Foundation

@MainActor
final class Engine {
    private nonisolated static let host = "127.0.0.1"
    private nonisolated static let port = 8793
    nonisolated static let baseURL = URL(string: "http://\(host):\(port)")!
    nonisolated static let supportDirectory = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("nee", isDirectory: true)
    nonisolated static let modelsDirectory = supportDirectory.appendingPathComponent("models", isDirectory: true)

    nonisolated static func models(in directory: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey])
            .filter { $0.pathExtension == "gguf" && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    nonisolated static func model(in directory: URL, preferred: String? = nil) throws -> URL? {
        let files = try models(in: directory)
        return files.first { $0.lastPathComponent == preferred } ?? files.first
    }

    enum Readiness: String {
        case standby = "On demand"
        case stopped = "Stopped"
        case modelMissing = "No model"
        case loading = "Loading model…"
        case unavailable = "Not responding"
        case ready = "Ready"

        var canStart: Bool { self == .ready || self == .standby }
    }

    private let directory: URL
    private let helper: URL
    private let defaults: UserDefaults
    private let idleTimeout: Duration
    private var idleStop: Task<Void, Never>?
    private var process: Process?
    private var launchedAt = Date.distantPast
    private var inactiveState = Readiness.modelMissing
    private(set) var currentModel: URL?
    private static let selectionKey = "dictationModelFilename"
    private var switching = false

    init(directory: URL = Engine.modelsDirectory,
         helper: URL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/crispasr"),
         defaults: UserDefaults = .standard, idleTimeout: Duration = .seconds(600)) {
        self.directory = directory
        self.helper = helper
        self.defaults = defaults
        self.idleTimeout = idleTimeout
    }

    nonisolated static func isReady() async -> Bool {
        let url = baseURL.appendingPathComponent("health")
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 1)
        struct Health: Decodable { let status: String }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let health = try? JSONDecoder().decode(Health.self, from: data) else { return false }
        return health.status == "ok"
    }

    func readiness() async -> Readiness {
        if switching { return .loading }
        guard isRunning else { return inactiveState }
        if await Self.isReady(), isRunning { return .ready }
        guard isRunning else { return inactiveState }
        return Date().timeIntervalSince(launchedAt) < 30 ? .loading : .unavailable
    }

    var isRunning: Bool { process?.isRunning ?? false }

    func prepare() -> Bool {
        // A force-quit can leave a helper holding the port and model even in a read-aloud-only session.
        let cleanup = Process()
        cleanup.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        cleanup.arguments = ["-f", "^" + NSRegularExpression.escapedPattern(for: helper.path) + " --server "]
        if (try? cleanup.run()) != nil { cleanup.waitUntilExit() }
        return selectInstalledModel() != nil
    }

    private func selectInstalledModel() -> URL? {
        let preferred = defaults.string(forKey: Self.selectionKey)
        guard let model = try? Self.model(in: directory, preferred: preferred) else {
            inactiveState = .modelMissing
            currentModel = nil
            return nil
        }
        remember(model)
        guard FileManager.default.isExecutableFile(atPath: helper.path) else {
            inactiveState = .stopped
            return nil
        }
        inactiveState = .standby
        return model
    }

    func beginDictation() -> Bool {
        guard !switching else { return false }
        cancelIdleStop()
        if isRunning { return true }
        guard let model = selectInstalledModel() else { return false }
        return launch(model)
    }

    // Count idle time from the end of transcription so long recordings cannot expire.
    func scheduleIdleStop() {
        cancelIdleStop()
        guard isRunning else { return }
        idleStop = Task { [weak self, idleTimeout] in
            try? await Task.sleep(for: idleTimeout)
            guard !Task.isCancelled, let self, self.isRunning else { return }
            self.stop()
        }
    }

    private func cancelIdleStop() {
        idleStop?.cancel()
        idleStop = nil
    }

    private func remember(_ model: URL) {
        currentModel = model
        defaults.set(model.lastPathComponent, forKey: Self.selectionKey)
    }

    private func launch(_ model: URL) -> Bool {
        inactiveState = .stopped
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

    func switchTo(_ model: URL) async throws {
        guard !switching else { throw ModelAsset.Failure.activation }
        cancelIdleStop()
        switching = true
        defer {
            switching = false
            scheduleIdleStop()
        }
        let previous = currentModel
        let wasRunning = isRunning
        try await stopForSwitch()
        do {
            guard launch(model) else { throw ModelAsset.Failure.activation }
            for _ in 0..<150 {
                try Task.checkCancellation()
                guard isRunning else { break }
                if await Self.isReady(), isRunning {
                    try Task.checkCancellation()
                    remember(model)
                    return
                }
                try await Task.sleep(for: .milliseconds(150))
            }
            throw ModelAsset.Failure.activation
        } catch {
            try await stopForSwitch()
            if let previous, wasRunning { _ = launch(previous) }
            else { inactiveState = previous == nil ? .modelMissing : .standby }
            throw error
        }
    }

    // Both models use the same local port. Wait for the old helper to release it before checking health.
    private func stopForSwitch() async throws {
        try Task.checkCancellation()
        if isRunning { process?.terminate() }
        for _ in 0..<100 where isRunning {
            try await Task.sleep(for: .milliseconds(40))
        }
        guard !isRunning else { throw ModelAsset.Failure.activation }
        process = nil
    }

    func stop() {
        cancelIdleStop()
        if isRunning { process?.terminate() }
        process = nil
        inactiveState = currentModel == nil ? .modelMissing : .standby
    }
}

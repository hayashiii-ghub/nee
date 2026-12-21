import CryptoKit
import Foundation

enum IrodoriVoice: String, CaseIterable {
    case male, female, bright

    var id: String { "irodori.\(rawValue)" }
    var label: String { "Irodori · \(rawValue.capitalized)" }
    var file: String { "\(rawValue).voice.gguf" }
}

@MainActor
final class IrodoriWorker: ReadingWorker {
    let sampleRate = 48_000.0
    static let directory = Engine.supportDirectory.appendingPathComponent("irodori", isDirectory: true)
    private let folder: URL
    private var process: Process?
    private var input: FileHandle?
    private var timeout: Task<Void, Never>?
    private var requestID: String?
    private var receive: ((Result<Data, Error>) -> Void)?
    private var nextSequence = 0
    private var audio = Data()

    init(folder: URL) {
        self.folder = folder
    }

    var isInstalled: Bool { Self.isInstalled(in: folder) }

    nonisolated static func isInstalled(in folder: URL) -> Bool {
        let files = FileManager.default
        return files.isExecutableFile(atPath: folder.appendingPathComponent("speech").path)
            && (["model.gguf"] + IrodoriVoice.allCases.map(\.file)).allSatisfy {
                files.isReadableFile(atPath: folder.appendingPathComponent($0).path)
            }
    }

    var isRunning: Bool { process?.isRunning == true }

    func start() throws {
        if isRunning { return }
        let executable = folder.appendingPathComponent("speech")
        // This optional helper lives outside the signed app. Only run the pinned arm64 release.
        guard isInstalled,
              SHA256.hash(data: try Data(contentsOf: executable, options: .mappedIfSafe))
                .map({ String(format: "%02x", $0) }).joined() ==
                ModelInstaller.speechSHA256
        else { throw CocoaError(.fileReadCorruptFile) }

        let worker = Process()
        worker.executableURL = executable
        worker.arguments = ["worker", folder.appendingPathComponent("model.gguf").path, "--device", "auto"]
            + IrodoriVoice.allCases.flatMap { ["--add-voice", "\($0.rawValue)=\(folder.appendingPathComponent($0.file).path)"] }
        let writer = Pipe()
        let reader = Pipe()
        worker.standardInput = writer
        worker.standardOutput = reader
        worker.standardError = FileHandle.nullDevice
        let handle = writer.fileHandleForWriting
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        _ = fcntl(handle.fileDescriptor, F_SETFL, O_NONBLOCK)
        try worker.run()
        process = worker
        input = handle

        let output = reader.fileHandleForReading
        DispatchQueue.global(qos: .userInitiated).async { [weak self, weak worker] in
            // EOF and malformed output both invalidate the current stream.
            try? Self.read(output) { message in
                DispatchQueue.main.async { [weak self, weak worker] in
                    guard let self, let worker, self.process === worker else { return }
                    self.accept(message)
                }
            }
            DispatchQueue.main.async { [weak self, weak worker] in
                guard let self, let worker, self.process === worker else { return }
                self.shutdown()
            }
        }
    }

    func synthesize(_ text: String, voice: IrodoriVoice,
                    receive: @escaping (Result<Data, Error>) -> Void) {
        cancel()
        do {
            try start()
            let id = UUID().uuidString
            // Fast generation can report "complete" in the middle of a word. Change tempo at playback.
            try send(["type": "synthesize", "id": id, "text": text, "language": "ja",
                      "voice": voice.rawValue, "speed": 1, "seed": 925, "keep_tail": true])
            requestID = id
            nextSequence = 0
            self.receive = receive
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(30))
                if self?.requestID == id { self?.shutdown() }
            }
        } catch {
            shutdown()
            receive(.failure(error))
        }
    }

    func cancel() {
        guard let id = requestID else { return }
        reset()
        try? send(["type": "cancel", "id": id])
    }

    func shutdown() {
        let completion = receive
        reset()
        try? input?.close()
        input = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
        completion?(.failure(CocoaError(.fileReadUnknown)))
    }

    private func reset() {
        timeout?.cancel()
        timeout = nil
        requestID = nil
        receive = nil
        audio = Data()
    }

    private func send(_ object: [String: Any]) throws {
        guard let input else { throw CocoaError(.fileWriteUnknown) }
        var line = try JSONSerialization.data(withJSONObject: object)
        line.append(10)
        try input.write(contentsOf: line)
    }

    private struct Message: Decodable {
        let type: String
        let id: String?
        let `protocol`: Int?
        let seq: Int?
        let pcm: Data?
        let samples: Int?
        let stop: String?
    }

    private nonisolated static func read(_ output: FileHandle, deliver: (Message) -> Void) throws {
        let decoder = JSONDecoder()
        var line = Data()
        // The worker keeps stdout open between requests. A fixed-size read can hold the final short line indefinitely.
        while true {
            let bytes = output.availableData
            guard !bytes.isEmpty else { return }
            var part = bytes[...]
            while let end = part.firstIndex(of: 10) {
                line.append(part[..<end])
                deliver(try decoder.decode(Message.self, from: line))
                line.removeAll(keepingCapacity: true)
                part = part[part.index(after: end)...]
            }
            line.append(part)
            guard line.count < 8_388_608 else { throw CocoaError(.fileReadTooLarge) }
        }
    }

    private func accept(_ message: Message) {
        if message.type == "ready" {
            if message.protocol != 4 { shutdown() }
            return
        }
        if message.type == "fatal" { shutdown(); return }
        guard let requestID, message.id == requestID, let receive else { return }
        switch message.type {
        case "progress": break
        case "chunk":
            guard message.seq == nextSequence, let data = message.pcm, data.count.isMultiple(of: 2)
            else { shutdown(); return }
            nextSequence += 1
            audio.append(data)
        case "end":
            guard message.stop == "complete", message.samples == audio.count / 2, !audio.isEmpty
            else { shutdown(); return }
            let complete = audio
            reset()
            receive(.success(complete))
        default:
            reset()
            receive(.failure(CocoaError(.fileReadCorruptFile)))
        }
    }
}

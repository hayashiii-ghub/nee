import CryptoKit
import Foundation

struct ModelAsset: Sendable, Hashable {
    let url: URL
    let bytes: Int64
    let sha256: String

    var filename: String { url.lastPathComponent }
    var name: String { self == .nano ? "Nano" : "Standard" }
    var size: String { self == .nano ? "0.5 GB" : "2.3 GB" }
    static let choices: [ModelAsset] = [.nano, .standard]

    static let standard = ModelAsset(
        url: URL(string: "https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/2965d8452a2b9f951439f66bc287ec469a4118af/cohere-transcribe-2-q8_0.gguf")!,
        bytes: 2_313_732_064,
        sha256: "4f9e7fa9b5af1f4f993d6984f2218ffa38502a8578dc821f99aecefbea561820")
    static let nano = ModelAsset(
        url: URL(string: "https://huggingface.co/cstr/cohere-transcribe-2.0-nano-GGUF/resolve/9a191d6b52e9f34aeb69411cb801c0ec4931f857/cohere-transcribe-2-nano-q8_0.gguf")!,
        bytes: 504_498_240,
        sha256: "190d17c4cc5eb57cea55d4b8dae41ec1c033c6f7e8a7bd1efcd526d0cc4e9037")

    func verify(_ file: URL) throws {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        guard try handle.seekToEnd() == bytes else { throw Failure.corrupt }
        try handle.seek(toOffset: 0)
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
        }
        guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == sha256 else {
            throw Failure.corrupt
        }
    }

    enum Failure: String, Error {
        case corrupt = "File verification failed. Try downloading again."
        case network = "Download failed. Check your connection and retry."
        case range = "Couldn’t resume. Try again or cancel to start over."
        case noSpace = "Not enough free space. Make room and retry."
        case existing = "The existing model file failed verification. Move it out of the models folder and try again."
        case activation = "Couldn’t load this model. Try again or choose a different model."
    }
}

struct ModelInstaller: Sendable {
    typealias Progress = @MainActor @Sendable (Int) -> Void
    typealias Transfer = @Sendable (ModelAsset, URL, @escaping @Sendable (Int64) async -> Void) async throws -> Void

    var root = Engine.supportDirectory
    var transfer: Transfer = { asset, destination, report in
        try await ModelTransfer.download(asset, to: destination, report: report)
    }

    private var cache: URL { root.appendingPathComponent("downloads", isDirectory: true) }
    var directory: URL { root.appendingPathComponent("models", isDirectory: true) }

    func destination(_ model: ModelAsset) -> URL {
        directory.appendingPathComponent(model.filename)
    }

    func partial(_ asset: ModelAsset) -> URL {
        cache.appendingPathComponent(asset.sha256 + ".part")
    }

    private func savedBytes(_ asset: ModelAsset) -> Int64? {
        guard let values = try? partial(asset).resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              values.isRegularFile == true, let size = values.fileSize else { return nil }
        return Int64(size)
    }

    func savedPercent(_ model: ModelAsset) -> Int? {
        guard let saved = savedBytes(model), saved > 0 else { return nil }
        return Int(min(model.bytes, saved) * 100 / model.bytes)
    }

    func discard(_ model: ModelAsset) throws {
        guard savedBytes(model) != nil else { return }
        try FileManager.default.removeItem(at: partial(model))
    }

    private func fetch(_ asset: ModelAsset, report: @escaping @Sendable (Int64) async -> Void) async throws {
        try Task.checkCancellation()
        let file = partial(asset)
        if savedBytes(asset) == nil { try Data().write(to: file, options: .withoutOverwriting) }
        do {
            if savedBytes(asset) != asset.bytes {
                try await transfer(asset, file, report)
            }
            try Task.checkCancellation()
            await report(asset.bytes)
            try asset.verify(file)
        } catch ModelAsset.Failure.corrupt {
            try FileManager.default.removeItem(at: file)
            throw ModelAsset.Failure.corrupt
        }
    }

    func install(_ model: ModelAsset, progress: @escaping Progress) async throws {
        try Task.checkCancellation()
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        let target = destination(model)
        if files.fileExists(atPath: target.path) {
            await progress(100)
            do { try model.verify(target) }
            catch ModelAsset.Failure.corrupt { throw ModelAsset.Failure.existing }
            try Task.checkCancellation()
            try discard(model)
            return
        }

        let remaining = max(0, model.bytes - (savedBytes(model) ?? 0))
        if let space = try root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage, space < remaining + 16_000_000 {
            throw ModelAsset.Failure.noSpace
        }
        try files.createDirectory(at: cache, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        try await fetch(model) { received in
            await progress(Int(received * 100 / model.bytes))
        }
        try Task.checkCancellation()
        // Never replace a model that appeared while the download was running.
        try files.moveItem(at: partial(model), to: target)
    }
}

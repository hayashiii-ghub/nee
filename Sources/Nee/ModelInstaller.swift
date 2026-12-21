import CryptoKit
import Foundation

struct ModelAsset: Sendable, Hashable {
    let url: URL
    let bytes: Int64
    let sha256: String

    static let standard = ModelAsset(
        url: URL(string: "https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/2965d8452a2b9f951439f66bc287ec469a4118af/cohere-transcribe-2-q8_0.gguf")!,
        bytes: 2_313_732_064,
        sha256: "4f9e7fa9b5af1f4f993d6984f2218ffa38502a8578dc821f99aecefbea561820")
    static let nano = ModelAsset(
        url: URL(string: "https://huggingface.co/cstr/cohere-transcribe-2.0-nano-GGUF/resolve/9a191d6b52e9f34aeb69411cb801c0ec4931f857/cohere-transcribe-2-nano-q8_0.gguf")!,
        bytes: 504_498_240,
        sha256: "190d17c4cc5eb57cea55d4b8dae41ec1c033c6f7e8a7bd1efcd526d0cc4e9037")
    static let irodori = ModelAsset(
        url: URL(string: "https://huggingface.co/sakasegawa/Irodori-TTS-v5-Small-PDD-4step-GGUF/resolve/555e378bc9b97d75ea17888bfc2c03dcd256d479/Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf")!,
        bytes: 1_759_757_216,
        sha256: "33b87bec3b9bcc7d777b7ecdaebd2b987584883098e119949f9aaf40cb3ad25d")
    static let speech = ModelAsset(
        url: URL(string: "https://github.com/nyosegawa/speech.cpp/releases/download/v0.20.0/speech-0.20.0-macos-arm64-metal.zip")!,
        bytes: 6_974_720,
        sha256: "51a42cc2b0ad5e084de9f82d9d382af9b777bfeb4f7f058c7fcbc1607940be3a")

    static func verify(_ file: URL, sha256: String, bytes: Int64? = nil) throws {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        if let bytes, try handle.seekToEnd() != bytes { throw Failure.corrupt }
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
        case incomplete = "The Irodori folder is incomplete. Check the setup guide."
        case noSpace = "Not enough free space. Make room and retry."
    }
}

struct ModelInstaller: Sendable {
    typealias Progress = @MainActor @Sendable (Int) -> Void
    typealias Transfer = @Sendable (ModelAsset, URL, @escaping @Sendable (Int64) async -> Void) async throws -> Void
    static let speechSHA256 = "1b424bfe7c9dbbe95c0de713f41393d71ae6357924e5499b0d428ead656961a0"

    var root = Engine.supportDirectory
    var voices = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Irodori")
    var transfer: Transfer = { asset, destination, report in
        try await ModelTransfer.download(asset, to: destination, report: report)
    }

    private var cache: URL { root.appendingPathComponent("downloads", isDirectory: true) }

    func partial(_ asset: ModelAsset) -> URL {
        cache.appendingPathComponent(asset.sha256 + ".part")
    }

    private func assets(for model: ModelAsset) -> [ModelAsset] {
        model == .irodori ? [.speech, model] : [model]
    }

    private func savedBytes(_ asset: ModelAsset) -> Int64? {
        guard let values = try? partial(asset).resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              values.isRegularFile == true, let size = values.fileSize else { return nil }
        return Int64(size)
    }

    func savedPercent(_ model: ModelAsset) -> Int? {
        let parts = assets(for: model)
        let sizes = parts.compactMap { savedBytes($0) }
        guard sizes.contains(where: { $0 > 0 }) else { return nil }
        let total = parts.reduce(Int64(0)) { $0 + $1.bytes }
        return Int(min(total, sizes.reduce(0, +)) * 100 / total)
    }

    func discard(_ model: ModelAsset) throws {
        for asset in assets(for: model) where savedBytes(asset) != nil {
            try FileManager.default.removeItem(at: partial(asset))
        }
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
            try ModelAsset.verify(file, sha256: asset.sha256, bytes: asset.bytes)
        } catch ModelAsset.Failure.corrupt {
            try FileManager.default.removeItem(at: file)
            throw ModelAsset.Failure.corrupt
        }
    }

    func install(_ model: ModelAsset, progress: @escaping Progress) async throws {
        try Task.checkCancellation()
        let files = FileManager.default
        let reading = model == .irodori
        let directory = root.appendingPathComponent(reading ? "irodori" : "models", isDirectory: true)
        try files.createDirectory(at: reading ? root : directory, withIntermediateDirectories: true)
        if reading {
            if IrodoriWorker.isInstalled(in: directory) { try discard(model); return }
            if files.fileExists(atPath: directory.path) { throw ModelAsset.Failure.incomplete }
        } else if try Engine.model(in: directory) != nil {
            try discard(model)
            return
        }

        let parts = assets(for: model)
        let total = parts.reduce(Int64(0)) { $0 + $1.bytes }
        let remaining = parts.reduce(Int64(0)) { $0 + max(0, $1.bytes - (savedBytes($1) ?? 0)) }
        if let space = try root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage, space < remaining + 16_000_000 {
            throw ModelAsset.Failure.noSpace
        }
        try files.createDirectory(at: cache, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        for asset in parts {
            let previous = parts.filter { $0 != asset }.reduce(Int64(0)) {
                $0 + min($1.bytes, savedBytes($1) ?? 0)
            }
            try await fetch(asset) { received in
                let count = previous + received
                await progress(Int(count * 100 / total))
            }
        }
        try Task.checkCancellation()
        if reading {
            if !IrodoriWorker.isInstalled(in: directory) {
                try installReader(in: directory)
            }
        } else if try Engine.model(in: directory) == nil {
            try files.moveItem(at: partial(model), to: directory.appendingPathComponent(model.url.lastPathComponent))
        }
        try discard(model)
    }

    private func installReader(in directory: URL) throws {
        let files = FileManager.default
        let stage = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: root, create: true)
        defer { try? files.removeItem(at: stage) }
        let payload = stage.appendingPathComponent("payload", isDirectory: true)
        try files.createDirectory(at: payload, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        for voice in IrodoriVoice.allCases {
            try files.copyItem(at: voices.appendingPathComponent(voice.file), to: payload.appendingPathComponent(voice.file))
        }
        try extractSpeech(from: partial(.speech), into: payload)
        // Keep the verified download available until the complete reader can be installed atomically.
        try files.linkItem(at: partial(.irodori), to: payload.appendingPathComponent("model.gguf"))
        try Task.checkCancellation()
        try files.moveItem(at: payload, to: directory)
    }

    private func extractSpeech(from archive: URL, into folder: URL) throws {
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-qq", "-j", archive.path, "speech", "-d", folder.path]
        try unzip.run()
        unzip.waitUntilExit()
        guard unzip.terminationStatus == 0 else { throw ModelAsset.Failure.corrupt }
        let executable = folder.appendingPathComponent("speech")
        try ModelAsset.verify(executable, sha256: Self.speechSHA256)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
    }
}

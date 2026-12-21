import Foundation
import Testing
@testable import Nee

struct ModelDownloadTests {
    private let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private var models: URL { root.appendingPathComponent("models") }
    private var reading: URL { root.appendingPathComponent("irodori") }
    private var project: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    private let sample = ModelAsset(url: URL(string: "https://example.invalid/test.gguf")!,
        bytes: 3, sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")

    @Test func pinsMatchTheSetupScripts() throws {
        let script = try String(contentsOf: project.appendingPathComponent("script/fetch_engine.sh"), encoding: .utf8)
        let readme = try String(contentsOf: project.appendingPathComponent("README.md"), encoding: .utf8)
        for asset in [ModelAsset.standard, .nano] {
            #expect(script.contains(asset.sha256))
            #expect(readme.contains(asset.url.absoluteString))
            for part in asset.url.pathComponents.dropFirst(2) where part != "resolve" {
                #expect(script.contains(part))
            }
        }
        let speech = try String(contentsOf: project.appendingPathComponent("script/install_irodori.sh"), encoding: .utf8)
        #expect(speech.contains(ModelInstaller.speechSHA256))
        #expect(speech.contains(ModelAsset.irodori.sha256))
    }

    @Test func installedModelsAreKeptEvenWhenAddedDuringTransfer() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let original = models.appendingPathComponent("own.gguf")
        let installer = ModelInstaller(root: root) { _, destination, _ in
            try Data("abc".utf8).write(to: destination)
            try Data("existing".utf8).write(to: original, options: .withoutOverwriting)
        }
        try await installer.install(sample) { _ in }
        try await installer.install(.nano) { _ in Issue.record("Should not download") }
        #expect(try FileManager.default.contentsOfDirectory(atPath: models.path) == ["own.gguf"])
        #expect(try Data(contentsOf: original) == Data("existing".utf8))
    }

    @Test func installedReaderSkipsAllDownloads() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: reading, withIntermediateDirectories: true)
        let helper = reading.appendingPathComponent("speech")
        try Data("existing".utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
        for name in ["model.gguf"] + IrodoriVoice.allCases.map(\.file) {
            try Data("original".utf8).write(to: reading.appendingPathComponent(name))
        }
        let installer = ModelInstaller(root: root) { _, _, _ in Issue.record("Should not download") }
        try await installer.install(.irodori) { _ in }
        #expect(try Data(contentsOf: helper) == Data("existing".utf8))
    }

    @Test func incompleteReaderIsPreserved() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: reading, withIntermediateDirectories: true)
        let file = reading.appendingPathComponent("model.gguf")
        try Data("keep".utf8).write(to: file)
        let installer = ModelInstaller(root: root) { _, _, _ in Issue.record("Should not download") }
        await #expect(throws: ModelAsset.Failure.incomplete) { try await installer.install(.irodori) { _ in } }
        #expect(try Data(contentsOf: file) == Data("keep".utf8))
    }

    @Test func invalidModelOrHelperNeverBecomesVisible() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root, voices: project.appendingPathComponent("Assets/Irodori")) { _, file, _ in
            try Data("bad".utf8).write(to: file)
        }
        for model in [sample, .irodori] {
            await #expect(throws: ModelAsset.Failure.corrupt) { try await installer.install(model) { _ in } }
        }
        #expect(try Engine.model(in: models) == nil)
        #expect(!FileManager.default.fileExists(atPath: reading.path))
    }

    @MainActor
    @Test func retryInstallsOnlyVerifiedDataAndNotifiesOnce() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { asset, target, _ in
            if asset == .standard { throw URLError(.badServerResponse) }
            try Data("abc".utf8).write(to: target)
        }
        var installed = 0
        let job = ModelDownload(.standard, installer: installer) { installed += 1 }
        job.start()
        try await wait(for: job)
        #expect(job.error == ModelAsset.Failure.network.rawValue)
        #expect(!job.installed && installed == 0)
        job.model = sample
        job.start()
        job.start()
        try await wait(for: job)
        #expect(job.error == nil && job.installed)
        #expect(installed == 1)
        let result = try #require(try Engine.model(in: models))
        #expect(result.lastPathComponent == "test.gguf")
        #expect(try Data(contentsOf: result) == Data("abc".utf8))
    }

    @MainActor
    @Test func cancellationLeavesNoModelOrError() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { model, file, report in
            try Data("a".utf8).write(to: file)
            await report(model.bytes / 2)
            try await Task.sleep(for: .seconds(5))
        }
        let job = ModelDownload(.nano, installer: installer) { Issue.record("Cancelled job installed") }
        job.start()
        for _ in 0..<200 where job.percent == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(job.percent == 50)
        job.cancel()
        try await wait(for: job)
        #expect(!job.installed && job.error == nil)
        #expect(job.savedPercent == nil)
        #expect(!FileManager.default.fileExists(atPath: installer.partial(.nano).path))
        #expect(try Engine.model(in: models) == nil)
    }

    @Test func quitDuringVerificationReusesTheWholeFile() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { _, _, _ in Issue.record("Already downloaded") }
        let prefix = installer.partial(sample)
        try FileManager.default.createDirectory(at: prefix.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("abc".utf8).write(to: prefix)
        #expect(installer.savedPercent(sample) == 100)
        try await installer.install(sample) { _ in }
        #expect(try Data(contentsOf: models.appendingPathComponent("test.gguf")) == Data("abc".utf8))
        #expect(installer.savedPercent(sample) == nil)
    }

    @MainActor
    @Test func connectionLossResumesWithoutAnotherClick() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { _, file, report in
            if try Data(contentsOf: file).isEmpty {
                try Data("a".utf8).write(to: file)
                await report(1)
                throw URLError(.networkConnectionLost)
            }
            try #require(try Data(contentsOf: file) == Data("a".utf8))
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data("bc".utf8))
        }
        var completions = 0
        let job = ModelDownload(sample, installer: installer) { completions += 1 }
        job.start()
        for _ in 0..<100 where !job.waiting { try await Task.sleep(for: .milliseconds(5)) }
        #expect(job.waiting && job.percent == 33)
        try await wait(for: job)
        #expect(job.installed && !job.waiting && job.error == nil)
        #expect(completions == 1 && installer.savedPercent(sample) == nil)
    }

    @MainActor
    @Test func quitKeepsBytesAndNewJobWaitsForResume() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { _, file, report in
            try Data("a".utf8).write(to: file)
            await report(1)
            try await Task.sleep(for: .seconds(5))
        }
        let job = ModelDownload(sample, installer: installer) { Issue.record("Interrupted transfer installed") }
        job.start()
        for _ in 0..<100 where job.percent == 0 { try await Task.sleep(for: .milliseconds(10)) }
        job.stopForQuit()
        try await wait(for: job)
        let next = ModelInstaller(root: root) { _, file, _ in
            try #require(try Data(contentsOf: file) == Data("a".utf8))
            try Data("abc".utf8).write(to: file)
        }
        let reopened = ModelDownload(sample, installer: next) {}
        #expect(reopened.savedPercent == 33 && reopened.percent == nil)
        #expect(try Engine.model(in: models) == nil)
        reopened.start()
        try await wait(for: reopened)
        #expect(reopened.installed && reopened.savedPercent == nil)
    }

    @MainActor
    @Test func restoresNanoAndCancelsOnlyTheRequestedModel() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root)
        try FileManager.default.createDirectory(at: installer.partial(.nano).deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        for asset in [ModelAsset.nano, .speech, .irodori] {
            try Data("prefix".utf8).write(to: installer.partial(asset))
        }
        let speech = ModelDownload(.standard, installer: installer) {}
        let reader = ModelDownload(.irodori, installer: installer) {}
        #expect(speech.model == .nano && speech.savedPercent == 0)
        #expect(reader.savedPercent == 0)
        reader.cancel()
        #expect(reader.savedPercent == nil)
        #expect(!FileManager.default.fileExists(atPath: installer.partial(.speech).path))
        #expect(!FileManager.default.fileExists(atPath: installer.partial(.irodori).path))
        #expect(try Data(contentsOf: installer.partial(.nano)) == Data("prefix".utf8))
        speech.cancel()
        #expect(speech.savedPercent == nil)
        #expect(!FileManager.default.fileExists(atPath: installer.partial(.nano).path))
    }

    @MainActor
    @Test func cancellingWhileOfflinePreventsRetries() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { _, file, _ in
            try Data("a".utf8).write(to: file)
            throw URLError(.notConnectedToInternet)
        }
        let job = ModelDownload(sample, installer: installer) { Issue.record("Cancelled job installed") }
        job.start()
        for _ in 0..<100 where !job.waiting { try await Task.sleep(for: .milliseconds(5)) }
        #expect(job.waiting)
        job.cancel()
        try await wait(for: job)
        #expect(!job.waiting && job.error == nil && installer.savedPercent(sample) == nil)
        #expect(!FileManager.default.fileExists(atPath: installer.partial(sample).path))
    }

    @MainActor
    private func wait(for job: ModelDownload) async throws {
        for _ in 0..<200 where job.percent != nil { try await Task.sleep(for: .milliseconds(10)) }
        try #require(job.percent == nil)
    }
}

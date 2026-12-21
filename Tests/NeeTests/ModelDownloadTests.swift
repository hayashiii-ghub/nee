import Foundation
import Testing
@testable import Nee

struct ModelDownloadTests {
    private let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private var models: URL { root.appendingPathComponent("models") }
    private var project: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    private let sample = ModelAsset(url: URL(string: "https://example.invalid/test.gguf")!,
        bytes: 3, sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")

    @Test func dictationPinsMatchTheSetupScriptReadmeAndNotices() throws {
        let script = try String(contentsOf: project.appendingPathComponent("script/fetch_engine.sh"), encoding: .utf8)
        let readme = try String(contentsOf: project.appendingPathComponent("README.md"), encoding: .utf8)
        let notices = try String(contentsOf: project.appendingPathComponent("THIRD_PARTY_NOTICES.md"), encoding: .utf8)
        for asset in [ModelAsset.standard, .nano] {
            #expect(script.contains(asset.sha256))
            #expect(readme.contains(asset.url.absoluteString))
            #expect(notices.contains(asset.url.absoluteString.replacingOccurrences(of: "/resolve/", with: "/blob/")))
            for part in asset.url.pathComponents.dropFirst(2) where part != "resolve" {
                #expect(script.contains(part))
            }
        }
    }

    @Test func installedModelsAreKeptEvenWhenAddedDuringTransfer() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let original = models.appendingPathComponent("own.gguf")
        let installer = ModelInstaller(root: root) { _, destination, _ in
            try Data("abc".utf8).write(to: destination)
            try Data("existing".utf8).write(to: original, options: .withoutOverwriting)
        }
        try await installer.install(sample) { _ in }
        try await installer.install(sample) { _ in }
        #expect(try FileManager.default.contentsOfDirectory(atPath: models.path).sorted() == ["own.gguf", "test.gguf"])
        #expect(try Data(contentsOf: installer.destination(sample)) == Data("abc".utf8))
        #expect(try Data(contentsOf: original) == Data("existing".utf8))
    }

    @MainActor
    @Test func firstSetupUsesNanoButResumesAnUnfinishedStandardDownload() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root)
        let fresh = ModelDownload(installer: installer) { _ in }
        #expect(fresh.model == .nano && fresh.active == nil)
        try FileManager.default.createDirectory(at: installer.partial(.standard).deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data("part".utf8).write(to: installer.partial(.standard))
        let resumed = ModelDownload(installer: installer, active: installer.destination(.nano)) { _ in }
        #expect(resumed.model == .standard && resumed.savedPercent == 0)
        #expect(resumed.active == installer.destination(.nano))
    }

    @Test func selectedFilenameWinsAndMissingChoicesFallBackToExistingFiles() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root)
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
        let standard = installer.destination(.standard)
        let nano = installer.destination(.nano)
        try Data([1]).write(to: standard)
        #expect(try Engine.model(in: models)?.standardizedFileURL == standard.standardizedFileURL)
        try Data([2]).write(to: nano)
        try FileManager.default.createDirectory(at: models.appendingPathComponent("a.gguf"), withIntermediateDirectories: false)
        #expect(try Engine.model(in: models, preferred: standard.lastPathComponent)?.standardizedFileURL == standard.standardizedFileURL)
        #expect(try Engine.model(in: models, preferred: nano.lastPathComponent)?.standardizedFileURL == nano.standardizedFileURL)
        #expect(try Engine.model(in: models, preferred: "../missing.gguf")?.standardizedFileURL == nano.standardizedFileURL)
        try FileManager.default.removeItem(at: nano)
        #expect(try Engine.model(in: models, preferred: nano.lastPathComponent)?.standardizedFileURL == standard.standardizedFileURL)
    }

    @MainActor
    @Test func switchingWaitsForSpeechAndReusesVerifiedModels() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { _, target, _ in
            try Data("abc".utf8).write(to: target, options: .atomic)
        }
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
        let original = installer.destination(.standard)
        try Data("untouched".utf8).write(to: original)
        var idle = false
        var used: [URL] = []
        let job = ModelDownload(installer: installer, active: original, canSwitch: { idle }) { used.append($0) }
        job.select(sample)
        for _ in 0..<150 where !job.waitingForIdle { try await Task.sleep(for: .milliseconds(10)) }
        try #require(job.waitingForIdle && used.isEmpty && job.active == original)
        job.select(.nano)
        idle = true
        try await wait(for: job)
        let target = installer.destination(sample)
        #expect(job.active == target && used == [target])
        #expect(try Data(contentsOf: original) == Data("untouched".utf8))
        let offline = ModelInstaller(root: root) { _, _, _ in Issue.record("Unexpected transfer") }
        let reopened = ModelDownload(installer: offline, active: original) { used.append($0) }
        reopened.select(sample)
        try await wait(for: reopened)
        #expect(reopened.active == target && used == [target, target])
    }

    @MainActor
    @Test func failedSwitchKeepsThePreviousSelectionAndNeverReplacesLocalFiles() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { _, _, _ in Issue.record("Unexpected transfer") }
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
        let original = installer.destination(.nano)
        let target = installer.destination(sample)
        try Data("keep".utf8).write(to: original)
        try Data("bad".utf8).write(to: target)
        let job = ModelDownload(installer: installer, active: original) { _ in throw ModelAsset.Failure.activation }
        job.select(sample)
        try await wait(for: job)
        #expect(job.error == ModelAsset.Failure.existing.rawValue && job.active == original)
        #expect(try Data(contentsOf: target) == Data("bad".utf8))
        try Data("abc".utf8).write(to: target)
        job.select(sample)
        try await wait(for: job)
        #expect(job.error == ModelAsset.Failure.activation.rawValue && job.active == original)
        #expect(try Data(contentsOf: original) == Data("keep".utf8))
    }

    @Test func invalidModelsNeverBecomeVisible() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for content in ["ab", "bad", "abcd"] {
            let installer = ModelInstaller(root: root) { _, file, _ in
                try Data(content.utf8).write(to: file)
            }
            await #expect(throws: ModelAsset.Failure.corrupt) { try await installer.install(sample) { _ in } }
            #expect(try Engine.model(in: models) == nil)
            #expect(!FileManager.default.fileExists(atPath: installer.partial(sample).path))
        }
    }

    @MainActor
    @Test func retryInstallsOnlyVerifiedDataAndNotifiesOnce() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { asset, target, _ in
            if asset == .standard { throw URLError(.badServerResponse) }
            try Data("abc".utf8).write(to: target)
        }
        var installed = 0
        let job = ModelDownload(.standard, installer: installer) { _ in installed += 1 }
        job.start()
        try await wait(for: job)
        #expect(job.error == ModelAsset.Failure.network.rawValue)
        #expect(job.active == nil && installed == 0)
        job.model = sample
        job.start()
        job.start()
        try await wait(for: job)
        #expect(job.error == nil && job.active != nil)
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
        let job = ModelDownload(.nano, installer: installer) { _ in Issue.record("Cancelled job installed") }
        job.start()
        for _ in 0..<200 where job.percent == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(job.percent == 50)
        job.cancel()
        try await wait(for: job)
        #expect(job.active == nil && job.error == nil)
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
        let job = ModelDownload(sample, installer: installer) { _ in completions += 1 }
        job.start()
        for _ in 0..<100 where !job.waiting { try await Task.sleep(for: .milliseconds(5)) }
        #expect(job.waiting && job.percent == 33)
        try await wait(for: job)
        #expect(job.active != nil && !job.waiting && job.error == nil)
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
        let job = ModelDownload(sample, installer: installer) { _ in Issue.record("Interrupted transfer installed") }
        job.start()
        for _ in 0..<100 where job.percent == 0 { try await Task.sleep(for: .milliseconds(10)) }
        job.stopForQuit()
        try await wait(for: job)
        let next = ModelInstaller(root: root) { _, file, _ in
            try #require(try Data(contentsOf: file) == Data("a".utf8))
            try Data("abc".utf8).write(to: file)
        }
        let reopened = ModelDownload(sample, installer: next) { _ in }
        #expect(reopened.savedPercent == 33 && reopened.percent == nil)
        #expect(try Engine.model(in: models) == nil)
        reopened.start()
        try await wait(for: reopened)
        #expect(reopened.active != nil && reopened.savedPercent == nil)
    }

    @MainActor
    @Test func restoresNanoAndCancelsOnlyTheRequestedModel() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root)
        try FileManager.default.createDirectory(at: installer.partial(.nano).deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        for asset in [ModelAsset.nano, .standard] {
            try Data("prefix".utf8).write(to: installer.partial(asset))
        }
        let job = ModelDownload(.standard, installer: installer) { _ in }
        #expect(job.model == .nano && job.savedPercent == 0)
        job.cancel()
        #expect(job.savedPercent == nil)
        #expect(!FileManager.default.fileExists(atPath: installer.partial(.nano).path))
        #expect(try Data(contentsOf: installer.partial(.standard)) == Data("prefix".utf8))
        let reopened = ModelDownload(.standard, installer: installer) { _ in }
        #expect(reopened.model == .standard && reopened.savedPercent == 0)
    }

    @MainActor
    @Test func cancellingWhileOfflinePreventsRetries() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let installer = ModelInstaller(root: root) { _, file, _ in
            try Data("a".utf8).write(to: file)
            throw URLError(.notConnectedToInternet)
        }
        let job = ModelDownload(sample, installer: installer) { _ in Issue.record("Cancelled job installed") }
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

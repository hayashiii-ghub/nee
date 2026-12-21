import Foundation
import Testing
@testable import Nee

@MainActor
struct EngineTests {
    private let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    @Test func startsOnDemandAndReleasesOnlyAfterDictationFinishes() async throws {
        let suite = "nee.engine.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let helper = directory.appendingPathComponent("helper")
        try Data("#!/bin/sh\nexec /bin/sleep 30\n".utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
        let engine = Engine(directory: directory, helper: helper, defaults: defaults, idleTimeout: .milliseconds(100))
        defer { engine.stop() }
        #expect(!engine.prepare())
        #expect(await engine.readiness() == .modelMissing)

        let file = directory.appendingPathComponent("selected.gguf")
        try Data().write(to: directory.appendingPathComponent("other.gguf"))
        try Data().write(to: file)
        defaults.set(file.lastPathComponent, forKey: "dictationModelFilename")
        try #require(engine.prepare())
        #expect(!engine.isRunning)
        #expect(engine.currentModel?.lastPathComponent == file.lastPathComponent)
        #expect(await engine.readiness() == .standby)

        try #require(engine.beginDictation())
        #expect(engine.isRunning)
        engine.scheduleIdleStop()
        try #require(engine.beginDictation())
        try await Task.sleep(for: .milliseconds(180))
        #expect(engine.isRunning)
        engine.scheduleIdleStop()
        for _ in 0..<150 where engine.isRunning { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!engine.isRunning)
        #expect(await engine.readiness() == .standby)
        #expect(engine.currentModel?.lastPathComponent == file.lastPathComponent)
        #expect(FileManager.default.fileExists(atPath: file.path))
        try #require(engine.beginDictation())
        #expect(engine.isRunning)
        #expect(engine.currentModel?.lastPathComponent == file.lastPathComponent)
    }

    @Test func aMissingHelperIsNotReportedAsStandby() async throws {
        let suite = "nee.engine.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data().write(to: directory.appendingPathComponent("voice.gguf"))
        let engine = Engine(directory: directory, helper: directory.appendingPathComponent("missing"), defaults: defaults)
        #expect(!engine.prepare())
        #expect(!engine.beginDictation())
        #expect(await engine.readiness() == .stopped)
    }
}

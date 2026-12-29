import Foundation
import Testing
@testable import Nee

struct AgentToolsFixture {
    let root: URL
    let installer: AgentTools
    let source: URL

    init(in root: URL) throws {
        self.root = root
        let app = root.appendingPathComponent("Test's Apps/nee.app")
        let files = FileManager.default
        let home = root.appendingPathComponent("Home")
        let project = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let resources = app.appendingPathComponent("Contents/Resources")
        let executable = app.appendingPathComponent("Contents/MacOS/nee")
        source = resources.appendingPathComponent("skills/nee-speak/SKILL.md")
        try files.createDirectory(at: home, withIntermediateDirectories: true)
        try files.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.createDirectory(at: source.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: executable)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        try files.copyItem(at: project.appendingPathComponent("skills/nee-speak/SKILL.md"), to: source)
        try files.copyItem(at: project.appendingPathComponent("Assets/AgentMarks"),
                           to: resources.appendingPathComponent("AgentMarks"))
        installer = AgentTools(app: app, home: home)
    }
}

struct AgentToolsTests {
    let files = FileManager.default

    private func fixture(_ body: (AgentToolsFixture) throws -> Void) throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        try body(AgentToolsFixture(in: root))
    }

    @Test func linkedCLIUsesTheSameAppAndSkillAsDirectLaunch() throws {
        try fixture { sample in
            let direct = sample.installer
            let binary = direct.app.appendingPathComponent("Contents/MacOS/nee")
            let link = direct.home.appendingPathComponent("nee")
            try files.createSymbolicLink(at: link, withDestinationURL: binary)
            let app = try #require(AgentTools.appURL(for: link))
            #expect(app == AgentTools.appURL(for: binary))
            let linked = AgentTools(app: app, home: direct.home)
            for client in AgentClient.allCases {
                #expect(try linked.perform(.setup, for: client) == .installed)
                #expect(direct.check(client) == .installed)
            }
            #expect(try files.destinationOfSymbolicLink(atPath: link.path) == binary.path)
            #expect(AgentTools.appURL(for: direct.home.appendingPathComponent("bin/nee")) == nil)
        }
    }

    @MainActor @Test func integrationStatesFollowOnlyTheChosenTool() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        let sample = try AgentToolsFixture(in: root)
        let controller = AgentToolsController(installer: sample.installer)
        #expect(controller.state(for: .codex) == .checking)
        await controller.change(.setup, for: .codex)
        #expect(controller.state(for: .codex) == .connected)
        #expect(controller.state(for: .claude) == .connect)
        try (Data(contentsOf: sample.source) + Data("\nUpdate".utf8)).write(to: sample.source)
        await controller.change(.setup, for: .claude)
        #expect(controller.state(for: .codex) == .update)
        let folder = sample.installer.folder(.codex)
        try Data("edited".utf8).write(to: folder.appendingPathComponent("SKILL.md"))
        await controller.change(.disconnect, for: .claude)
        #expect(controller.state(for: .claude) == .connect && !controller.busy)
        guard case .review(_, let url) = controller.state(for: .codex) else {
            Issue.record("Expected an edited skill to require review")
            return
        }
        #expect(url == folder)
    }

    @Test func independentClientsAndReversibleChanges() throws {
        try fixture { sample in
            let tools = sample.installer
            for client in AgentClient.allCases {
                #expect(tools.check(client) == .missing)
            }
            #expect(try files.contentsOfDirectory(atPath: tools.home.path).isEmpty)
            for client in AgentClient.allCases {
                #expect(try tools.perform(.setup, for: client) == .installed)
                #expect(try tools.perform(.setup, for: client) == .installed)
                let installed = try String(contentsOf: tools.folder(client).appendingPathComponent("SKILL.md"), encoding: .utf8)
                #expect(installed.contains("Test'\\''s Apps/nee.app/Contents/MacOS/nee' speak --if-idle -"))
            }
            #expect(!files.fileExists(atPath: tools.home.appendingPathComponent(".local/bin").path))
            #expect(!files.fileExists(atPath: tools.home.appendingPathComponent(".claude/settings.json").path))
            #expect(!files.fileExists(atPath: tools.home.appendingPathComponent(".codex/hooks.json").path))
            try tools.perform(.disconnect, for: .codex)
            #expect(tools.check(.codex) == .missing)
            for other in [AgentClient.claude, .grok, .antigravity] {
                #expect(tools.check(other) == .installed)
                #expect(try tools.perform(.disconnect, for: other) == .missing)
            }
        }
    }

    @Test func updatesOnlySelectedOwnedCopy() throws {
        try fixture { sample in
            let tools = sample.installer
            try tools.perform(.setup, for: .claude)
            try tools.perform(.setup, for: .grok)
            let original = try Data(contentsOf: sample.source)
            try (original + Data("\nNew version\n".utf8)).write(to: sample.source)
            #expect(tools.check(.claude) == .outdated)
            #expect(try tools.perform(.setup, for: .claude) == .installed)
            #expect(tools.check(.grok) == .outdated)
            try files.removeItem(at: sample.source)
            #expect(tools.check(.claude) == .unavailable)
            #expect(throws: (any Error).self) { try tools.perform(.setup, for: .grok) }
            #expect(files.fileExists(atPath: tools.folder(.grok).path))
        }
    }

    @Test func protectsEditedUnmanagedAndExtendedSkills() throws {
        try fixture { sample in
            let tools = sample.installer
            let note = Data("Keep this".utf8)
            for client in AgentClient.allCases {
                try tools.perform(.setup, for: client)
                let folder = tools.folder(client)
                let changed: URL
                switch client {
                case .codex: changed = folder.appendingPathComponent("SKILL.md")
                case .claude: changed = folder.appendingPathComponent("notes.txt")
                case .antigravity: changed = folder.appendingPathComponent(".nee-install-manifest")
                case .grok:
                    try files.removeItem(at: folder.appendingPathComponent(".nee-install-manifest"))
                    changed = folder.appendingPathComponent("SKILL.md")
                }
                try note.write(to: changed)
                #expect(tools.check(client) == .conflict)
                #expect(throws: (any Error).self) { try tools.perform(.setup, for: client) }
                #expect(throws: (any Error).self) { try tools.perform(.disconnect, for: client) }
                #expect(try Data(contentsOf: changed) == note)
            }
        }
    }

    @Test func refusesLinkedParentsAndTargets() throws {
        try fixture { sample in
            let tools = sample.installer
            let outside = sample.root.appendingPathComponent("outside")
            try files.createDirectory(at: outside, withIntermediateDirectories: true)
            try files.createSymbolicLink(at: tools.home.appendingPathComponent(".gemini"), withDestinationURL: outside)
            try tools.perform(.setup, for: .codex)
            let skill = tools.folder(.codex).appendingPathComponent("SKILL.md")
            let copy = outside.appendingPathComponent("other.md")
            try files.moveItem(at: skill, to: copy)
            try files.createSymbolicLink(at: skill, withDestinationURL: copy)
            let folder = tools.folder(.grok)
            try files.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.createSymbolicLink(at: folder, withDestinationURL: outside)
            for client in [AgentClient.antigravity, .codex, .grok] {
                #expect(tools.check(client) == .conflict)
                #expect(throws: (any Error).self) { try tools.perform(.setup, for: client) }
                #expect(throws: (any Error).self) { try tools.perform(.disconnect, for: client) }
            }
            #expect(try files.contentsOfDirectory(atPath: outside.path) == ["other.md"])
        }
    }
}

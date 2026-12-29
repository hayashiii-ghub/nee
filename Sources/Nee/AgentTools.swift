import CryptoKit
import Darwin
import Foundation

enum AgentClient: String, CaseIterable, Identifiable, Sendable {
    case codex, claude, grok, antigravity

    var id: String { rawValue }

    var title: String {
        switch self {
        case .codex: "Codex"
        case .claude: "Claude Code"
        case .grok: "Grok Build"
        case .antigravity: "Antigravity"
        }
    }

    var skillsPath: String {
        switch self {
        case .codex: ".codex/skills"
        case .claude: ".claude/skills"
        case .grok: ".grok/skills"
        case .antigravity: ".gemini/config/skills"
        }
    }
}

struct AgentTools: Sendable {
    enum Status: String, Sendable {
        case missing, installed, outdated, conflict, unavailable
    }

    enum Action: String, Sendable {
        case check, setup, disconnect
    }

    let app: URL
    let home: URL
    private let skill = "nee-speak"
    private let manifest = ".nee-install-manifest"

    // Through a CLI symlink, Bundle.main can name the directory containing the link.
    static func appURL(for executable: URL) -> URL? {
        let binary = executable.resolvingSymlinksInPath()
        let app = binary.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard app.pathExtension == "app",
              binary.path == app.appendingPathComponent("Contents/MacOS/nee").path else { return nil }
        return app
    }

    init(app: URL = Bundle.main.bundleURL, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.app = app.standardizedFileURL
        self.home = home.resolvingSymlinksInPath().standardizedFileURL
    }

    func folder(_ client: AgentClient) -> URL {
        home.appendingPathComponent(client.skillsPath).appendingPathComponent(skill)
    }

    private func source() throws -> Data {
        let executable = app.appendingPathComponent("Contents/MacOS/nee").path
        let path = app.appendingPathComponent("Contents/Resources/skills/\(skill)/SKILL.md")
        let instructions = try String(contentsOf: path, encoding: .utf8)
        let example = "'/Applications/nee.app/Contents/MacOS/nee'"
        guard FileManager.default.isExecutableFile(atPath: executable), instructions.contains(example),
              !executable.contains(where: \.isNewline), !executable.contains("\u{60}") else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // The agent's PATH can point at a different copy of nee.
        let quoted = "'" + executable.replacingOccurrences(of: "'", with: "'\\''") + "'"
        return Data(instructions.replacingOccurrences(of: example, with: quoted).utf8)
    }

    private func receipt(_ bytes: Data) -> Data {
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        return Data("work.hayashigoto.nee nee-speak v1\n\(hash)\n".utf8)
    }

    private func type(_ url: URL) throws -> FileAttributeType? {
        do {
            return try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    private func prepare(_ client: AgentClient, create: Bool) throws -> Bool {
        var parent = home
        for part in client.skillsPath.split(separator: "/") {
            parent.appendPathComponent(String(part))
            if try type(parent) == nil {
                guard create else { return false }
                try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false,
                                                        attributes: [.posixPermissions: 0o700])
            }
            guard try type(parent) == .typeDirectory else { throw CocoaError(.fileWriteNoPermission) }
        }
        return true
    }

    private func inspect(_ directory: URL, source: Data) throws -> Status {
        guard let kind = try type(directory) else { return .missing }
        let file = directory.appendingPathComponent("SKILL.md")
        let marker = directory.appendingPathComponent(manifest)
        guard kind == .typeDirectory,
              try Set(FileManager.default.contentsOfDirectory(atPath: directory.path)) == ["SKILL.md", manifest],
              try type(file) == .typeRegular, try type(marker) == .typeRegular else { return .conflict }
        let installed = try Data(contentsOf: file)
        guard try Data(contentsOf: marker) == receipt(installed) else { return .conflict }
        return installed == source ? .installed : .outdated
    }

    func check(_ client: AgentClient) -> Status {
        guard let source = try? source() else { return .unavailable }
        do {
            guard try prepare(client, create: false) else { return .missing }
            return try inspect(folder(client), source: source)
        } catch {
            return .conflict
        }
    }

    @discardableResult
    func perform(_ action: Action, for client: AgentClient) throws -> Status {
        if action == .check { return check(client) }
        let bytes = try source()
        guard try prepare(client, create: action == .setup) else { return .missing }
        let files = FileManager.default
        let target = folder(client)
        let current = try inspect(target, source: bytes)
        guard current != .conflict else { throw CocoaError(.fileWriteFileExists) }
        let desired: Status = action == .setup ? .installed : .missing
        if current == desired { return desired }
        let stage = target.deletingLastPathComponent().appendingPathComponent(".nee-\(UUID())")
        if action == .setup {
            try files.createDirectory(at: stage, withIntermediateDirectories: false,
                                      attributes: [.posixPermissions: 0o700])
            do {
                try bytes.write(to: stage.appendingPathComponent("SKILL.md"), options: .withoutOverwriting)
                try receipt(bytes).write(to: stage.appendingPathComponent(manifest), options: .withoutOverwriting)
                // Publish both files together, never merging with an existing skill.
                let flag = current == .missing ? RENAME_EXCL : RENAME_SWAP
                guard renamex_np(stage.path, target.path, UInt32(flag)) == 0 else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
            } catch {
                try? files.removeItem(at: stage)
                throw error
            }
        } else {
            try files.moveItem(at: target, to: stage)
        }
        if current != .missing {
            // An editor may have saved the original while the replacement was being staged.
            guard (try? inspect(stage, source: bytes)) == current else {
                let flag = action == .setup ? RENAME_SWAP : RENAME_EXCL
                guard renamex_np(stage.path, target.path, UInt32(flag)) == 0 else {
                    throw CocoaError(.fileWriteUnknown)
                }
                if action == .setup { try? files.removeItem(at: stage) }
                throw CocoaError(.fileWriteFileExists)
            }
            try files.removeItem(at: stage)
        }
        guard check(client) == desired else { throw CocoaError(.fileWriteUnknown) }
        return desired
    }

    static let usage = "nee ai-tools check|setup|disconnect codex|claude|grok|antigravity"

    static func run(_ arguments: [String]) -> Int32 {
        guard arguments.count == 3, let action = Action(rawValue: arguments[1]),
              let client = AgentClient(rawValue: arguments[2]) else {
            FileHandle.standardError.write(Data((usage + "\n").utf8))
            return 1
        }
        guard let executable = Bundle.main.executableURL, let app = appURL(for: executable) else {
            print(Status.unavailable.rawValue)
            return 1
        }
        do {
            let state = try AgentTools(app: app).perform(action, for: client)
            print(state.rawValue)
            return state == .unavailable || state == .conflict ? 1 : 0
        } catch {
            FileHandle.standardError.write(Data("Could not change \(client.title). Check Integrations in nee.\n".utf8))
            return 1
        }
    }
}

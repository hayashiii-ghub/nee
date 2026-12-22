import AppKit
import SwiftUI

@MainActor
final class AgentToolsController: ObservableObject {
    @Published private(set) var states: [AgentClient: AgentTools.Status] = [:]
    @Published private(set) var checking = false
    @Published private(set) var workingClient: AgentClient?
    var busy: Bool { checking || workingClient != nil }
    @Published private(set) var message: String?
    @Published private(set) var failed = false
    let installer: AgentTools
    let marks: [AgentClient: NSImage]

    init(installer: AgentTools = AgentTools()) {
        self.installer = installer
        let directory = installer.app.appendingPathComponent("Contents/Resources/AgentMarks")
        marks = AgentClient.allCases.reduce(into: [:]) { marks, client in
            marks[client] = NSImage(contentsOf: directory.appendingPathComponent("\(client.id).svg"))
        }
    }

    var summary: String {
        if workingClient != nil { return "Working…" }
        if checking || states.isEmpty { return "Checking…" }
        if failed || states.values.contains(.unavailable) || states.values.contains(.conflict) {
            return "Needs attention"
        }
        if states.values.contains(.outdated) { return "Update available" }
        let count = states.values.filter { $0 == .installed }.count
        return count == 0 ? "Connect" : "\(count) connected"
    }

    func state(for client: AgentClient) -> IntegrationState {
        if workingClient == client { return .working }
        switch states[client] {
        case .missing: return .connect
        case .installed: return .connected
        case .outdated: return .update
        case .conflict:
            return .review("Check for an edited skill or a linked folder. Existing files are preserved.", installer.folder(client))
        case .unavailable: return .unavailable
        case nil: return .checking
        }
    }

    func refresh() {
        guard !busy else { return }
        checking = true
        message = nil
        failed = false
        Task {
            await load()
            checking = false
        }
    }

    private func load() async {
        let installer = installer
        states = await Task.detached(priority: .utility) {
            Dictionary(uniqueKeysWithValues: AgentClient.allCases.map { ($0, installer.check($0)) })
        }.value
    }

    func change(_ action: AgentTools.Action, for client: AgentClient) async {
        guard !busy else { return }
        workingClient = client
        message = nil
        failed = false
        defer { workingClient = nil }
        let installer = installer
        let result = await Task.detached(priority: .userInitiated) {
            try? installer.perform(action, for: client)
        }.value
        await load()
        failed = result == nil || result != states[client]
        if failed {
            message = "Couldn’t change \(client.title). Check the skill folder and try again."
        } else if action == .disconnect {
            message = "Disconnected \(client.title). Start a new session."
        } else {
            message = "Connected \(client.title). Start a new chat and ask “Use nee for reports in this chat.”"
        }
    }
}

struct AgentToolsView: View {
    @ObservedObject var tools: AgentToolsController

    var body: some View {
        SetupIntro(title: "Spoken reports", detail: "New chats start with speech off.")
        PreferenceGroup {
            ForEach(AgentClient.allCases) { client in
                let status = tools.states[client]
                let removable = status == .installed || status == .outdated
                IntegrationRow(name: client.title, state: tools.state(for: client),
                               connect: { Task { await tools.change(.setup, for: client) } },
                               disconnect: removable ? { Task { await tools.change(.disconnect, for: client) } } : nil,
                               removalMessage: "Remove the nee-speak skill for this tool. Other settings stay the same.") {
                    mark(client)
                }
            }
        }
        .disabled(tools.busy)
        if let message = tools.message {
            SettingsNote(message, isWarning: tools.failed)
        } else if tools.states.values.contains(.installed) {
            SettingsNote("In a new chat, try “Use nee for reports in this chat.”")
        }
    }

    @ViewBuilder private func mark(_ client: AgentClient) -> some View {
        if let image = tools.marks[client] {
            let icon = Image(nsImage: image).renderingMode(.template).resizable().scaledToFit()
            switch client {
            case .claude:
                icon.foregroundStyle(SettingsStyle.adaptive(light: 0xC35733, dark: 0xF1916D))
            case .antigravity:
                icon.foregroundStyle(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
            default: icon
            }
        } else {
            Image(systemName: "terminal").foregroundStyle(.secondary)
        }
    }
}

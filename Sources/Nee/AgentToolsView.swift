import AppKit
import SwiftUI

@MainActor
final class AgentToolsController: ObservableObject {
    @Published private(set) var states: [AgentClient: AgentTools.Status] = [:]
    @Published private(set) var busy = false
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
        if states.isEmpty { return "Checking…" }
        if states.values.contains(.unavailable) { return "Unavailable" }
        if states.values.contains(.conflict) { return "Needs review" }
        if states.values.contains(.outdated) { return "Update available" }
        let count = states.values.filter { $0 == .installed }.count
        return count == 0 ? "Set Up" : "\(count) installed"
    }

    func refresh() {
        guard !busy else { return }
        busy = true
        Task {
            await load()
            busy = false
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
        busy = true
        defer { busy = false }
        let installer = installer
        let result = await Task.detached(priority: .userInitiated) {
            try? installer.perform(action, for: client)
        }.value
        await load()
        failed = result == nil || result != states[client]
        if failed {
            message = "Couldn’t change \(client.title). Check the skill folder and try again."
        } else if action == .disconnect {
            message = "Removed the skill for \(client.title). Start a new chat for the change to take effect."
        } else {
            message = "Start a new chat in \(client.title) and ask “Use nee for reports in this chat.”"
        }
    }
}

struct AgentToolsView: View {
    @ObservedObject var tools: AgentToolsController
    @State private var removing: AgentClient?

    var body: some View {
        SetupIntro(title: "Spoken reports", detail: "Install the skill for each tool you use. New chats start with speech off.")
        PreferenceGroup {
            ForEach(AgentClient.allCases) { client in
                row(client)
            }
        }
        .confirmationDialog("Disconnect \(removing?.title ?? "AI tool")?",
                            isPresented: Binding(get: { removing != nil },
                                                 set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            if let client = removing {
                Button("Disconnect", role: .destructive) {
                    Task { await tools.change(.disconnect, for: client) }
                }
            }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: {
            Text("Remove the nee-speak skill for this tool. Other settings stay the same.")
        }
        SettingsNote(tools.message ?? "In a new chat, try “Use nee for reports in this chat.”", isWarning: tools.failed)
    }

    private func row(_ client: AgentClient) -> some View {
        let status = tools.states[client]
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                mark(client).frame(width: 24, height: 24).accessibilityHidden(true)
                Text(client.title)
                Spacer(minLength: 0)
                switch status {
                case .missing, .outdated:
                    let label = status == .outdated ? "Update" : "Set Up"
                    Button(label) {
                        Task { await tools.change(.setup, for: client) }
                    }
                    .buttonStyle(SettingsActionButton())
                    .accessibilityLabel("\(label) \(client.title)")
                case .installed:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        .accessibilityLabel("Skill installed").help("Skill installed")
                case .conflict:
                    Button("Review…") { showFolder(client) }.buttonStyle(.link)
                case .unavailable:
                    Text("Unavailable").font(SettingsStyle.note).foregroundStyle(.secondary)
                case nil:
                    ProgressView().controlSize(.small)
                }
                if status == .installed || status == .outdated {
                    Menu {
                        Button("Show in Finder") { showFolder(client) }
                        Button("Disconnect…", role: .destructive) { removing = client }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 23, height: 26).contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden)
                    .frame(width: 23).tint(.secondary)
                    .accessibilityLabel("More for \(client.title)")
                }
            }
            .frame(minHeight: 34)
            if status == .conflict {
                Text("Check for an edited skill or a linked folder. Existing files are preserved.")
                    .font(SettingsStyle.note).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 13).padding(.vertical, 6)
        .disabled(tools.busy)
        .accessibilityElement(children: .contain)
    }

    private func showFolder(_ client: AgentClient) {
        NSWorkspace.shared.activateFileViewerSelecting([tools.installer.folder(client)])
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

import ServiceManagement
import SwiftUI

struct LoginItemControl: View {
    @State private var status = SMAppService.mainApp.status
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("ログイン時に起動", isOn: Binding(
                get: { status == .enabled || status == .requiresApproval },
                set: { enabled in
                    do {
                        if enabled {
                            try SMAppService.mainApp.register()
                        } else {
                            try SMAppService.mainApp.unregister()
                        }
                        error = nil
                    } catch {
                        self.error = error.localizedDescription
                    }
                    status = SMAppService.mainApp.status
                }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .frame(minHeight: 36)

            if status == .requiresApproval {
                Button("ログイン項目の設定で許可", action: SMAppService.openSystemSettingsLoginItems)
                    .buttonStyle(.link)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.orange)
            }
        }
        .padding(.horizontal, 12)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = SMAppService.mainApp.status
        }
    }
}

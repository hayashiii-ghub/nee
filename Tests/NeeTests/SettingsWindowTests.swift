import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing
@testable import Nee

@MainActor
struct SettingsWindowTests {
    @Test func keyboardNavigationAndEdgePlacement() async throws {
        guard let folder = ProcessInfo.processInfo.environment["SETTINGS_TEST_RENDER"] else { return }
        _ = NSApplication.shared
        let suite = "settings.test.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let updates = AppUpdateController()
        let title = "nee."
        let shortcut = DictationShortcut(defaults: defaults, onDown: {}, onUp: {})
        let menu = MenuBarPreference(defaults: defaults)
        let navigation = SettingsNavigation<DashboardPanel.Details>(defaults: defaults)
        let model = PillModel()
        let missing = DictationStatus(phase: .idle, engine: .modelMissing, microphone: .notDetermined, canPaste: false)
        let ready = DictationStatus(phase: .idle, engine: .ready, microphone: .authorized, canPaste: true)
        var status = missing
        #expect(navigation.showSetupOnce(.status, needed: !missing.canDictate))
        let controller = PanelController(title: title) { close in
            DashboardPanel(model: model, status: status, statusNote: nil, shortcut: shortcut, menuBar: menu,
                           updates: updates, navigation: navigation, onClose: close).defaultAppStorage(defaults)
        }
        controller.show()
        let window = try #require(NSApp.windows.first { $0.delegate === controller })
        defer { window.close() }
        let host = try #require(window.contentView)
        window.appearance = NSAppearance(named: .aqua)
        func settle() async throws {
            try await Task.sleep(for: .milliseconds(200))
            host.layoutSubtreeIfNeeded()
        }
        func render(_ name: String) throws {
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent("nee-\(name).png"))
        }
        func press(_ code: Int) async throws {
            let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(code)))
            window.sendEvent(event)
            try await settle()
        }
        try await settle()
        let screen = try #require(window.screen).visibleFrame
        #expect(window.frame.size == CGSize(width: 698, height: 400))
        try render("first-setup")
        try await press(kVK_Escape)
        status = ready
        controller.show()
        try await settle()
        #expect(window.frame.size == CGSize(width: 342, height: 400))
        window.setFrameOrigin(CGPoint(x: screen.minX + 36, y: window.frame.minY))
        let home = window.frame
        try render("home")
        for (index, _) in DashboardPanel.Details.allCases.enumerated() {
            try await press(kVK_DownArrow)
            #expect(window.frame.size == CGSize(width: 698, height: 400))
            #expect(window.frame.minX == home.minX)
            try render("detail-\(index)")
            if navigation.page == .about {
                updates.showReady { _ in }
                try await settle()
                try render("ready")
                updates.dismissUpdateInstallation()
            }
        }
        try await press(kVK_Escape)
        #expect(window.frame == home)
        window.setFrameOrigin(CGPoint(x: screen.maxX - 362, y: home.minY))
        let right = window.frame
        window.appearance = NSAppearance(named: .darkAqua)
        try await press(kVK_DownArrow)
        #expect(window.frame.maxX == right.maxX)
        #expect(window.frame.minX < right.minX)
        try render("left")
        try await press(kVK_UpArrow)
        #expect(window.frame == right)
        try await press(kVK_Escape)
        #expect(!window.isVisible)
        #expect(!shortcut.isEditing)

        let display = try #require(window.screen ?? NSScreen.main)
        let icon = NSRect(x: display.visibleFrame.maxX - 222, y: display.visibleFrame.maxY, width: 32, height: 24)
        controller.toggleMenu(below: icon, on: display)
        defer { controller.closeMenu() }
        let menuPanel = try #require(NSApp.windows.first { $0.delegate === controller })
        try await Task.sleep(for: .milliseconds(200))
        #expect(menuPanel.styleMask.contains(.nonactivatingPanel))
        #expect(menuPanel.frame.midX == icon.midX && menuPanel.frame.maxY == icon.minY - 4)
        #expect(menuPanel.frame.size == CGSize(width: 342, height: 400))
        controller.toggleMenu(below: icon, on: display)
        #expect(!menuPanel.isVisible)
    }
}

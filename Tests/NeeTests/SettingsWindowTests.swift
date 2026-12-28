import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing
@testable import Nee

@MainActor
struct SettingsWindowTests {
    @Observable final class Editor {
        var word: DictionaryEdit?
    }

    @Test func pillPreviewMovesOnlyWhileHovered() async throws {
        guard let folder = ProcessInfo.processInfo.environment["SETTINGS_TEST_RENDER"] else { return }
        _ = NSApplication.shared
        let suite = "nee.preview.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 80, height: 40),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        defer { panel.close() }
        func preview(_ hover: Bool, reduceMotion: Bool = false) -> some View {
            PillColorPreview(hovering: hover, reduceMotion: reduceMotion)
                .defaultAppStorage(defaults)
                .frame(width: 80, height: 40)
        }
        let host = NSHostingView(rootView: preview(false))
        panel.contentView = host
        panel.orderFrontRegardless()
        func frame(_ name: String) async throws -> [Int] {
            try await Task.sleep(for: .milliseconds(180))
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent("pill-\(name).png"))
            // Glass highlights vary slightly when another test window gets focus. Measure the mouth itself.
            func isInside(_ x: Int, _ y: Int) -> Bool {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                return color.alphaComponent > 0.9 && color.redComponent < 0.47
            }
            let w = bitmap.pixelsWide, h = bitmap.pixelsHigh
            return [(0..<w).count { isInside($0, h / 2) }, (0..<h).count { isInside(w / 2, $0) }]
        }
        let rest = try await frame("rest")
        host.rootView = preview(true)
        try await Task.sleep(for: .milliseconds(300))
        #expect(rest[0] > rest[1] && rest[1] > 0)
        var frames = Set<[Int]>()
        for n in 1...5 { frames.insert(try await frame("hover-\(n)")) }
        #expect(!frames.contains(rest))
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(frames.count > 1) }
        host.rootView = preview(true, reduceMotion: true)
        try await Task.sleep(for: .milliseconds(300))
        let reduced = try await frame("reduced")
        let still = try await frame("still")
        #expect(reduced == still)
        host.rootView = preview(false)
        try await Task.sleep(for: .milliseconds(350))
        let end = try await frame("end")
        #expect(rest == end)
    }

    @Test func editingShortcutCancelsOnSecondClickOrFocusLoss() throws {
        guard ProcessInfo.processInfo.environment["SETTINGS_TEST_RENDER"] != nil else { return }
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 315, height: 72),
                              styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let key = ShortcutBinding.standard
        var editing = false
        var cancellations = 0
        func content() -> some View {
            ShortcutRecorder(binding: key, isRecording: editing, actionName: "Dictation",
                             onBegin: { editing = true },
                             onCancel: { editing = false; cancellations += 1 },
                             onRecord: { _ in Issue.record("Unexpected shortcut change") })
        }
        let host = NSHostingView(rootView: content())
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        func recorder(in view: NSView) -> ShortcutRecorderButton? {
            if let button = view as? ShortcutRecorderButton { return button }
            return view.subviews.lazy.compactMap { recorder(in: $0) }.first
        }
        let button = try #require(recorder(in: host))
        button.performClick(nil)
        #expect(window.firstResponder === button && editing)
        host.rootView = content()
        host.layoutSubtreeIfNeeded()
        #expect(button.toolTip == "Press a shortcut or Esc to cancel.")
        button.performClick(nil)
        #expect(!editing && cancellations == 1)
        button.performClick(nil)
        #expect(editing)
        window.makeFirstResponder(nil)
        #expect(!editing && cancellations == 2)
    }

    @Test func keyboardNavigationAndEdgePlacement() async throws {
        guard let folder = ProcessInfo.processInfo.environment["SETTINGS_TEST_RENDER"] else { return }
        _ = NSApplication.shared
        let suite = "settings.test.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let updates = AppUpdateController()
        let title = "nee."
        let shortcut = AppShortcut(.dictate, defaults: defaults, onDown: {})
        let readingShortcut = AppShortcut(.readSelection, defaults: defaults, onDown: {})
        let root = URL.temporaryDirectory.appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at: root) }
        let chibi = ProcessInfo.processInfo.environment["NEE_CHIBI_DIR"].map { URL(fileURLWithPath: $0) }
        let reader = ReadAloud(defaults: defaults, chibiFolder: chibi)
        defer { reader.shutdown() }
        let installer = ModelInstaller(root: root) { asset, file, report in
            if asset == .standard { throw URLError(.badServerResponse) }
            let handle = try FileHandle(forWritingTo: file)
            try handle.truncate(atOffset: UInt64(asset.bytes / 2))
            try handle.close()
            await report(asset.bytes / 2)
            try await Task.sleep(for: .seconds(10))
        }
        let download = ModelDownload(installer: installer) { _ in }
        defer { download.stopForQuit() }
        reader.refreshVoices()
        let menu = MenuBarPreference(defaults: defaults)
        let agentFixture = try AgentToolsFixture(in: root.appendingPathComponent("agents"))
        let tools = AgentToolsController(installer: agentFixture.installer)
        #expect(tools.marks.count == AgentClient.allCases.count)
        let navigation = SettingsNavigation<DashboardPanel.Details>(defaults: defaults)
        let model = PillModel()
        let missing = DictationStatus(phase: .idle, engine: .modelMissing, microphone: .notDetermined, canPaste: false)
        let ready = DictationStatus(phase: .idle, engine: .ready, microphone: .authorized, canPaste: true)
        var status = missing
        @Bindable var editor = Editor()
        #expect(navigation.showSetupOnce(needed: !missing.canDictate))
        let controller = PanelController(title: title) { close in
            DashboardPanel(model: model, status: status, statusNote: nil, shortcut: shortcut,
                           readingShortcut: readingShortcut, reader: reader, dictionary: reader.dictionary,
                           dictationDownload: download, menuBar: menu,
                           updates: updates, tools: tools, navigation: navigation,
                           editingWord: $editor.word, onClose: close).defaultAppStorage(defaults)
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
        func press(_ code: Int, characters: String = "") async throws {
            let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: UInt16(code)))
            window.sendEvent(event)
            try await settle()
        }
        try await settle()
        let screen = try #require(window.screen).visibleFrame
        #expect(window.frame.size == CGSize(width: 342, height: 400))
        try render("first-setup")
        let trial = PillModel()
        let readPanel = NSHostingView(rootView: NeeFirstRun(step: 1, status: missing, model: trial, download: download,
            reader: reader, shortcut: shortcut.binding, readingShortcut: readingShortcut.binding,
            readOnly: .constant(true), changeStep: { _ in }, accent: .pink) {
                Text("nee.")
            }.frame(width: 342, height: 400))
        readPanel.frame = NSRect(x: 0, y: 0, width: 342, height: 400)
        readPanel.layoutSubtreeIfNeeded()
        let snapshot = try #require(readPanel.bitmapImageRepForCachingDisplay(in: readPanel.bounds))
        readPanel.cacheDisplay(in: readPanel.bounds, to: snapshot)
        try snapshot.representation(using: .png, properties: [:])?.write(to:
            URL(fileURLWithPath: folder).appendingPathComponent("nee-read-only.png"))
        #expect(download.model == .nano && download.percent == nil && trial.trial == nil)
        try await settle()
        try render("setup-nano")
        download.start()
        try await settle()
        #expect(download.percent == 50)
        try render("downloading")
        for step in 1...2 {
            navigation.setupStep = step
            try await settle()
            #expect(window.frame.width == 342 && download.percent == 50)
            try render("first-setup-\(step)")
        }
        navigation.setupStep = 0
        download.stopForQuit()
        try await settle()
        #expect(download.savedPercent == 50)
        try render("resume")
        download.cancel()
        try await settle()
        download.model = .standard
        download.start()
        try await settle()
        #expect(download.error != nil)
        try render("download-error")
        try await press(kVK_Escape)
        download.model = .nano
        download.refresh(active: installer.destination(.nano))
        status = ready
        controller.show()
        try await settle()
        #expect(window.frame.size == CGSize(width: 342, height: 400))
        window.setFrameOrigin(CGPoint(x: screen.minX + 36, y: window.frame.minY))
        let home = window.frame
        try render("home")
        menu.isVisible = false
        try await settle()
        try render("menu-hidden")
        #expect(window.frame == home)
        menu.isVisible = true
        for (index, page) in DashboardPanel.Details.allCases.enumerated() {
            try await press(kVK_DownArrow)
            #expect(window.frame.size == CGSize(width: 698, height: 400))
            #expect(window.frame.minX == home.minX)
            try render("detail-\(index)")
            if page == .general || page == .about {
                window.appearance = NSAppearance(named: .darkAqua)
                try await settle()
                try render("\(page.rawValue)-dark")
                window.appearance = NSAppearance(named: .aqua)
            }
            if navigation.page == .dictionary {
                #expect(reader.dictionary.customTerms.isEmpty)
                try render("dictionary-empty")
                let frame = window.frame
                editor.word = DictionaryEdit(original: nil)
                try await settle()
                #expect(window.attachedSheet == nil && window.frame == frame)
                let term = try #require(window.firstResponder as? NSTextView)
                #expect(term.convert(term.bounds, to: nil).maxX < frame.width / 2)
                try render("dictionary-add")
                term.insertText("音羽", replacementRange: term.selectedRange())
                try await settle()
                try await press(kVK_Return, characters: "\r")
                let reading = try #require(window.firstResponder as? NSTextView)
                try #require(reading.string.isEmpty)
                reading.insertText("おとわ", replacementRange: reading.selectedRange())
                try await settle()
                try render("dictionary-filled")
                let save = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    characters: "s", charactersIgnoringModifiers: "s", isARepeat: false, keyCode: UInt16(kVK_ANSI_S)))
                #expect(window.performKeyEquivalent(with: save))
                try await settle()
                #expect(editor.word == nil && navigation.page == .dictionary && window.frame == frame)
                #expect(reader.dictionary.words["音羽"] == .init(reading: "おとわ", usage: .both))
                #expect(reader.dictionary.customTerms == ["音羽"])
                try render("dictionary")
                editor.word = DictionaryEdit(original: "音羽")
                try await settle()
                let edit = try #require(window.firstResponder as? NSTextView)
                #expect(edit.string == "音羽")
                try render("dictionary-edit")
                try await press(kVK_DownArrow, characters: "\u{F701}")
                #expect(editor.word?.original == "音羽" && navigation.page == .dictionary)
                edit.selectAll(nil)
                edit.insertText("下書き", replacementRange: edit.selectedRange())
                try await settle()
                try await press(kVK_Escape)
                #expect(editor.word == nil && navigation.page == .dictionary && reader.dictionary.customTerms == ["音羽"])

                func usagePicker(in view: NSView) -> NSSegmentedControl? {
                    if let control = view as? NSSegmentedControl, control.accessibilityLabel() == "Use for" {
                        return control
                    }
                    return view.subviews.lazy.compactMap { usagePicker(in: $0) }.first
                }
                editor.word = DictionaryEdit(original: "音羽")
                try await settle()
                let picker = try #require(usagePicker(in: host))
                let rect = picker.convert(picker.bounds, to: host)
                #expect(rect.minX == 2 * PanelLayout.horizontalInset)
                #expect(rect.maxX == home.width - rect.minX)
                #expect(picker.selectedSegment == 0)
                try #require(window.makeFirstResponder(picker))
                // performClick can exit SwiftPM's event loop before the remaining panels render.
                picker.selectedSegment = 1
                try #require(picker.sendAction(picker.action, to: picker.target))
                try await settle()
                #expect(picker.selectedSegment == 1)
                try render("dictionary-dictation")
                #expect(window.performKeyEquivalent(with: save))
                try await settle()
                #expect(editor.word == nil && navigation.page == .dictionary)
                #expect(reader.dictionary.words["音羽"] == .init(reading: "おとわ", usage: .dictation))

                window.appearance = NSAppearance(named: .darkAqua)
                try await settle()
                try render("dictionary-dark")
                window.appearance = NSAppearance(named: .aqua)
                if let original = reader.dictionary.words["nene"] {
                    editor.word = DictionaryEdit(original: "nene")
                    try await settle()
                    let voice = try #require(window.firstResponder as? NSTextView)
                    #expect(voice.string == original.reading)
                    let voiceUsage = try #require(usagePicker(in: host))
                    #expect(voiceUsage.selectedSegment == 2)
                    #expect(window.frame == frame && window.attachedSheet == nil)
                    try render("dictionary-voice")
                    voice.selectAll(nil)
                    voice.insertText("ねねさん", replacementRange: voice.selectedRange())
                    try await settle()
                    try await press(kVK_Return, characters: "\r")
                    #expect(editor.word == nil && navigation.page == .dictionary)
                    #expect(reader.dictionary.words["nene"] == .init(reading: "ねねさん", usage: original.usage))
                    let edited = SpeechDictionary.Word(reading: original.reading, usage: .both)
                    #expect(reader.dictionary.save(term: "nene", word: edited, replacing: "nene"))
                    try await settle()
                    #expect(reader.dictionary.customTerms == ["音羽"])
                    try render("dictionary-custom-usage")
                    #expect(reader.dictionary.save(term: "nene", word: original, replacing: "nene"))
                }
            }
            if page == .status {
                status = DictationStatus(phase: .idle, engine: .ready, microphone: .authorized, canPaste: false)
                controller.show()
                try await settle()
                #expect(navigation.page == .status && status.canDictate)
                try render("dictation-copy-only")
                status = ready
                controller.show()
                try await settle()
            }
            if navigation.page == .customize {
                if !reader.chibiVoices.isEmpty {
                    let previous = (reader.rate, reader.volume)
                    reader.rate = ReadAloud.rateRange.upperBound
                    reader.volume = reader.volumeRange.upperBound
                    try await settle()
                    try render("reading-maximum")
                    (reader.rate, reader.volume) = previous
                }
                defaults.set(0x409AA0, forKey: PillTint.customKey)
                defaults.set(0x409AA0, forKey: PillTint.storageKey)
                try await settle()
                try render("customize-custom-color")
                defaults.removeObject(forKey: PillTint.customKey)
                defaults.removeObject(forKey: PillTint.storageKey)
                window.appearance = NSAppearance(named: .darkAqua)
                try await settle()
                try render("customize-dark")
                if !reader.chibiVoices.isEmpty {
                    let previous = (reader.voiceID, reader.volume)
                    reader.volume = 0
                    reader.preview(.mio)
                    try await settle()
                    #expect(reader.previewVoice == .mio && reader.voiceID == previous.0)
                    try render("voice-audition")
                    reader.stop()
                    reader.volume = previous.1
                }
                window.appearance = NSAppearance(named: .aqua)
                for voice in reader.chibiVoices {
                    reader.voiceID = voice.id
                    try await settle()
                    try render("reading-\(voice.label)")
                }
                reader.voiceID = ""
            }
            if navigation.page == .agents {
                #expect(tools.summary == "Connect")
                try render("ai-tools")
                for client in AgentClient.allCases { await tools.change(.setup, for: client) }
                try await settle()
                #expect(tools.summary == "4 connected")
                #expect(!tools.failed)
                try render("ai-tools-ready")
                window.appearance = NSAppearance(named: .darkAqua)
                try await settle()
                try render("ai-tools-dark")
                window.appearance = NSAppearance(named: .aqua)
                await tools.change(.disconnect, for: .grok)
                #expect(tools.summary == "3 connected")
                try await settle()
                try render("ai-tools-partial")
            }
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
        navigation.page = .dictionary
        try await settle()
        editor.word = DictionaryEdit(original: nil)
        try await settle()
        let rightField = try #require(window.firstResponder as? NSTextView)
        #expect(rightField.convert(rightField.bounds, to: nil).minX > window.frame.width / 2)
        #expect(window.frame.maxX == right.maxX && window.attachedSheet == nil)
        try render("dictionary-add-right")
        try await press(kVK_Escape)
        #expect(editor.word == nil && navigation.page == .dictionary)
        try await press(kVK_Escape)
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

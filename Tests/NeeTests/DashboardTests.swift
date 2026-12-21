import AppKit
import AVFoundation
import Carbon.HIToolbox
import XCTest
@testable import Nee

final class DashboardTests: XCTestCase {
    private func summary(
        _ phase: PillPhase = .idle, engine: Engine.Readiness? = .ready,
        mic: AVAuthorizationStatus = .authorized, canPaste: Bool = true
    ) -> DictationStatus.Summary {
        DictationStatus(phase: phase, engine: engine, microphone: mic, canPaste: canPaste).summary
    }

    func testDictationRequiresModelAndMicrophoneButPastingIsOptional() {
        XCTAssertTrue(DictationStatus(phase: .idle, engine: .ready, microphone: .authorized, canPaste: false).canDictate)
        XCTAssertFalse(DictationStatus(phase: .idle, engine: .modelMissing, microphone: .authorized, canPaste: true).canDictate)
        XCTAssertFalse(DictationStatus(phase: .idle, engine: .ready, microphone: .notDetermined, canPaste: true).canDictate)
    }

    func testReadyAndCopyOnlyAreDistinct() {
        XCTAssertEqual(summary().title, "Ready to dictate")
        XCTAssertNil(summary().action)
        let copying = summary(canPaste: false)
        XCTAssertEqual(copying.title, "Copies to clipboard")
        XCTAssertEqual(copying.action, .pasting)
    }

    func testOnDemandModelAllowsDictationWithoutOfferingSetup() {
        let available = DictationStatus(phase: .idle, engine: .standby, microphone: .authorized, canPaste: true)
        XCTAssertTrue(available.canDictate)
        XCTAssertEqual(available.summary.title, summary(engine: .ready).title)
        XCTAssertNil(available.summary.action)
        XCTAssertEqual(summary(engine: .standby, canPaste: false).action, .pasting)
        XCTAssertEqual(summary(engine: .standby, mic: .denied).action, .microphone)
    }

    func testMissingRequirementsSuggestOneActionAtATime() {
        for state in [Engine.Readiness.modelMissing, .stopped, .unavailable] {
            XCTAssertEqual(summary(engine: state, mic: .denied, canPaste: false).action, .setup)
        }
        XCTAssertEqual(summary(mic: .denied, canPaste: false).action, .microphone)
    }

    func testSetupHelpUsesTheAppNameWithoutDoublingThePeriod() {
        for status in [summary(engine: .stopped), summary(engine: .unavailable), summary(mic: .denied)] {
            XCTAssertTrue(status.detail.hasSuffix("nee."))
        }
    }

    func testPendingAndRestrictedStatesDoNotOfferUnusableActions() {
        for status in [summary(engine: nil), summary(engine: .loading),
                       summary(mic: .notDetermined), summary(mic: .restricted)] {
            XCTAssertNotEqual(status.title, "Ready to dictate")
            XCTAssertNil(status.action)
        }
    }

    func testLiveDictationTakesPriorityOverLastReadinessCheck() {
        let recording = summary(.recording, engine: .loading, canPaste: false)
        XCTAssertEqual(recording.title, "Recording…")
        XCTAssertNil(recording.action)
        let transcribing = summary(.transcribing, engine: .unavailable)
        XCTAssertEqual(transcribing.title, "Transcribing…")
        XCTAssertNil(transcribing.action)
    }

    @MainActor
    func testMenuBarStartsVisibleAndRemembersBothChoices() throws {
        let suite = "NeeMenuBarTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preference = MenuBarPreference(defaults: defaults)
        XCTAssertTrue(preference.isVisible)
        XCTAssertNil(defaults.object(forKey: "showInMenuBar"))

        preference.isVisible = false
        let reopened = MenuBarPreference(defaults: defaults)
        XCTAssertFalse(reopened.isVisible)
        reopened.isVisible = true
        XCTAssertTrue(MenuBarPreference(defaults: defaults).isVisible)
    }

    @MainActor
    func testOnlySecondaryAndControlClicksOpenTheStatusMenu() throws {
        func click(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: flags,
                                            timestamp: 0, windowNumber: 0, context: nil,
                                            eventNumber: 1, clickCount: 1, pressure: 1))
        }
        XCTAssertFalse(StatusMenu.isMenuClick(nil))
        XCTAssertFalse(StatusMenu.isMenuClick(try click(.leftMouseUp)))
        XCTAssertFalse(StatusMenu.isMenuClick(try click(.leftMouseUp, .option)))
        XCTAssertTrue(StatusMenu.isMenuClick(try click(.rightMouseUp)))
        XCTAssertTrue(StatusMenu.isMenuClick(try click(.leftMouseUp, .control)))
    }

    @MainActor
    func testShortcutUpgradesOnlyTheOldDefaultAndAllowsRebindingIt() throws {
        let suite = "NeeShortcutTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func load() -> ShortcutBinding {
            AppShortcut(.dictate, defaults: defaults, onDown: {}).binding
        }
        let optionN = ShortcutBinding(keyCode: UInt32(kVK_ANSI_N), modifiers: UInt32(optionKey))
        let optionV = ShortcutBinding(keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(optionKey))
        let custom = ShortcutBinding(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | cmdKey))
        XCTAssertEqual(load(), optionN)
        defaults.set(try JSONEncoder().encode(custom), forKey: "dictationShortcut")
        XCTAssertEqual(load(), custom)
        defaults.set(try JSONEncoder().encode(optionV), forKey: "dictationShortcut")
        XCTAssertEqual(load(), optionN)
        defaults.set(try JSONEncoder().encode(optionV), forKey: "dictationShortcut.v2")
        XCTAssertEqual(load(), optionV)
    }

    func testMultiwordKeyRemainsOneKeycap() {
        let shortcut = ShortcutBinding(keyCode: UInt32(kVK_ForwardDelete), modifiers: UInt32(cmdKey | optionKey))
        XCTAssertEqual(shortcut.modifierSymbols, "⌥⌘")
        XCTAssertEqual(shortcut.keyName, "Forward Delete")
        XCTAssertEqual(shortcut.displayString, "⌥⌘ Forward Delete")
        XCTAssertEqual(shortcut.keycaps, ["⌥", "⌘", "Forward Delete"])
        XCTAssertEqual(shortcut.accessibilityString, "Option Command Forward Delete")
        let tab = ShortcutBinding(keyCode: UInt32(kVK_Tab), modifiers: UInt32(optionKey))
        XCTAssertEqual(tab.keycaps, ["⌥", "⇥"])
        XCTAssertEqual(tab.accessibilityString, "Option Tab")
    }
}

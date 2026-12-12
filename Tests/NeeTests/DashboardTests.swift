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

    func testReadyAndCopyOnlyAreDistinct() {
        XCTAssertEqual(summary().title, "Ready to dictate")
        XCTAssertNil(summary().action)
        let copying = summary(canPaste: false)
        XCTAssertEqual(copying.title, "Copies to clipboard")
        XCTAssertEqual(copying.action, .pasting)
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

    func testMultiwordKeyRemainsOneKeycap() {
        let shortcut = ShortcutBinding(keyCode: UInt32(kVK_ForwardDelete), modifiers: UInt32(cmdKey | optionKey))
        XCTAssertEqual(shortcut.modifierSymbols, "⌥⌘")
        XCTAssertEqual(shortcut.keyName, "Forward Delete")
        XCTAssertEqual(shortcut.displayString, "⌥⌘ Forward Delete")
        XCTAssertEqual(shortcut.accessibilityString, "Option Command Forward Delete")
    }
}

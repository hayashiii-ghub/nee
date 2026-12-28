import XCTest
@testable import Nee

final class DictationTests: XCTestCase {
    func testDictationMatchesKanaAcrossTokensWithoutGuessingHomophones() {
        let terms = DictationReplacements(["音羽": "おとわ"])
        XCTAssertEqual(terms.apply(to: "今日は、おとわさんと打ち合わせです。"), "今日は、音羽さんと打ち合わせです。")
        XCTAssertEqual(terms.apply(to: "おとわに行きます。オトワ、ｵﾄﾜ。"), "音羽に行きます。音羽、音羽。")
        XCTAssertEqual(terms.apply(to: "音羽さん、音は大きい。乙羽。"), "音羽さん、音は大きい。乙羽。")
        XCTAssertEqual(terms.apply(to: "おとわり"), "おとわり")
    }

    func testDictationPrefersLongerReadingsAndNeverRewritesReplacements() {
        let terms = DictationReplacements(["山田": "やまだ", "山田町": "やまだちょう", "やまだ": "たなか"])
        XCTAssertEqual(terms.apply(to: "やまだちょう、ヤマダ、たなか。"), "山田町、山田、やまだ。")
        let latin = DictationReplacements(["音羽": "otowa"])
        XCTAssertEqual(latin.apply(to: "OTOWA, otowasan!  🐈\nＯＴＯＷＡ"), "音羽, otowasan!  🐈\n音羽")
        XCTAssertEqual(latin.apply(to: "my_otowa otowa3 otowa_test"), "my_otowa otowa3 otowa_test")
        XCTAssertEqual(DictationReplacements([:]).apply(to: "ＡＢＣ ｶﾅ"), "ＡＢＣ ｶﾅ")
    }

    @MainActor
    func testRejectedDictationKeepsTheReadersPhaseAndCLILabel() {
        let activity = VoiceActivity()
        var dictation = Dictation()
        for (state, expected) in [(ReadAloud.State.playing, "reading"), (.paused, "paused")] {
            activity.update(dictation: dictation.state, reading: state)
            XCTAssertEqual(dictation.handle(.keyDown), .startRecording)
            _ = dictation.handle(.finished)
            activity.update(dictation: dictation.state, reading: state, notice: .message("Switching speech model…"))
            XCTAssertEqual(activity.status.phase.rawValue, expected)
            XCTAssertNotNil(activity.status.notice)
            XCTAssertFalse(activity.status.showsPasteShortcut)
        }
    }

    @MainActor
    func testFeedbackCannotTurnRecordingOrTranscribingIntoIdle() {
        let activity = VoiceActivity()
        var dictation = Dictation()
        _ = dictation.handle(.keyDown)
        activity.update(dictation: dictation.state, reading: .idle)
        XCTAssertEqual(activity.status.phase.rawValue, "recording")
        _ = dictation.handle(.keyUp(heldFor: 1))
        activity.update(dictation: dictation.state, reading: .idle, notice: .message("Couldn’t read selection"))
        XCTAssertEqual(activity.status.phase.rawValue, "transcribing")
        _ = dictation.handle(.finished)
        activity.update(dictation: dictation.state, reading: .idle, notice: .delivery(.sent))
        XCTAssertEqual(activity.status.phase.rawValue, "idle")
        XCTAssertNil(activity.status.notice)
        activity.update(dictation: .idle, reading: .idle, notice: .delivery(.failed))
        XCTAssertFalse(activity.status.showsPasteShortcut)
    }

    @MainActor
    func testManualPasteHintExpiresAndCannotClearTheNextActivity() async throws {
        let activity = VoiceActivity(pasteDuration: .milliseconds(15))
        activity.update(dictation: .idle, reading: .idle, notice: .delivery(.copied))
        XCTAssertTrue(activity.status.showsPasteShortcut)
        XCTAssertEqual(activity.status.phase.rawValue, "idle")
        for _ in 0..<100 where activity.status.showsPasteShortcut {
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertNil(activity.status.notice)
        activity.update(dictation: .idle, reading: .idle, notice: .delivery(.copied))
        activity.update(dictation: .idle, reading: .playing, notice: .message("Switching speech model…"))
        XCTAssertFalse(activity.status.showsPasteShortcut)
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(activity.status.phase, .reading)
        XCTAssertNotNil(activity.status.notice)
    }

    func testReleaseAtTapThresholdStopsImmediately() {
        var dictation = Dictation()
        XCTAssertEqual(dictation.handle(.keyDown), .startRecording)
        XCTAssertNil(dictation.handle(.keyDown))
        XCTAssertEqual(dictation.handle(.keyUp(heldFor: Dictation.tapThreshold)), .stopAndTranscribe)
        XCTAssertEqual(dictation.state, .transcribing)
    }

    func testHoldRecordsUntilRelease() {
        var dictation = Dictation()
        XCTAssertEqual(dictation.handle(.keyDown), .startRecording)
        XCTAssertEqual(dictation.handle(.keyUp(heldFor: 2)), .stopAndTranscribe)
        XCTAssertEqual(dictation.state, .transcribing)
    }

    func testTapRecordsUntilNextPress() {
        var dictation = Dictation()
        XCTAssertEqual(dictation.handle(.keyDown), .startRecording)
        XCTAssertNil(dictation.handle(.keyUp(heldFor: 0.1)))
        XCTAssertEqual(dictation.state, .recording(latched: true))
        XCTAssertEqual(dictation.handle(.keyDown), .stopAndTranscribe)
        XCTAssertNil(dictation.handle(.keyUp(heldFor: 0.1)))
        XCTAssertEqual(dictation.state, .transcribing)
    }

    func testKeyIsIgnoredWhileTranscribingAndWorksAgainAfterFinish() {
        var dictation = Dictation()
        _ = dictation.handle(.keyDown)
        _ = dictation.handle(.keyUp(heldFor: 2))
        XCTAssertNil(dictation.handle(.keyDown))
        XCTAssertNil(dictation.handle(.finished))
        XCTAssertEqual(dictation.handle(.keyDown), .startRecording)
    }
}

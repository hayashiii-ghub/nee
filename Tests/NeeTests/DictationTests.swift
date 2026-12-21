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

import XCTest
@testable import Nee

final class DictationTests: XCTestCase {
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

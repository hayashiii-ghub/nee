import XCTest
@testable import Nee

final class PillTests: XCTestCase {
    private let expanded = CGSize(width: 48, height: 15)

    @MainActor
    func testMenuBarKeepsThePeriodInEveryState() {
        XCTAssertEqual(PillPhase.idle.menuBarImage()?.accessibilityDescription, "nee.")
        XCTAssertEqual(PillPhase.recording.menuBarImage()?.accessibilityDescription, "nee. Recording")
        XCTAssertEqual(PillPhase.transcribing.menuBarImage()?.accessibilityDescription, "nee. Transcribing")
    }

    func testRestingMouthMatchesTheIconAndOpensOnHover() {
        let resting = PillPhase.idle.mouthSize(in: CGSize(width: 40, height: 12), hovered: false,
                                               level: 1, reduceMotion: false)
        XCTAssertEqual(resting.width, 26.4, accuracy: 0.001)
        XCTAssertEqual(resting.height, 2.65, accuracy: 0.001)
        XCTAssertEqual(resting.height / 12, 3.25 / 14.5, accuracy: 0.005)
        let hover = PillPhase.idle.mouthSize(in: expanded, hovered: true, level: 0, reduceMotion: false)
        XCTAssertEqual(hover.width, 31.68, accuracy: 0.001)
        XCTAssertEqual(hover.height, 4.3875, accuracy: 0.001)
    }

    func testRecordingOpensInwardAndRespectsReduceMotion() {
        func size(_ level: CGFloat, reduced: Bool = false) -> CGSize {
            PillPhase.recording.mouthSize(in: expanded, hovered: false, level: level, reduceMotion: reduced)
        }
        XCTAssertLessThan(size(1).width, size(0).width)
        XCTAssertGreaterThan(size(1).height, size(0).height)
        XCTAssertLessThan(size(1).height, expanded.height)
        XCTAssertEqual(size(1, reduced: true), size(0, reduced: true))
        for level in [0.0, 0.5, 1.0] {
            let processing = PillPhase.transcribing.mouthSize(in: expanded, hovered: true,
                                                              level: level, reduceMotion: false)
            XCTAssertEqual(processing, CGSize(width: expanded.width * 0.49, height: 7.5))
        }
    }

    func testVoiceEnvelopeRisesFasterThanItFallsAndClampsSamples() {
        let model = PillModel()
        model.push(level: 2)
        let peak = model.level
        XCTAssertTrue((0.5...1).contains(peak))
        model.push(level: -1)
        XCTAssertGreaterThan(model.level, peak / 2)
        XCTAssertLessThan(model.level, peak)
        for _ in 0..<30 { model.push(level: 0) }
        XCTAssertEqual(model.level, 0, accuracy: 0.001)
    }
}

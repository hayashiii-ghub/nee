import Foundation

enum DictationState: Equatable {
    case idle
    case recording(latched: Bool)
    case transcribing
}

enum DictationEvent {
    case keyDown
    case keyUp(heldFor: TimeInterval)
    case finished
}

enum DictationAction: Equatable {
    case startRecording
    case stopAndTranscribe
}

/// One key serves both uses: hold to talk, or tap to start and tap again to stop.
struct Dictation {
    /// A release sooner than this counts as a tap, so recording continues until the next press.
    static let tapThreshold: TimeInterval = 0.35

    private(set) var state: DictationState = .idle

    mutating func handle(_ event: DictationEvent) -> DictationAction? {
        switch (state, event) {
        case (.idle, .keyDown):
            state = .recording(latched: false)
            return .startRecording
        case (.recording(latched: false), .keyUp(let heldFor)):
            if heldFor < Self.tapThreshold {
                state = .recording(latched: true)
                return nil
            }
            state = .transcribing
            return .stopAndTranscribe
        case (.recording(latched: true), .keyDown):
            state = .transcribing
            return .stopAndTranscribe
        case (_, .finished):
            state = .idle
            return nil
        default:
            return nil
        }
    }
}

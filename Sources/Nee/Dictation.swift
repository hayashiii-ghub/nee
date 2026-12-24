import Combine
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

/// Shared by the CLI and both visual indicators. Feedback never changes what the audio engine is doing.
enum VoicePhase: String {
    case idle, recording, transcribing, reading, paused

    init(dictation: DictationState, reading: ReadAloud.State) {
        switch dictation {
        case .recording: self = .recording
        case .transcribing: self = .transcribing
        case .idle:
            switch reading {
            case .idle: self = .idle
            case .playing: self = .reading
            case .paused: self = .paused
            }
        }
    }
}

struct VoiceStatus: Equatable {
    enum Notice: Equatable {
        case message(String)
        case copied

        var text: String {
            switch self {
            case .message(let message): message
            case .copied: "Copied. Press ⌘V to paste"
            }
        }

        static func delivery(_ result: Paster.Result) -> Self? {
            switch result {
            case .sent: nil
            case .copied: .copied
            case .failed: .message("Couldn’t copy the text")
            }
        }
    }

    let phase: VoicePhase
    let notice: Notice?
    var showsPasteShortcut: Bool { phase == .idle && notice == .copied }
}

@MainActor
final class VoiceActivity: ObservableObject {
    @Published private(set) var status = VoiceStatus(phase: .idle, notice: nil)
    private var dismissal: Task<Void, Never>?
    private let pasteDuration: Duration

    init(pasteDuration: Duration = .seconds(3)) {
        self.pasteDuration = pasteDuration
    }

    func update(dictation: DictationState, reading: ReadAloud.State, notice: VoiceStatus.Notice? = nil) {
        dismissal?.cancel()
        let phase = VoicePhase(dictation: dictation, reading: reading)
        status = VoiceStatus(phase: phase, notice: notice)
        guard status.showsPasteShortcut else { return }
        dismissal = Task { [weak self, pasteDuration] in
            try? await Task.sleep(for: pasteDuration)
            guard !Task.isCancelled, let self else { return }
            self.status = VoiceStatus(phase: self.status.phase, notice: nil)
        }
    }
}

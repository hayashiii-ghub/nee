import AVFoundation

struct DictationStatus {
    let phase: VoicePhase
    let engine: Engine.Readiness?
    let microphone: AVAuthorizationStatus
    let canPaste: Bool

    enum Action {
        case setup, microphone, pasting
    }

    struct Summary {
        let title: String
        let detail: String
        var action: Action? = nil
    }

    var canDictate: Bool { engine?.canStart == true && microphone == .authorized }

    var summary: Summary {
        switch phase {
        case .recording:
            return Summary(title: "Recording…", detail: "Release or tap again to finish.")
        case .transcribing:
            return Summary(title: "Transcribing…", detail: "Turning speech into text on this Mac.")
        case .reading:
            return Summary(title: "Reading aloud", detail: "Right-click the pill to pause or stop.")
        case .paused:
            return Summary(title: "Reading paused", detail: "Right-click the pill to resume or stop.")
        case .idle:
            break
        }
        switch engine {
        case nil:
            return Summary(title: "Checking…", detail: "Checking the speech engine.")
        case .loading:
            return Summary(title: "Loading model…", detail: "Getting ready to dictate.")
        case .modelMissing:
            return Summary(title: "No speech model", detail: "Set up the model to dictate.", action: .setup)
        case .stopped:
            return Summary(title: "Speech engine stopped", detail: "Check the setup and reopen \(NeeApplication.displayName)", action: .setup)
        case .unavailable:
            return Summary(title: "Engine not responding", detail: "Try reopening \(NeeApplication.displayName)", action: .setup)
        case .ready, .standby:
            break
        }
        switch microphone {
        case .notDetermined:
            return Summary(title: "Microphone access needed", detail: "Choose Allow… in Dictation.")
        case .restricted:
            return Summary(title: "Microphone restricted", detail: "This Mac restricts microphone access.")
        case .denied:
            return Summary(title: "Microphone is off", detail: "Allow microphone access for \(NeeApplication.displayName)", action: .microphone)
        case .authorized:
            break
        @unknown default:
            return Summary(title: "Microphone unavailable", detail: "Check microphone access.")
        }
        if !canPaste {
            return Summary(title: "Copies to clipboard", detail: "Allow pasting in Accessibility.", action: .pasting)
        }
        return Summary(title: "Ready to dictate", detail: "Hold to talk, or tap to start and stop.")
    }

    var microphoneLabel: String {
        switch microphone {
        case .authorized: "Allowed"
        case .notDetermined: "Not asked yet"
        case .restricted: "Restricted"
        case .denied: "Not allowed"
        @unknown default: "Unavailable"
        }
    }
}

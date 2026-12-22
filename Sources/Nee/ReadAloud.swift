import AppKit
import AVFoundation
import CoreAudio
import NaturalLanguage

@MainActor
enum SelectedText {
    enum Failure: String, Error {
        case permission = "Allow Accessibility in Dictation to read selected text"
        case empty = "Select some text first"
        case unavailable = "This app didn’t share the selection"
    }

    static func read() async throws -> String {
        guard AXIsProcessTrusted() else { throw Failure.permission }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.5)
        if let focused = element(system, kAXFocusedUIElementAttribute) {
            return try selectedText(in: focused)
        }
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier == "com.google.Chrome" else { throw Failure.unavailable }
        let app = AXUIElementCreateApplication(front.processIdentifier)
        guard let window = element(app, kAXFocusedWindowAttribute),
              let title = value(window, kAXTitleAttribute) as? String else { throw Failure.unavailable }

        // Chrome builds its web accessibility tree asynchronously when a client first asks for the app role.
        _ = value(app, kAXRoleAttribute)
        return try await waitForChromeFocus(stillCurrent: {
            front.isActive && element(app, kAXFocusedWindowAttribute) == window
                && value(window, kAXTitleAttribute) as? String == title
        }, selection: {
            guard let focused = element(app, kAXFocusedUIElementAttribute) else { return nil }
            return try selectedText(in: focused)
        })
    }

    static func waitForChromeFocus(stillCurrent: () -> Bool, selection: () throws -> String?) async throws -> String {
        for delay in [30, 60, 120, 200] {
            try await Task.sleep(for: .milliseconds(delay))
            guard stillCurrent() else { throw CancellationError() }
            if let text = try selection() { return text }
        }
        throw Failure.unavailable
    }

    private static func value(_ item: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(item, attribute as CFString, &result) == .success else { return nil }
        return result
    }

    private static func element(_ item: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let result = value(item, attribute), CFGetTypeID(result) == AXUIElementGetTypeID() else { return nil }
        return (result as! AXUIElement)
    }

    private static func selectedText(in element: AXUIElement) throws -> String {
        guard value(element, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
              let selection = value(element, kAXSelectedTextAttribute) as? String else { throw Failure.unavailable }
        let text = selection.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw Failure.empty }
        return text
    }
}

@MainActor
final class ReadAloud: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    enum State { case idle, playing, paused }

    static let rateRange = (AVSpeechUtteranceDefaultSpeechRate * 0.7)...(AVSpeechUtteranceDefaultSpeechRate * 1.5)
    let volumeRange: ClosedRange<Float>

    @Published var voiceID: String { didSet { defaults.set(voiceID, forKey: "readingVoice") } }
    @Published var rate: Float { didSet { defaults.set(rate, forKey: "readingRate") } }
    @Published var volume: Float { didSet { defaults.set(volume, forKey: "readingVolume") } }
    let dictionary: SpeechDictionary
    @Published private(set) var state: State = .idle {
        didSet { onStateChange(state) }
    }
    private(set) var previewVoice: ChibiVoice?
    var isReading: Bool { state != .idle }
    var isPaused: Bool { state == .paused }
    @Published private(set) var voices: [AVSpeechSynthesisVoice] = []

    var canStart: () -> Bool = { true }
    var onStateChange: (State) -> Void = { _ in }
    var onWord: () -> Void = {}
    var onFailure: (String) -> Void = { _ in }
    var playbackLevel: Float { playback?.level ?? 0 }
    private let chibi: ChibiWorker?
    private var playback: ReadingPlayback?
    private let defaults: UserDefaults
    private let synthesizer: AVSpeechSynthesizer?
    private(set) var outputListener: (id: UUID, callback: AudioObjectPropertyListenerBlock)?
    private var current: AVSpeechUtterance? {
        didSet { updateOutputListener() }
    }

    // A change of device can leave the audio format unchanged, or happen before the first buffer.
    private func updateOutputListener() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var property = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        if let outputListener {
            AudioObjectRemovePropertyListenerBlock(system, &property, .main, outputListener.callback)
            self.outputListener = nil
        }
        guard current != nil else { return }
        let request = UUID()
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                guard let self, self.outputListener?.id == request else { return }
                self.stop()
            }
        }
        if AudioObjectAddPropertyListenerBlock(system, &property, .main, listener) == noErr {
            outputListener = (request, listener)
        }
    }

    init(defaults: UserDefaults = .standard, chibiFolder: URL? = ChibiWorker.directory) {
        chibi = ChibiWorker(folder: chibiFolder)
        synthesizer = chibi == nil ? AVSpeechSynthesizer() : nil
        self.defaults = defaults
        voiceID = defaults.string(forKey: "readingVoice") ?? ""
        dictionary = SpeechDictionary(defaults: defaults, builtIns: chibi == nil ? [:] : Pronunciations.voiceNames)
        let savedRate = defaults.object(forKey: "readingRate") as? Float ?? AVSpeechUtteranceDefaultSpeechRate
        rate = min(Self.rateRange.upperBound, max(Self.rateRange.lowerBound, savedRate))
        volumeRange = chibi == nil ? 0...1 : ReadingPlayback.volumeRange
        let savedVolume = defaults.object(forKey: "readingVolume") as? Float ?? 1
        volume = min(volumeRange.upperBound, max(0, savedVolume))
        super.init()
        synthesizer?.delegate = self
    }

    var voice: AVSpeechSynthesisVoice? {
        voices.first { $0.identifier == voiceID }
    }

    var chibiVoices: [ChibiVoice] { chibi == nil ? [] : ChibiVoice.allCases }

    var chibiVoice: ChibiVoice? {
        guard chibi != nil else { return nil }
        // Keep a preference from a different build intact until the user picks a voice.
        return ChibiVoice.allCases.first { $0.id == voiceID } ?? .bright
    }

    var selectedVoiceID: String { chibiVoice?.id ?? voice?.identifier ?? "" }
    var voiceName: String { chibiVoice?.label ?? voice?.name ?? "Automatic" }

    func refreshVoices() {
        if let chibi {
            chibi.start()
        } else {
            voices = AVSpeechSynthesisVoice.speechVoices().sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
    }

    func preview(_ sampleVoice: ChibiVoice? = nil) {
        guard !isReading || previewVoice != nil else { return }
        let language = chibi != nil ? "ja-JP" : voice?.language ?? AVSpeechSynthesisVoice.currentLanguageCode()
        let sample = language.hasPrefix("ja")
            ? "選んだ文章を、この声で読み上げます。"
            : "Here’s how your text will sound with this voice."
        _ = start(sample, preview: sampleVoice ?? chibiVoice)
    }

    @discardableResult
    func speak(_ text: String) -> Bool {
        start(text, preview: nil)
    }

    // Check and start on the main actor. A separate status request can race another speaker.
    func speakIfIdle(_ text: String) -> Bool {
        !isReading && speak(text)
    }

    private func start(_ text: String, preview: ChibiVoice?) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, canStart() else { return false }
        // Chibi applies the dictionary after stripping Markdown, one line at a time.
        let textToRead = chibi == nil
            ? Pronunciations(words: dictionary.readings, expandShortcuts: false).apply(to: trimmed)
            : trimmed
        let speech = AVSpeechUtterance(string: textToRead)
        speech.rate = rate
        // AVSpeechUtterance only accepts 0...1. The bundled voices have their own gain stage.
        speech.volume = min(volume, 1)

        cancelCurrent()
        current = speech
        previewVoice = preview
        state = .playing
        if let chibi, let selected = preview ?? chibiVoice {
            play(speech, worker: chibi, voice: selected)
        } else {
            let language = NLLanguageRecognizer.dominantLanguage(for: String(textToRead.prefix(512)))?.rawValue
            speech.voice = voice ?? AVSpeechSynthesisVoice(language: language)
            synthesizer?.speak(speech)
        }
        return true
    }

    private func play(_ speech: AVSpeechUtterance, worker: ChibiWorker, voice: ChibiVoice) {
        let audio = ReadingPlayback(worker: worker, voice: voice, text: speech.speechString,
                                    rate: speech.rate, volume: volume,
                                    pronunciations: Pronunciations(words: dictionary.readings))
        playback = audio
        audio.play { [weak self] outcome in
            guard let self, current === speech else { return }
            playback = nil
            endReading()
            if outcome == .failed { onFailure("Couldn’t finish reading") }
        }
    }

    private func cancelCurrent() {
        guard current != nil else { return }
        current = nil
        if let playback {
            playback.stop()
            self.playback = nil
        } else {
            synthesizer?.stopSpeaking(at: .immediate)
        }
    }

    func pause() {
        guard state == .playing, previewVoice == nil else { return }
        if let playback {
            playback.pause()
        } else if synthesizer?.pauseSpeaking(at: .immediate) != true {
            return
        }
        state = .paused
    }

    func resume() {
        guard isPaused else { return }
        if let playback {
            state = .playing
            playback.resume()
        } else if synthesizer?.continueSpeaking() == true {
            state = .playing
        }
    }

    func stop() {
        guard isReading else { return }
        cancelCurrent()
        endReading()
    }

    func shutdown() {
        stop()
        chibi?.shutdown()
    }

    private func endReading() {
        current = nil
        previewVoice = nil
        state = .idle
    }

    private nonisolated func finish(_ utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            // Cancellation of the previous request can arrive after a new one has started.
            guard let self, current === utterance else { return }
            endReading()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finish(utterance)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finish(utterance)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange,
                                       utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self, current === utterance, !isPaused else { return }
            onWord()
        }
    }
}

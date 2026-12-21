import AppKit
import AVFoundation
import CoreAudio
import NaturalLanguage

enum SelectedText {
    enum Failure: String, Error {
        case permission = "Allow Accessibility in Status to read selected text"
        case empty = "Select some text first"
        case unavailable = "This app didn’t share the selection"
    }

    static func read() throws -> String {
        guard AXIsProcessTrusted() else { throw Failure.permission }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.5)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { throw Failure.unavailable }
        let element = focused as! AXUIElement
        func value(_ attribute: String) -> String? {
            var result: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else { return nil }
            return result as? String
        }
        guard value(kAXSubroleAttribute) != kAXSecureTextFieldSubrole,
              let selection = value(kAXSelectedTextAttribute) else { throw Failure.unavailable }
        let text = selection.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw Failure.empty }
        return text
    }
}

@MainActor
final class ReadAloud: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    enum State { case idle, playing, paused }

    @Published var voiceID: String {
        didSet {
            defaults.set(voiceID, forKey: "readingVoice")
            updateWorker()
        }
    }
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
    @Published private(set) var irodoriVoices: [IrodoriVoice] = []

    var canStart: () -> Bool = { true }
    var onStateChange: (State) -> Void = { _ in }
    var onWord: () -> Void = {}
    var onFailure: (String) -> Void = { _ in }
    var playbackLevel: Float { playback?.level ?? 0 }
    private let worker: IrodoriWorker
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

    init(defaults: UserDefaults = .standard, irodoriFolder: URL? = nil, chibiFolder: URL? = ChibiWorker.directory) {
        worker = IrodoriWorker(folder: irodoriFolder ?? IrodoriWorker.directory)
        chibi = ChibiWorker(folder: chibiFolder)
        synthesizer = chibi == nil ? AVSpeechSynthesizer() : nil
        self.defaults = defaults
        voiceID = defaults.string(forKey: "readingVoice") ?? ""
        dictionary = SpeechDictionary(defaults: defaults, builtIns: chibi == nil ? [:] : Pronunciations.voiceNames)
        rate = defaults.object(forKey: "readingRate") as? Float ?? AVSpeechUtteranceDefaultSpeechRate
        volume = defaults.object(forKey: "readingVolume") as? Float ?? 1
        super.init()
        synthesizer?.delegate = self
    }

    var voice: AVSpeechSynthesisVoice? {
        voices.first { $0.identifier == voiceID }
    }

    var irodoriVoice: IrodoriVoice? {
        irodoriVoices.first { $0.id == voiceID }
    }

    var chibiVoices: [ChibiVoice] { chibi == nil ? [] : ChibiVoice.allCases }

    var chibiVoice: ChibiVoice? {
        guard chibi != nil else { return nil }
        // Keep a preference from a different build intact until the user picks a voice.
        return ChibiVoice.allCases.first { $0.id == voiceID } ?? .bright
    }

    var selectedVoiceID: String { chibiVoice?.id ?? irodoriVoice?.id ?? voice?.identifier ?? "" }
    var voiceName: String { chibiVoice?.label ?? irodoriVoice?.label ?? voice?.name ?? "Automatic" }
    private var usesJapaneseVoice: Bool { chibiVoice != nil || irodoriVoice != nil }

    private func updateWorker() {
        if let chibi {
            chibi.start()
            return
        }
        if irodoriVoice != nil {
            try? worker.start()
        } else {
            worker.shutdown()
        }
    }

    func refreshVoices() {
        if chibi == nil {
            irodoriVoices = worker.isInstalled ? IrodoriVoice.allCases : []
            voices = AVSpeechSynthesisVoice.speechVoices().sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
        updateWorker()
    }

    func preview(_ sampleVoice: ChibiVoice? = nil) {
        guard !isReading || previewVoice != nil else { return }
        let language = usesJapaneseVoice ? "ja-JP" : voice?.language ?? AVSpeechSynthesisVoice.currentLanguageCode()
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
        speech.volume = volume

        cancelCurrent()
        current = speech
        previewVoice = preview
        state = .playing
        if let chibi, let selected = preview ?? chibiVoice {
            play(speech, worker: chibi, voice: selected)
        } else {
            let language = NLLanguageRecognizer.dominantLanguage(for: String(textToRead.prefix(512)))?.rawValue
            speech.voice = voice ?? AVSpeechSynthesisVoice(language: language)
            if Self.isJapanese(textToRead, language: language), let irodoriVoice {
                play(speech, worker: worker, voice: irodoriVoice)
            } else {
                synthesizer?.speak(speech)
            }
        }
        return true
    }

    private func play<Worker: ReadingWorker>(_ speech: AVSpeechUtterance, worker: Worker, voice: Worker.Voice) {
        let audio = ReadingPlayback(worker: worker, voice: voice, text: speech.speechString,
                                    rate: speech.rate, volume: speech.volume,
                                    pronunciations: chibi == nil ? nil : Pronunciations(words: dictionary.readings))
        playback = audio
        audio.play { [weak self, weak audio] outcome in
            guard let self, current === speech else { return }
            playback = nil
            // Only retry before playback starts, so a failed phrase never repeats earlier sentences.
            if outcome == .failed, audio?.started == false, let synthesizer {
                synthesizer.speak(speech)
            } else {
                endReading()
                if outcome == .failed { onFailure("Couldn’t finish reading") }
            }
        }
    }

    private static func isJapanese(_ text: String, language: String?) -> Bool {
        language == "ja" || text.prefix(512).unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }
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
        worker.shutdown()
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

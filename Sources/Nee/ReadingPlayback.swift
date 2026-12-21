import Accelerate
import AVFoundation

@MainActor
protocol ReadingWorker: AnyObject {
    associatedtype Voice
    var sampleRate: Double { get }
    func canRead(_ phrase: String) -> Bool
    func synthesize(_ text: String, voice: Voice, receive: @escaping (Result<Data, Error>) -> Void)
    func cancel()
}

extension ReadingWorker {
    func canRead(_ phrase: String) -> Bool { true }
}

@MainActor
final class ReadingPlayback {
    enum Outcome { case finished, interrupted, failed }
    static let volumeRange: ClosedRange<Float> = 0...1.5

    private let worker: any ReadingWorker
    private let synthesize: (String, @escaping (Result<Data, Error>) -> Void) -> Void
    private let rate: Float
    private let volume: Float
    private let engine: AVAudioEngine
    private let player = AVAudioPlayerNode()
    private var configurationObserver: NSObjectProtocol?
    private var remaining: Substring
    private var japaneseText: JapaneseReadingText?
    private var generating = false
    private var failed = false
    private var queuedPhrases = 0
    private(set) var level: Float = 0
    private var completion: ((Outcome) -> Void)?
    private(set) var started = false
    private var paused = false

    init<Worker: ReadingWorker>(worker: Worker, voice: Worker.Voice, text: String, rate: Float, volume: Float,
                                pronunciations: Pronunciations? = nil, engine: AVAudioEngine = AVAudioEngine()) {
        self.worker = worker
        synthesize = { worker.synthesize($0, voice: voice, receive: $1) }
        self.engine = engine
        self.rate = rate
        self.volume = min(Self.volumeRange.upperBound, max(0, volume))
        japaneseText = pronunciations.map { JapaneseReadingText(text, pronunciations: $0) }
        remaining = pronunciations == nil ? text[...] : ""
    }

    func play(completion: @escaping (Outcome) -> Void) {
        self.completion = completion
        advance()
    }

    func pause() {
        guard completion != nil, !paused else { return }
        paused = true
        if started { player.pause() }
        level = 0
    }

    func resume() {
        guard completion != nil, paused else { return }
        paused = false
        if started || queuedPhrases > 0 {
            guard engine.isRunning else { finish(.interrupted); return }
            do { try startPlayer() } catch { finish(.failed); return }
        }
        advance()
    }

    func stop() {
        guard completion != nil else { return }
        completion = nil
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
            self.configurationObserver = nil
        }
        worker.cancel()
        if started { player.stop() }
        engine.stop()
        level = 0
    }

    private func finish(_ outcome: Outcome) {
        guard let completion else { return }
        stop()
        completion(outcome)
    }

    // Buffer whole phrases, with bounded lookahead even for very long selections.
    private func advance() {
        guard completion != nil, !paused, !generating, queuedPhrases < 3 else { return }
        while !failed, let part = nextPhrase() {
            guard worker.canRead(part) else { continue }
            generating = true
            synthesize(part) { [weak self] result in
                self?.receive(result)
            }
            return
        }
        if queuedPhrases == 0 { finish(failed ? .failed : .finished) }
    }

    private func nextPhrase() -> String? {
        while true {
            if let part = Self.nextPart(&remaining) { return part }
            guard let line = japaneseText?.nextLine() else { return nil }
            remaining = line[...]
        }
    }

    private func receive(_ response: Result<Data, Error>) {
        guard completion != nil else { return }
        generating = false
        do {
            let buffer = try ReadingAudio.pcm16(response.get(), sampleRate: worker.sampleRate)
            if !started { try prepare(sampleRate: buffer.format.sampleRate) }
            guard engine.isRunning else { finish(.interrupted); return }
            guard player.outputFormat(forBus: 0).sampleRate == buffer.format.sampleRate else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try schedule(buffer)
            if !started && !paused { try startPlayer() }
            queuedPhrases += 1
        } catch {
            // Let any already scheduled speech finish before reporting a later failure.
            failed = true
        }
        advance()
    }

    // Match the pill's 20 Hz meter to audible playback.
    private func schedule(_ buffer: AVAudioPCMBuffer) throws {
        let format = player.outputFormat(forBus: 0)
        let count = Int(buffer.frameLength)
        let step = Int(buffer.format.sampleRate / 20)
        // Keep the pill responsive to the original voice even when playback is muted or compressed.
        let meters = stride(from: 0, to: count, by: step).map { start -> Float in
            var peak: Float = 0
            vDSP_maxmgv(buffer.floatChannelData![0] + start, 1, &peak, vDSP_Length(min(step, count - start)))
            return min(1, peak * 3)
        }
        ReadingAudio.levelSpeech(buffer)
        for (index, meter) in meters.enumerated() {
            let start = index * step
            let size = min(step, count - start)
            let frames = AVAudioFrameCount(size)
            guard let part = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
                throw CocoaError(.fileReadUnknown)
            }
            part.frameLength = frames
            let samples = buffer.floatChannelData![0] + start
            for channel in 0..<Int(format.channelCount) {
                part.floatChannelData![channel].update(from: samples, count: size)
            }
            player.scheduleBuffer(part, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                DispatchQueue.main.async { [weak self] in
                    // An already played buffer can report completion just after pause.
                    guard let self, completion != nil, engine.isRunning, player.isPlaying || paused else { return }
                    if !paused { level = meter }
                    if start + size == count {
                        queuedPhrases -= 1
                        advance()
                    }
                }
            }
        }
    }

    private func startPlayer() throws {
        #if compiler(>=6.4)
        if #available(macOS 27, *) { try player.playAudio() } else { player.play() }
        #else
        player.play()
        #endif
        started = true
    }

    nonisolated static func nextPart(_ text: inout Substring) -> String? {
        text = text.drop(while: \.isWhitespace)
        guard !text.isEmpty else { return nil }
        let prefix = text.prefix(80)
        let boundary = prefix.firstIndex(where: { "。！？!?\n".contains($0) })
        let split = boundary ?? (prefix.endIndex < text.endIndex
            ? prefix.lastIndex(where: { "、，,・ ".contains($0) }) : nil)
        var end = split.map { text.index(after: $0) } ?? prefix.endIndex
        while end < prefix.endIndex && "。！？!?」』）".contains(text[end]) {
            end = text.index(after: end)
        }
        let part = text[..<end].trimmingCharacters(in: .whitespacesAndNewlines)
        text = text[end...]
        return part
    }

    private func prepare(sampleRate: Double) throws {
        // The mixer's automatic mono pan attenuates each ear on some stereo outputs.
        let outputFormat = engine.isInManualRenderingMode ? engine.manualRenderingFormat : engine.outputNode.inputFormat(forBus: 0)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate,
                                         channels: outputFormat.channelCount == 2 ? 2 : 1) else {
            throw CocoaError(.featureUnsupported)
        }
        func connect(_ node: AVAudioNode, to destination: AVAudioNode) throws {
            #if compiler(>=6.4)
            if #available(macOS 27, *) {
                try engine.connectNode(node, to: destination, format: format)
                return
            }
            #endif
            engine.connect(node, to: destination, format: format)
        }
        engine.attach(player)
        var output: AVAudioNode = player
        if rate != AVSpeechUtteranceDefaultSpeechRate {
            let tempo = AVAudioUnitTimePitch()
            tempo.rate = rate / AVSpeechUtteranceDefaultSpeechRate
            tempo.overlap = 16
            engine.attach(tempo)
            try connect(player, to: tempo)
            output = tempo
        }
        // Time stretching can introduce new peaks, so the limiter must come last.
        let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
        engine.attach(limiter)
        try connect(output, to: limiter)
        try connect(limiter, to: engine.mainMixerNode)
        try configureGain(limiter)
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in self?.finish(.interrupted) }
        }
        try engine.start()
    }

    private func configureGain(_ limiter: AVAudioUnitEffect) throws {
        // Keep the limiter independent of the slider so increasing volume never reduces a loud passage.
        let maximum = Self.volumeRange.upperBound
        let headroomDB: Float = 1
        engine.mainMixerNode.outputVolume = volume / maximum * pow(10, -headroomDB / 20)
        func configure(_ unit: AUAudioUnit) throws {
            guard let parameters = unit.parameterTree,
                  let gain = parameters.parameter(withAddress: AUParameterAddress(kLimiterParam_PreGain)),
                  let attack = parameters.parameter(withAddress: AUParameterAddress(kLimiterParam_AttackTime)) else {
                throw CocoaError(.featureUnsupported)
            }
            // Short lookahead can over-attenuate sustained tones at 1.5×.
            attack.value = 0.03
            gain.value = 4 + headroomDB + 20 * log10(maximum)
        }
        #if compiler(>=6.4)
        if #available(macOS 27, *) { return try limiter.withAUAudioUnit { try configure($0) } }
        #endif
        try configure(limiter.auAudioUnit)
    }
}

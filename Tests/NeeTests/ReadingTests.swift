import AppKit
import AVFoundation
import Carbon.HIToolbox
import CoreAudio
import Testing
@testable import Nee

@MainActor
struct ReadingTests {
    @Test func chromeReadsOnceFocusIsReady() async throws {
        var attempts = 0
        let text = try await SelectedText.waitForChromeFocus(stillCurrent: { true }) {
            attempts += 1
            return attempts == 2 ? "選んだ文章" : nil
        }
        #expect(text == "選んだ文章")
        #expect(attempts == 2)
    }

    @Test func chromeStopsLookingWhenTheTargetChanges() async {
        var attempts = 0
        await #expect(throws: CancellationError.self) {
            try await SelectedText.waitForChromeFocus(stillCurrent: { attempts == 0 }) {
                attempts += 1
                return attempts == 1 ? nil : "別のページ"
            }
        }
        #expect(attempts == 1)
    }

    @Test func chromeNeverReadsAfterCancellation() async {
        let request = Task { @MainActor in
            try await SelectedText.waitForChromeFocus(stillCurrent: { true }) {
                Issue.record("Cancelled request queried the selection")
                return nil
            }
        }
        request.cancel()
        await #expect(throws: CancellationError.self) { try await request.value }
    }

    @Test func chromeDoesNotRetryAnEmptyOrProtectedSelection() async {
        for failure in [SelectedText.Failure.empty, .unavailable] {
            var attempts = 0
            await #expect(throws: failure) {
                try await SelectedText.waitForChromeFocus(stillCurrent: { true }) {
                    attempts += 1
                    throw failure
                }
            }
            #expect(attempts == 1)
        }
    }

    @Test func chromeGivesUpWhenNoFocusAppears() async {
        await #expect(throws: SelectedText.Failure.unavailable) {
            try await SelectedText.waitForChromeFocus(stillCurrent: { true }) { nil }
        }
    }

    @Test func commandsAcceptOnlyExplicitText() {
        func parse(_ arguments: [String], _ data: Data = Data()) -> ReadingCommand? {
            ReadingCommand(arguments: arguments, input: { data })
        }
        #expect(parse(["speak", "ねえ、明日は？"]) == .speak("ねえ、明日は？"))
        #expect(parse(["speak", "-"], Data("一文目。\n二文目。".utf8)) == .speak("一文目。\n二文目。"))
        #expect(parse(["speak", "--if-idle", "-"], Data("報告です。".utf8)) == .speakIfIdle("報告です。"))
        #expect(parse(["speak", "--if-idle", "質問です。"]) == .speakIfIdle("質問です。"))
        #expect(parse(["speak", "--help"]) == nil)
        #expect(parse(["speak", "--if-idle", "-h"]) == nil)
        #expect(parse(["speak", "Use --help"]) == .speak("Use --help"))
        #expect(parse(["speak", "-"], Data("--help".utf8)) == .speak("--help"))
        #expect(parse(["speak", "--if-idle"]) == nil)
        #expect(parse(["speak", "--if-idle", "-"]) == nil)
        #expect(parse(["speak", "--if-idle", "-"], Data([0xff])) == nil)
        #expect(parse(["speak", "--if-idle", "-"], Data(repeating: 65, count: 1_048_577)) == nil)
        #expect(parse(["speak", "--bad", "text"]) == nil)
        #expect(parse(["speak"]) == nil)
        #expect(parse(["speak", "  \n "]) == nil)
        #expect(parse(["speak", "-"], Data([0xff])) == nil)
        #expect(parse(["speak", "-"], Data(repeating: 65, count: 1_048_577)) == nil)
        #expect(parse(["stop"]) == .stop)
        #expect(parse(["pause"]) == .pause)
        #expect(parse(["resume"]) == .resume)
        #expect(parse(["pause", "now"]) == nil)
        #expect(parse(["resume", "text"]) == nil)
        #expect(parse(["stop", "other"]) == nil)
        #expect(parse(["status"]) == .status)
        #expect(ReadingCommand.runIfRequested(["-NSDocumentRevisionsDebugMode", "YES"]) == nil)
    }

    @Test func helpNeverSendsAReadingCommand() async throws {
        let name = "work.hayashigoto.nee.test.\(UUID())"
        var received: [ReadingCommand] = []
        let port = try #require(ReadingCommand.listen(portName: name) { command in
            received.append(command)
            return "reading"
        })
        defer { CFMessagePortInvalidate(port) }
        let requests = [["speak", "--help"], ["speak", "-h"], ["speak", "--if-idle", "--help"],
                        ["status", "--help"], ["pause", "-h"], ["ai-tools", "--help"]]
        let results = await Task.detached {
            requests.map { ReadingCommand.runIfRequested($0, portName: name) }
        }.value
        #expect(results.allSatisfy { $0 == 0 })
        #expect(received.isEmpty)
    }

    @Test func idleOnlyReportsUseADistinctMessage() async throws {
        let name = "work.hayashigoto.nee.test.\(UUID())"
        var received: [ReadingCommand] = []
        let port = try #require(ReadingCommand.listen(portName: name) { command in
            received.append(command)
            return command == .speakIfIdle("報告") ? "skipped" : "reading"
        })
        defer { CFMessagePortInvalidate(port) }
        let results = await Task.detached {
            [["speak", "--if-idle", "報告"], ["speak", "手動"]].map {
                ReadingCommand.runIfRequested($0, portName: name)
            }
        }.value
        #expect(results == [0, 0])
        #expect(received == [.speakIfIdle("報告"), .speak("手動")])
    }

    @Test func shortcutsHaveIndependentDefaults() throws {
        let suite = "nee.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let custom = ShortcutBinding(keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(optionKey))
        defaults.set(try JSONEncoder().encode(custom), forKey: "dictationShortcut.v2")
        let input = AppShortcut(.dictate, defaults: defaults, onDown: {})
        let read = AppShortcut(.readSelection, defaults: defaults, onDown: {})
        #expect(input.binding == custom)
        #expect(read.binding.keyCode == kVK_ANSI_N)
        #expect(read.binding.modifiers == UInt32(optionKey | shiftKey))
        #expect(read.binding.validationMessage == nil)
    }

    @Test func readingNeedsNeitherMicrophoneNorDictationModel() throws {
        let status = DictationStatus(phase: .reading, engine: .modelMissing, microphone: .denied, canPaste: false)
        #expect(!status.canDictate)
        #expect(status.summary.title == "Reading aloud")
        #expect(status.summary.action == nil)
        #expect(VoicePhase.reading.menuBarImage()?.accessibilityDescription == "nee. Reading aloud")
        #expect(VoicePhase.paused.menuBarImage()?.accessibilityDescription == "nee. Reading paused")
        func height(_ level: CGFloat, reduced: Bool = false) -> CGFloat {
            VoicePhase.reading.mouthSize(in: CGSize(width: 48, height: 15), hovered: false, level: level,
                                        reduceMotion: reduced).height
        }
        #expect(height(1) > height(0))
        #expect(height(1, reduced: true) == height(0, reduced: true))
    }

    @Test func registeredHotKeysRoutePressAndReleaseToTheRightAction() async throws {
        guard ProcessInfo.processInfo.environment["SETTINGS_TEST_RENDER"] != nil else { return }
        _ = NSApplication.shared
        var events: [String] = []
        let flags = UInt32(controlKey | shiftKey | optionKey)
        let input = try #require(HotKey(action: .dictate,
            binding: ShortcutBinding(keyCode: UInt32(kVK_F17), modifiers: flags),
            onDown: { events.append("talk") }, onUp: { events.append("release") }))
        let reading = try #require(HotKey(action: .readSelection,
            binding: ShortcutBinding(keyCode: UInt32(kVK_F18), modifiers: flags),
            onDown: { events.append("read") }, onUp: {}))
        defer { withExtendedLifetime((input, reading)) {} }
        func send(_ action: HotKey.Action, _ kind: Int) throws {
            var raw: EventRef?
            let result = CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kind), GetCurrentEventTime(),
                                     0, &raw)
            #expect(result == noErr)
            let event = try #require(raw)
            defer { ReleaseEvent(event) }
            var id = EventHotKeyID(signature: 0x4E454548, id: action.rawValue)
            let set = SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        MemoryLayout<EventHotKeyID>.size, &id)
            #expect(set == noErr)
            #expect(SendEventToEventTarget(event, GetApplicationEventTarget()) == noErr)
        }
        try send(.readSelection, kEventHotKeyPressed)
        try send(.readSelection, kEventHotKeyReleased)
        try send(.dictate, kEventHotKeyPressed)
        try send(.dictate, kEventHotKeyReleased)
        try await Task.sleep(for: .milliseconds(100))
        #expect(events == ["read", "talk", "release"])
    }

    @Test func settingsSurviveRelaunchAndRemovedVoicesFallBack() throws {
        let suite = "nee.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let reader = ReadAloud(defaults: defaults)
        #expect(reader.rate == AVSpeechUtteranceDefaultSpeechRate)
        #expect(reader.volume == 1)
        reader.voiceID = "removed.voice"
        reader.rate = 0.54
        reader.volume = 0.45
        let reopened = ReadAloud(defaults: defaults)
        reopened.refreshVoices()
        #expect(reopened.voice == nil)
        #expect(reopened.voiceID == "removed.voice")
        #expect(reopened.rate == 0.54)
        #expect(reopened.volume == 0.45)
        #expect(!reopened.speak("   "))
        reopened.canStart = { false }
        #expect(!reopened.speak("Do not speak while recording"))
        #expect(!reopened.speakIfIdle("Skip while dictating"))
        #expect(!reopened.isReading)
    }

    @Test func bundledVoicesKeepTheNewLimitsAcrossRelaunches() throws {
        guard let path = ProcessInfo.processInfo.environment["NEE_CHIBI_DIR"] else { return }
        let suite = "nee.test.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = URL(fileURLWithPath: path)
        let reader = ReadAloud(defaults: defaults, chibiFolder: folder)
        #expect(reader.volumeRange == 0...1.5)
        #expect(ReadAloud.rateRange.lowerBound == AVSpeechUtteranceDefaultSpeechRate * 0.7)
        reader.rate = ReadAloud.rateRange.upperBound
        reader.volume = reader.volumeRange.upperBound
        let system = ReadAloud(defaults: defaults, chibiFolder: nil)
        #expect(system.volumeRange.upperBound == 1 && system.volume == 1)
        let reopened = ReadAloud(defaults: defaults, chibiFolder: folder)
        #expect(reopened.rate == AVSpeechUtteranceDefaultSpeechRate * 1.5)
        #expect(reopened.volume == 1.5)
    }

    @Test func japaneseReadingKeepsLinkLabelsAndCommands() {
        let url = "https://example.com/" + String(repeating: "path/", count: 30) + "page_(a)?id=123#456"
        var text = JapaneseReadingText("""
        ## **確認事項**
        - [x] [詳細](\(url))を見て、`git status` を実行。
        ```swift
        print("スキップ")
        ```
        > 続きは\(url)。次の文です。
        """)
        #expect(text.nextLine() == "確認事項")
        #expect(text.nextLine() == "詳細を見て、git status を実行。")
        #expect(text.nextLine() == "続きはリンク。次の文です。")
        #expect(text.nextLine() == nil)
    }

    @Test func japaneseReadingExpandsDatesAndNumbersOnlyWhereAppropriate() {
        var text = JapaneseReadingText("""
        期限は2026/12/21の15:30。#123を確認。
        2024-02-29と2025-02-29、2026/2/31、12/21
        GitHubとOpenAI、10MB、#123abc、#123番、C#、-5
        """)
        #expect(text.nextLine() == "期限は2026年12月21日の15:30。123番を確認。")
        #expect(text.nextLine() == "2024年2月29日と2025-02-29、2026/2/31、12/21")
        #expect(text.nextLine() == "GitHubとOpenAI、10MB、#123abc、#123番、C#、-5")
        #expect(text.nextLine() == nil)
    }

    @Test func voiceNamesAndShortcutsHaveStableReadings() {
        var text = JapaneseReadingText("""
        nee、nene、neo。neneに切り替えます。
        ⌥⇧N、⌥⇧ N、⌘ + V、⌃⌥a、⌘。
        needed neon _nee neo1 nene_test や GitHub
        """)
        #expect(text.nextLine() == "ニー、ネネ、ネオ。ネネに切り替えます。")
        #expect(text.nextLine() == "オプション、シフト、エヌ、オプション、シフト、エヌ、コマンド、ブイ、コントロール、オプション、エー、コマンド。")
        #expect(text.nextLine() == "needed neon _nee neo1 nene_test や GitHub")
    }

    @Test func pronunciationOverridesAreLiteralAndPersistLocally() throws {
        let suite = "nee.test.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let readings = ["nee": "ねえ", "山田": "ヤマダ", "山田町": "ヤマダチョウ", "a.b": "nee", "⌘S": "保存"]
        defaults.set(readings.mapValues { ["reading": $0, "usage": "readAloud"] }, forKey: "speechDictionary")
        let dictionary = SpeechDictionary(defaults: defaults, builtIns: Pronunciations.voiceNames)
        #expect(dictionary.words.values.allSatisfy { $0.usage == .readAloud })
        #expect(dictionary.dictation.apply(to: "ねえ、やまだ") == "ねえ、やまだ")
        #expect(dictionary.readings["山田"] == "ヤマダ")
        #expect(dictionary.save(term: "音羽", word: .init(reading: "おとわ", usage: .both)))
        let reopened = SpeechDictionary(defaults: defaults, builtIns: Pronunciations.voiceNames)
        #expect(reopened.words == dictionary.words)
        var text = JapaneseReadingText("neeと山田町、山田、a.b、axb、⌘S、音羽", pronunciations: Pronunciations(words: reopened.readings))
        #expect(text.nextLine() == "ねえとヤマダチョウ、ヤマダ、nee、axb、保存、おとわ")
        #expect(reopened.dictation.apply(to: "おとわさんとやまださん") == "音羽さんとやまださん")
        reopened.remove("山田")
        #expect(SpeechDictionary(defaults: defaults, builtIns: Pronunciations.voiceNames).words["山田"] == nil)
    }

    @Test func dictionaryDirectionsAndDuplicateReadings() throws {
        let suite = "nee.test.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let dictionary = ReadAloud(defaults: defaults, chibiFolder: nil).dictionary
        #expect(!dictionary.save(term: "", word: .init(reading: "おとわ", usage: .both)))
        #expect(!dictionary.save(term: "音羽", word: .init(reading: "", usage: .both)))
        #expect(dictionary.save(term: "音羽", word: .init(reading: "おとわ", usage: .both)))
        #expect(!dictionary.save(term: "音羽", word: .init(reading: "おとは", usage: .readAloud)))
        #expect(!dictionary.save(term: "乙羽", word: .init(reading: "ｵﾄﾜ", usage: .dictation)))
        #expect(dictionary.save(term: "乙羽", word: .init(reading: "オトワ", usage: .readAloud)))
        #expect(dictionary.save(term: "音和", word: .init(reading: "おとわ", usage: .dictation), replacing: "音羽"))
        let reopened = ReadAloud(defaults: defaults, chibiFolder: nil).dictionary
        #expect(reopened.readings == ["乙羽": "オトワ"])
        #expect(reopened.dictation.apply(to: "オトワ") == "音和")
        #expect(Pronunciations(words: reopened.readings, expandShortcuts: false)
            .apply(to: "乙羽、音和、⌘S、nee") == "オトワ、音和、⌘S、nee")
        reopened.remove("乙羽")
        reopened.remove("音和")
        #expect(ReadAloud(defaults: defaults, chibiFolder: nil).dictionary.words.isEmpty)
    }

    @Test func customWordsExcludeVoiceNamesEvenAfterEditingAndRelaunch() throws {
        let suite = "nee.test.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let dictionary = SpeechDictionary(defaults: defaults, builtIns: Pronunciations.voiceNames)
        #expect(dictionary.customTerms.isEmpty)
        #expect(dictionary.save(term: "neo", word: .init(reading: "ねお", usage: .both), replacing: "neo"))
        #expect(dictionary.customTerms.isEmpty)
        #expect(dictionary.save(term: "音羽", word: .init(reading: "おとわ", usage: .both)))
        #expect(dictionary.save(term: "乙羽", word: .init(reading: "おとわ", usage: .readAloud)))
        let reopened = SpeechDictionary(defaults: defaults, builtIns: Pronunciations.voiceNames)
        #expect(reopened.customTerms.sorted() == ["乙羽", "音羽"])
        #expect(reopened.words["neo"]?.reading == "ねお")
        reopened.remove("乙羽")
        #expect(reopened.customTerms == ["音羽"])
        reopened.remove("音羽")
        #expect(reopened.customTerms.isEmpty)
    }

    @Test func voiceNamesOnlyAffectDictationWhenEnabled() throws {
        let suite = "nee.test.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let dictionary = SpeechDictionary(defaults: defaults, builtIns: Pronunciations.voiceNames)
        #expect(dictionary.dictation.apply(to: "ネネ") == "ネネ")
        #expect(dictionary.save(term: "nene", word: .init(reading: "ネネ", usage: .both), replacing: "nene"))
        let reopened = SpeechDictionary(defaults: defaults, builtIns: Pronunciations.voiceNames)
        #expect(reopened.dictation.apply(to: "ねねに切り替えます。") == "neneに切り替えます。")
        #expect(reopened.save(term: "nene", word: .init(reading: "ねね", usage: .dictation), replacing: "nene"))
        #expect(Pronunciations(words: reopened.readings).apply(to: "nee nene neo") == "ニー nene ネオ")
        reopened.remove("nene")
        #expect(reopened.save(term: "nene", word: .init(reading: "ネネ", usage: .readAloud), replacing: "nene"))
        #expect(SpeechDictionary(defaults: defaults, builtIns: Pronunciations.voiceNames).dictation.apply(to: "ねね") == "ねね")
    }

    @Test func japaneseReadingPreservesSurroundingTextAndFullWidthNumbers() {
        var text = JapaneseReadingText("""
        https://example.org/help?item=123を開いてください。
        ２０２６／１２／２１の＃１２３
        ```git status```
        その次の行。
        """)
        #expect(text.nextLine() == "リンクを開いてください。")
        #expect(text.nextLine() == "2026年12月21日の123番")
        #expect(text.nextLine() == "git status")
        #expect(text.nextLine() == "その次の行。")
        #expect(text.nextLine() == nil)
    }

    @Test func playbackSplitsLongSelectionsWithoutLosingText() {
        let text = "「もう終わった？」\n　はい！" + String(repeating: "テスト、これは長い文章です", count: 30)
        var remaining = text[...]
        var parts: [String] = []
        while let next = ReadingPlayback.nextPart(&remaining) { parts.append(next) }
        #expect(parts.prefix(2) == ["「もう終わった？」", "はい！"])
        #expect(parts.allSatisfy { !$0.isEmpty && $0.count <= 80 })
        #expect(parts.joined() == text.filter { !$0.isWhitespace })
        var blank = " \n\t "[...]
        #expect(ReadingPlayback.nextPart(&blank) == nil)
    }

    @Test func longPausesShrinkWhileQuietSpeechAndShortBreaksSurvive() throws {
        func run(_ value: Int16, ms: Int) -> [Int16] {
            Array(repeating: value, count: ms * 48)
        }
        let first = run(12000, ms: 25) + run(0, ms: 75) + run(-200, ms: 15)
        let second = run(-8000, ms: 20) + [10000]
        let samples = run(0, ms: 250) + first + run(0, ms: 360) + second
        let result = try ReadingAudio.pcm16(samples.withUnsafeBytes { Data($0) }, sampleRate: 48_000)
        let expected = run(0, ms: 60) + first + run(0, ms: 160) + second
        try #require(Int(result.frameLength) == expected.count)
        let channel = try #require(result.floatChannelData?[0])
        let scale = channel[60 * 48] / 12000
        #expect(scale > 0)
        #expect(expected.indices.allSatisfy { abs(channel[$0] - Float(expected[$0]) * scale) < 0.00001 })
        #expect(throws: CocoaError.self) { try ReadingAudio.pcm16(Data([0]), sampleRate: 48_000) }
    }

    @Test func speechLevelingPreservesPausesAndSoftensVolumeChanges() throws {
        func leveled(_ samples: [Int16]) throws -> [Float] {
            let buffer = try ReadingAudio.pcm16(samples.withUnsafeBytes { Data($0) }, sampleRate: 24_000)
            ReadingAudio.levelSpeech(buffer)
            return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        }
        let quiet = [Int16](repeating: 3_000, count: 7_200)
        let loud = [Int16](repeating: 12_000, count: 7_200)
        let pause = [Int16](repeating: 0, count: 1_200)
        let mixed = try leveled(quiet + pause + loud)
        #expect(mixed.count == 15_600)
        #expect(mixed[7_200..<8_400].allSatisfy { $0 == 0 })
        #expect((1.1...2.0).contains(mixed[12_000] / mixed[3_600]))
        let reply = try leveled(quiet)
        let report = try leveled(loud + loud)
        #expect((1...2).contains(report[3_600] / reply[3_600]))
        let lowNoise = try leveled([10, -10, 0])
        #expect(lowNoise == [10, -10, 0].map { Float($0) * (0.78 / 32_768) })
        #expect(try leveled([0]) == [0])
    }

    private func renderTone(volume: Float, speed: Float = 1, sampleRate: Double = 24_000,
                            channels: AVAudioChannelCount = 1) throws -> [Float] {
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: channels))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 1024)
        let playback = ReadingPlayback(worker: ToneWorker(), voice: (), text: "一。",
            rate: AVSpeechUtteranceDefaultSpeechRate * speed, volume: volume, engine: engine)
        defer { playback.stop() }
        playback.play { _ in }
        try #require(playback.started)
        let block = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024))
        var samples: [Float] = []
        while samples.count < Int(sampleRate * 1.25) {
            let status = try engine.renderOffline(1024, to: block)
            try #require(status == .success && block.frameLength > 0)
            let count = Int(block.frameLength)
            let left = UnsafeBufferPointer(start: block.floatChannelData![0], count: count)
            if channels == 2 {
                let right = UnsafeBufferPointer(start: block.floatChannelData![1], count: count)
                try #require(left.elementsEqual(right))
            }
            samples += left
        }
        return samples
    }

    @Test func stereoPlaybackHasTheSameLevelAtBothDeviceRates() throws {
        func power(at sampleRate: Double) throws -> Double {
            let samples = try renderTone(volume: 1.5, speed: 1.5, sampleRate: sampleRate, channels: 2)
            #expect(samples.allSatisfy { $0.isFinite && abs($0) < 1 })
            return samples.reduce(0.0) { $0 + Double($1 * $1) } / sampleRate
        }
        let earPods = try power(at: 44_100)
        let speakers = try power(at: 48_000)
        #expect(earPods > 0 && speakers > 0)
        #expect(abs(10 * log10(earPods / speakers)) < 0.1)
    }

    @Test func boostedPlaybackPreservesMuteAndLimitsPeaksAtFullSpeed() throws {
        let muted = try renderTone(volume: 0)
        #expect(muted.allSatisfy { $0 == 0 })
        let normal = try renderTone(volume: 1)
        let boosted = try renderTone(volume: 1.5)
        let fastNormal = try renderTone(volume: 1, speed: 1.5)
        let fast = try renderTone(volume: 1.5, speed: 1.5)
        let reference = try #require(normal[3000..<9000].max())
        let input = try ReadingAudio.pcm16(ToneWorker.data, sampleRate: 24_000)
        ReadingAudio.levelSpeech(input)
        let leveled = try #require(UnsafeBufferPointer(start: input.floatChannelData![0] + 3_000, count: 6_000).max())
        #expect((3.9...4.1).contains(20 * log10(reference / leveled)))
        for (base, signal) in [(normal, boosted), (fastNormal, fast)] {
            #expect(signal.allSatisfy { $0.isFinite && abs($0) < 1 })
            for range in [3_000..<6_000, 13_000..<15_000] {
                let peak = try #require(base[range].max())
                let boostedPeak = try #require(signal[range].max())
                #expect((1.48...1.52).contains(boostedPeak / peak))
            }
            #expect(signal[13_000..<15_000].contains { abs($0) > 0.6 })
        }
        func duration(_ samples: [Float]) throws -> Double {
            let first = try #require(samples.firstIndex { abs($0) > 0.05 })
            let last = try #require(samples.lastIndex { abs($0) > 0.05 })
            return Double(last - first)
        }
        let speed = try duration(boosted) / duration(fast)
        #expect((1.45...1.55).contains(speed))
    }

    @Test func automaticVoiceStartsLongSelectionsWithSystemSpeech() async throws {
        guard ProcessInfo.processInfo.environment["SETTINGS_TEST_RENDER"] != nil else { return }
        let suite = "nee.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let reader = ReadAloud(defaults: defaults)
        defer { reader.shutdown() }
        reader.volume = 0
        var words = 0
        reader.onWord = { words += 1 }
        #expect(reader.voiceName == "Automatic")
        try #require(reader.speak(String(repeating: "長い文章の読み上げを確認します。", count: 20)))
        for _ in 0..<250 where reader.isReading && words == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(reader.isReading && words > 0)
        #expect(reader.playbackLevel == 0)
        reader.stop()
        #expect(!reader.isReading)
    }

    @Test func missingBundleUsesSystemSpeechAndPreservesSavedIDs() throws {
        let suite = "nee.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for id in ["unknown.voice", ChibiVoice.bright.id] {
            defaults.set(id, forKey: "readingVoice")
            let reader = ReadAloud(defaults: defaults, chibiFolder: nil)
            reader.refreshVoices()
            #expect(reader.chibiVoices.isEmpty)
            #expect(reader.selectedVoiceID.isEmpty)
            #expect(reader.voiceName == "Automatic")
            #expect(reader.voiceID == id && defaults.string(forKey: "readingVoice") == id)
        }
    }

    @Test func builtInNamesKeepTheirModelAndPreferenceIDs() {
        #expect(ChibiVoice.allCases.map(\.label) == ["nee", "nene", "neo"])
        #expect(ChibiVoice.allCases.map(\.id) == ["chibi.bright", "chibi.mio", "chibi.yamato"])
    }

    @Test func bundledReaderCarriesItsLicenseAndModificationNotices() throws {
        guard let path = ProcessInfo.processInfo.environment["NEE_CHIBI_DIR"] else { return }
        let folder = URL(fileURLWithPath: path)
        let license = try String(contentsOf: folder.appendingPathComponent("LICENSE"), encoding: .utf8)
        #expect(license.contains("Apache License") && license.contains("Version 2.0, January 2004"))
        let script = try String(contentsOf: folder.appendingPathComponent("reader.js"), encoding: .utf8)
        #expect(script.hasPrefix("/*! Modified by hayashiii for nee."))
        let model = try Data(contentsOf: folder.appendingPathComponent("bright-110240-q4.gguf"), options: .mappedIfSafe)
        let header = String(decoding: model.prefix(512), as: UTF8.self)
        #expect(header.contains("general.description") && header.contains("Modified by hayashiii for nee."))
        #expect(header.contains("Bright") && header.contains("4-bit quantization"))
    }

    @Test(arguments: [false, true])
    func builtInVoicesSynthesizeDifferentJapaneseAudio(withoutRelaxedSIMD: Bool) async throws {
        guard let path = ProcessInfo.processInfo.environment["NEE_CHIBI_DIR"] else { return }
        _ = NSApplication.shared
        let source = URL(fileURLWithPath: path)
        let copy = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { if withoutRelaxedSIMD { try? FileManager.default.removeItem(at: copy) } }
        if withoutRelaxedSIMD {
            // New WebKit can compile both builds. Make accidental use of either relaxed module fail here.
            try FileManager.default.copyItem(at: source, to: copy)
            let script = copy.appendingPathComponent("reader.js")
            let code = try String(contentsOf: script, encoding: .utf8)
            try ("WebAssembly.validate = () => false;\n" + code).write(to: script, atomically: true, encoding: .utf8)
            for name in ["chibi_tts_bg.wasm", "chibi_yomi_bg.wasm"] {
                try Data().write(to: copy.appendingPathComponent(name), options: .atomic)
            }
        }
        let worker = try #require(ChibiWorker(folder: withoutRelaxedSIMD ? copy : source))
        defer { worker.shutdown() }
        #expect(!worker.canRead("---"))
        #expect(worker.canRead("12月"))
        func audio(_ voice: ChibiVoice) async throws -> Data {
            try await withCheckedThrowingContinuation { continuation in
                worker.synthesize("選んだ文章を、この声で読み上げます。", voice: voice) {
                    continuation.resume(with: $0)
                }
            }
        }
        var clips = Set<Data>()
        for voice in ChibiVoice.allCases {
            let data = try await audio(voice)
            #expect(clips.insert(data).inserted)
            let buffer = try ReadingAudio.pcm16(data, sampleRate: worker.sampleRate)
            #expect(buffer.format.sampleRate == 24_000)
            #expect((48_000...96_000).contains(Int(buffer.frameLength)))
            let samples = try #require(buffer.floatChannelData?[0])
            let level = UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)).lazy.map { abs($0) }.max() ?? 0
            #expect(level > 0.05 && level < 1)
        }
    }

    @Test func builtInPreviewsStopReplaceAndNeverSwitchVoices() async throws {
        guard let path = ProcessInfo.processInfo.environment["NEE_CHIBI_DIR"] else { return }
        _ = NSApplication.shared
        let suite = "nee.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = URL(fileURLWithPath: path)
        let reader = ReadAloud(defaults: defaults, chibiFolder: folder)
        defer { reader.shutdown() }
        reader.refreshVoices()
        #expect(reader.voices.isEmpty)
        try #require(reader.chibiVoices == [.bright, .mio, .yamato])
        #expect(reader.voiceName == "nee")
        for id in ["unknown.voice", "com.apple.voice.example", ChibiVoice.bright.id] {
            defaults.set(id, forKey: "readingVoice")
            let restored = ReadAloud(defaults: defaults, chibiFolder: folder)
            #expect(restored.selectedVoiceID == "chibi.bright")
            #expect(restored.voiceName == "nee")
            #expect(defaults.string(forKey: "readingVoice") == id)
        }
        reader.volume = 0
        var systemWords = 0
        reader.onWord = { systemWords += 1 }
        reader.onFailure = { Issue.record("Unexpected failure: \($0)") }
        func waitForEnd() async throws -> Float {
            var peak: Float = 0
            for _ in 0..<600 where reader.isReading {
                try await Task.sleep(for: .milliseconds(20))
                peak = max(peak, reader.playbackLevel)
            }
            try #require(!reader.isReading)
            return peak
        }
        for voice in reader.chibiVoices {
            reader.voiceID = voice.id
            reader.rate = voice == .bright ? ReadAloud.rateRange.upperBound : AVSpeechUtteranceDefaultSpeechRate
            #expect(reader.voiceName == voice.label)
            #expect(reader.selectedVoiceID == voice.id)
            let reopened = ReadAloud(defaults: defaults, chibiFolder: folder)
            #expect(reopened.chibiVoice == voice)
            #expect(reopened.voiceName == voice.label)
            reader.preview()
            reader.stop()
            #expect(!reader.isReading)
            reader.preview()
            #expect(reader.isReading)
            #expect(!reader.speakIfIdle("試聴中は割り込まない"))
            #expect(reader.previewVoice == voice)
            let peak = try await waitForEnd()
            #expect(peak > 0)
        }
        #expect(reader.speakIfIdle(String(repeating: "長い文章の途中で止めます。", count: 25)))
        #expect(!reader.speakIfIdle("直後の別の報告"))
        for _ in 0..<200 where reader.playbackLevel == 0 { try await Task.sleep(for: .milliseconds(20)) }
        try #require(reader.playbackLevel > 0)
        reader.pause()
        try #require(reader.isPaused)
        #expect(!reader.speakIfIdle("一時停止中の別の報告"))
        #expect(reader.isPaused)
        reader.stop()
        #expect(!reader.isReading && reader.playbackLevel == 0)
        #expect(reader.speak("先ほどの文章を置き換えます。"))
        #expect(reader.speak("一文目です。\n---\n二文目です。"))
        let peak = try await waitForEnd()
        #expect(peak > 0 && systemWords == 0)
        #expect(reader.speak("This is a voice preview."))
        let englishPeak = try await waitForEnd()
        #expect(englishPeak > 0 && systemWords == 0)
        #expect(reader.speak("## [変更](https://example.org)は2026/12/21、#123です。"))
        let formattedPeak = try await waitForEnd()
        #expect(formattedPeak > 0 && systemWords == 0)
        reader.voiceID = ""
        #expect(reader.voiceName == "nee")
    }

    @Test func auditionDoesNotChangeTheSavedVoiceOrInterruptPausedText() async throws {
        guard let path = ProcessInfo.processInfo.environment["NEE_CHIBI_DIR"] else { return }
        _ = NSApplication.shared
        let suite = "nee.test.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let reader = ReadAloud(defaults: defaults, chibiFolder: URL(fileURLWithPath: path))
        defer { reader.shutdown() }
        reader.volume = 0
        reader.voiceID = ChibiVoice.bright.id
        reader.onFailure = { Issue.record("Playback failed: \($0)") }
        reader.preview(.mio)
        #expect(reader.previewVoice == .mio && reader.chibiVoice == .bright)
        reader.preview(.yamato)
        for _ in 0..<150 where reader.playbackLevel == 0 { try await Task.sleep(for: .milliseconds(20)) }
        try #require(reader.previewVoice == .yamato && reader.playbackLevel > 0)
        #expect(reader.voiceName == "nee" && defaults.string(forKey: "readingVoice") == "chibi.bright")
        reader.stop()
        #expect(reader.previewVoice == nil)
        try #require(reader.speak("neneに切り替えます。次に、⌥⇧Nを押します。"))
        reader.pause()
        reader.preview(.mio)
        try await Task.sleep(for: .milliseconds(450))
        #expect(reader.isPaused && reader.playbackLevel == 0 && reader.previewVoice == nil)
        reader.resume()
        for _ in 0..<150 where reader.playbackLevel == 0 { try await Task.sleep(for: .milliseconds(20)) }
        try #require(reader.playbackLevel > 0)
        reader.pause()
        try await Task.sleep(for: .milliseconds(350))
        #expect(reader.isPaused && reader.playbackLevel == 0)
        reader.stop()
        reader.resume()
        #expect(!reader.isReading && reader.outputListener == nil)
    }

    @Test func pauseResumesMidPhraseWithoutReplayingOrSkippingBuffers() async throws {
        guard ProcessInfo.processInfo.environment["SETTINGS_TEST_RENDER"] != nil else { return }
        let worker = MeterWorker()
        let playback = ReadingPlayback(worker: worker, voice: (), text: "一。二。三。四。",
                                       rate: AVSpeechUtteranceDefaultSpeechRate, volume: 0)
        defer { playback.stop() }
        var outcomes: [ReadingPlayback.Outcome] = []
        playback.play { outcomes.append($0) }
        for _ in 0..<200 {
            if playback.level > 0 && playback.level < 0.15 { break }
            try await Task.sleep(for: .milliseconds(15))
        }
        try #require(playback.level > 0 && playback.level < 0.15)
        playback.pause()
        try await Task.sleep(for: .milliseconds(800))
        #expect(playback.level == 0 && outcomes.isEmpty)
        #expect(worker.phrases == ["一。", "二。", "三。"])
        playback.resume()
        var levels: [Float] = []
        for _ in 0..<350 where outcomes.isEmpty {
            levels.append(playback.level)
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(levels.contains { $0 > 0 && $0 < 0.15 })
        #expect(levels.contains { $0 > 0.2 && $0 < 0.4 })
        #expect(!levels.contains { $0 > 0.5 })
        #expect(outcomes == [.finished])
        #expect(worker.phrases == ["一。", "二。", "三。", "四。"])
    }

    @Test func outputChangeStopsPlaybackAndDiscardsQueuedSpeech() async throws {
        guard let path = ProcessInfo.processInfo.environment["NEE_CHIBI_DIR"] else { return }
        _ = NSApplication.shared
        let worker = try #require(ChibiWorker(folder: URL(fileURLWithPath: path)))
        defer { worker.shutdown() }
        let engine = AVAudioEngine()
        let audio = ReadingPlayback(worker: worker, voice: .bright,
            text: "途中で声が途切れずに最後まで続いて聞こえるかどうかを確かめています。次は、どこを直しますか？",
            rate: 0.65, volume: 0, engine: engine)
        defer { audio.stop() }
        var results: [ReadingPlayback.Outcome] = []
        audio.play { results.append($0) }
        for _ in 0..<500 where audio.level == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(audio.level > 0 && engine.isRunning)
        engine.stop()
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: engine)
        for _ in 0..<100 where results.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(results == [.interrupted])
        #expect(audio.level == 0)
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: engine)
        try await Task.sleep(for: .milliseconds(500))
        #expect(!engine.isRunning)
        #expect(results == [.interrupted])
    }

    @Test func outputChangeStopsOnlyTheCurrentReading() async throws {
        guard ProcessInfo.processInfo.environment["SETTINGS_TEST_RENDER"] != nil else { return }
        let suite = "nee.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let reader = ReadAloud(defaults: defaults)
        defer { reader.shutdown() }
        reader.volume = 0
        var states: [ReadAloud.State] = []
        var words = 0
        reader.onWord = { words += 1 }
        reader.onStateChange = { states.append($0) }
        var property = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        try #require(reader.speak("開始前に取り消します。"))
        let first = try #require(reader.outputListener?.callback)
        first(1, &property)
        #expect(!reader.isReading)
        try #require(reader.speak("二回目の読み上げの途中で、出力先を変更します。"))
        first(1, &property)
        try #require(reader.isReading)
        for _ in 0..<250 where words == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(words > 0 && reader.isReading)
        reader.pause()
        try #require(reader.isPaused)
        let second = try #require(reader.outputListener?.callback)
        second(1, &property)
        second(1, &property)
        try await Task.sleep(for: .milliseconds(300))
        #expect(!reader.isReading && reader.playbackLevel == 0)
        reader.resume()
        #expect(!reader.isReading)
        #expect(reader.outputListener == nil)
        #expect(states == [.playing, .idle, .playing, .paused, .idle])
    }

    @Test func systemVoicesStopAndFinishWithoutStaleCallbacks() async throws {
        guard ProcessInfo.processInfo.environment["SETTINGS_TEST_RENDER"] != nil else { return }
        let suite = "nee.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let reader = ReadAloud(defaults: defaults)
        reader.refreshVoices()
        reader.volume = 0
        let japanese = reader.voices.first { $0.language == "ja-JP" && $0.name == "Kyoko" }
        reader.voiceID = try #require(japanese).identifier
        reader.rate = 0.65
        var states: [ReadAloud.State] = []
        var words = 0
        reader.onStateChange = { states.append($0) }
        reader.onWord = { words += 1 }
        defer { reader.stop() }
        #expect(reader.speak("途中で止める文章です。"))
        reader.stop()
        #expect(!reader.isReading)
        #expect(reader.speak("これは、読み上げのテストです。"))
        try await Task.sleep(for: .milliseconds(250))
        #expect(reader.isReading)
        reader.pause()
        try #require(reader.isPaused)
        try await Task.sleep(for: .milliseconds(200))
        reader.resume()
        #expect(reader.state == .playing)
        var peak: Float = 0
        for _ in 0..<80 where reader.isReading {
            peak = max(peak, reader.playbackLevel)
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(!reader.isReading)
        #expect(states == [.playing, .idle, .playing, .paused, .playing, .idle])
        #expect(peak == 0)
        #expect(words > 0)
    }
}

@MainActor
private final class ToneWorker: ReadingWorker {
    let sampleRate = 24_000.0

    static let data: Data = {
        // The first half stays below the limiter, the second would clip without it.
        let samples: [Int16] = (0..<24_000).map { index in
            let amplitude: Double = index < 12_000 ? 8_000 : 32_000
            return Int16(amplitude * sin(Double(index) * .pi / 24))
        }
        return samples.withUnsafeBytes { Data($0) }
    }()

    func synthesize(_ text: String, voice: Void, receive: @escaping (Result<Data, Error>) -> Void) {
        receive(.success(Self.data))
    }

    func cancel() {}
}

@MainActor
private final class MeterWorker: ReadingWorker {
    let sampleRate = 24_000.0
    var phrases: [String] = []

    func synthesize(_ text: String, voice: Void, receive: @escaping (Result<Data, Error>) -> Void) {
        phrases.append(text)
        // The loud start, quiet tail and subsequent phrases have distinct meter levels.
        let samples: [Int16] = phrases.count == 1
            ? Array(repeating: 12_000, count: 9_600) + Array(repeating: 1_000, count: 16_800)
            : Array(repeating: 4_000, count: 9_600)
        receive(.success(samples.withUnsafeBytes { Data($0) }))
    }

    func cancel() {}
}

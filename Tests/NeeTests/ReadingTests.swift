import AppKit
import AVFoundation
import Carbon.HIToolbox
import CoreAudio
import Testing
@testable import Nee

@MainActor
struct ReadingTests {
    @Test func commandsAcceptOnlyExplicitText() {
        func parse(_ arguments: [String], _ data: Data = Data()) -> ReadingCommand? {
            ReadingCommand(arguments: arguments, input: { data })
        }
        #expect(parse(["speak", "ねえ、明日は？"]) == .speak("ねえ、明日は？"))
        #expect(parse(["speak", "-"], Data("一文目。\n二文目。".utf8)) == .speak("一文目。\n二文目。"))
        #expect(parse(["speak", "--if-idle", "-"], Data("報告です。".utf8)) == .speakIfIdle("報告です。"))
        #expect(parse(["speak", "--if-idle", "質問です。"]) == .speakIfIdle("質問です。"))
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
        defaults.set(try JSONEncoder().encode(ShortcutBinding.previousStandard), forKey: "dictationShortcut.v2")
        let input = AppShortcut(.dictate, defaults: defaults, onDown: {})
        let read = AppShortcut(.readSelection, defaults: defaults, onDown: {})
        #expect(input.binding == .previousStandard)
        #expect(read.binding.keyCode == kVK_ANSI_N)
        #expect(read.binding.modifiers == UInt32(optionKey | shiftKey))
        #expect(read.binding.validationMessage == nil)
    }

    @Test func readingNeedsNeitherMicrophoneNorDictationModel() throws {
        let status = DictationStatus(phase: .reading, engine: .modelMissing, microphone: .denied, canPaste: false)
        #expect(!status.canDictate)
        #expect(status.summary.title == "Reading aloud")
        #expect(status.summary.action == nil)
        #expect(PillPhase.reading.menuBarImage()?.accessibilityDescription == "nee. Reading aloud")
        #expect(PillPhase.paused.menuBarImage()?.accessibilityDescription == "nee. Reading paused")
        func height(_ level: CGFloat, reduced: Bool = false) -> CGFloat {
            PillPhase.reading.mouthSize(in: CGSize(width: 48, height: 15), hovered: false, level: level,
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
        let old = ["nee": "ねえ", "山田": "ヤマダ", "山田町": "ヤマダチョウ", "a.b": "nee", "⌘S": "保存"]
        defaults.set(old, forKey: "readingPronunciations")
        let dictionary = SpeechDictionary(defaults: defaults, builtIns: Pronunciations.voiceNames)
        #expect(dictionary.words.values.allSatisfy { $0.usage == .readAloud })
        #expect(dictionary.dictation.apply(to: "ねえ、やまだ") == "ねえ、やまだ")
        #expect(defaults.dictionary(forKey: "readingPronunciations") as? [String: String] == old)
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

    @Test func irodoriSplitsLongSelectionsWithoutLosingText() {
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

    @Test func missingIrodoriFallsBackWithoutErasingTheSavedChoice() throws {
        let suite = "nee.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(IrodoriVoice.bright.id, forKey: "readingVoice")
        let reader = ReadAloud(defaults: defaults, irodoriFolder: URL.temporaryDirectory.appendingPathComponent(suite))
        reader.refreshVoices()
        #expect(reader.irodoriVoices.isEmpty)
        #expect(reader.voiceName == "Automatic")
        #expect(reader.voiceID == "irodori.bright")
    }

    @Test func builtInVoiceIDsAreSeparateFromIrodoriAndSurviveAnAbsentBundle() throws {
        let suite = "nee.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(ChibiVoice.bright.id != IrodoriVoice.bright.id)
        defaults.set(ChibiVoice.bright.id, forKey: "readingVoice")
        let reader = ReadAloud(defaults: defaults, chibiFolder: nil)
        #expect(reader.chibiVoices.isEmpty)
        #expect(reader.selectedVoiceID.isEmpty)
        #expect(reader.voiceName == "Automatic")
        #expect(reader.voiceID == "chibi.bright")
    }

    @Test func builtInNamesKeepTheirModelAndPreferenceIDs() {
        #expect(ChibiVoice.allCases.map(\.label) == ["nee", "nene", "neo"])
        #expect(ChibiVoice.allCases.map(\.id) == ["chibi.bright", "chibi.mio", "chibi.yamato"])
    }

    @Test func builtInVoicesSynthesizeDifferentJapaneseAudio() async throws {
        guard let path = ProcessInfo.processInfo.environment["NEE_CHIBI_DIR"] else { return }
        _ = NSApplication.shared
        let worker = try #require(ChibiWorker(folder: URL(fileURLWithPath: path)))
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
        #expect(reader.voices.isEmpty && reader.irodoriVoices.isEmpty)
        try #require(reader.chibiVoices == [.bright, .mio, .yamato])
        #expect(reader.voiceName == "nee")
        for id in ["irodori.bright", "irodori.male", "com.apple.voice.example", "chibi.bright"] {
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
            reader.rate = voice == .bright ? 0.65 : AVSpeechUtteranceDefaultSpeechRate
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

    @Test func irodoriPreviewsInterruptAndSwitchBackToApple() async throws {
        guard ProcessInfo.processInfo.environment["NEE_TEST_IRODORI"] != nil else { return }
        let suite = "nee.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let reader = ReadAloud(defaults: defaults)
        defer { reader.shutdown() }
        reader.refreshVoices()
        reader.volume = 0
        var words = 0
        var failures: [String] = []
        reader.onWord = { words += 1 }
        reader.onFailure = { failures.append($0) }
        func waitForEnd() async throws -> Float {
            var peak: Float = 0
            for _ in 0..<750 where reader.isReading {
                try await Task.sleep(for: .milliseconds(20))
                peak = max(peak, reader.playbackLevel)
            }
            try #require(!reader.isReading)
            return peak
        }
        try #require(reader.irodoriVoices == [.male, .female, .bright])
        for voice in reader.irodoriVoices {
            reader.voiceID = voice.id
            reader.rate = voice == .bright ? 0.65 : AVSpeechUtteranceDefaultSpeechRate
            #expect(reader.voiceName == voice.label)
            reader.preview()
            #expect(reader.isReading)
            let peak = try await waitForEnd()
            #expect(peak > 0)
        }
        #expect(reader.speak("最初の一文です。二つ目の文章も読み上げます。"))
        for _ in 0..<250 where reader.playbackLevel == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(reader.playbackLevel > 0)
        reader.stop()
        #expect(!reader.isReading && reader.playbackLevel == 0)
        #expect(reader.speak("置き換える前の文章です。"))
        #expect(reader.speak("一文目です。二文目です。ファイルを保存しました。次は、どこを直しますか？"))
        let peak = try await waitForEnd()
        #expect(peak > 0)
        #expect(words == 0)
        #expect(failures.isEmpty)
        #expect(reader.speak("This is a voice preview."))
        let englishPeak = try await waitForEnd()
        #expect(englishPeak == 0)
        #expect(words > 0)
        reader.voiceID = ""
        #expect(reader.voiceName == "Automatic")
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
        guard ProcessInfo.processInfo.environment["NEE_TEST_IRODORI"] != nil else { return }
        let worker = IrodoriWorker(folder: IrodoriWorker.directory)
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

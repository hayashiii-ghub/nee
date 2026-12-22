import AppKit
import Testing
@testable import Nee

@MainActor
struct PasterTests {
    @Test func setupOnlyRecordsForALiveTrialAndDoesNotCaptureAnExternalTarget() {
        let trial = DictationTrial()
        var reads = 0
        func route(_ step: Int?, _ sample: DictationTrial?) -> DictationDestination? {
            DictationDestination(step: step, trial: sample) { reads += 1; return nil }
        }
        for step in [0, 1, 2] { #expect(route(step, nil) == nil) }
        #expect(route(1, trial) == nil)
        #expect(route(nil, trial) == nil)
        guard case .trial(let saved) = route(2, trial) else { Issue.record("Missing trial"); return }
        #expect(saved === trial)
        #expect(reads == 0)
        guard case .input(nil) = route(nil, nil) else { Issue.record("Missing manual paste"); return }
        #expect(reads == 1)
    }

    @Test func focusChangeOrMissingTargetOnlyCopies() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let paster = Paster(pasteboard: board)
        let source = Paster.Target(process: 1, element: AXUIElementCreateApplication(1))
        let other = Paster.Target(process: 2, element: AXUIElementCreateApplication(2))
        var sent: [pid_t] = []
        let field = Paster.Target(process: 1, element: AXUIElementCreateApplication(3))
        for target in [other, field, nil] {
            #expect(paster.deliver("text", to: source, current: { target }, sendPaste: { sent.append($0) }) == .copied)
        }
        var sequence = [source, other]
        #expect(paster.deliver("changed", to: source, current: { sequence.removeFirst() }, sendPaste: { sent.append($0) }) == .copied)
        #expect(paster.deliver("manual", to: nil, current: { nil }, sendPaste: { sent.append($0) }) == .copied)
        #expect(board.string(forType: .string) == "manual")
        #expect(sent.isEmpty)
        #expect(paster.deliver("ok", to: source, current: { source }, sendPaste: { sent.append($0) }) == .sent)
        #expect(sent == [source.process])
    }

    @Test func discardingOnlyRemovesTheCurrentRecording() throws {
        let first = Recorder(), second = Recorder()
        let a = first.stop(), b = second.stop()
        defer { first.discard(); second.discard() }
        #expect(a != b)
        try Data("a".utf8).write(to: a)
        try Data("b".utf8).write(to: b)
        first.discard()
        #expect(!FileManager.default.fileExists(atPath: a.path))
        #expect(try Data(contentsOf: b) == Data("b".utf8))
    }

    private final class UnreadableCopy: NSObject, NSPasteboardItemDataProvider {
        func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
            Issue.record("Dictation requested the previous clipboard contents")
        }
    }

    @Test func sendsPasteOnceAfterWritingTheTranscript() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let item = NSPasteboardItem()
        try #require(item.setDataProvider(UnreadableCopy(), forTypes: [.rtf]))
        try #require(board.writeObjects([item]))

        let paster = Paster(pasteboard: board)
        var pasted: [String?] = []
        let result = paster.paste("音声入力") { pasted.append(board.string(forType: .string)) }
        #expect(result == .sent)
        #expect(pasted == ["音声入力"])
        #expect(board.types?.contains(.rtf) == false)
        #expect(board.types?.contains(.init("org.nspasteboard.TransientType")) == true)
    }

    @Test func earlyReadDoesNotRestoreThePreviousCopyBeforeASlowPaste() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        try #require(board.setString("https://example.org/", forType: .string))
        let paster = Paster(pasteboard: board)
        let result = paster.paste("音声入力") {
            #expect(board.string(forType: .string) == "音声入力")
        }
        try #require(result == .sent)
        let change = board.changeCount
        try await Task.sleep(for: .seconds(1))
        #expect(board.changeCount == change)
        #expect(board.string(forType: .string) == "音声入力")
    }

    @Test func manualPasteKeepsTheTranscript() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("元のコピー", forType: .string)
        let paster = Paster(pasteboard: board)
        #expect(paster.paste("手動", sendPaste: nil) == .copied)
        #expect(board.string(forType: .string) == "手動")
        #expect(board.types?.contains(.init("org.nspasteboard.TransientType")) == false)
    }

    @Test func consecutiveDictationsLeaveTheLatestTranscript() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let paster = Paster(pasteboard: board)
        #expect(paster.paste("最初", sendPaste: {}) == .sent)
        #expect(paster.paste("次", sendPaste: {}) == .sent)
        #expect(board.string(forType: .string) == "次")
    }

    @Test func aLaterCopyIsLeftAlone() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let paster = Paster(pasteboard: board)
        #expect(paster.paste("音声入力", sendPaste: {}) == .sent)
        #expect(board.string(forType: .string) == "音声入力")
        let change = board.clearContents()
        try #require(board.setString("新しいコピー", forType: .string))
        try await Task.sleep(for: .seconds(1))
        #expect(board.changeCount == change)
        #expect(board.string(forType: .string) == "新しいコピー")
    }
}

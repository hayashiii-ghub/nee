import AppKit
import Testing
@testable import Nee

@MainActor
struct PasterTests {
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

import Foundation

struct Pronunciations {
    static let voiceNames = ["nee": "ニー", "nene": "ネネ", "neo": "ネオ"]
    private static let modifiers: [Character: String] = ["⌃": "コントロール", "⌥": "オプション", "⇧": "シフト", "⌘": "コマンド"]
    private static let letters = Dictionary(uniqueKeysWithValues: zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ",
        ["エー", "ビー", "シー", "ディー", "イー", "エフ", "ジー", "エイチ", "アイ", "ジェー", "ケー", "エル",
         "エム", "エヌ", "オー", "ピー", "キュー", "アール", "エス", "ティー", "ユー", "ブイ", "ダブリュー",
         "エックス", "ワイ", "ゼット"]))
    private let words: [String: String]
    private let matcher: NSRegularExpression?

    init(words: [String: String] = Self.voiceNames, expandShortcuts: Bool = true) {
        self.words = words
        // Match longer terms first. Keep Latin names out of identifiers such as "needed" and "neon".
        let identifier = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")
        var terms = words.keys.filter { !$0.isEmpty }.sorted { $0.count > $1.count }.map { word in
            let start = word.unicodeScalars.first.map(identifier.contains) == true ? "(?<![a-zA-Z0-9_])" : ""
            let end = word.unicodeScalars.last.map(identifier.contains) == true ? "(?![a-zA-Z0-9_])" : ""
            return start + NSRegularExpression.escapedPattern(for: word) + end
        }
        let shortcut = #"(?:[⌃⌥⇧⌘][ \t]*(?:\+[ \t]*)?)+[a-zA-Z](?![a-zA-Z0-9_])"#
        if expandShortcuts { terms += [shortcut, "[⌃⌥⇧⌘]"] }
        matcher = terms.isEmpty ? nil : try? NSRegularExpression(pattern: terms.joined(separator: "|"))
    }

    func apply(to line: String) -> String {
        guard let matcher else { return line }
        var result = ""
        var cursor = line.startIndex
        // Do not reinterpret a replacement as another dictionary entry.
        matcher.enumerateMatches(in: line, range: NSRange(line.startIndex..., in: line)) { match, _, _ in
            guard let match, let range = Range(match.range, in: line) else { return }
            result += line[cursor..<range.lowerBound]
            let term = String(line[range])
            result += words[term] ?? term.uppercased().compactMap {
                Self.modifiers[$0] ?? Self.letters[$0]
            }.joined(separator: "、")
            cursor = range.upperBound
        }
        return result + line[cursor...]
    }
}

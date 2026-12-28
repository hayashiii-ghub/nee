import Foundation

struct JapaneseReadingText {
    private var source: Substring
    private var fence: Substring?
    private let pronunciations: Pronunciations

    init(_ text: String, pronunciations: Pronunciations = Pronunciations()) {
        source = text[...]
        self.pronunciations = pronunciations
    }

    // Strip destinations before the 80-character split, including URLs that contain ? or !.
    mutating func nextLine() -> String? {
        while !source.isEmpty {
            let end = source.firstIndex(where: \.isNewline) ?? source.endIndex
            let line = source[..<end].drop(while: \.isWhitespace)
            source = source[end...].dropFirst()
            if let fence {
                if line.hasPrefix(fence), line.dropFirst(fence.count).allSatisfy({ $0 == fence.first || $0.isWhitespace }) {
                    self.fence = nil
                }
                continue
            }
            if (line.hasPrefix("```") && !line.dropFirst(3).contains("`")) || line.hasPrefix("~~~") {
                fence = line.prefix(while: { $0 == line.first })
                continue
            }
            if line.isEmpty { continue }
            return pronunciations.apply(to: Self.prepare(String(line)))
        }
        return nil
    }

    private static func prepare(_ line: String) -> String {
        var text = line.contains(where: { ("０"..."９").contains($0) || $0 == "＃" })
            ? line.folding(options: .widthInsensitive, locale: nil) : line
        if text.contains("](") {
            text = text.replacing(#/!?\[([^\[\]\n]*)\]\((?:[^\s()]|\([^()]*\))*(?:\s+"[^"]*")?\)/#) { String($0.1) }
        }
        if text.contains("://") {
            // A Japanese particle can follow a bare address without a separating space.
            text = text.replacing(#/<https?:\/\/[^<>\s]+>|https?:\/\/[a-z0-9._~:/?#@!$&'()*+,;=%-]+/#.ignoresCase(),
                                  with: "リンク")
        }
        text = text.replacing(#/^(?:>\s*)+/#, with: "")
        text = text.replacing(#/^(?:#{1,6}\s+|[-+*]\s+(?:\[[ xX]\]\s+)?)/#, with: "")
        if text.contains("**") || text.contains("__") || text.contains("~~") {
            text = text.replacing(#/(\*\*|__|~~)(.+?)\1/#) { String($0.2) }
        }
        if text.contains("`") {
            text = text.replacing(#/(`{1,3})([^`]+)\1/#) { String($0.2) }
        }
        if text.contains("/") || text.contains("-") {
            text = text.replacing(#/([0-9]{4})([\/-])([0-9]{1,2})\2([0-9]{1,2})/#) { match in
                guard text[..<match.range.lowerBound].last?.isNumber != true,
                      text[match.range.upperBound...].first?.isNumber != true,
                      let year = Int(match.1), let month = Int(match.3), let day = Int(match.4),
                      DateComponents(year: year, month: month, day: day)
                        .isValidDate(in: Calendar(identifier: .gregorian)) else { return String(match.0) }
                return "\(year)年\(month)月\(day)日"
            }
        }
        if text.contains("#") {
            text = text.replacing(#/#([0-9]+)(?![a-zA-Z0-9_番])/#) { "\($0.1)番" }
        }
        return text
    }
}

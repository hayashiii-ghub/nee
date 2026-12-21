import Foundation
import NaturalLanguage

@MainActor
final class SpeechDictionary: ObservableObject {
    enum Usage: String, CaseIterable {
        case both, dictation, readAloud

        var title: String {
            switch self {
            case .both: "Both"
            case .dictation: "Dictation"
            case .readAloud: "Read aloud"
            }
        }
    }

    struct Word: Equatable {
        var reading: String
        var usage: Usage
    }

    private let defaults: UserDefaults
    let builtIns: [String: String]
    @Published private(set) var words: [String: Word]
    private(set) var dictation: DictationReplacements

    init(defaults: UserDefaults, builtIns: [String: String]) {
        self.defaults = defaults
        self.builtIns = builtIns
        let saved: [String: Word]
        if let entries = defaults.dictionary(forKey: "speechDictionary") as? [String: [String: String]] {
            saved = entries.compactMapValues { entry in
                guard let reading = entry["reading"], !reading.isEmpty,
                      let use = entry["usage"].flatMap(Usage.init(rawValue:)) else { return nil }
                return Word(reading: reading, usage: use)
            }
        } else {
            // Existing pronunciations were never intended to rewrite dictated text.
            let old = defaults.dictionary(forKey: "readingPronunciations") as? [String: String] ?? [:]
            saved = old.mapValues { Word(reading: $0, usage: .readAloud) }
        }
        let initial = builtIns.mapValues { Word(reading: $0, usage: .readAloud) }
            .merging(saved) { _, custom in custom }
        words = initial
        dictation = Self.replacements(for: initial)
    }

    var customTerms: [String] {
        words.keys.filter { builtIns[$0] == nil }
    }

    var readings: [String: String] {
        words.filter { $0.value.usage != .dictation }.mapValues(\.reading)
    }

    private static func replacements(for words: [String: Word]) -> DictationReplacements {
        DictationReplacements(words.filter { $0.value.usage != .readAloud }.mapValues(\.reading))
    }

    func conflict(term: String, word: Word, replacing original: String?) -> String? {
        if term != original, words[term] != nil { return "This word is already in the dictionary." }
        if word.usage != .readAloud, let other = dictation.word(for: word.reading), other != original {
            return "Dictation already uses this reading for “\(other)”."
        }
        return nil
    }

    @discardableResult
    func save(term: String, word: Word, replacing original: String? = nil) -> Bool {
        if let original, original != term, builtIns[original] != nil { return false }
        guard !term.isEmpty, !word.reading.isEmpty,
              conflict(term: term, word: word, replacing: original) == nil else { return false }
        var updated = words
        if let original { updated.removeValue(forKey: original) }
        updated[term] = word
        persist(updated)
        return true
    }

    func remove(_ term: String) {
        guard builtIns[term] == nil else { return }
        var updated = words
        updated.removeValue(forKey: term)
        persist(updated)
    }

    private func persist(_ updated: [String: Word]) {
        let custom = updated.filter { name, word in
            word.usage != .readAloud || builtIns[name] != word.reading
        }
        defaults.set(custom.mapValues { ["reading": $0.reading, "usage": $0.usage.rawValue] },
                     forKey: "speechDictionary")
        defaults.removeObject(forKey: "readingPronunciations")
        dictation = Self.replacements(for: updated)
        words = updated
    }
}

struct DictationReplacements {
    private let replacements: [String: String]

    init(_ readings: [String: String]) {
        replacements = Dictionary(readings.map { (Self.key($0.value), $0.key) },
                                  uniquingKeysWith: { first, _ in first })
    }

    func word(for reading: String) -> String? {
        replacements[Self.key(reading)]
    }

    private static func key(_ reading: String) -> String {
        let folded = reading.folding(options: [.widthInsensitive, .caseInsensitive], locale: nil)
        return folded.applyingTransform(.hiraganaToKatakana, reverse: false) ?? folded
    }

    func apply(to text: String) -> String {
        guard !text.isEmpty, let longest = replacements.keys.map(\.count).max() else { return text }
        // A name can span several Japanese tokens. Never replace part of a token or infer a reading from kanji.
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.setLanguage(.japanese)
        tokenizer.string = text
        var boundaries: Set<String.Index> = [text.startIndex, text.endIndex]
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            boundaries.insert(range.lowerBound)
            boundaries.insert(range.upperBound)
            return true
        }
        // NLTokenizer can split "name_1" at the underscore or before a digit.
        func isIdentifier(_ character: Character) -> Bool {
            character.isASCII && (character.isLetter || character.isNumber || character == "_")
        }
        let positions = boundaries.filter { index in
            index == text.startIndex || index == text.endIndex ||
            !isIdentifier(text[index]) || !isIdentifier(text[text.index(before: index)])
        }.sorted()
        let parts = zip(positions, positions.dropFirst()).map { Self.key(String(text[$0..<$1])) }
        var result = ""
        var i = 0
        while i < parts.count {
            var candidate = ""
            var next = i + 1
            var replacement: String?
            for j in i..<parts.count {
                candidate += parts[j]
                if candidate.count > longest { break }
                if let match = replacements[candidate] {
                    replacement = match
                    next = j + 1
                }
            }
            result += replacement ?? String(text[positions[i]..<positions[next]])
            i = next
        }
        return result
    }
}

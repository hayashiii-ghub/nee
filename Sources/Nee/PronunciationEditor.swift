import SwiftUI

struct DictionarySettings: View {
    private struct Selection: Identifiable {
        let id: String?
    }

    @ObservedObject var dictionary: SpeechDictionary
    @State private var editing: Selection?

    var body: some View {
        let terms = dictionary.customTerms
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("My words").font(SettingsStyle.action).foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { editing = Selection(id: nil) } label: { Label("Add word", systemImage: "plus") }
                    .buttonStyle(SettingsActionButton(primary: true))
            }
            .padding(.leading, 13).padding(.trailing, 8)
            if terms.isEmpty {
                SettingsNote("Add a word for dictation, reading aloud, or both.")
            } else {
                PreferenceGroup { wordRows(terms.sorted()) }
            }
        }
        .sheet(item: $editing) { selection in
            PronunciationEditor(dictionary: dictionary, original: selection.id)
        }

        if !dictionary.builtIns.isEmpty {
            PreferenceGroup("Built-in voice names") {
                wordRows(dictionary.builtIns.keys.sorted())
            }
        }
        SettingsNote("Dictation matches both hiragana and katakana. Your words stay on this Mac.")
    }

    private func wordRows(_ terms: [String]) -> some View {
        ForEach(terms, id: \.self) { term in
            if let word = dictionary.words[term] {
                Button { editing = Selection(id: term) } label: {
                    PreferenceRow(term, detail: word.reading, compact: true) {
                        HStack(spacing: 10) {
                            Text(word.usage.title).font(SettingsStyle.note).foregroundStyle(.secondary)
                            Image(systemName: "pencil").foregroundStyle(.tint)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Edit \(term)")
            }
        }
    }
}

struct PronunciationEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var dictionary: SpeechDictionary
    private let original: String?
    @State private var term: String
    @State private var reading: String
    @State private var usage: SpeechDictionary.Usage
    @State private var confirmRemoval = false

    init(dictionary: SpeechDictionary, original: String?) {
        self.dictionary = dictionary
        self.original = original
        let word = original.flatMap { dictionary.words[$0] }
        _term = State(initialValue: original ?? "")
        _reading = State(initialValue: word?.reading ?? "")
        _usage = State(initialValue: word?.usage ?? .both)
    }

    var body: some View {
        let name = term.trimmingCharacters(in: .whitespacesAndNewlines)
        let word = SpeechDictionary.Word(reading: reading.trimmingCharacters(in: .whitespacesAndNewlines), usage: usage)
        let builtIn = original.flatMap { dictionary.builtIns[$0] }
        let conflict = dictionary.conflict(term: name, word: word, replacing: original)

        VStack(alignment: .leading, spacing: 16) {
            Text(original == nil ? "Add word" : "Edit word").font(SettingsStyle.title)
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow {
                    Text("Word")
                    TextField("e.g. 音羽", text: $term)
                        .accessibilityLabel("Word").disabled(builtIn != nil)
                }
                GridRow {
                    Text("Reading")
                    TextField("e.g. おとわ", text: $reading).accessibilityLabel("Reading")
                }
                GridRow {
                    Text("Use for")
                    Picker("Use for", selection: $usage) {
                        ForEach(SpeechDictionary.Usage.allCases, id: \.self) { option in
                            Text(option.title).tag(option)
                        }
                    }.labelsHidden().pickerStyle(.segmented)
                }
            }
            .textFieldStyle(.roundedBorder)
            Group {
                if let conflict {
                    Text(conflict).foregroundStyle(.orange).lineLimit(2)
                } else if name.isEmpty || word.reading.isEmpty {
                    Text("Enter the written word and how to say it.").foregroundStyle(.secondary)
                } else {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                        if usage != .readAloud { example("Dictation", from: word.reading, to: name) }
                        if usage != .dictation { example("Read aloud", from: name, to: word.reading) }
                    }
                }
            }
            .font(SettingsStyle.note)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            HStack(spacing: 10) {
                if let builtIn {
                    Button("Reset") {
                        reading = builtIn
                        usage = .readAloud
                    }.disabled(reading == builtIn && usage == .readAloud)
                } else if let original {
                    Button("Remove", role: .destructive) { confirmRemoval = true }
                        .confirmationDialog("Remove “\(original)”?", isPresented: $confirmRemoval, titleVisibility: .visible) {
                            Button("Remove", role: .destructive) {
                                dictionary.remove(original)
                                dismiss()
                            }
                        }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    if dictionary.save(term: name, word: word, replacing: original) { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty || word.reading.isEmpty || conflict != nil)
            }
        }
        .padding(22).frame(width: 406).background(.background)
    }

    private func example(_ title: String, from: String, to: String) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(from)
            Image(systemName: "arrow.right").foregroundStyle(.secondary)
            Text(to).fontWeight(.medium)
        }.lineLimit(1)
    }
}

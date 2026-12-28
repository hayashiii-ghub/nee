import AppKit
import SwiftUI

struct DictionaryEdit: Hashable {
    let original: String?
    var title: String { original == nil ? "Add Word" : "Edit Word" }
}

struct DictionarySettings: View {
    @ObservedObject var dictionary: SpeechDictionary
    @Binding var editing: DictionaryEdit?

    var body: some View {
        let terms = dictionary.customTerms
        if !terms.isEmpty {
            PreferenceGroup("My words") { wordRows(terms.sorted()) }
        }
        SettingsAddButton(title: "Add Word…") { editing = DictionaryEdit(original: nil) }
            .disabled(editing != nil)

        if !dictionary.builtIns.isEmpty {
            PreferenceGroup("Voice names") {
                wordRows(dictionary.builtIns.keys.sorted())
            }
        }
    }

    private func wordRows(_ terms: [String]) -> some View {
        ForEach(terms, id: \.self) { term in
            if let word = dictionary.words[term] {
                let voice = dictionary.builtIns[term] != nil
                let active = editing?.original == term
                Button { editing = DictionaryEdit(original: term) } label: {
                    HStack(spacing: 10) {
                        if voice {
                            Text(term).frame(width: 46, alignment: .leading)
                            Text(word.reading).font(SettingsStyle.body).foregroundStyle(.secondary)
                        } else {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(term)
                                Text(word.reading).font(SettingsStyle.note).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                        if active {
                            Text("Editing").font(SettingsStyle.note).foregroundStyle(.tint).fixedSize()
                        } else if !voice || word.usage != .readAloud {
                            Text(word.usage.title).font(SettingsStyle.note).foregroundStyle(.secondary).fixedSize()
                        }
                        SettingsEditIndicator()
                    }
                    .lineLimit(1)
                    .padding(.horizontal, 13).padding(.vertical, 3)
                    .frame(minHeight: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SettingsRowStyle())
                .disabled(editing != nil)
                .opacity(editing != nil && !active ? 0.5 : 1)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityLabel("Edit \(term)")
                .accessibilityValue("\(word.reading), \(word.usage.title)")
                .help("\(term) · \(word.reading) · \(word.usage.title)")
            }
        }
    }
}

// SwiftUI's segmented picker keeps its intrinsic width even in a wider frame.
private struct WordUsagePicker: NSViewRepresentable {
    typealias Usage = SpeechDictionary.Usage
    @Binding var selection: Usage

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(labels: Usage.allCases.map(\.title), trackingMode: .selectOne,
                                         target: context.coordinator, action: #selector(Coordinator.selectUsage(_:)))
        control.segmentDistribution = .fillEqually
        control.setAccessibilityLabel("Use for")
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.selection = $selection
        control.isEnabled = context.environment.isEnabled
        if let index = Usage.allCases.firstIndex(of: selection), control.selectedSegment != index {
            control.selectedSegment = index
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
        let size = nsView.intrinsicContentSize
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    @MainActor final class Coordinator: NSObject {
        var selection: Binding<Usage>?

        @objc func selectUsage(_ control: NSSegmentedControl) {
            let choices = Usage.allCases
            guard choices.indices.contains(control.selectedSegment) else { return }
            selection?.wrappedValue = choices[control.selectedSegment]
        }
    }
}

struct PronunciationEditor: View {
    private enum Field { case term, reading }
    @FocusState private var focused: Field?
    @ObservedObject var dictionary: SpeechDictionary
    private let original: String?
    private let close: () -> Void
    @State private var term: String
    @State private var reading: String
    @State private var usage: SpeechDictionary.Usage
    @State private var confirmRemoval = false
    @State private var editMonitor: Any?

    init(dictionary: SpeechDictionary, original: String?, close: @escaping () -> Void) {
        self.dictionary = dictionary
        self.original = original
        self.close = close
        let word = original.flatMap { dictionary.words[$0] }
        _term = State(initialValue: original ?? "")
        _reading = State(initialValue: word?.reading ?? "")
        _usage = State(initialValue: word?.usage ?? .both)
    }

    private var draft: (String, SpeechDictionary.Word) {
        (term.trimmingCharacters(in: .whitespacesAndNewlines),
         .init(reading: reading.trimmingCharacters(in: .whitespacesAndNewlines), usage: usage))
    }

    private func save() {
        // The keyboard shortcut can retain its action while the selection changes.
        let (name, word) = draft
        if dictionary.save(term: name, word: word, replacing: original) { close() }
    }

    var body: some View {
        let (name, word) = draft
        let builtIn = original.flatMap { dictionary.builtIns[$0] }
        let conflict = dictionary.conflict(term: name, word: word, replacing: original)
        let valid = !name.isEmpty && !word.reading.isEmpty && conflict == nil

        VStack(alignment: .leading, spacing: 12) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 14) {
                GridRow {
                    Text("Word")
                    if builtIn != nil {
                        Text(term).textSelection(.enabled)
                    } else {
                        TextField("e.g. 音羽", text: $term)
                            .accessibilityLabel("Word").focused($focused, equals: .term)
                            .onSubmit { focused = .reading }
                    }
                }
                GridRow {
                    Text("Reading")
                    TextField("e.g. おとわ", text: $reading).accessibilityLabel("Reading")
                        .focused($focused, equals: .reading)
                        .onSubmit(save)
                        .help("Dictation matches both hiragana and katakana.")
                }
            }
            .textFieldStyle(.roundedBorder)
            .padding(.top, 16)
            Text("Use for")
            WordUsagePicker(selection: $usage)
            Group {
                if let conflict {
                    Text(conflict).foregroundStyle(.orange).lineLimit(2)
                } else if !name.isEmpty && !word.reading.isEmpty {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                        if usage != .readAloud { example("Dictation", from: word.reading, to: name) }
                        if usage != .dictation { example("Read aloud", from: name, to: word.reading) }
                    }
                }
            }
            .font(SettingsStyle.note)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            Spacer(minLength: 0)
            SettingsEditorActions(canSave: valid, cancel: close, save: save) {
                if let builtIn {
                    Button("Reset") {
                        reading = builtIn
                        usage = .readAloud
                    }.disabled(reading == builtIn && usage == .readAloud)
                } else if let original {
                    Button("Remove…") { confirmRemoval = true }
                        .confirmationDialog("Remove “\(original)”?", isPresented: $confirmRemoval, titleVisibility: .visible) {
                            Button("Remove", role: .destructive) {
                                dictionary.remove(original)
                                close()
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("This removes the word and its reading from your dictionary.")
                        }
                }
            }
        }
        .padding(.horizontal, PanelLayout.horizontalInset)
        .containerRelativeFrame(.vertical) { height, _ in max(290, height - 16) }
        .task {
            await Task.yield()
            if !Task.isCancelled { focused = builtIn == nil ? .term : .reading }
        }
        .onChange(of: focused != nil) {
            stopEditingShortcuts()
            if focused != nil {
                editMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: Self.handleEditingShortcut)
            }
        }
        .onDisappear(perform: stopEditingShortcuts)
    }

    private func stopEditingShortcuts() {
        if let editMonitor { NSEvent.removeMonitor(editMonitor) }
        editMonitor = nil
    }

    // The menu bar app has no Edit menu to forward shortcuts to the field editor.
    private static func handleEditingShortcut(_ event: NSEvent) -> NSEvent? {
        guard let window = event.window ?? NSApp.keyWindow, window.isKeyWindow,
              let editor = window.firstResponder as? NSTextView, editor.isEditable else { return event }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])
        let key = event.charactersIgnoringModifiers?.lowercased()
        if modifiers == [.command, .shift], key == "z" {
            editor.undoManager?.redo()
            return nil
        }
        guard modifiers == .command else { return event }
        switch key {
        case "a": editor.selectAll(nil)
        case "x": editor.cut(nil)
        case "c": editor.copy(nil)
        case "v": editor.pasteAsPlainText(nil)
        case "z": editor.undoManager?.undo()
        default: return event
        }
        return nil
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

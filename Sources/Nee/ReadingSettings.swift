import AVFoundation
import SwiftUI

@MainActor
struct ReadingSettings: View {
    @ObservedObject var reader: ReadAloud
    @ObservedObject var download: ModelDownload
    let shortcut: ShortcutBinding
    let status: DictationStatus

    private var dictating: Bool { status.phase == .recording || status.phase == .transcribing }
    private var readingText: Bool { reader.isReading && reader.previewVoice == nil }

    var body: some View {
        if !reader.chibiVoices.isEmpty {
            PreferenceGroup("Voice") {
                ForEach(reader.chibiVoices, id: \.id) { voice in
                    builtInRow(voice)
                }
            }
            .disabled(readingText)
        }
        PreferenceGroup {
            if reader.chibiVoices.isEmpty { voicePicker }
            PreferenceRow("Speed") {
                let speed = reader.rate / AVSpeechUtteranceDefaultSpeechRate
                let value = speed.formatted(.number.precision(.fractionLength(1...2))) + "×"
                slider("Reading speed", value: $reader.rate, range: 0.35...0.65, display: value)
            }
            PreferenceRow("Volume") {
                slider("Reading volume", value: $reader.volume, range: 0...1,
                       display: reader.volume.formatted(.percent.precision(.fractionLength(0))))
            }
        }
        .disabled(reader.isReading)
        .onAppear { reader.refreshVoices() }
        if reader.chibiVoices.isEmpty && reader.irodoriVoices.isEmpty {
            PreferenceGroup { ModelDownloadRow(download: download) }
        }
        if readingText {
            PreferenceGroup {
                PreferenceRow(reader.isPaused ? "Paused" : "Reading aloud") {
                    HStack(spacing: 16) {
                        Button {
                            if reader.isPaused { reader.resume() } else { reader.pause() }
                        } label: {
                            Label(reader.isPaused ? "Resume" : "Pause", systemImage: reader.isPaused ? "play.fill" : "pause.fill")
                        }
                        Button(action: reader.stop) { Label("Stop", systemImage: "stop.fill") }
                    }
                    .buttonStyle(.link)
                }
            }
        } else if reader.chibiVoices.isEmpty {
            PreferenceGroup {
                PreferenceRow("Try this voice") {
                    Button { reader.preview() } label: { Label("Preview", systemImage: "play.fill") }
                        .buttonStyle(.link).disabled(dictating)
                }
            }
        }
        if status.canPaste && !readingText {
            SettingsNote("Press \(shortcut.displayString) to read selected text or stop.")
        } else if !status.canPaste {
            PreferenceRow("Read selected text", detail: "Allow Accessibility to use \(shortcut.displayString).") {
                Button("Open Settings…", action: Paster.openPermissionSettings).buttonStyle(.link)
            }
        }
    }

    private func builtInRow(_ voice: ChibiVoice) -> some View {
        let selected = reader.chibiVoice == voice
        let playing = reader.previewVoice == voice
        let action = playing ? "Stop preview" : "Preview \(voice.label)"
        return HStack(spacing: 6) {
            Button {
                reader.voiceID = voice.id
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.tint).opacity(selected ? 1 : 0).accessibilityHidden(true)
                    Text(voice.label).fontWeight(selected ? .semibold : .medium)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 32).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            Button {
                if playing { reader.stop() } else { reader.preview(voice) }
            } label: {
                Image(systemName: playing ? "stop.fill" : "play.fill").foregroundStyle(.tint)
            }
            .buttonStyle(ClipIconButton(size: 30, iconSize: 12))
            .accessibilityLabel(action).help(action)
            .disabled(dictating)
        }
        .padding(.leading, 13).padding(.trailing, 9)
    }

    private func slider(_ title: String, value: Binding<Float>, range: ClosedRange<Float>, display: String) -> some View {
        HStack(spacing: 12) {
            Text(display).font(SettingsStyle.note.monospacedDigit()).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Slider(value: value, in: range).frame(width: 148).accessibilityLabel(title).accessibilityValue(display)
        }
    }

    private var voicePicker: some View {
        PreferenceRow("Voice", detail: voiceDetail) {
            Menu {
                voiceChoice("Automatic", id: "")
                Divider()
                if !reader.irodoriVoices.isEmpty {
                    ForEach(reader.irodoriVoices, id: \.id) { voice in
                        voiceChoice(voice.label, id: voice.id)
                    }
                    Divider()
                }
                ForEach(languages, id: \.self) { language in
                    Menu(Locale(identifier: "en").localizedString(forIdentifier: language) ?? language) {
                        ForEach(reader.voices.filter { $0.language == language }, id: \.identifier) { voice in
                            voiceChoice(voice.name, id: voice.identifier)
                        }
                    }
                }
            } label: {
                Text(reader.voiceName).lineLimit(1).truncationMode(.tail)
            }
            .frame(maxWidth: 174, alignment: .trailing)
            .accessibilityLabel("Reading voice")
        }
    }

    private var voiceDetail: String? {
        if reader.irodoriVoice != nil { return "Japanese" }
        return download.installed && !reader.irodoriVoices.isEmpty ? "Irodori available" : nil
    }

    private var languages: [String] {
        let preferred = AVSpeechSynthesisVoice.currentLanguageCode()
        return Set(reader.voices.map(\.language)).sorted {
            ($0 != preferred && $0 != "ja-JP" ? 1 : 0, $0) < ($1 != preferred && $1 != "ja-JP" ? 1 : 0, $1)
        }
    }

    private func voiceChoice(_ title: String, id: String) -> some View {
        Button { reader.voiceID = id } label: {
            if reader.selectedVoiceID == id {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }
}

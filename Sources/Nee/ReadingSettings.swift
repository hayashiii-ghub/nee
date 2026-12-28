import AVFoundation
import SwiftUI

@MainActor
struct ReadingSettings: View {
    @ObservedObject var reader: ReadAloud
    let shortcut: ShortcutBinding
    let status: DictationStatus

    private var dictating: Bool { status.phase == .recording || status.phase == .transcribing }
    private var readingText: Bool { reader.isReading && reader.previewVoice == nil }

    var body: some View {
        if !reader.chibiVoices.isEmpty {
            GlassEffectContainer(spacing: 2) {
                PreferenceGroup {
                    ForEach(reader.chibiVoices, id: \.id) { voice in
                        builtInRow(voice)
                    }
                }
            }
            .disabled(readingText)
        }
        GlassEffectContainer(spacing: 2) {
            PreferenceGroup {
                if reader.chibiVoices.isEmpty { voicePicker }
                PreferenceRow("Speed") {
                    let speed = reader.rate / AVSpeechUtteranceDefaultSpeechRate
                    let value = speed.formatted(.number.precision(.fractionLength(1...2))) + "×"
                    ReadingSlider(title: "Reading speed", value: $reader.rate, range: ReadAloud.rateRange, display: value)
                }
                PreferenceRow("Volume") {
                    ReadingSlider(title: "Reading volume", value: $reader.volume, range: reader.volumeRange,
                                  display: reader.volume.formatted(.percent.precision(.fractionLength(0))))
                }
            }
        }
        .disabled(reader.isReading)
        .onAppear { reader.refreshVoices() }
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
                    .buttonStyle(SettingsLinkStyle())
                }
            }
        } else if reader.chibiVoices.isEmpty {
            PreferenceGroup {
                PreferenceRow("Try this voice") {
                    Button { reader.preview() } label: { Label("Preview", systemImage: "play.fill") }
                        .buttonStyle(SettingsLinkStyle()).disabled(dictating)
                }
            }
        }
        if !status.canPaste {
            PreferenceRow("Read selected text", detail: "Allow Accessibility to use \(shortcut.displayString).") {
                Button("Open Settings…", action: Paster.openPermissionSettings).buttonStyle(SettingsLinkStyle())
            }
        }
    }

    private func builtInRow(_ voice: ChibiVoice) -> some View {
        let selected = reader.chibiVoice == voice
        let playing = reader.previewVoice == voice
        let action = playing ? "Stop preview" : "Preview \(voice.label)"
        return HStack(spacing: 0) {
            SettingsOption(title: voice.label, selected: selected) {
                reader.voiceID = voice.id
            }
            Button {
                if playing { reader.stop() } else { reader.preview(voice) }
            } label: {
                Image(systemName: playing ? "stop.fill" : "play.fill")
                    .font(.system(size: 12, weight: .semibold)).offset(x: playing ? 0 : 1)
                    .foregroundStyle(.tint)
            }
            .buttonStyle(PanelToolbarButton())
            .accessibilityLabel(action).help(action)
            .disabled(dictating)
        }
        .padding(.trailing, 9)
    }

    private var voicePicker: some View {
        PreferenceRow("Voice") {
            Menu {
                voiceChoice("Automatic", id: "")
                Divider()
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

private struct ReadingSlider: View {
    let title: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let display: String
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var editing = false

    var body: some View {
        let nativeThumb = reduceTransparency || contrast == .increased || !enabled
        let progress = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
        HStack(spacing: 12) {
            Text(display).font(SettingsStyle.note.monospacedDigit()).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Slider(value: $value, in: range, onEditingChanged: { editing = $0 })
                .frame(width: 148, height: 26)
                .sliderThumbVisibility(nativeThumb ? .visible : .hidden)
                .overlay {
                    // Keep dragging, keyboard adjustments and VoiceOver on the system slider.
                    if !nativeThumb {
                        GeometryReader { track in
                            let width: CGFloat = 24
                            Capsule().strokeBorder(.primary.opacity(0.18), lineWidth: 0.75)
                                .frame(width: width, height: 18)
                                .glassEffect(.regular, in: .capsule)
                                .scaleEffect(editing && !reduceMotion ? 1.12 : 1)
                                .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: editing)
                                .position(x: width / 2 + progress * (track.size.width - width), y: track.size.height / 2)
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(title).accessibilityValue(display)
        }
    }
}

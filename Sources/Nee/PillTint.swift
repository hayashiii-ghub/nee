import Combine
import SwiftUI

enum PillTint {
    static let storageKey = "pillTintRGB"
    static let customKey = "customPillTintRGB"

    static func color(_ value: Int) -> Color {
        guard (0...0xFFFFFF).contains(value) else { return .accentColor }
        return Color(.sRGB, red: Double(value >> 16) / 255,
                     green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }

    static func rgb(_ color: Color) -> Int? {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func byte(_ component: CGFloat) -> Int { Int((min(1, max(0, component)) * 255).rounded()) }
        return byte(rgb.redComponent) << 16 | byte(rgb.greenComponent) << 8 | byte(rgb.blueComponent)
    }

    static func isDark(_ value: Int) -> Bool {
        guard (0...0xFFFFFF).contains(value) else { return false }
        let red = (value >> 16) & 255, green = (value >> 8) & 255, blue = value & 255
        return (red * 299 + green * 587 + blue * 114) / 1000 < 75
    }

    static func mouthColor(_ value: Int) -> Color {
        if value == PillSwatch.rose.value { return color(0x401320) }
        return color(value).mix(with: isDark(value) ? .white : .black, by: 0.55)
    }

    static func surface(_ value: Int) -> LinearGradient {
        let base = color(value)
        let rose = value == PillSwatch.rose.value
        let top = rose ? color(0xEB9097) : base.mix(with: .white, by: 0.26)
        let bottom = rose ? color(0x923C51) : base.mix(with: .black, by: 0.15)
        return LinearGradient(colors: [top.opacity(0.9), base.opacity(0.88), bottom.opacity(0.94)],
                              startPoint: .top, endPoint: .bottom)
    }

    static let rim = LinearGradient(
        stops: [.init(color: .white.opacity(0.64), location: 0),
                .init(color: .white.opacity(0.12), location: 0.4),
                .init(color: .white.opacity(0.22), location: 1)],
        startPoint: .top, endPoint: .bottom
    )

    static let mouthEdge = LinearGradient(colors: [.black.opacity(0.27), .clear, .white.opacity(0.46)],
                                          startPoint: .top, endPoint: .bottom)
}

enum PillSwatch: String, CaseIterable {
    case blush = "Blush"
    case rosePink = "Rose pink"
    case rose = "Natural rose"
    case mauve = "Mauve"
    case violet = "Violet"

    var value: Int {
        switch self {
        case .blush: 0xFFB3CC
        case .rosePink: 0xD48596
        case .rose: 0xA95660
        case .mauve: 0xA66CA7
        case .violet: 0xA281EE
        }
    }
}

struct PillColorSettings: View {
    @ObservedObject var reader: ReadAloud
    let dictating: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 6) {
            Button {
                if reader.previewVoice != nil { reader.stop() } else { reader.preview() }
            } label: {
                PillColorPreview(hovering: hovering || reader.previewVoice != nil, reduceMotion: reduceMotion)
                    .scaleEffect(1.6).frame(width: 114, height: 46)
            }
            .buttonStyle(.plain)
            .disabled(dictating || (reader.isReading && reader.previewVoice == nil))
            .onHover { hovering = $0 }
            .accessibilityLabel(reader.previewVoice == nil ? "Preview \(reader.voiceName)" : "Stop preview")
            .help(reader.previewVoice == nil ? "Preview \(reader.voiceName)" : "Stop preview")
            PillTintControl().accessibilityLabel("Pill color")
        }
        .frame(maxWidth: .infinity)
    }
}

struct PillColorPreview: View {
    let hovering: Bool
    let reduceMotion: Bool
    @StateObject private var sample = PillModel()

    var body: some View {
        let size = hovering ? Pill.expandedSize : Pill.restingSize
        PillView(model: sample)
            .frame(width: size.width + 2 * Pill.margin, height: size.height + 2 * Pill.margin)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: hovering)
            .frame(width: Pill.expandedSize.width + 2 * Pill.margin, height: Pill.expandedSize.height + 2 * Pill.margin)
            .contentShape(Rectangle())
            .onChange(of: hovering, initial: true) { _, over in sample.phase = over ? .reading : .idle }
            .task(id: hovering && !reduceMotion) {
                guard hovering && !reduceMotion else { sample.level = 0; return }
                // Use a synthetic envelope so a preview never touches the microphone or live pill.
                let levels: [Float] = [0.18, 0.82, 0.24, 0.07, 0.67, 0.95, 0.12, 0.03, 0.01]
                while !Task.isCancelled {
                    for level in levels {
                        sample.push(level: level)
                        do { try await Task.sleep(for: .milliseconds(105)) } catch { return }
                    }
                }
            }
            .accessibilityLabel("Pill color preview")
    }
}

struct PillTintControl: View {
    @AppStorage(PillTint.storageKey) private var tint = PillSwatch.rose.value
    @AppStorage(PillTint.customKey) private var custom = -1
    @StateObject private var picker = PillColorPicker()

    var body: some View {
        HStack(spacing: 6) {
            ForEach(PillSwatch.allCases, id: \.self) { swatch in
                swatchButton(value: swatch.value, title: swatch.rawValue)
            }
            Divider().frame(height: 18)
            if custom >= 0, !PillSwatch.allCases.contains(where: { $0.value == custom }) {
                swatchButton(value: custom, title: "Custom color")
            }
            Button {
                picker.open(custom >= 0 ? custom : tint) { [custom = $custom, tint = $tint] value in
                    custom.wrappedValue = value
                    tint.wrappedValue = value
                }
            } label: {
                Image(systemName: "paintpalette").font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.tint)
            }
            .buttonStyle(PanelToolbarButton())
            .accessibilityLabel("Choose a custom color")
            .help("Choose a custom color")
        }
        .onDisappear { picker.close() }
    }

    private func swatchButton(value: Int, title: String) -> some View {
        let selected = tint == value
        return Button {
            picker.close()
            tint = value
        } label: {
            Circle()
                .fill(PillTint.color(value))
                .overlay {
                    Circle().strokeBorder(.black.opacity(0.16), lineWidth: 0.75)
                }
                .frame(width: 20, height: 20)
                .frame(width: 24, height: 28)
                .overlay {
                    if selected {
                        Circle().strokeBorder(.primary.opacity(0.8), lineWidth: 1.5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

@MainActor
private final class PillColorPicker: NSObject, ObservableObject {
    // Let the color well own the panel connection without replacing the shared panel's target.
    private let well = NSColorWell()
    private var onChange: ((Int) -> Void)?
    private var windowClose: AnyCancellable?

    func open(_ value: Int, onChange: @escaping (Int) -> Void) {
        if well.isActive && NSColorPanel.shared.isVisible { close(); return }
        // A standalone settings window keeps its hosting view after the window closes.
        if let window = NSApp.currentEvent?.window ?? NSApp.keyWindow {
            windowClose = NotificationCenter.default.publisher(for: NSWindow.willCloseNotification, object: window)
                .sink { [weak self] _ in self?.close() }
        }
        well.supportsAlpha = false
        well.color = NSColor(PillTint.color(value))
        well.target = self
        well.action = #selector(changed)
        self.onChange = onChange
        well.activate(true)
        NSColorPanel.shared.orderFront(nil)
    }

    func close() {
        windowClose = nil
        onChange = nil
        if well.isActive {
            well.deactivate()
            NSColorPanel.shared.orderOut(nil)
        }
    }

    @objc private func changed() {
        if let value = PillTint.rgb(Color(nsColor: well.color)) { onChange?(value) }
    }
}

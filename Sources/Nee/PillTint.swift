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
        if value == PillSwatch.rose.value { return color(0x492029) }
        return color(value).mix(with: isDark(value) ? .white : .black, by: 0.55)
    }

    static func surface(_ value: Int) -> LinearGradient {
        let base = color(value)
        let rose = value == PillSwatch.rose.value
        let top = rose ? color(0xC77781) : base.mix(with: .white, by: 0.2)
        let bottom = rose ? color(0x974453) : base.mix(with: .black, by: 0.12)
        return LinearGradient(colors: [top.opacity(0.85), base.opacity(0.86), bottom.opacity(0.9)],
                              startPoint: .top, endPoint: .bottom)
    }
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

struct PillTintControl: View {
    @AppStorage(PillTint.storageKey) private var tint = PillSwatch.rose.value

    @AppStorage(PillTint.customKey) private var custom = -1

    var body: some View {
        HStack(spacing: 6) {
            ForEach(PillSwatch.allCases, id: \.self) { swatch in
                swatchButton(value: swatch.value, title: swatch.rawValue)
            }
            Divider().frame(height: 18)
            if custom >= 0, !PillSwatch.allCases.contains(where: { $0.value == custom }) {
                swatchButton(value: custom, title: "Custom color")
            }
            ColorPicker("Choose a custom color", selection: Binding(
                get: { PillTint.color(custom >= 0 ? custom : tint) },
                set: { color in
                    guard let value = PillTint.rgb(color) else { return }
                    custom = value
                    tint = value
                }
            ), supportsOpacity: false)
            .labelsHidden()
            .help("Choose a custom color")
        }
    }

    private func swatchButton(value: Int, title: String) -> some View {
        let selected = tint == value
        return Button {
            tint = value
        } label: {
            Circle()
                .fill(PillTint.color(value))
                .overlay {
                    Circle().strokeBorder(.black.opacity(0.16), lineWidth: 0.75)
                }
                .frame(width: 20, height: 20)
                .frame(width: 26, height: 28)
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

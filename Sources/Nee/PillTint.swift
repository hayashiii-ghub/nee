import SwiftUI

enum PillTint {
    static let storageKey = "pillTintRGB"
    static let customKey = "customPillTintRGB"
    static let silver = -4
    static let coral = -3
    static let clear = -1

    static func migratePreviousSwatch() {
        let defaults = UserDefaults.standard
        guard let value = defaults.object(forKey: storageKey) as? Int else { return }
        let custom = defaults.object(forKey: customKey) as? Int
        guard value != custom else { return }
        switch value {
        case 0xE799AA: defaults.set(PillSwatch.rosePink.value, forKey: storageKey)
        case 0xF16A9D, 0xCF7F88: defaults.set(PillSwatch.rose.value, forKey: storageKey)
        case 0xF478FE, 0xB980BB: defaults.set(PillSwatch.mauve.value, forKey: storageKey)
        default:
            if custom == nil, (0...0xFFFFFF).contains(value), !PillSwatch.allCases.contains(where: { $0.value == value }) {
                defaults.set(value, forKey: customKey)
            }
        }
    }

    static func color(_ value: Int) -> Color? {
        if value == clear { return nil }
        if value == silver { return Color(.sRGB, red: 0.68, green: 0.70, blue: 0.73) }
        if value == coral { return Color(.sRGB, red: 1, green: 0.36, blue: 0.42) }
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
        color(value)?.mix(with: isDark(value) ? .white : .black, by: 0.48) ?? .black.opacity(0.76)
    }
}

enum PillSwatch: String, CaseIterable {
    case blush = "淡いピンク"
    case rosePink = "ローズピンク"
    case rose = "ナチュラルローズ"
    case mauve = "モーヴ"
    case violet = "バイオレット"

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
                swatchButton(value: custom, title: "作った色")
            }
            ColorPicker("好きな色を作る", selection: Binding(
                get: { PillTint.color(custom >= 0 ? custom : tint) ?? .white },
                set: { color in
                    guard let value = PillTint.rgb(color) else { return }
                    custom = value
                    tint = value
                }
            ), supportsOpacity: false)
            .labelsHidden()
            .help("好きな色を作る")
        }
    }

    private func swatchButton(value: Int, title: String) -> some View {
        let selected = tint == value
        return Button {
            tint = value
        } label: {
            Circle()
                .fill(PillTint.color(value) ?? .clear)
                .overlay {
                    Circle().strokeBorder(.black.opacity(0.16), lineWidth: 0.75)
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(PillTint.isDark(value) ? .white : .black.opacity(0.8))
                    }
                }
                .frame(width: 20, height: 20)
                .frame(width: 26, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

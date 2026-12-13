import Combine
import Foundation

@MainActor
final class DictationShortcut: ObservableObject {
    @Published private(set) var binding: ShortcutBinding
    @Published private(set) var isEditing = false
    @Published private(set) var error: String?

    private let storageKey = "dictationShortcut.v2"
    private let defaults: UserDefaults
    private let onDown: () -> Void
    private let onUp: () -> Void
    private var hotKey: HotKey?

    init(defaults: UserDefaults = .standard, onDown: @escaping () -> Void, onUp: @escaping () -> Void) {
        self.defaults = defaults
        self.onDown = onDown
        self.onUp = onUp
        // An explicit choice of Option-V after the upgrade must survive the next launch.
        let current = defaults.data(forKey: storageKey)
        if let data = current ?? defaults.data(forKey: "dictationShortcut"),
           let saved = try? JSONDecoder().decode(ShortcutBinding.self, from: data),
           current != nil || saved != .previousStandard,
           saved.validationMessage == nil {
            binding = saved
        } else {
            binding = .standard
        }
    }

    func start() {
        hotKey = register(binding)
        error = hotKey == nil ? "Couldn’t register \(binding.displayString). Choose another shortcut." : nil
    }

    func beginEditing() {
        hotKey = nil
        error = nil
        isEditing = true
    }

    func cancelEditing() {
        guard isEditing else { return }
        isEditing = false
        start()
    }

    func apply(_ candidate: ShortcutBinding) {
        hotKey = nil
        isEditing = false
        if let reason = candidate.validationMessage {
            start()
            if hotKey != nil { error = reason }
            return
        }
        guard let registration = register(candidate) else {
            start()
            if hotKey != nil { error = "That shortcut is unavailable. Choose another." }
            return
        }
        hotKey = registration
        binding = candidate
        error = nil
        defaults.set(try? JSONEncoder().encode(candidate), forKey: storageKey)
    }

    private func register(_ binding: ShortcutBinding) -> HotKey? {
        guard !binding.isReserved else { return nil }
        return HotKey(keyCode: binding.keyCode, modifiers: binding.modifiers, onDown: onDown, onUp: onUp)
    }
}

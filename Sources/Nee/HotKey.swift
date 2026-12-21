import Carbon.HIToolbox
import Foundation

/// A system-wide shortcut that reports both press and release, which holding to talk needs.
final class HotKey {
    enum Action: UInt32 {
        case dictate = 1, readSelection

        var standard: ShortcutBinding { self == .dictate ? .standard : .readSelection }
        var name: String { self == .dictate ? "Dictation" : "Read selection" }
    }

    private let id: EventHotKeyID
    private var hotKeyReference: EventHotKeyRef?
    private var eventHandlerReference: EventHandlerRef?
    private let onDown: () -> Void
    private let onUp: () -> Void

    init?(action: Action, binding: ShortcutBinding, onDown: @escaping () -> Void, onUp: @escaping () -> Void) {
        id = EventHotKeyID(signature: 0x4E454548, id: action.rawValue)
        self.onDown = onDown
        self.onUp = onUp

        var eventTypes = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                let hotKey = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
                var key = EventHotKeyID()
                guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                      key.signature == hotKey.id.signature, key.id == hotKey.id.id
                else { return OSStatus(eventNotHandledErr) }
                let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
                DispatchQueue.main.async { [weak hotKey] in
                    guard let hotKey else { return }
                    if pressed { hotKey.onDown() } else { hotKey.onUp() }
                }
                return noErr
            },
            eventTypes.count,
            &eventTypes,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerReference
        )
        guard handlerStatus == noErr else { return nil }

        let registrationStatus = RegisterEventHotKey(
            binding.keyCode,
            binding.modifiers,
            id,
            GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive),
            &hotKeyReference
        )
        guard registrationStatus == noErr else {
            invalidate()
            return nil
        }
    }

    deinit {
        invalidate()
    }

    private func invalidate() {
        if let hotKeyReference {
            UnregisterEventHotKey(hotKeyReference)
            self.hotKeyReference = nil
        }
        if let eventHandlerReference {
            RemoveEventHandler(eventHandlerReference)
            self.eventHandlerReference = nil
        }
    }
}

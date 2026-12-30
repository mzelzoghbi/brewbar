import AppKit
import Carbon.HIToolbox

/// A key with modifiers that works in every app.
struct KeyCombo: Codable, Equatable, Sendable {
    var key: UInt32
    /// Carbon modifier flags.
    var modifiers: UInt32

    init(key: Int, modifiers: Int) {
        self.key = UInt32(key)
        self.modifiers = UInt32(modifiers)
    }

    /// Nil unless the keys include Control, Option or Command, because a plain letter would stop typing everywhere.
    init?(event: NSEvent) {
        let flags = event.modifierFlags
        var modifiers = 0
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.command) { modifiers |= cmdKey }
        guard modifiers != 0 else { return nil }
        if flags.contains(.shift) { modifiers |= shiftKey }
        self.init(key: Int(event.keyCode), modifiers: modifiers)
    }

    var title: String {
        [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
            .filter { Int(modifiers) & $0.0 != 0 }.map(\.1).joined() + keyName
    }

    private static let names: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4", kVK_ANSI_5: "5",
        kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9", kVK_ANSI_0: "0",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]

    /// What the key types on the keyboard in use, so a French keyboard shows its own letters.
    private var keyName: String {
        if let name = Self.names[Int(key)] { return name }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "?" }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0, characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(key), UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &characters)
        }
        return status == noErr && length > 0 ? String(utf16CodeUnits: characters, count: length).uppercased() : "?"
    }
}

enum ShortcutAction: String, CaseIterable, Codable, Sendable {
    case open, area, window, screen

    var title: String {
        switch self {
        case .open: L("Open Brewbar")
        case .area: L("Capture area")
        case .window: L("Capture window")
        case .screen: L("Capture screen")
        }
    }

    var standard: KeyCombo {
        switch self {
        case .open: KeyCombo(key: kVK_Space, modifiers: optionKey)
        case .area: KeyCombo(key: kVK_ANSI_4, modifiers: controlKey | shiftKey)
        case .window: KeyCombo(key: kVK_ANSI_5, modifiers: controlKey | shiftKey)
        case .screen: KeyCombo(key: kVK_ANSI_3, modifiers: controlKey | shiftKey)
        }
    }
}

/// Registers shortcuts with macOS. This needs no permission, and the key never reaches the app in front.
@MainActor
final class ShortcutCenter {
    var onAction: (ShortcutAction) -> Void = { _ in }
    private var keys: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private static let signature = OSType(0x42524557) // "BREW"

    func register(_ combos: [ShortcutAction: KeyCombo]) {
        keys.forEach { UnregisterEventHotKey($0) }
        keys = []
        installHandler()
        for (index, action) in ShortcutAction.allCases.enumerated() {
            guard let combo = combos[action] else { continue }
            var reference: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: UInt32(index))
            if RegisterEventHotKey(combo.key, combo.modifiers, id, GetApplicationEventTarget(), 0, &reference) == noErr, let reference {
                keys.append(reference)
            }
        }
    }

    private func installHandler() {
        guard handler == nil else { return }
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard let context, ShortcutAction.allCases.indices.contains(Int(id.id)) else { return noErr }
            let center = Unmanaged<ShortcutCenter>.fromOpaque(context).takeUnretainedValue(), action = ShortcutAction.allCases[Int(id.id)]
            MainActor.assumeIsolated { center.onAction(action) }
            return noErr
        }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}

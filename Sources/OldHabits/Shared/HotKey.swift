import Carbon.HIToolbox

/// A keyboard shortcut that only exists while this object is alive. The system matches the keys and tells us
/// about that one shortcut, so nothing else that is typed ever reaches Old Habits.
final class HotKey {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var nextID: UInt32 = 1
    private static var listening = false
    private let number: UInt32
    private var key: EventHotKeyRef?

    /// nil when another app already owns the shortcut.
    init?(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        Self.listen()
        number = Self.nextID
        Self.nextID += 1
        let signature: OSType = 0x4F48_4142 // "OHAB"
        guard RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: signature, id: number),
                                  GetApplicationEventTarget(), 0, &key) == noErr else { return nil }
        Self.actions[number] = action
    }

    /// The key that types this letter on the keyboard layout in use. Z is where Y is on a German keyboard, and hardly
    /// a letter stays put on Dvorak. Layouts without Latin letters answer with the last one used that has them.
    /// Some layouts move their letters while Cmd is held, so the modifier counts. With Ctrl no key types a letter.
    static func code(for letter: Character, modifier: Int) -> Int? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        let held = modifier == cmdKey ? UInt32(cmdKey >> 8) : 0
        return layout.withUnsafeBytes { bytes in
            guard let keys = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            return (0..<128).first { code in
                var dead: UInt32 = 0, length = 0, typed = [UniChar](repeating: 0, count: 4)
                UCKeyTranslate(keys, UInt16(code), UInt16(kUCKeyActionDown), held, UInt32(LMGetKbdType()),
                               OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, typed.count, &length, &typed)
                return String(utf16CodeUnits: typed, count: length) == String(letter)
            }
        }
    }

    deinit {
        key.map { _ = UnregisterEventHotKey($0) }
        Self.actions[number] = nil
    }

    private static func listen() {
        guard !listening else { return }
        listening = true
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            HotKey.actions[id.id]?()
            return noErr
        }, 1, &kind, nil, nil)
    }
}

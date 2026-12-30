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

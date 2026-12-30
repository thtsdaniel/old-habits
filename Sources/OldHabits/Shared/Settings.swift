import Foundation

/// What the person chose, kept in the app's own preferences.
final class Settings {
    private let store: UserDefaults
    init(store: UserDefaults) { self.store = store }

    func isOn(_ habit: Habit) -> Bool { store.object(forKey: habit.id + ".on") as? Bool ?? true }
    func set(_ habit: Habit, on: Bool) { store.set(on, forKey: habit.id + ".on") }

    /// Bundle ids of apps the red button must not quit.
    var leaveAlone: Set<String> {
        get { Set(store.stringArray(forKey: "redButton.leaveAlone") ?? []) }
        set { store.set(newValue.sorted(), forKey: "redButton.leaveAlone") }
    }

    /// Cmd+X and Cmd+V for files, and not Ctrl+X and Ctrl+V.
    var cutsWithCmd: Bool {
        get { store.bool(forKey: "cutPaste.withCmd") }
        set { store.set(newValue, forKey: "cutPaste.withCmd") }
    }

    /// Whether the welcome window has been shown.
    var welcomed: Bool {
        get { store.bool(forKey: "welcomed") }
        set { store.set(newValue, forKey: "welcomed") }
    }

    /// The macOS version the red button's self-check last passed on.
    var checkedOn: String? {
        get { store.string(forKey: "redButton.checkedOn") }
        set { store.set(newValue, forKey: "redButton.checkedOn") }
    }
}

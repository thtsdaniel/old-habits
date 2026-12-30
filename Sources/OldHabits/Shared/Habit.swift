import SwiftUI

/// One Windows habit. Each lives in its own folder and is listed once, in `AppDelegate.habits`.
protocol Habit: AnyObject {
    /// Used to remember the on/off switch. Never change it once released.
    var id: String { get }
    /// How the menu and the welcome window show it.
    var look: HabitLook { get }
    /// A few words for the menu when the habit is on but cannot work.
    var problem: String? { get }
    func start()
    func stop()
    /// Extra menu items, shown while the habit is on.
    func menuItems() -> [NSMenuItem]
}

struct HabitLook {
    let title: String
    /// Small text under the title.
    let detail: String
    /// The name of an SF Symbol.
    let symbol: String
    let tint: Color
}

extension Habit {
    var problem: String? { nil }
    func menuItems() -> [NSMenuItem] { [] }
}

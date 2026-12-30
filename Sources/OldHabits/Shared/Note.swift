import SwiftUI
import HabitsCore

/// A short note over the Finder window that goes away by itself. It takes no keys and no clicks, so nobody has to wait.
enum Note {
    private static var panel: NSPanel?

    static func show(_ text: String, symbol: String, over finderWindow: CGRect?) {
        panel?.orderOut(nil)
        let content = NSHostingView(rootView: HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.accentColor)
            Text(text).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
        }.padding(.horizontal, 18).frame(maxWidth: 420).frame(height: 40).fixedSize())
        let size = content.fittingSize

        let note = NSPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        note.isOpaque = false
        note.backgroundColor = .clear
        note.hasShadow = true
        note.level = .statusBar
        note.ignoresMouseEvents = true
        note.isReleasedWhenClosed = false
        note.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let back = NSVisualEffectView.rounded()
        content.frame = CGRect(origin: .zero, size: size)
        back.addSubview(content)
        note.contentView = back
        note.setFrame(boxFrame(size: size, finderWindow: finderWindow, mainScreenHeight: NSScreen.screens.first?.frame.height ?? 0,
                               screens: NSScreen.screens.map(\.visibleFrame)), display: true)
        note.orderFrontRegardless()
        panel = note
        NSAccessibility.post(element: note, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            NSAnimationContext.runAnimationGroup { fade in
                fade.duration = 0.25
                note.animator().alphaValue = 0
            } completionHandler: {
                note.orderOut(nil)
                if panel === note { panel = nil }
            }
        }
    }
}

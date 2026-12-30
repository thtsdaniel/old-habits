import AppKit

extension NSVisualEffectView {
    /// What the address box and the notes are drawn on. Rounded with a mask and not on the layer, because the window's
    /// shadow only follows a mask.
    static func rounded() -> NSVisualEffectView {
        let back = NSVisualEffectView()
        back.material = .popover
        back.state = .active
        back.maskImage = corners
        return back
    }

    private static let corners: NSImage = {
        let radius: CGFloat = 18
        let image = NSImage(size: NSSize(width: radius * 2 + 1, height: radius * 2 + 1), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }()
}

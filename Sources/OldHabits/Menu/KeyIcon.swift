import AppKit

/// The menu bar icon: a small Ctrl key, like the app icon. Drawn as a template, so macOS colours it for light and
/// dark menu bars.
enum KeyIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 28, height: 18), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let cap = NSRect(x: 1.5, y: 3.5, width: 25, height: 13)
            fill(NSRect(x: 0, y: 0.5, width: 28, height: 17), radius: 4.5, .black.withAlphaComponent(0.4))
            context.setBlendMode(.copy)
            fill(cap, radius: 3.2, .black)

            // The letters are cut out, so the menu bar shows through them.
            let font = NSFont.systemFont(ofSize: 9.5, weight: .bold)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Ctrl", attributes: [.font: font]))
            let letters = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            context.setBlendMode(.destinationOut)
            context.textPosition = CGPoint(x: cap.midX - letters.midX, y: cap.midY - letters.midY)
            CTLineDraw(line, context)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Old Habits"
        return image
    }()

    private static func fill(_ rect: NSRect, radius: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }
}

import AppKit

/// The box itself: one text field with a hint line under it.
/// A non-activating panel, so it can take the keyboard while Finder stays the front app.
final class Box: NSPanel, NSTextFieldDelegate {
    static let hintText = "cmd    code    cursor    claude    or a path"
    var onSubmit: (String) -> Void = { _ in }
    var onCancel: () -> Void = {}
    let field = NSTextField()
    private let hint = NSTextField(labelWithString: Box.hintText)
    /// Rounds the box. Done with a mask and not on the layer, because the shadow only follows a mask.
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

    init(text: String, width: CGFloat) {
        super.init(contentRect: CGRect(x: 0, y: 0, width: width, height: 78),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        isReleasedWhenClosed = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        let back = NSVisualEffectView()
        back.material = .popover
        back.state = .active
        back.maskImage = Box.corners
        contentView = back

        let icon = NSImageView(image: NSImage(systemSymbolName: "folder.fill", accessibilityDescription: "Folder") ?? NSImage())
        icon.contentTintColor = .controlAccentColor
        icon.symbolConfiguration = .init(pointSize: 17, weight: .regular)

        field.stringValue = text
        field.placeholderString = "Type a command or a path"
        field.font = .systemFont(ofSize: 18)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.delegate = self
        field.setAccessibilityLabel("Command or path")

        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        hint.lineBreakMode = .byTruncatingTail

        for v in [icon, field, hint] { v.translatesAutoresizingMaskIntoConstraints = false; back.addSubview(v) }
        hint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: back.leadingAnchor, constant: 18),
            icon.widthAnchor.constraint(equalToConstant: 24),
            icon.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            field.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            field.trailingAnchor.constraint(equalTo: back.trailingAnchor, constant: -18),
            field.topAnchor.constraint(equalTo: back.topAnchor, constant: 15),
            hint.leadingAnchor.constraint(equalTo: field.leadingAnchor, constant: 2),
            hint.trailingAnchor.constraint(equalTo: field.trailingAnchor),
            hint.bottomAnchor.constraint(equalTo: back.bottomAnchor, constant: -13),
        ])
    }

    override var canBecomeKey: Bool { true }

    func show(problem: String) {
        hint.stringValue = problem
        hint.textColor = .systemRed
        NSAccessibility.post(element: self, notification: .announcementRequested,
                             userInfo: [.announcement: problem, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        field.selectText(nil)
    }

    func controlTextDidChange(_ note: Notification) {
        hint.stringValue = Box.hintText
        hint.textColor = .secondaryLabelColor
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): onSubmit(field.stringValue)
        case #selector(NSResponder.cancelOperation(_:)): onCancel()
        default: return false
        }
        return true
    }
}

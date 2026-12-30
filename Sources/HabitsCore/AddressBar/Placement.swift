import CoreGraphics

/// Where the box goes: centred over the top of the Finder window, where Windows has its address bar.
/// Finder counts y down from the top of the main screen, AppKit counts up from its bottom.
public func boxFrame(
    size: CGSize,
    finderWindow: CGRect?,
    mainScreenHeight: CGFloat,
    screens: [CGRect]
) -> CGRect {
    guard let main = screens.first else { return CGRect(origin: .zero, size: size) }
    guard let window = finderWindow else {
        return CGRect(x: main.midX - size.width / 2, y: main.minY + main.height * 0.7, width: size.width, height: size.height)
    }
    let flipped = CGRect(x: window.minX, y: mainScreenHeight - window.maxY, width: window.width, height: window.height)
    let overlap = { (s: CGRect) -> CGFloat in let i = s.intersection(flipped); return i.isNull ? 0 : i.width * i.height }
    let screen = screens.max { overlap($0) < overlap($1) } ?? main
    let x = min(max(flipped.midX - size.width / 2, screen.minX + 8), screen.maxX - size.width - 8)
    let y = min(max(flipped.maxY - size.height - 8, screen.minY + 8), screen.maxY - size.height - 8)
    return CGRect(x: x, y: y, width: size.width, height: size.height)
}

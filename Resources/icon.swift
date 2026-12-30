// Draws the app icon, an old beige Ctrl key. scripts/icon.sh runs this and packs the result.
import AppKit
import SwiftUI

func rgb(_ hex: UInt32) -> Color {
    Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
}
func shade(_ top: Color, _ bottom: Color) -> LinearGradient { LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom) }

/// Drawn on a 1024 point square with the usual margin around it. When `small`, the key is bigger, the letters fill
/// it and the fine edges go, because at 16 and 32 pixels they only turn to mush.
struct CtrlKey: View {
    let small: Bool

    var body: some View {
        let base = RoundedRectangle(cornerRadius: 186, style: .continuous)
        ZStack {
            base.fill(shade(rgb(0xC9BFA6), rgb(small ? 0x8F8366 : 0xA2967A)))
            if !small { base.strokeBorder(shade(rgb(0xE6DEC9), rgb(0x857A60)), lineWidth: 7) }
            cap.offset(y: small ? -36 : -46).shadow(color: rgb(0x5E543C).opacity(small ? 0 : 0.55), radius: 20, y: 18)
        }
        .frame(width: 824, height: 824)
        .compositingGroup()
        .shadow(color: .black.opacity(0.28), radius: 18, y: 12)
        .frame(width: 1024, height: 1024)
    }

    private var cap: some View {
        let top = RoundedRectangle(cornerRadius: 118, style: .continuous)
        return ZStack(alignment: small ? .center : .topLeading) {
            top.fill(shade(rgb(0xF7F2E4), rgb(0xE7DFCB)))
            if !small { top.strokeBorder(shade(.white, rgb(0xCFC5AD)), lineWidth: 8) }
            Text("Ctrl")
                .font(.system(size: small ? 330 : 236, weight: small ? .bold : .medium))
                .tracking(small ? -14 : -6)
                .foregroundStyle(rgb(small ? 0x2A271F : 0x3B372E))
                .fixedSize()
                .padding(small ? [] : [.leading], 62)
                .padding(small ? [] : [.top], 52)
        }
        .frame(width: small ? 716 : 648, height: small ? 660 : 612)
        .compositingGroup()
    }
}

@MainActor func save(_ pixels: Int, _ name: String) throws {
    let renderer = ImageRenderer(content: CtrlKey(small: pixels <= 32))
    renderer.scale = CGFloat(pixels) / 1024
    guard let picture = renderer.cgImage, let png = NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try png.write(to: URL(filePath: CommandLine.arguments[1]).appending(path: name))
}

try MainActor.assumeIsolated {
    for points in [16, 32, 128, 256, 512] {
        try save(points, "icon_\(points)x\(points).png")
        try save(points * 2, "icon_\(points)x\(points)@2x.png")
    }
}

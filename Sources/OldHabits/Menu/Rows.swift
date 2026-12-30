import SwiftUI

/// The top of the menu.
struct MenuHeader: View {
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 32, height: 32)
            Text("Old Habits").font(.system(size: 14, weight: .semibold))
            Spacer()
            Text(version).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(.leading, 12).padding(.trailing, 16).padding(.vertical, 4)
    }
}

/// One habit in the menu, with its switch. Flipping it leaves the menu open.
struct HabitRow: View {
    let look: HabitLook
    let problem: String?
    @State var on: Bool
    let flip: (Bool) -> Void

    var body: some View {
        Toggle(isOn: $on) { HabitLabel(look: look, on: on, problem: on ? problem : nil) }
            .toggleStyle(RowSwitch())
            .onChange(of: on) { flip(on) }
            .padding(.horizontal, 14).padding(.vertical, 6)
    }
}

/// A habit's picture, name and one line about it. The welcome window uses it too.
struct HabitLabel: View {
    let look: HabitLook
    var on = true
    var problem: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: look.symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .frame(width: 28, height: 28)
                .background(on ? AnyShapeStyle(look.tint.gradient) : AnyShapeStyle(.quaternary), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(look.title).font(.system(size: 13, weight: .medium))
                Text(problem ?? look.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
            }
        }
    }
}

/// Our own switch, because the system one turns grey inside a menu. The whole row can be clicked.
private struct RowSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 0)
                Capsule()
                    .fill(configuration.isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary))
                    .frame(width: 32, height: 19)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).shadow(color: .black.opacity(0.25), radius: 1, y: 0.5).padding(2)
                    }
                    .animation(.snappy(duration: 0.18), value: configuration.isOn)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

extension NSMenu {
    /// Puts a view in the menu. `title` is what VoiceOver and typing to select go by.
    func add(_ view: some View, title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let host = NSHostingView(rootView: view.frame(minWidth: 290, maxWidth: .infinity))
        host.frame.size = host.fittingSize
        host.autoresizingMask = .width
        item.view = host
        addItem(item)
    }
}

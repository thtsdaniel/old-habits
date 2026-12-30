import SwiftUI

/// Shown once, the first time Old Habits opens. Without it apps would start quitting with nothing saying why.
struct Welcome: View {
    let habits: [HabitLook]
    let asksAboutLogin: Bool
    let done: (_ startAtLogin: Bool) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("Welcome to Old Habits").font(.system(size: 22, weight: .bold)).padding(.top, 6)
            Text("These habits are back from now on.").foregroundStyle(.secondary).padding(.top, 4)

            VStack(alignment: .leading, spacing: 14) {
                ForEach(habits, id: \.title) { HabitLabel(look: $0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 14))
            .padding(.top, 20)

            HStack(spacing: 6) {
                Text("Switch any of them off from")
                Image(nsImage: KeyIcon.image)
                Text("in your menu bar.")
            }
            .font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 14)

            if asksAboutLogin {
                Text("Start Old Habits when you log in?").font(.system(size: 13, weight: .medium)).padding(.top, 24)
            }
            HStack(spacing: 10) {
                if asksAboutLogin {
                    Button { done(false) } label: { Text("Not Now").frame(maxWidth: .infinity) }
                }
                Button { done(asksAboutLogin) } label: { Text(asksAboutLogin ? "Start at Login" : "Done").frame(maxWidth: .infinity) }
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large).padding(.top, asksAboutLogin ? 10 : 24)
        }
        .padding(.horizontal, 32).padding(.top, 28).padding(.bottom, 28)
        .frame(width: 400)
    }

    /// Not an alert, so the habits already work while it is open.
    static func show(_ habits: [HabitLook]) {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Welcome to Old Habits"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        // Nothing else holds on to the window, so its own buttons do, until one of them closes it.
        window.contentView = NSHostingView(rootView: Welcome(habits: habits, asksAboutLogin: !StartAtLogin.isOn) { login in
            if login { StartAtLogin.set(true) }
            window.close()
            window.contentView = nil
        }.ignoresSafeArea())
        window.setContentSize(window.contentView!.fittingSize)
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

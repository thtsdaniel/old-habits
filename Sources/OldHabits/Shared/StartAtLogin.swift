import ServiceManagement

enum StartAtLogin {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// When macOS says no, its own settings page is the only place left to do it.
    static func set(_ on: Bool) {
        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() } catch {
            Log.write("login item: \(error)")
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}

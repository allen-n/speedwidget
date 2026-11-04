import Foundation
import ServiceManagement

/// "Open at Login" through SMAppService (the App Store way). Off until the user turns it on in the menu.
/// Only works for the .app bundle; the GitHub install uses its LaunchAgent instead.
enum LoginItem {
    static var isAvailable: Bool { Bundle.main.bundleURL.pathExtension == "app" }
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Flips the login item; returns the new state. Errors go to widget.log.
    @discardableResult
    static func toggle() -> Bool {
        do {
            if isEnabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            Log.write("open at login failed: \(error.localizedDescription)")
        }
        Log.write("open at login: \(isEnabled ? "on" : "off")")
        return isEnabled
    }
}

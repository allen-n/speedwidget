import AppKit

/// Menu bar icon + the same menu on right-click of the card: the visible controls of the app
/// (run a test, open at login, data folder, terminal command, about, quit).
final class StatusMenu: NSObject, NSMenuDelegate {
    static let cliLinkTarget = "~/.local/bin/speedwidget"

    let menu = NSMenu()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let runNow: () -> Void
    private let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")

    init(runNow: @escaping () -> Void) {
        self.runNow = runNow
        super.init()
        item.button?.image = NSImage(systemSymbolName: "gauge.with.dots.needle.67percent", accessibilityDescription: "speedwidget")
        item.button?.toolTip = "speedwidget"
        build()
        menu.delegate = self
        item.menu = menu
    }

    private func build() {
        add("Run Speed Test Now (256 KB)", #selector(runTest), key: "t")
        menu.addItem(.separator())
        if LoginItem.isAvailable { loginItem.target = self; menu.addItem(loginItem) }
        add("Show Data Folder", #selector(showData))
        add("Copy Terminal Command (CLI + API)", #selector(copyCLI))
        menu.addItem(.separator())
        add("About speedwidget", #selector(about))
        add("Quit speedwidget", #selector(quit), key: "q")
    }

    private func add(_ title: String, _ action: Selector, key: String = "") {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        menu.addItem(entry)
    }

    func menuWillOpen(_ menu: NSMenu) { loginItem.state = LoginItem.isEnabled ? .on : .off }

    @objc private func runTest() { runNow() }
    @objc private func toggleLogin() { loginItem.state = LoginItem.toggle() ? .on : .off }
    @objc private func showData() { NSWorkspace.shared.activateFileViewerSelecting([StatusFile().url]) }
    @objc private func quit() { NSApp.terminate(nil) }

    /// Puts a symlink command for the CLI on the clipboard; the app itself never writes outside its container.
    @objc private func copyCLI() {
        let exe = Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
        let command = "mkdir -p ~/.local/bin && ln -sf '\(exe)' \(Self.cliLinkTarget) && speedwidget status"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        Log.write("copied CLI command")
    }

    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(string: "Open source: github.com/franzenzenhofer/speedwidget\nNo account, no tracking. Talks only to Cloudflare (1.1.1.1, speed.cloudflare.com)."),
        ])
    }
}

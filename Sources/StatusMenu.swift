import AppKit

/// The app's UI: native menu bar summary and commands. Opening it never runs a test.
final class StatusMenu: NSObject, NSMenuDelegate {
    static let cliLinkTarget = "~/.local/bin/speedwidget"

    let menu = NSMenu()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let snapshot: () -> Snapshot
    private let runNow: () -> Void
    private let summaryItems = (0..<7).map { _ in NSMenuItem(title: "", action: nil, keyEquivalent: "") }
    private let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")

    init(snapshot: @escaping () -> Snapshot, runNow: @escaping () -> Void) {
        self.snapshot = snapshot
        self.runNow = runNow
        super.init()
        item.button?.image = NSImage(systemSymbolName: "gauge.with.dots.needle.67percent", accessibilityDescription: "speedwidget")
        item.button?.toolTip = "speedwidget"
        build()
        menu.delegate = self
        item.menu = menu
    }

    private func build() {
        for entry in summaryItems {
            entry.isEnabled = false
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        add("Run Network Quality Test (data-heavy)", #selector(runTest), key: "t")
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

    func menuWillOpen(_ menu: NSMenu) {
        loginItem.state = LoginItem.isEnabled ? .on : .off
        let s = snapshot()
        let failure = s.lastFailedTest
        let latestTest = s.testCompletedAt ?? [s.burst?.at, s.upload?.at, failure?.at].compactMap { $0 }.max()
        let download = s.burst.map { String(format: "%.1f Mbps", $0.mbps) } ?? "Not measured yet"
        let upload = s.upload.map { String(format: "%.1f Mbps", $0.mbps) } ?? "Not measured yet"
        let latency = s.idleLatencyMs.map { String(format: "%.1f ms", $0) } ?? "Not measured yet"
        let rpm = s.responsivenessRpm.map { String(format: "%.0f RPM", $0) } ?? "Not measured yet"
        let testedAt = latestTest.map { DateFormatter.localizedString(from: $0, dateStyle: .short, timeStyle: .short) }
            ?? "Not measured yet"
        var titles = ["\(s.state.text.capitalized) · \(s.info.label)", "Last download: \(download)",
                      "Last upload: \(upload)", "Idle latency: \(latency)", "Responsiveness: \(rpm)", "Last test: \(testedAt)"]
        if s.isTesting { titles.append("Testing with networkQuality…") }
        else if let failure { titles.append(failure.text) }
        for (index, entry) in summaryItems.enumerated() {
            entry.isHidden = index >= titles.count
            entry.title = index < titles.count ? titles[index] : ""
        }
    }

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
            .credits: NSAttributedString(string: "Fork: github.com/allen-n/speedwidget\nNo account or tracking. Manual tests use Apple networkQuality; background probes use an Apple endpoint."),
        ])
    }
}

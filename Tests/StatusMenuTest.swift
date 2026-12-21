import AppKit

@main enum StatusMenuTest {
    static var failures = 0
    static func check(_ ok: Bool, _ name: String) {
        print(ok ? "PASS" : "FAIL", name)
        if !ok { failures += 1 }
    }

    static func main() {
        _ = NSApplication.shared
        var snapshot = Snapshot()
        var runs = 0
        let status = StatusMenu(snapshot: { snapshot }, runNow: { runs += 1 })
        func rows() -> [String] {
            status.menuWillOpen(status.menu)
            return status.menu.items.prefix(while: { !$0.isSeparatorItem }).filter { !$0.isHidden }.map(\.title)
        }
        let empty = rows()
        for metric in ["Last download", "Last upload", "Idle latency", "Responsiveness", "Last test"] {
            check(empty.contains("\(metric): Not measured yet"), "missing \(metric) is explicit")
        }
        check(empty.contains { $0.contains("Offline") }, "offline state is visible")
        check(status.menu.items.prefix(empty.count).allSatisfy { $0.action == nil && !$0.isEnabled }, "summary rows are read-only")
        let at = Date(timeIntervalSince1970: 1_700_000_000)
        snapshot.state = .online
        snapshot.info.kind = "Wi-Fi"
        snapshot.burst = (125, at)
        snapshot.upload = (25, at)
        snapshot.idleLatencyMs = 24.5
        snapshot.responsivenessRpm = 1200
        snapshot.testCompletedAt = at
        let online = rows()
        check(online.contains("Online · Wi-Fi"), "menu reopening reads current connection")
        check(online.contains("Last download: 125.0 Mbps") && online.contains("Last upload: 25.0 Mbps"), "native rates have units")
        check(online.contains("Idle latency: 24.5 ms"), "native idle latency is labeled separately from background probes")
        check(online.contains("Responsiveness: 1200 RPM"), "native responsiveness has RPM units")
        let time = DateFormatter.localizedString(from: at, dateStyle: .short, timeStyle: .short)
        check(online.contains("Last test: \(time)"), "test time includes date")
        snapshot.isTesting = true
        check(rows().contains("Testing with networkQuality…"), "native test in-progress status is visible")
        snapshot.isTesting = false
        snapshot.lastFailedTest = (at, "networkQuality failed: timed out")
        check(rows().contains("networkQuality failed: timed out") && rows().contains("Last upload: 25.0 Mbps"), "failure retains previous measurements")
        snapshot.lastFailedTest = nil
        check(!rows().contains("networkQuality failed: timed out"), "successful retry clears failure")
        snapshot.state = .noInternet
        check(rows().contains("No Internet · Wi-Fi"), "no-internet state is visible")
        check(runs == 0, "opening the menu never triggers networkQuality")
        if let run = status.menu.items.first(where: { $0.title == "Run Network Quality Test (data-heavy)" }), let action = run.action {
            _ = NSApp.sendAction(action, to: run.target, from: run)
        }
        check(runs == 1, "manual test command works")
        check(status.menu.items.contains { $0.title == "Quit speedwidget" }, "existing commands are preserved")
        exit(failures == 0 ? 0 : 1)
    }
}

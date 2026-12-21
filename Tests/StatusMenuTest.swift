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
        check(empty.contains("Last download: Not measured yet"), "missing download is explicit")
        check(empty.contains("Last upload: Not measured yet"), "missing upload is explicit")
        check(empty.contains("Last ping: Not measured yet"), "missing ping is explicit")
        check(empty.contains("Last test: Not measured yet"), "missing test time is explicit")
        check(empty.contains { $0.contains("Offline") }, "offline state is visible")
        check(status.menu.items.prefix(empty.count).allSatisfy { $0.action == nil && !$0.isEnabled },
              "summary rows are read-only")

        let testedAt = Date(timeIntervalSince1970: 1_700_000_000)
        snapshot.state = .online
        snapshot.info.kind = "Wi-Fi"
        snapshot.pingMs = 24.8
        snapshot.burst = (48, testedAt)
        snapshot.upload = (12.5, testedAt)
        let online = rows()
        check(online.contains("Online · Wi-Fi"), "menu reopening reads current connection")
        check(online.contains("Last download: 48.0 Mbps"), "latest successful download has units")
        check(online.contains("Last upload: 12.5 Mbps"), "latest successful upload has units")
        check(online.contains("Last ping: 24 ms"), "latest ping has units")
        let time = DateFormatter.localizedString(from: testedAt, dateStyle: .short, timeStyle: .short)
        check(online.contains("Last test: \(time)"), "test time includes date for older results")

        snapshot.isTesting = true
        check(rows().contains("Testing now (512 KB payload)…"), "in-progress status is visible")
        snapshot.isTesting = false
        snapshot.lastFailedTest = (testedAt.addingTimeInterval(60), "speed test failed: timed out")
        let failed = rows()
        check(failed.contains("speed test failed: timed out"), "newer failure is visible")
        let failedTime = DateFormatter.localizedString(from: snapshot.lastFailedTest!.at, dateStyle: .short, timeStyle: .short)
        check(failed.contains("Last test: \(failedTime)"), "latest test time includes failed attempts")
        check(failed.contains("Last download: 48.0 Mbps"), "failure retains clearly labeled last download")
        snapshot.isTesting = true
        let retrying = rows()
        check(retrying.contains("Testing now (512 KB payload)…") && !retrying.contains("speed test failed: timed out"),
              "retry shows testing instead of previous error")
        snapshot.isTesting = false
        snapshot.burst = (8.5, testedAt.addingTimeInterval(120))
        snapshot.lastFailedTest = nil
        let recovered = rows()
        check(recovered.contains("Last download: 8.5 Mbps") && !recovered.contains("speed test failed: timed out"),
              "newer success clears old failure")
        snapshot.lastFailedTest = (testedAt.addingTimeInterval(130), "download speed test failed: timed out")
        snapshot.upload = (15, testedAt.addingTimeInterval(140))
        check(rows().contains("download speed test failed: timed out"), "successful upload does not hide a download failure")
        snapshot.lastFailedTest = (testedAt.addingTimeInterval(150), "upload speed test failed: timed out")
        check(rows().contains("upload speed test failed: timed out") && rows().contains("Last upload: 15.0 Mbps"),
              "upload failure retains previous upload result")
        snapshot.state = .noInternet
        check(rows().contains("No Internet · Wi-Fi"), "no-internet state is visible")
        check(runs == 0, "opening the menu never triggers a speed test")
        if let run = status.menu.items.first(where: { $0.title == "Run Speed Test Now (512 KB payload)" }), let action = run.action {
            _ = NSApp.sendAction(action, to: run.target, from: run)
        }
        check(runs == 1, "existing Run Speed Test command still works")
        check(status.menu.items.contains { $0.title == "Quit speedwidget" }, "existing app commands are preserved")
        exit(failures == 0 ? 0 : 1)
    }
}

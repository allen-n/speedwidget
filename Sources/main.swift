import AppKit

/// `speedwidget --once` runs ping + 256 KB download + 256 KB upload and prints JSON.
/// `speedwidget` with no args starts monitoring with a menu bar icon, without a desktop card.
if let code = CLI.run(CommandLine.arguments) { exit(code) }

if CommandLine.arguments.contains("--once") {
    Task {
        var result: [String: Any] = ["pingMs": await Ping.run() ?? -1]
        var bytesUsed = Ping.estimatedBytes
        var failed = false
        do {
            let download = try await Burst.run()
            result["burstMbps"] = download.mbps
            bytesUsed += download.bytesUsed
        } catch {
            result["downloadError"] = Monitor.shortError(error)
            bytesUsed += Burst.tlsOverheadEstimate
            failed = true
        }
        bytesUsed += UploadBurst.estimatedBytes
        do {
            result["uploadMbps"] = try await UploadBurst.run().mbps
        } catch {
            result["uploadError"] = Monitor.shortError(error)
            failed = true
        }
        result["bytesUsed"] = bytesUsed
        let json = try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        print(String(data: json, encoding: .utf8)!)
        exit(failed ? 1 : 0)
    }
    dispatchMain()
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let monitor = Monitor()
let statusMenu = StatusMenu(snapshot: { monitor.snap }) { monitor.runNow(trigger: "menu") }
monitor.start()
app.run()

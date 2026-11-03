import AppKit

/// `speedwidget --once` runs one ping + one 256 KB burst and prints JSON (used by test.sh).
/// `speedwidget` with no args shows the desktop widget.
if let code = CLI.run(CommandLine.arguments) { exit(code) }

if CommandLine.arguments.contains("--once") {
    Task {
        let ping = await Ping.run()
        do {
            let burst = try await Burst.run()
            print(String(format: "{\"pingMs\":%.1f,\"burstMbps\":%.2f,\"bytesUsed\":%d}",
                         ping ?? -1, burst.mbps, burst.bytesUsed + Ping.estimatedBytes))
            exit(0)
        } catch {
            FileHandle.standardError.write("speedwidget error: \(error)\n".data(using: .utf8)!)
            exit(1)
        }
    }
    dispatchMain()
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = WidgetController(monitor: Monitor())
controller.start()
app.run()

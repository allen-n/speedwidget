import AppKit

if let code = CLI.run(CommandLine.arguments) { exit(code) }

// Explicit, potentially data-heavy test. Never called by startup or background timers.
if CommandLine.arguments.contains("--once") {
    Task {
        do {
            let result = try await NetworkQuality().run()
            let json = try JSONEncoder().encode(result)
            print(String(data: json, encoding: .utf8)!)
            exit(result.error == nil ? 0 : 1)
        } catch {
            FileHandle.standardError.write("speedwidget error: \(error)\n".data(using: .utf8)!)
            exit(1)
        }
    }
    dispatchMain()
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let monitor = Monitor()
let statusMenu = StatusMenu(snapshot: { monitor.snap }) { monitor.runNow(trigger: "menu") }
monitor.start()
app.run()

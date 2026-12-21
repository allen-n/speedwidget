import AppKit

/// Runs the real app in isolated data folders, without the old headless override.
@main enum MenuOnlyTest {
    static var runningApp: Process?
    static func require(_ ok: Bool, _ message: String) {
        guard ok else {
            if let app = runningApp, app.isRunning { app.terminate(); app.waitUntilExit() }
            print("FAIL", message)
            exit(1)
        }
        print("PASS", message)
    }

    static func main() throws {
        for failedDirection in ["", "UPLOAD", "BURST"] {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("speedwidget-menu-\(UUID())")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            // A recent test suppresses the automatic test, so only the CLI request runs a pair.
            var sample = Sample(t: Date(), state: .online, pingMs: 20, rxPeakMbps: 0, rxAvgMbps: 0,
                                txAvgMbps: 0, burstMbps: 1, bytesUsed: 0, link: "test")
            sample.uploadMbps = 2
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try (encoder.encode(sample) + [0x0A]).write(to: dir.appendingPathComponent("history.jsonl"))
            var environment = ProcessInfo.processInfo.environment
            environment["SPEEDWIDGET_DIR"] = dir.path
            environment.removeValue(forKey: "SPEEDWIDGET_HEADLESS")
            if !failedDirection.isEmpty { environment["SPEEDWIDGET_\(failedDirection)_URL"] = "http://127.0.0.1:1/" }
            let app = Process()
            app.executableURL = URL(fileURLWithPath: "build/speedwidget")
            app.environment = environment
            app.standardOutput = FileHandle.nullDevice
            app.standardError = FileHandle.nullDevice
            try app.run()
            runningApp = app
            defer { if app.isRunning { app.terminate(); app.waitUntilExit() } }
            let statusURL = dir.appendingPathComponent("status.json")
            let deadline = Date().addingTimeInterval(10)
            var status: [String: Any] = [:]
            while Date() < deadline {
                if let data = try? Data(contentsOf: statusURL),
                   let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    status = object
                    if status["state"] as? String == "online" { break }
                }
                Thread.sleep(forTimeInterval: 0.05)
            }
            require(app.isRunning && status["state"] as? String == "online", "menu-only app starts monitoring")
            require(status["uploadMbps"] as? Double == 2, "latest upload is restored from history")
            let windows = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
            let desktopCards = windows.filter {
                guard $0[kCGWindowOwnerPID as String] as? Int32 == app.processIdentifier,
                      $0[kCGWindowIsOnscreen as String] as? Bool == true,
                      let bounds = $0[kCGWindowBounds as String] as? [String: Any],
                      let width = bounds["Width"] as? Double, let height = bounds["Height"] as? Double else { return false }
                return width > 200 && height > 100
            }
            require(desktopCards.isEmpty, "normal startup shows no desktop card")
            let cli = Process()
            cli.executableURL = app.executableURL
            cli.arguments = ["test"]
            cli.environment = environment
            let output = Pipe()
            cli.standardOutput = output
            cli.standardError = FileHandle.nullDevice
            try cli.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            cli.waitUntilExit()
            let result = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            require(cli.terminationStatus == (failedDirection.isEmpty ? 0 : 1), "CLI reports paired-test success or failure")
            require(result["testing"] as? Bool == false && result["testCompletedAt"] is String,
                    "CLI waits for both directions to finish")
            if failedDirection != "BURST" {
                require((result["burstMbps"] as? Double ?? 0) > 1, "successful download is preserved")
            }
            if failedDirection != "UPLOAD" {
                require((result["uploadMbps"] as? Double ?? 0) > 0, "successful upload is preserved")
            } else {
                require(result["uploadMbps"] as? Double == 2, "failed upload retains the prior successful result")
            }
            if !failedDirection.isEmpty {
                let direction = failedDirection == "UPLOAD" ? "upload" : "download"
                require((result["lastFailedTest"] as? String)?.contains("\(direction) speed test failed") == true,
                        "partial failure identifies its direction")
            }
            require((result["widgetBytesToday"] as? Int ?? 0) >= Burst.bytes + Burst.tlsOverheadEstimate,
                    "upload attempts are included in data accounting")
        }
    }
}

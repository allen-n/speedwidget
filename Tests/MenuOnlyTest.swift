import AppKit
import Network

/// Full-test fixtures + a local TCP listener: no real load tests or external probes.
@main enum MenuOnlyTest {
    static var runningApp: Process?
    static func require(_ ok: Bool, _ message: String) {
        guard ok else {
            if let app = runningApp, app.isRunning { app.terminate(); app.waitUntilExit() }
            print("FAIL", message); exit(1)
        }
        print("PASS", message)
    }

    static func main() throws {
        let listener = try NWListener(using: .tcp, on: .any)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { connection.cancel() }
        }
        listener.start(queue: .global())
        defer { listener.cancel() }
        require(ready.wait(timeout: .now() + 5) == .success, "local reachability fixture starts")
        for mode in ["complete", "legacy", "failedHistory", "partial", "malformed", "offline"] {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("speedwidget-native-\(UUID())")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            var sample = Sample(t: Date().addingTimeInterval(-4 * 3600), state: .online, pingMs: 20,
                                rxPeakMbps: 0, rxAvgMbps: 0, txAvgMbps: 0, burstMbps: 1, bytesUsed: 0, link: "test")
            sample.uploadMbps = 2
            // One failed attempt followed by a successful retry in the same minute.
            sample.burstFailed = mode == "complete" || mode == "failedHistory" ? true : nil
            sample.testError = mode == "failedHistory" ? "networkQuality failed: fixture" : nil
            if mode != "legacy" {
                sample.measurementSource = "networkQuality"
                sample.idleLatencyMs = 40
                sample.responsivenessRpm = 600
            }
            let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
            try (encoder.encode(sample) + [0x0A]).write(to: dir.appendingPathComponent("history.jsonl"))
            let calls = dir.appendingPathComponent("calls")
            var environment = ProcessInfo.processInfo.environment
            environment["SPEEDWIDGET_DIR"] = dir.path
            environment["SPEEDWIDGET_PING_HOST"] = "127.0.0.1"
            environment["SPEEDWIDGET_PING_PORT"] = mode == "offline" ? "1" : String(listener.port!.rawValue)
            environment["SPEEDWIDGET_NETWORK_QUALITY_EXECUTABLE"] = URL(fileURLWithPath: "Tests/Fixtures/networkQuality").path
            environment["SPEEDWIDGET_TEST_CALLS"] = calls.path
            environment["SPEEDWIDGET_TEST_JSON"] = mode == "malformed" ? "not JSON" : mode == "partial"
                ? #"{"dl_throughput":125000000,"error_code":42,"error_domain":"fixture"}"#
                : #"{"dl_throughput":125000000,"ul_throughput":25000000,"base_rtt":24.5,"responsiveness":1200}"#
            let app = Process()
            app.executableURL = URL(fileURLWithPath: "build/speedwidget")
            app.environment = environment
            app.standardOutput = FileHandle.nullDevice; app.standardError = FileHandle.nullDevice
            try app.run(); runningApp = app
            defer { if app.isRunning { app.terminate(); app.waitUntilExit() } }
            let statusURL = dir.appendingPathComponent("status.json")
            let deadline = Date().addingTimeInterval(mode == "offline" ? Ping.timeout + 3 : 5)
            let expectedState = mode == "offline" ? "noInternet" : "online"
            var status: [String: Any] = [:]
            while Date() < deadline {
                if let data = try? Data(contentsOf: statusURL), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    status = obj
                    if status["state"] as? String == expectedState { break }
                }
                Thread.sleep(forTimeInterval: 0.05)
            }
            require(app.isRunning && status["state"] as? String == expectedState, "background probe tracks connectivity")
            require(mode == "legacy" ? status["uploadMbps"] == nil : status["uploadMbps"] as? Double == 2,
                    "native history restores; legacy results are not relabeled as Apple")
            require(mode == "failedHistory" ? status["lastFailedTest"] is String : status["lastFailedTest"] == nil,
                    "latest-attempt error restores separately from aggregate minute failures")
            Thread.sleep(forTimeInterval: 2.1) // Cross the passive traffic timer, with a test >3 h old.
            require(!FileManager.default.fileExists(atPath: calls.path), "startup and traffic timers never launch full tests")
            let windows = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
            require(!windows.contains {
                guard $0[kCGWindowOwnerPID as String] as? Int32 == app.processIdentifier,
                      $0[kCGWindowIsOnscreen as String] as? Bool == true,
                      let bounds = $0[kCGWindowBounds as String] as? [String: Any] else { return false }
                return (bounds["Width"] as? Double ?? 0) > 200 && (bounds["Height"] as? Double ?? 0) > 100
            }, "no desktop card is shown")
            let cli = Process(); cli.executableURL = app.executableURL; cli.arguments = ["test"]; cli.environment = environment
            let output = Pipe(); cli.standardOutput = output; cli.standardError = FileHandle.nullDevice
            try cli.run()
            let data = output.fileHandleForReading.readDataToEndOfFile(); cli.waitUntilExit()
            let result = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            let failed = mode == "partial" || mode == "malformed"
            require(cli.terminationStatus == (failed ? 1 : 0), "CLI distinguishes complete and failed native tests")
            require(result["testing"] as? Bool == false && result["testCompletedAt"] is String, "CLI waits for completion")
            if !failed {
                require(result["burstMbps"] as? Double == 125 && result["uploadMbps"] as? Double == 25
                        && result["idleLatencyMs"] as? Double == 24.5 && result["responsivenessRpm"] as? Double == 1200,
                        "native throughput, idle latency, and RPM reach the status API")
            } else {
                require(result["lastFailedTest"] is String && result["state"] as? String == "online", "tool errors do not invent an internet outage")
                if mode == "partial" { require(result["burstMbps"] as? Double == 125 && result["uploadMbps"] as? Double == 2, "partial success keeps prior missing-direction result") }
                let events = try String(contentsOf: dir.appendingPathComponent("events.jsonl"), encoding: .utf8)
                require(events.contains("\"testFailed\":true"), "native failure is logged")
            }
            require(result["widgetBytesToday"] == nil, "unknown native data use is not a fake fixed-size total")
            let command = try String(contentsOf: calls, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
            require(command == "-c -M 30", "exactly one manual system test uses JSON and a runtime limit")
        }
    }
}

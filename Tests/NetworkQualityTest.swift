import Foundation

@main enum NetworkQualityTest {
    static var failures = 0
    static let fixture = #"{"dl_throughput":125000000,"ul_throughput":25000000,"base_rtt":24.5,"responsiveness":1200}"#

    static func check(_ ok: Bool, _ name: String) {
        print(ok ? "PASS" : "FAIL", name)
        if !ok { failures += 1 }
    }

    static func main() async throws {
        let result = try NetworkQualityResult.parse(Data(fixture.utf8))
        check(result.downloadMbps == 125 && result.uploadMbps == 25, "native bits/s convert to decimal Mbps")
        check(result.idleLatencyMs == 24.5 && result.responsivenessRpm == 1200, "native latency and RPM keep their units")
        check(result.error == nil, "complete native result succeeds")
        let reportedError = try NetworkQualityResult.parse(Data(#"{"error_code":42,"error_domain":"test","dl_throughput":125000000}"#.utf8))
        check(reportedError.error != nil && reportedError.downloadMbps == 125, "JSON error is caught even with exit zero; partial result retained")
        // Captured from the real binary with a local /dev/null config: exit 0, but no remote load test.
        let nativeError = try NetworkQualityResult.parse(Data(contentsOf: URL(fileURLWithPath: "Tests/Fixtures/networkQuality-error.json")))
        check(nativeError.error?.contains("NetworkQualityErrorDomain (1000)") == true, "actual native zero-exit error JSON is recognized")
        let exitError = try NetworkQualityResult.parse(Data(fixture.utf8), exitStatus: 1)
        check(exitError.error != nil, "nonzero process exit is not success")
        let empty = try NetworkQualityResult.parse(Data("{}".utf8))
        check(empty.error != nil, "empty JSON is not a successful test")
        let invalid = try NetworkQualityResult.parse(Data(#"{"dl_throughput":true,"ul_throughput":-10,"base_rtt":"24","responsiveness":0}"#.utf8))
        check(invalid.downloadMbps == nil && invalid.uploadMbps == nil && invalid.idleLatencyMs == nil && invalid.responsivenessRpm == nil,
              "invalid types and nonpositive rates are not measurements")
        do { _ = try NetworkQualityResult.parse(Data("not JSON".utf8)); check(false, "malformed JSON rejected") }
        catch { check(true, "malformed JSON rejected") }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("networkquality-tests-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let script = dir.appendingPathComponent("fixture")
        try "#!/bin/sh\nprintf '%s\\n' '\(fixture)'\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        let native = try await NetworkQuality(executable: script).run()
        check(native.downloadMbps == 125 && native.error == nil, "runner consumes executable JSON without a shell command string")
        do { _ = try await NetworkQuality(executable: dir.appendingPathComponent("missing")).run(); check(false, "missing executable reported") }
        catch { check(true, "missing executable reported") }
        try "#!/bin/sh\nexec /bin/sleep 30\n".write(to: script, atomically: true, encoding: .utf8)
        let start = Date()
        do { _ = try await NetworkQuality(executable: script, timeout: 0.1).run(); check(false, "hung process times out") }
        catch { check(Date().timeIntervalSince(start) < 5, "hung process times out and is reaped") }
        let runner = NetworkQuality(executable: script)
        let task = Task { try await runner.run() }
        try await Task.sleep(nanoseconds: 100_000_000)
        runner.cancel()
        do { _ = try await task.value; check(false, "running process can be cancelled") }
        catch { check(true, "running process can be cancelled") }
        exit(failures == 0 ? 0 : 1)
    }
}

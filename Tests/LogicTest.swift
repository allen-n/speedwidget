import Foundation

/// Plain assertion tests for the pure logic. Built with all Sources except main.swift.
@main enum LogicTest {
    static var failures = 0

    static func check(_ ok: Bool, _ name: String) {
        print(ok ? "PASS" : "FAIL", name)
        if !ok { failures += 1 }
    }

    static func main() {
        testStateMachine()
        testMeasurementHistory()
        testNiceCeiling()
        testStoreRoundTrip()
        testStability()
        testSpeedHistory()
        testInfoText()
        testGateway()
        exit(failures == 0 ? 0 : 1)
    }

    static func testStateMachine() {
        typealias M = LinkStateMachine
        check(M.next(current: .online, pathUp: false, pingOK: nil, failStreak: 0) == .offline, "no path -> offline")
        check(M.next(current: .online, pathUp: true, pingOK: false, failStreak: 1) == .online, "one lost ping stays online")
        check(M.next(current: .online, pathUp: true, pingOK: false, failStreak: 2) == .noInternet, "two lost pings -> no internet")
        check(M.next(current: .offline, pathUp: true, pingOK: nil, failStreak: 0) == .offline, "link back, no ping answer yet -> unchanged")
        check(M.next(current: .offline, pathUp: true, pingOK: false, failStreak: 1) == .noInternet, "link back but ping fails -> no internet")
        check(M.next(current: .noInternet, pathUp: true, pingOK: true, failStreak: 0) == .online, "ping ok -> online")
        check(M.pingInterval(for: .online) == 60 && M.pingInterval(for: .noInternet) == 10, "fast pings while down")
        check(M.describeDowntime(42) == "42 s" && M.describeDowntime(300) == "5 min" && M.describeDowntime(3720) == "1h 02m", "downtime text")
    }

    static func testMeasurementHistory() {
        let original = sample(1, ping: 20)
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let legacy = try! decoder.decode(Sample.self, from: encoder.encode(original))
        check(legacy.measurementSource == nil && legacy.idleLatencyMs == nil, "legacy history still loads")
        var native = original
        native.uploadMbps = 25
        native.measurementSource = "networkQuality"
        native.idleLatencyMs = 24.5
        native.responsivenessRpm = 1200
        native.testCompletedAt = original.t
        native.testError = "fixture failure"
        let roundTrip = try! decoder.decode(Sample.self, from: encoder.encode(native))
        check(roundTrip.uploadMbps == 25 && roundTrip.idleLatencyMs == 24.5 && roundTrip.responsivenessRpm == 1200
              && roundTrip.measurementSource == "networkQuality" && roundTrip.testError == "fixture failure", "native metrics, source and error round-trip")
        var s = Snapshot()
        s.upload = (25, original.t)
        s.idleLatencyMs = 24.5
        s.responsivenessRpm = 1200
        s.testCompletedAt = original.t
        let status = StatusFile.status(from: s)
        check(status.uploadMbps == 25 && status.idleLatencyMs == 24.5 && status.responsivenessRpm == 1200, "API exposes native measurements")
        check(status.widgetBytesToday == nil, "unknown full-test byte use is not reported as a fixed budget")
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        check(status.testCompletedAt.flatMap { formatter.date(from: $0) } != nil, "completion has subsecond precision")
    }

    static func testNiceCeiling() {
        check(ChartView.niceCeiling(0) == 1 && ChartView.niceCeiling(41) == 50 && ChartView.niceCeiling(180) == 200
              && ChartView.niceCeiling(1061) == 2000, "nice axis maxima")
    }

    static func sample(_ minutesAgo: Double, ping: Double?, state: LinkState = .online, fails: Int? = nil, failedTest: Bool? = nil) -> Sample {
        Sample(t: Date().addingTimeInterval(-minutesAgo * 60), state: state, pingMs: ping, rxPeakMbps: 1, rxAvgMbps: 0.1,
               txAvgMbps: 0.1, burstMbps: nil, bytesUsed: 250, link: "test", burstFailed: failedTest, pingFails: fails)
    }

    static func testStability() {
        let calm = (1...60).map { sample(Double($0), ping: 40 + Double($0 % 5)) }
        let r1 = Stability.rate(state: .online, samples: calm, events: [])
        check(r1.label == "stable" && r1.score == 100 && r1.reasons.isEmpty, "calm hour -> stable 100")

        let startup = ConnectionEvent(t: Date(), state: .offline, link: "x", note: "network: x")
        check(Stability.rate(state: .online, samples: calm, events: [startup]).label == "stable", "startup bookkeeping event is not a drop")
        let legacy = ConnectionEvent(t: Date(), state: .offline, link: "x")
        check(Stability.rate(state: .online, samples: calm, events: [legacy]).drops == 0, "legacy event without note is not a drop")
        let asleep = [ConnectionEvent(t: Date(), state: .online, link: "x", note: "sleep: Mac going to sleep"),
                      ConnectionEvent(t: Date(), state: .offline, link: "x", note: "offline (Mac asleep)"),
                      ConnectionEvent(t: Date(), state: .offline, link: "x", note: "sleep: Mac woke up")]
        check(Stability.rate(state: .online, samples: calm, events: asleep).drops == 0, "Mac sleep is not a drop")
        let oldDrop = ConnectionEvent(t: Date().addingTimeInterval(-1800), state: .noInternet, link: "x", note: "no internet")
        let badOld = [sample(30, ping: nil, state: .noInternet, fails: 3)] + (1...10).map { sample(Double($0), ping: 40) }
        let switched = ConnectionEvent(t: Date().addingTimeInterval(-660), state: .online, link: "Wi-Fi", note: "network: Wi-Fi via 192.168.1.1")
        let r4 = Stability.rate(state: .online, samples: badOld, events: [oldDrop, switched])
        check(r4.label == "stable" && r4.score == 100 && r4.since == switched.t, "switch to a new network resets the rating")
        check(Stability.rate(state: .online, samples: badOld, events: [oldDrop]).drops == 1, "no switch -> old drop still counts")
        let s30 = ChartView.span(for: [sample(10, ping: 1)]), s6h = ChartView.span(for: [sample(900, ping: 1)])
        check(s30 == 1800 && s6h == 6 * 3600, "chart span: min 30 min, max 6 h")

        let drop = ConnectionEvent(t: Date().addingTimeInterval(-600), state: .noInternet, link: "x", note: "no internet")
        let shaky = calm + [sample(10, ping: nil, state: .noInternet, fails: 2), sample(20, ping: nil, failedTest: true)]
        let r2 = Stability.rate(state: .online, samples: shaky, events: [drop])
        check(r2.label == "unstable" && r2.drops == 1 && r2.lostPings == 2 && r2.failedTests == 1 && r2.downMinutes == 1,
              "drop + lost pings + failed test -> unstable (\(r2.score), \(r2.reasons))")

        let spiky = (1...60).map { sample(Double($0), ping: $0 % 4 == 0 ? 2500 : 150) }
        let r3 = Stability.rate(state: .online, samples: spiky, events: [])
        check(r3.reasons.contains { $0.contains("spikes") } && r3.score == 80, "ping spikes are penalised")

        check(Stability.rate(state: .noInternet, samples: calm, events: []).label == "down", "not online -> down")
        check(Stability.explain(r1) == "No problems so far. Score 100/100, 80+ counts as stable.", "plain text: calm")
        let e3 = Stability.explain(r3)
        check(e3.hasPrefix("Ping jumped up to 2.5 s (normally 150 ms)") && e3.hasSuffix("Score 80/100, 80+ counts as stable."), "plain text: spikes -> \(e3)")
        let old = [sample(120, ping: nil, state: .offline, fails: 9)]
        check(Stability.rate(state: .online, samples: calm + old, events: []).score == 100, "problems older than 1 h do not count")
    }

    static func testSpeedHistory() {
        var hist = (1...8).map { m -> Sample in
            let s = sample(Double(60 - m), ping: 1)
            return Sample(t: s.t, state: .online, pingMs: 1, rxPeakMbps: 0, rxAvgMbps: 0, txAvgMbps: 0,
                          burstMbps: Double(m), bytesUsed: 0, link: "x")
        }
        hist.append(sample(3, ping: nil, failedTest: true))
        let pending = TestResult(at: Date(), mbps: 9.5)
        let r = SpeedHistoryView.recent(from: hist, pending: pending)
        check(r.count == 6 && r.last == pending && r[4].mbps == nil && r[0].mbps == 5,
              "speed history: last 6 tests incl. failed and the not yet written one")
    }

    static func testInfoText() {
        check(InfoText.verdict(ping: 39) == "Good" && InfoText.verdict(ping: 150) == "OK" && InfoText.verdict(ping: 300) == "Bad"
              && InfoText.verdict(ping: 900) == "Very bad", "ping verdicts (100 / 300 / 800 ms)")
        check(InfoText.verdict(download: 2) == "Bad" && InfoText.verdict(download: 4) == "OK" && InfoText.verdict(download: 8) == "Good"
              && InfoText.verdict(download: 31) == "Very good", "download verdicts (3 / 5 / 15 Mbps)")
        check(InfoText.verdict(rssi: -65) == "Good" && InfoText.verdict(rssi: -69) == "OK" && InfoText.verdict(rssi: -75) == "Weak"
              && InfoText.verdict(rssi: -85) == "Unusable", "Wi-Fi verdicts (-67 / -70 / -80 dBm)")
        check(InfoText.ping(nil).first == "Ping: -", "no value -> dash, no verdict")
    }

    static func testStoreRoundTrip() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("speedwidget-test-\(UUID().uuidString)")
        let store = JSONLStore<ConnectionEvent>(name: "e.jsonl", directory: dir)
        store.append(ConnectionEvent(t: Date(), state: .noInternet, link: "iPhone hotspot"))
        store.append(ConnectionEvent(t: Date().addingTimeInterval(-8 * 24 * 3600), state: .offline, link: "old"))
        let reloaded = JSONLStore<ConnectionEvent>(name: "e.jsonl", directory: dir)
        check(reloaded.items.count == 1 && reloaded.items[0].state == .noInternet, "store round trip drops >7 day records")
    }

    /// The sysctl routing-table reader must agree with `route -n get default` (the old subprocess method).
    static func testGateway() {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/sbin/route")
        proc.arguments = ["-n", "get", "default"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        try? proc.run()
        proc.waitUntilExit()
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let expected = out.split(separator: "\n").first { $0.contains("gateway:") }?
            .split(separator: ":").last?.trimmingCharacters(in: .whitespaces) ?? ""
        let got = Gateway.defaultIPv4()
        check(got == expected, "gateway sysctl '\(got)' == route '\(expected)'")
    }
}

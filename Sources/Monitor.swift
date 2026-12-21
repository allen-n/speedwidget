import AppKit
import Foundation
import Network

/// Shared by the menu, status API, and legacy card renderer.
struct Snapshot {
    var state: LinkState = .offline
    var stateSince = Date()
    var lastEventText = "starting..."
    var info = ConnectionInfo()
    /// Lightweight Apple TCP reachability latency, not networkQuality's idle latency.
    var pingMs: Double?
    var burst: (mbps: Double, at: Date)?
    var upload: (mbps: Double, at: Date)?
    var idleLatencyMs: Double?
    var responsivenessRpm: Double?
    var testCompletedAt: Date?
    var liveRxMbps = 0.0
    var samples: [Sample] = []
    var events: [ConnectionEvent] = []
    /// Known probe traffic only; networkQuality's data use is not included.
    var bytesToday = 0
    var isTesting = false
    var lastFailedTest: (at: Date, text: String)?
    var stability: StabilityRating?
    var testsToday = 0
    var recentTests: [TestResult] = []
    var testBytesToday = 0
}

/// Passive traffic + tiny Apple reachability probes. Full networkQuality tests are manual only.
/// Mutable state stays on the main queue; the subprocess runner manages its own worker/lock.
final class Monitor: @unchecked Sendable {
    static let runNowNotification = Notification.Name("io.github.franzenzenhofer.speedwidget.runNow"
        + (ProcessInfo.processInfo.environment["SPEEDWIDGET_DIR"].map { "." + $0 } ?? ""))
    static let trafficInterval: TimeInterval = 2
    static let sampleInterval: TimeInterval = 60
    static let chartWindow: TimeInterval = 6 * 3600
    static let switchPrefix = "network: "

    let samples = JSONLStore<Sample>(name: "history.jsonl")
    let events = JSONLStore<ConnectionEvent>(name: "events.jsonl")
    var onChange: ((Snapshot) -> Void)?
    private(set) var snap = Snapshot()
    private let quality = NetworkQuality()
    private let meter = TrafficMeter()
    private let pathMonitor = NWPathMonitor()
    private var pathUp = false
    private var failStreak = 0
    private var minutePing: Double?
    private var minuteQuality: NetworkQualityResult?
    private var minuteTestFailed = false
    private var minutePingFails = 0
    private var minuteBytes = 0
    private var pingTimer: Timer?
    private var hasDecided = false
    private var networkKey: String?
    private var isAsleep = false
    private var sleptWhileDown = false
    let statusFile = StatusFile()

    func start() {
        Log.write("started, pid \(ProcessInfo.processInfo.processIdentifier)")
        networkKey = events.items.last { $0.note?.hasPrefix(Self.switchPrefix) == true }?.note.map { String($0.dropFirst(Self.switchPrefix.count)) }
        // Keep old history on disk, but don't label Cloudflare burst estimates as Apple results.
        let native = samples.items.filter { $0.measurementSource == "networkQuality" }
        snap.burst = native.last { $0.burstMbps != nil }.map { ($0.burstMbps!, $0.testCompletedAt ?? $0.t) }
        snap.upload = native.last { $0.uploadMbps != nil }.map { ($0.uploadMbps!, $0.testCompletedAt ?? $0.t) }
        if let last = native.last {
            snap.testCompletedAt = last.testCompletedAt ?? last.t
            snap.idleLatencyMs = last.idleLatencyMs
            snap.responsivenessRpm = last.responsivenessRpm
            if let error = last.testError { snap.lastFailedTest = (snap.testCompletedAt!, error) }
        }
        DistributedNotificationCenter.default().addObserver(forName: Self.runNowNotification, object: nil, queue: .main) { [weak self] _ in
            self?.runNow(trigger: "run-now notification")
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.quality.cancel()
        }
        observeSleep()
        pathMonitor.pathUpdateHandler = { [weak self] path in DispatchQueue.main.async { self?.pathChanged(path) } }
        pathMonitor.start(queue: .main)
        Timer.scheduledTimer(withTimeInterval: Self.trafficInterval, repeats: true) { [weak self] _ in self?.tickTraffic() }
        Timer.scheduledTimer(withTimeInterval: Self.sampleInterval, repeats: true) { [weak self] _ in self?.closeMinute() }
        publish()
    }

    private func observeSleep() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            (isAsleep, sleptWhileDown) = (true, true)
            record(event: "sleep: Mac going to sleep")
        }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            isAsleep = false
            failStreak = 0
            record(event: "sleep: Mac woke up")
            ping()
        }
    }

    /// The only full-test entry point: explicitly requested from the menu or CLI.
    func runNow(trigger: String) {
        guard !snap.isTesting else { return }
        Log.write("manual networkQuality test via \(trigger)")
        snap.isTesting = true
        publish()
        Task { @MainActor in
            do {
                let result = try await quality.run()
                minuteQuality = result
                let now = Date()
                if let mbps = result.downloadMbps { snap.burst = (mbps, now) }
                if let mbps = result.uploadMbps { snap.upload = (mbps, now) }
                snap.idleLatencyMs = result.idleLatencyMs
                snap.responsivenessRpm = result.responsivenessRpm
                if let error = result.error { testFailed(error) }
                else { snap.lastFailedTest = nil }
            } catch {
                testFailed(Self.shortError(error))
            }
            snap.testCompletedAt = Date()
            snap.isTesting = false
            publish()
        }
    }

    private func pathChanged(_ path: NWPath) {
        pathUp = path.status == .satisfied
        let old = snap.info
        snap.info = ConnectionProbe.local(from: path)
        if old.interface != snap.info.interface { meter.reset() }
        if pathUp, let key = snap.info.networkKey, key != networkKey {
            networkKey = key
            record(event: "\(Self.switchPrefix)\(key)")
        }
        apply(pingOK: nil)
        ping()
    }

    private func tickTraffic() {
        guard pathUp else { return }
        let before = meter.windowPeakRxMbps
        meter.sample(interface: snap.info.interface)
        snap.liveRxMbps = meter.windowPeakRxMbps > before ? meter.windowPeakRxMbps : snap.liveRxMbps
    }

    private func ping() {
        pingTimer?.invalidate()
        guard pathUp else { return schedulePing() }
        minuteBytes += Ping.estimatedBytes
        Task { @MainActor in
            let ms = await Ping.run()
            if let ms { snap.pingMs = ms; minutePing = ms } else { minutePingFails += 1 }
            apply(pingOK: ms != nil)
            schedulePing()
        }
    }

    private func schedulePing() {
        pingTimer = Timer.scheduledTimer(withTimeInterval: LinkStateMachine.pingInterval(for: snap.state), repeats: false) { [weak self] _ in self?.ping() }
    }

    private func apply(pingOK: Bool?) {
        if let pingOK { failStreak = pingOK ? 0 : failStreak + 1 }
        let next = LinkStateMachine.next(current: snap.state, pathUp: pathUp, pingOK: pingOK, failStreak: failStreak)
        guard next != snap.state else { return publish() }
        let downFor = Date().timeIntervalSince(snap.stateSince)
        let wasDown = snap.state != .online && hasDecided
        hasDecided = hasDecided || pingOK != nil
        snap.state = next
        snap.stateSince = Date()
        let down = LinkStateMachine.describeDowntime(downFor)
        let text: String
        if next == .online && wasDown {
            text = sleptWhileDown ? "back online after sleep (\(down))" : "back online (down \(down))"
        } else {
            text = next == .offline && isAsleep ? "offline (Mac asleep)" : next.text
        }
        if next == .online { sleptWhileDown = false }
        record(event: text)
    }

    private func testFailed(_ reason: String) {
        let text = "networkQuality failed: \(reason)"
        minuteTestFailed = true
        snap.lastFailedTest = (Date(), text)
        record(event: text, testFailed: true)
        // A tool/JSON error isn't proof the internet is down; verify with the separate probe.
        ping()
    }

    static func shortError(_ error: Error) -> String {
        let ns = error as NSError
        return ns.domain == NSURLErrorDomain ? ns.localizedDescription : "\(error)"
    }

    private func record(event text: String, testFailed: Bool = false) {
        events.append(ConnectionEvent(t: Date(), state: snap.state, link: snap.info.label, note: text, testFailed: testFailed ? true : nil))
        snap.lastEventText = text
        Log.write("event: \(text) [\(snap.info.label)]")
        publish()
    }

    private func closeMinute() {
        let w = meter.closeWindow()
        let tested = minuteQuality != nil || minuteTestFailed
        samples.append(Sample(
            t: Date(), state: snap.state, pingMs: minutePing, rxPeakMbps: w.peak, rxAvgMbps: w.rxAvg,
            txAvgMbps: w.txAvg, burstMbps: minuteQuality?.downloadMbps, bytesUsed: minuteBytes, link: snap.info.label,
            burstFailed: minuteTestFailed ? true : nil, pingFails: minutePingFails > 0 ? minutePingFails : nil,
            uploadMbps: minuteQuality?.uploadMbps, measurementSource: tested ? "networkQuality" : "reachability",
            idleLatencyMs: minuteQuality?.idleLatencyMs, responsivenessRpm: minuteQuality?.responsivenessRpm,
            testCompletedAt: tested ? snap.testCompletedAt : nil, testError: tested ? snap.lastFailedTest?.text : nil
        ))
        (minutePing, minuteQuality, minuteBytes, minuteTestFailed, minutePingFails) = (nil, nil, 0, false, 0)
        snap.liveRxMbps = 0
        publish()
    }

    private func publish() {
        let from = Date().addingTimeInterval(-Self.chartWindow)
        snap.samples = samples.since(from)
        snap.events = events.since(from)
        snap.stability = Stability.rate(state: snap.state, samples: snap.samples, events: snap.events)
        let pending = minuteQuality?.downloadMbps.map { TestResult(at: snap.burst?.at ?? Date(), mbps: $0) }
        snap.recentTests = SpeedHistoryView.recent(from: samples.items, pending: pending)
        let today = samples.since(Calendar.current.startOfDay(for: Date()))
        snap.testsToday = today.filter { $0.measurementSource == "networkQuality" }.count
        snap.bytesToday = today.filter { $0.measurementSource == "networkQuality" || $0.measurementSource == "reachability" }
            .reduce(minuteBytes) { $0 + $1.bytesUsed }
        onChange?(snap)
        statusFile.write(snap)
    }
}

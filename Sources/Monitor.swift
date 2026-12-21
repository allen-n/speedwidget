import AppKit
import Foundation
import Network

/// Current measurements, shared by the menu, status API, and legacy card renderer.
struct Snapshot {
    var state: LinkState = .offline
    var stateSince = Date()
    var lastEventText = "starting..."
    var info = ConnectionInfo()
    var pingMs: Double?
    var burst: (mbps: Double, at: Date)?
    var upload: (mbps: Double, at: Date)?
    var testCompletedAt: Date?
    var liveRxMbps = 0.0
    var samples: [Sample] = []
    var events: [ConnectionEvent] = []
    var bytesToday = 0
    var isTesting = false
    var lastFailedTest: (at: Date, text: String)?
    var stability: StabilityRating?
    var testsToday = 0
    var recentTests: [TestResult] = []
    var testBytesToday = 0
}

/// Owns all measuring: passive traffic, TCP pings, paired 256 KB down/up tests, connection events.
/// Everything runs on the main queue; network calls are awaited in Tasks.
/// Main-queue only (all timers and Task bodies run on main), hence @unchecked Sendable.
final class Monitor: @unchecked Sendable {
    // Isolated data directories also isolate CLI requests from the user’s running app.
    static let runNowNotification = Notification.Name("io.github.franzenzenhofer.speedwidget.runNow"
        + (ProcessInfo.processInfo.environment["SPEEDWIDGET_DIR"].map { "." + $0 } ?? ""))
    static let trafficInterval: TimeInterval = 2
    static let sampleInterval: TimeInterval = 60
    static let chartWindow: TimeInterval = 6 * 3600
    static let traceBytes = 6_000
    static let publicInfoRefresh: TimeInterval = 30 * 60
    static let publicInfoRetry: TimeInterval = 60

    let samples = JSONLStore<Sample>(name: "history.jsonl")
    let events = JSONLStore<ConnectionEvent>(name: "events.jsonl")
    var onChange: ((Snapshot) -> Void)?

    private(set) var snap = Snapshot()
    private let meter = TrafficMeter()
    private let pathMonitor = NWPathMonitor()
    private var pathUp = false
    private var failStreak = 0
    private var minutePing: Double?
    private var minuteBurst: Double?
    private var minuteUpload: Double?
    private var minuteBurstFailed = false
    private var minuteUploadFailed = false
    private var minutePingFails = 0
    private var minuteBytes = 0
    private var lastBurstStart = Date.distantPast
    private var pingTimer: Timer?
    private var publicInfoTimer: Timer?
    private var hasDecided = false
    /// Last network seen up, restored from the event log so a widget restart is no switch.
    private var networkKey: String?
    static let switchPrefix = "network: "
    /// Sleep is not an outage: offline while asleep is logged but not counted as a drop.
    private var isAsleep = false
    private var sleptWhileDown = false
    let statusFile = StatusFile()

    func start() {
        Log.write("started, pid \(ProcessInfo.processInfo.processIdentifier)")
        lastBurstStart = BurstPolicy.lastTestAt(in: samples.items) ?? .distantPast
        networkKey = events.items.last { $0.note?.hasPrefix(Self.switchPrefix) == true }?.note.map { String($0.dropFirst(Self.switchPrefix.count)) }
        snap.burst = samples.items.last { $0.burstMbps != nil }.map { ($0.burstMbps!, $0.t) }
        snap.upload = samples.items.last { $0.uploadMbps != nil }.map { ($0.uploadMbps!, $0.t) }
        snap.testCompletedAt = BurstPolicy.lastTestAt(in: samples.items)
        // CLI requests must work without creating a desktop window.
        DistributedNotificationCenter.default().addObserver(forName: Self.runNowNotification, object: nil, queue: .main) { [weak self] _ in
            self?.runNow(trigger: "run-now notification")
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

    /// Manual test (menu / CLI): ping + download + upload right away, on any network.
    func runNow(trigger: String) {
        Log.write(String(format: "manual test via %@", trigger))
        ping()
        burst()
    }

    private func pathChanged(_ path: NWPath) {
        pathUp = path.status == .satisfied
        let old = snap.info
        snap.info = ConnectionProbe.local(from: path)
        let sameNetwork = old.interface == snap.info.interface && old.gateway == snap.info.gateway
        if sameNetwork { (snap.info.publicIP, snap.info.location) = (old.publicIP, old.location) }
        if old.interface != snap.info.interface { meter.reset() }
        // "offline" itself is logged once by apply(); here only real switches to a different network.
        // Compared with the last network that was up, so drop + reconnect to the same network is no switch.
        if pathUp, let key = snap.info.networkKey, key != networkKey {
            networkKey = key
            record(event: "\(Self.switchPrefix)\(key)")
        }
        if pathUp && (!sameNetwork || snap.info.publicIP.isEmpty) { fetchPublicInfo() }
        apply(pingOK: nil)
        ping()
    }

    /// ~200 byte trace: on network change, every 30 min, and 60 s after a failure.
    private func fetchPublicInfo() {
        publicInfoTimer?.invalidate()
        guard pathUp else { return }
        minuteBytes += Self.traceBytes
        Task { @MainActor in
            let pub = await ConnectionProbe.publicInfo()
            if let pub { (snap.info.publicIP, snap.info.location) = pub }
            Log.write(String(format: "public info %@", pub.map { "\($0.ip) \($0.location)" } ?? "failed, retry in 60 s"))
            let next = pub == nil ? Self.publicInfoRetry : Self.publicInfoRefresh
            publicInfoTimer = Timer.scheduledTimer(withTimeInterval: next, repeats: false) { [weak self] _ in self?.fetchPublicInfo() }
            publish()
        }
    }

    private func tickTraffic() {
        guard pathUp else { return }
        let before = meter.windowPeakRxMbps
        meter.sample(interface: snap.info.interface)
        snap.liveRxMbps = meter.windowPeakRxMbps > before ? meter.windowPeakRxMbps : snap.liveRxMbps
        let hourAgo = Date().addingTimeInterval(-3600)
        let recentPeak = max(samples.since(hourAgo).map(\.rxPeakMbps).max() ?? 0, meter.windowPeakRxMbps)
        let due = BurstPolicy.shouldAutoTest(now: Date(), lastTestAt: lastBurstStart, state: snap.state,
                                             lastBurstMbps: snap.burst?.mbps, recentPeakMbps: recentPeak)
        if due {
            Log.write("automatic burst (3 h interval)")
            burst()
        }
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
        let interval = LinkStateMachine.pingInterval(for: snap.state)
        pingTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in self?.ping() }
    }

    private func burst() {
        guard pathUp, !snap.isTesting else { return }
        lastBurstStart = Date()
        snap.isTesting = true
        publish()
        Task { @MainActor in
            do {
                let r = try await Burst.run()
                minuteBurst = r.mbps
                minuteBytes += r.bytesUsed
                snap.burst = (r.mbps, Date())
                Log.write(String(format: "burst %.1f Mbps on %@", r.mbps, snap.info.label))
            } catch {
                testFailed(error)
            }
            // Charge the payload estimate even on failure: some or all of it may have been sent.
            minuteBytes += UploadBurst.estimatedBytes
            do {
                let r = try await UploadBurst.run()
                minuteUpload = r.mbps
                snap.upload = (r.mbps, Date())
                Log.write(String(format: "upload %.1f Mbps on %@", r.mbps, snap.info.label))
            } catch {
                testFailed(error, upload: true)
            }
            if let failure = snap.lastFailedTest, failure.at < lastBurstStart { snap.lastFailedTest = nil }
            snap.testCompletedAt = Date()
            snap.isTesting = false
            publish()
        }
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

    /// A failed speed test is evidence of a broken connection: log it, count it as a failed probe, re-check now.
    private func testFailed(_ error: Error, upload: Bool = false) {
        let text = "\(upload ? "upload" : "download") speed test failed: \(Self.shortError(error))"
        if upload { minuteUploadFailed = true }
        else { minuteBurstFailed = true; minuteBytes += Burst.tlsOverheadEstimate }
        snap.lastFailedTest = (Date(), text)
        record(event: text, testFailed: true)
        apply(pingOK: false)
        ping()
    }

    static func shortError(_ error: Error) -> String {
        let ns = error as NSError
        return ns.domain == NSURLErrorDomain ? ns.localizedDescription : "\(error)"
    }

    private func record(event text: String, testFailed: Bool = false) {
        events.append(ConnectionEvent(t: Date(), state: snap.state, link: snap.info.label, note: text, testFailed: testFailed ? true : nil))
        snap.lastEventText = text
        Log.write(String(format: "event: %@ [%@]", text, snap.info.label))
        publish()
    }

    private func closeMinute() {
        let w = meter.closeWindow()
        samples.append(Sample(
            t: Date(), state: snap.state, pingMs: minutePing, rxPeakMbps: w.peak, rxAvgMbps: w.rxAvg,
            txAvgMbps: w.txAvg, burstMbps: minuteBurst, bytesUsed: minuteBytes, link: snap.info.label,
            burstFailed: minuteBurstFailed ? true : nil, pingFails: minutePingFails > 0 ? minutePingFails : nil,
            uploadMbps: minuteUpload, uploadFailed: minuteUploadFailed ? true : nil
        ))
        (minutePing, minuteBurst, minuteUpload, minuteBytes, minuteBurstFailed, minuteUploadFailed, minutePingFails) = (nil, nil, nil, 0, false, false, 0)
        snap.liveRxMbps = 0
        publish()
    }

    private func publish() {
        let from = Date().addingTimeInterval(-Self.chartWindow)
        snap.samples = samples.since(from)
        snap.events = events.since(from)
        snap.stability = Stability.rate(state: snap.state, samples: snap.samples, events: snap.events)
        let pending: TestResult? = minuteBurst.map { TestResult(at: snap.burst?.at ?? Date(), mbps: $0) }
            ?? (minuteBurstFailed ? TestResult(at: snap.lastFailedTest?.at ?? Date(), mbps: nil) : nil)
        snap.recentTests = SpeedHistoryView.recent(from: samples.items, pending: pending)
        let today = samples.since(Calendar.current.startOfDay(for: Date()))
        let testMinutes = today.filter { $0.burstMbps != nil || $0.burstFailed == true || $0.uploadMbps != nil || $0.uploadFailed == true }
        snap.testsToday = testMinutes.count
        snap.testBytesToday = testMinutes.reduce(0) { $0 + $1.bytesUsed }
        snap.bytesToday = samples.since(Calendar.current.startOfDay(for: Date())).reduce(minuteBytes) { $0 + $1.bytesUsed }
        onChange?(snap)
        statusFile.write(snap)
    }
}

import Foundation

/// Machine-readable live status for Claude and scripts:
/// ~/Library/Application Support/speedwidget/status.json, rewritten atomically on every change.
struct Status: Codable {
    struct Wifi: Codable { let rssiDbm: Int; let noiseDbm: Int; let linkMbps: Double; let channel: Int; let band: String }
    struct Window: Codable { let hours: Int; let medianPingMs: Double?; let maxObservedMbps: Double; let maxBurstMbps: Double?; let failedTests: Int; let minutesOffline: Int; let minutesNoInternet: Int }

    let updatedAt: Date
    let state: String
    let stateSince: Date
    let lastEvent: String
    let network: String
    let interface: String
    let kind: String
    let metered: Bool
    let iPhoneHotspot: Bool
    let gateway: String
    let wifi: Wifi?
    let publicIP: String
    let cloudflareLocation: String
    let pingMs: Double?
    let burstMbps: Double?
    let burstAt: Date?
    let uploadMbps: Double?
    let uploadAt: Date?
    let idleLatencyMs: Double?
    let responsivenessRpm: Double?
    let measurementSource: String
    /// ISO 8601 with fractional seconds so subsecond CLI tests cannot be mistaken for stale results.
    let testCompletedAt: String?
    let testing: Bool
    /// Unknown: the system test does not document complete byte accounting.
    let widgetBytesToday: Int?
    let reachabilityBytesToday: Int
    let last6h: Window
    let stability: StabilityRating?
    let lastFailedTest: String?
    let lastFailedTestAt: Date?
    let files: [String: String]
}

final class StatusFile {
    static let name = "status.json"
    let url = defaultStoreDirectory().appendingPathComponent(StatusFile.name)

    func write(_ s: Snapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(Self.status(from: s)) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func status(from s: Snapshot) -> Status {
        let wifi = s.info.wifi.map { Status.Wifi(rssiDbm: $0.rssi, noiseDbm: $0.noise, linkMbps: $0.txRate, channel: $0.channel, band: $0.band) }
        let dir = defaultStoreDirectory()
        return Status(
            updatedAt: Date(), state: s.state.rawValue, stateSince: s.stateSince, lastEvent: s.lastEventText,
            network: s.info.label, interface: s.info.interface, kind: s.info.kind, metered: s.info.isMetered,
            iPhoneHotspot: s.info.isHotspot, gateway: s.info.gateway, wifi: wifi, publicIP: s.info.publicIP,
            cloudflareLocation: s.info.location, pingMs: s.pingMs, burstMbps: s.burst?.mbps, burstAt: s.burst?.at,
            uploadMbps: s.upload?.mbps, uploadAt: s.upload?.at,
            idleLatencyMs: s.idleLatencyMs, responsivenessRpm: s.responsivenessRpm, measurementSource: "networkQuality",
            testCompletedAt: s.testCompletedAt?.ISO8601Format(.init(includingFractionalSeconds: true)),
            testing: s.isTesting, widgetBytesToday: nil, reachabilityBytesToday: s.bytesToday, last6h: window(s.samples),
            stability: s.stability, lastFailedTest: s.lastFailedTest?.text, lastFailedTestAt: s.lastFailedTest?.at,
            files: ["history": dir.appendingPathComponent("history.jsonl").path,
                    "events": dir.appendingPathComponent("events.jsonl").path]
        )
    }

    static func window(_ samples: [Sample]) -> Status.Window {
        let pings = samples.compactMap(\.pingMs).sorted()
        return Status.Window(
            hours: 6, medianPingMs: pings.isEmpty ? nil : pings[pings.count / 2],
            maxObservedMbps: samples.map(\.rxPeakMbps).max() ?? 0,
            maxBurstMbps: samples.compactMap(\.burstMbps).max(),
            failedTests: samples.filter { $0.burstFailed == true || $0.uploadFailed == true }.count,
            minutesOffline: samples.filter { $0.state == .offline }.count,
            minutesNoInternet: samples.filter { $0.state == .noInternet }.count
        )
    }
}

import AppKit

/// Renders the real widget with FICTIONAL data (documentation IP 203.0.113.7) to docs/widget.png for the README.
/// Run: see test.sh. Uses a throwaway data dir and no window, so nothing real is touched.
@main enum ReadmeRender {
    static let now = Date()

    static func main() {
        setenv("SPEEDWIDGET_DIR", FileManager.default.temporaryDirectory.appendingPathComponent("speedwidget-readme").path, 1)
        setenv("SPEEDWIDGET_HEADLESS", "1", 1)
        _ = NSApplication.shared
        let controller = WidgetController(monitor: Monitor())
        let snap = snapshot()
        controller.render(snap)
        let card = controller.card
        card.layoutForHeight(ceil(card.fittingHeight))
        card.layoutSubtreeIfNeeded()
        let rep = card.bitmapImageRepForCachingDisplay(in: card.bounds)!
        card.cacheDisplay(in: card.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "docs/widget.png"))
        print("PASS rendered docs/widget.png (\(Int(card.bounds.width))x\(Int(card.bounds.height)) pt, fictional data)")
    }

    /// 6 hours of made-up minutes: evening traffic, one 3-minute outage, hourly speed tests, one failed test.
    static func samples() -> [Sample] {
        (1...360).reversed().map { m in
            let outage = (128...130).contains(m)
            let burst: Double? = m % 60 == 5 && !outage ? [48, 52, 45, 61, 55, 58][m / 60 % 6] : nil
            let traffic = m % 47 < 6 ? 30 + Double(m % 13) : Double(m % 7) * 0.8
            return Sample(t: now.addingTimeInterval(-Double(m) * 60), state: outage ? .noInternet : .online,
                          pingMs: outage ? nil : 22 + Double(m % 9) * 2 + (m % 71 == 0 ? 140 : 0),
                          rxPeakMbps: outage ? 0 : traffic, rxAvgMbps: traffic / 6, txAvgMbps: 0.4,
                          burstMbps: burst, bytesUsed: burst == nil ? 250 : 262_250, link: "Wi-Fi",
                          burstFailed: m == 129 ? true : nil, pingFails: outage ? 6 : nil)
        }
    }

    static func snapshot() -> Snapshot {
        var s = Snapshot()
        s.samples = samples()
        s.state = .online
        s.stateSince = now.addingTimeInterval(-125 * 60)
        s.lastEventText = "back online (down 3 min)"
        s.info.interface = "en0"; s.info.kind = "Wi-Fi"; s.info.gateway = "192.168.1.1"
        s.info.wifi = WifiInfo(rssi: -58, noise: -92, txRate: 573, channel: 36, band: "5 GHz")
        s.info.publicIP = "203.0.113.7"; s.info.location = "VIE AT"
        s.pingMs = 24
        s.recentTests = SpeedHistoryView.recent(from: s.samples, pending: nil)
        s.burst = s.recentTests.last.flatMap { t in t.mbps.map { ($0, t.at) } }
        let today = s.samples.filter { $0.burstMbps != nil || $0.burstFailed == true }
        (s.testsToday, s.testBytesToday) = (today.count, today.reduce(0) { $0 + $1.bytesUsed })
        s.bytesToday = s.samples.reduce(0) { $0 + $1.bytesUsed }
        s.stability = Stability.rate(state: .online, samples: s.samples, events: [], now: now)
        return s
    }
}

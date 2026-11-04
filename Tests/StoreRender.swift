import AppKit

/// Renders the real widget in several FICTIONAL states at 3x for the App Store screenshots:
/// marketing/aso/captures/<name>.png. No network, throwaway data dir, no window shown.
/// Run: bash marketing/aso/render-captures.sh
@main enum StoreRender {
    static let scale: CGFloat = 3
    static let outDir = URL(fileURLWithPath: "marketing/aso/captures")

    static func main() {
        setenv("SPEEDWIDGET_DIR", FileManager.default.temporaryDirectory.appendingPathComponent("speedwidget-store").path, 1)
        setenv("SPEEDWIDGET_HEADLESS", "1", 1)
        _ = NSApplication.shared
        try! FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        render("online", FictionalData.snapshot())
        render("hotspot", hotspot())
        render("down", down())
        render("wifi-tip", FictionalData.snapshot()) { card in
            card.tips.set(card.radioRow, InfoText.rssi(-58, band: "5 GHz", channel: 36, linkMbps: 573))
            card.showTip(at: card.convert(NSPoint(x: 60, y: card.radioRow.bounds.midY), from: card.radioRow))
        }
        render("ping-tip", FictionalData.snapshot()) { card in
            card.showTip(at: card.convert(NSPoint(x: card.pingBlock.bounds.midX, y: card.pingBlock.bounds.midY), from: card.pingBlock))
        }
    }

    /// iPhone hotspot with Low Data Mode: the case speedwidget is built for.
    static func hotspot() -> Snapshot {
        var s = FictionalData.snapshot()
        s.info.gateway = "172.20.10.1"
        s.info.isMetered = true
        s.info.wifi = WifiInfo(rssi: -52, noise: -94, txRate: 286, channel: 149, band: "5 GHz")
        s.lastEventText = "network: iPhone hotspot"
        s.stateSince = FictionalData.now.addingTimeInterval(-42 * 60)
        return s
    }

    /// Connected, but the internet behind it is gone (e.g. a hotspot out of mobile data).
    static func down() -> Snapshot {
        var s = FictionalData.snapshot()
        let now = FictionalData.now
        let outage = (1...4).map { m in
            Sample(t: now.addingTimeInterval(-Double(m) * 60), state: .noInternet, pingMs: nil, rxPeakMbps: 0, rxAvgMbps: 0,
                   txAvgMbps: 0, burstMbps: nil, bytesUsed: 250, link: "Wi-Fi", burstFailed: m == 2 ? true : nil, pingFails: 6)
        }
        s.samples = Array(s.samples.dropLast(4)) + outage.reversed()
        s.state = .noInternet
        s.stateSince = now.addingTimeInterval(-4 * 60)
        s.lastEventText = "speed test failed: timed out"
        s.pingMs = nil
        let events = [ConnectionEvent(t: s.stateSince, state: .noInternet, link: "Wi-Fi", note: "no internet")]
        s.stability = Stability.rate(state: .noInternet, samples: s.samples, events: events, now: now)
        return s
    }

    static func render(_ name: String, _ snap: Snapshot, prepare: (CardView) -> Void = { _ in }) {
        let controller = WidgetController(monitor: Monitor())
        let card = controller.card
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: CardView.width, height: 900),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = card
        controller.render(snap)
        card.layoutForHeight(ceil(card.fittingHeight))
        window.setContentSize(card.frame.size)
        card.layoutSubtreeIfNeeded()
        prepare(card)
        let size = card.bounds.size
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        card.cacheDisplay(in: card.bounds, to: rep)
        let url = outDir.appendingPathComponent("\(name).png")
        try! rep.representation(using: .png, properties: [:])!.write(to: url)
        print("PASS \(url.path) \(rep.pixelsWide)x\(rep.pixelsHigh)")
    }
}

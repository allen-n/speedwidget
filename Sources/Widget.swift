import AppKit

/// Borderless window on the desktop layer (under all windows, on every Space) that shows a CardView.
final class WidgetController: NSObject {
    static let margin: CGFloat = 24
    static let runNowNotification = Notification.Name("io.github.franzenzenhofer.speedwidget.runNow")
    /// SPEEDWIDGET_HEADLESS=1 runs the monitor without showing a window (tests).
    static let headless = ProcessInfo.processInfo.environment["SPEEDWIDGET_HEADLESS"] == "1"

    private let window: NSWindow
    private let monitor: Monitor
    let card = CardView()

    init(monitor: Monitor) {
        self.monitor = monitor
        window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        super.init()
        configureWindow()
        card.onClick = { [weak self] point in self?.clicked(at: point) }
        window.contentView = card
        monitor.onChange = { [weak self] snap in self?.render(snap) }
    }

    func start() {
        if !Self.headless { window.orderFront(nil) }
        // Sandboxed apps may only post/observe distributed notifications with userInfo nil (CLI.swift posts nil).
        DistributedNotificationCenter.default().addObserver(forName: Self.runNowNotification, object: nil, queue: .main) { [weak self] _ in
            self?.monitor.runNow(trigger: "run-now notification")
        }
        monitor.start()
    }

    func render(_ s: Snapshot) {
        let stateColor: NSColor = s.state == .online ? .systemGreen : s.state == .offline ? .systemRed : .systemOrange
        card.dot.layer?.backgroundColor = stateColor.cgColor
        card.stateLabel.stringValue = s.state.text.capitalized
        card.headerIcon.image = NSImage(systemSymbolName: s.state == .online ? "gauge.with.dots.needle.67percent" : "gauge.with.dots.needle.0percent", accessibilityDescription: nil)
        let since = "\(s.state.text.capitalized) since \(Self.time(s.stateSince))"
        card.eventLabel.stringValue = s.lastEventText == s.state.text ? since : "\(since) · last: \(s.lastEventText)"
        renderStability(s.stability)
        card.speedNumber.stringValue = s.burst.map { $0.mbps >= 10 ? String(format: "%.0f", $0.mbps) : String(format: "%.1f", $0.mbps) } ?? "--"
        card.speedUnit.stringValue = "Mbps"
        card.pingNumber.stringValue = s.pingMs.map { "\(Int($0)) ms" } ?? "-- ms"
        card.speedCaption.stringValue = s.isTesting ? "Testing now (256 KB)..."
            : s.burst.map { "Download, 256 KB test at \(Self.time($0.at))" } ?? "Download, click the card to test"
        let networkIcon = s.info.isHotspot ? "iphone" : s.info.kind == "Ethernet" ? "cable.connector" : "network"
        card.networkRow.set(networkIcon, s.info.label)
        card.radioRow.set(s.info.wifi == nil ? "point.3.connected.trianglepath.dotted" : "antenna.radiowaves.left.and.right", s.info.radioLine)
        card.publicRow.set("mappin.and.ellipse", s.info.publicLine)
        let other = max(s.bytesToday - s.testBytesToday, 0)
        card.footerRow.set("leaf", "used \(Self.kb(s.bytesToday)) today: \(s.testsToday) speed test\(s.testsToday == 1 ? "" : "s") \(Self.kb(s.testBytesToday)), pings \(Self.kb(other)) · click to test")
        let span = ChartView.span(for: s.samples)
        card.historyTitle.stringValue = "HISTORY · LAST \(Self.duration(span).uppercased())"
        card.chart.span = span
        card.chart.samples = s.samples
        card.speedHistory.tests = s.recentTests
        registerTips(s)
        card.chart.latestPingMs = s.pingMs
        fitWindow()
    }

    /// Grow/shrink to the content height, keeping the top-right corner in place.
    private func fitWindow() {
        let h = ceil(card.fittingHeight)
        guard abs(window.frame.height - h) > 0.5, let screen = NSScreen.main?.visibleFrame else { return }
        let origin = NSPoint(x: screen.maxX - CardView.width - Self.margin, y: screen.maxY - h - Self.margin)
        window.setFrame(NSRect(origin: origin, size: NSSize(width: CardView.width, height: h)), display: true)
        card.layoutForHeight(h)
    }

    private static func duration(_ t: TimeInterval) -> String {
        t >= 3600 ? String(format: "%.0f h", t / 3600) : "\(Int(t / 60)) min"
    }

    /// Click on the public IP copies it; a click anywhere else runs a speed test.
    private func clicked(at point: NSPoint) {
        let ip = monitor.snap.info.publicIP
        if card.publicRow.bounds.contains(card.publicRow.convert(point, from: card)), !ip.isEmpty {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(ip, forType: .string)
            Log.write("copied public IP \(ip)")
            card.flash(["Copied \(ip)", "The public IP is now in your clipboard."], at: point)
            return
        }
        monitor.runNow(trigger: "click")
    }

    /// Every number gets a mouse-over: what it is, good / bad values, verdict for the current value.
    private func registerTips(_ s: Snapshot) {
        let t = card.tips
        let stateTip: InfoText.Tip = ["\(s.state.text.capitalized) since \(Self.time(s.stateSince))",
            "Online: pings to Cloudflare answer. No internet: connected to a network, but 2 pings in a row failed. Offline: no network at all.",
            "Last event: \(s.lastEventText)"]
        t.set(card.headerBlock, stateTip)
        t.set(card.eventLabel, stateTip)
        t.set(card.speedBlock, InfoText.download(s.burst?.mbps))
        t.set(card.speedCaption, InfoText.download(s.burst?.mbps))
        t.set(card.pingBlock, InfoText.ping(s.pingMs))
        t.set(card.speedHistory) { [weak card] p in card?.speedHistory.test(atX: p.x).map(InfoText.speedTest) }
        if let r = s.stability {
            let st = InfoText.stability(score: r.score, label: r.label)
            for v in [card.stabilityBadge, card.stabilityTitle, card.stabilityText] as [NSView] { t.set(v, st) }
            let cellTips: [InfoText.Tip] = [
                InfoText.count("Drops", r.drops, what: "Times the connection was lost (no internet or offline), not counting Mac sleep or network switches."),
                InfoText.count("Down", r.downMinutes, what: "Minutes without working internet.", unit: " min"),
                InfoText.count("Lost pings", r.lostPings, what: "Pings (sent once a minute, every 10 s while down) that got no answer."),
                InfoText.count("Failed tests", r.failedTests, what: "Speed tests that did not finish - often the first sign the connection broke."),
                InfoText.pingStat("Ping median", r.pingMedianMs, what: "The typical ping: half of all pings were faster, half slower."),
                InfoText.pingStat("Ping p90", r.pingP90Ms, what: "90% of pings were faster than this. Shows the spikes: far above the median = jittery connection."),
            ]
            for (cell, tip) in zip(card.stabilityGrid.cells, cellTips) { t.set(cell.0, tip); t.set(cell.1, tip) }
        }
        t.set(card.networkRow, InfoText.network(label: s.info.label, gateway: s.info.gateway, metered: s.info.isMetered))
        if let w = s.info.wifi { t.set(card.radioRow, InfoText.rssi(w.rssi, band: w.band, channel: w.channel, linkMbps: w.txRate)) }
        t.set(card.publicRow, InfoText.publicIP(s.info.publicIP, location: s.info.location))
        t.set(card.footerRow, InfoText.dataUsed(total: s.bytesToday, tests: s.testsToday, testBytes: s.testBytesToday))
    }

    private func renderStability(_ r: StabilityRating?) {
        guard let r else { return }
        let color: NSColor = r.label == "stable" ? .systemGreen : r.label == "unstable" ? .systemOrange : .systemRed
        card.stabilityBadge.stringValue = "● \(r.label == "down" ? "Down" : r.label.capitalized + " connection")"
        card.stabilityText.stringValue = Stability.explain(r)
        let fullHour = Date().timeIntervalSince(r.since) >= Stability.window - 60
        card.stabilityTitle.stringValue = fullHour ? "STABILITY · LAST HOUR" : "STABILITY · SINCE \(Self.time(r.since))"
        card.stabilityBadge.textColor = color
        let ms = { (v: Double?) in v.map { "\(Int($0)) ms" } ?? "-" }
        card.stabilityGrid.set([
            ("Drops", "\(r.drops)"), ("Down", "\(r.downMinutes) min"),
            ("Lost pings", "\(r.lostPings)"), ("Failed tests", "\(r.failedTests)"),
            ("Ping median", ms(r.pingMedianMs)), ("Ping p90", ms(r.pingP90Ms)),
        ])
    }

    private func configureWindow() {
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.acceptsMouseMovedEvents = true
        window.setFrame(NSRect(x: 0, y: 0, width: CardView.width, height: 600), display: false)
    }

    private static func time(_ date: Date) -> String {
        DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
    }

    private static func kb(_ bytes: Int) -> String {
        bytes >= 1_000_000 ? String(format: "%.1f MB", Double(bytes) / 1e6) : "\(max(bytes / 1000, bytes > 0 ? 1 : 0)) KB"
    }
}

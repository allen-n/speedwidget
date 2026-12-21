import AppKit

/// Design B: two strips over the last 6 h.
/// Download strip: light blue bars = real traffic peak per minute (0 bytes), blue dots = manual speed tests, red x = failed test.
/// Ping strip: thin line. Pink band = offline, peach band = connected but no internet.
final class ChartView: NSView {
    static let font = NSFont.systemFont(ofSize: 16)
    static let boldFont = NSFont.systemFont(ofSize: 16, weight: .bold)
    static let rowText: CGFloat = 22
    static let offlineColor = NSColor.systemRed.withAlphaComponent(0.22)
    static let noInternetColor = NSColor.systemOrange.withAlphaComponent(0.28)
    static let trafficColor = NSColor.systemBlue.withAlphaComponent(0.45)
    static let burstColor = NSColor.systemBlue
    static let pingColor = NSColor(white: 0.15, alpha: 1)
    static let gray = NSColor(white: 0.42, alpha: 1)

    var samples: [Sample] = [] { didSet { needsDisplay = true } }
    /// x of the mouse while hovering (see ChartHover.swift)
    var hoverX: CGFloat? { didSet { needsDisplay = true } }
    var latestPingMs: Double? { didSet { needsDisplay = true } }
    var span: TimeInterval = Monitor.chartWindow

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width
        let stripH = (bounds.height - 3 * Self.rowText - 12) / 2
        let speedRect = NSRect(x: 0, y: Self.rowText + 2, width: w, height: stripH)
        let pingTitleY = speedRect.maxY + 6
        let pingRect = NSRect(x: 0, y: pingTitleY + Self.rowText + 2, width: w, height: stripH)
        drawSpeed(in: speedRect)
        drawPing(in: pingRect, titleY: pingTitleY)
        let start = Date().addingTimeInterval(-span)
        text(DateFormatter.localizedString(from: start, dateStyle: .none, timeStyle: .short), NSPoint(x: 0, y: pingRect.maxY + 4), Self.font, Self.gray)
        textRight("now", y: pingRect.maxY + 4, Self.font, Self.gray)
        drawHover()
    }

    func x(_ t: Date) -> CGFloat {
        CGFloat(t.timeIntervalSince(Date().addingTimeInterval(-span)) / span) * bounds.width
    }

    private var minuteWidth: CGFloat { max(bounds.width / CGFloat(span / 60) - 0.5, 1) }

    /// y for value v in a flipped strip (bottom = 0).
    private func y(_ v: Double, top: Double, in r: NSRect) -> CGFloat {
        r.maxY - r.height * CGFloat(min(v / top, 1))
    }

    private func drawBands(in r: NSRect) {
        for s in samples where s.state != .online {
            (s.state == .offline ? Self.offlineColor : Self.noInternetColor).setFill()
            NSRect(x: x(s.t) - minuteWidth, y: r.minY, width: minuteWidth + 0.5, height: r.height).fill()
        }
    }

    private func drawSpeed(in r: NSRect) {
        let top = Self.niceCeiling(samples.map { max($0.rxPeakMbps, $0.burstMbps ?? 0) }.max() ?? 0)
        text("Download", NSPoint(x: 0, y: 0), Self.boldFont, .black)
        textRight("\(Int(top)) Mbps", y: 0, Self.font, Self.gray)
        drawBaseline(r)
        drawBands(in: r)
        Self.trafficColor.setFill()
        for s in samples where s.rxPeakMbps > 0 {
            let top = y(s.rxPeakMbps, top: top, in: r)
            NSRect(x: x(s.t) - minuteWidth, y: top, width: minuteWidth, height: r.maxY - top).fill()
        }
        Self.burstColor.setFill()
        for s in samples {
            guard let mbps = s.burstMbps else { continue }
            NSBezierPath(ovalIn: NSRect(x: x(s.t) - 4, y: y(mbps, top: top, in: r) - 4, width: 8, height: 8)).fill()
        }
        for s in samples where s.burstFailed == true { drawCross(at: NSPoint(x: x(s.t), y: r.minY + 7)) }
    }

    private func drawPing(in r: NSRect, titleY: CGFloat) {
        text("Ping", NSPoint(x: 0, y: titleY), Self.boldFont, .black)
        if let latest = latestPingMs { textRight("\(Int(latest)) ms", y: titleY, Self.font, Self.gray) }
        drawBaseline(r)
        drawBands(in: r)
        let pings = samples.compactMap { s in s.pingMs.map { (s.t, $0) } }
        let top = Self.niceCeiling(pings.map(\.1).max() ?? 0)
        let path = NSBezierPath()
        path.lineWidth = 1.5
        path.lineJoinStyle = .round
        for (i, p) in pings.enumerated() {
            let point = NSPoint(x: x(p.0), y: y(p.1, top: top, in: r))
            let gap = i == 0 || p.0.timeIntervalSince(pings[i - 1].0) > 180
            gap ? path.move(to: point) : path.line(to: point)
        }
        Self.pingColor.setStroke()
        path.stroke()
    }

    private func drawBaseline(_ r: NSRect) {
        NSColor(white: 0.85, alpha: 1).setFill()
        NSRect(x: 0, y: r.maxY - 1, width: r.width, height: 1).fill()
    }

    private func drawCross(at c: NSPoint) {
        let cross = NSBezierPath()
        cross.lineWidth = 2.5
        cross.move(to: NSPoint(x: c.x - 5, y: c.y - 5)); cross.line(to: NSPoint(x: c.x + 5, y: c.y + 5))
        cross.move(to: NSPoint(x: c.x - 5, y: c.y + 5)); cross.line(to: NSPoint(x: c.x + 5, y: c.y - 5))
        NSColor.systemRed.setStroke()
        cross.stroke()
    }

    private func text(_ s: String, _ p: NSPoint, _ font: NSFont, _ color: NSColor) {
        NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color]).draw(at: p)
    }

    private func textRight(_ s: String, y: CGFloat, _ font: NSFont, _ color: NSColor) {
        let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
        a.draw(at: NSPoint(x: bounds.width - a.size().width, y: y))
    }

    /// Axis span: the time we actually have data for, at least 30 min, at most 6 h.
    static func span(for samples: [Sample], now: Date = Date()) -> TimeInterval {
        let have = samples.first.map { now.timeIntervalSince($0.t) + 60 } ?? 0
        return min(max(have, 30 * 60), Monitor.chartWindow)
    }

    /// Rounds up to 1, 2, 5 x 10^n so axis maxima read cleanly.
    static func niceCeiling(_ value: Double) -> Double {
        guard value > 1 else { return 1 }
        let magnitude = pow(10, floor(log10(value)))
        return [1.0, 2, 5, 10].map { $0 * magnitude }.first { $0 >= value } ?? value
    }
}

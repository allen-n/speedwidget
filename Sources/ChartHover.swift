import AppKit

/// Mouse-over details for the history chart: a guide line and a box with everything known about that minute.
extension ChartView {
    static let tipFont = NSFont.systemFont(ofSize: 16)
    static let tipBold = NSFont.systemFont(ofSize: 16, weight: .bold)
    static let tipPadding: CGFloat = 10
    static let tipLine: CGFloat = 21

    /// The sample whose minute is closest to x (within 3 minutes), nil if none.
    func sample(atX px: CGFloat) -> Sample? {
        let t = Date().addingTimeInterval(-span + Double(px / max(bounds.width, 1)) * span)
        let best = samples.min { abs($0.t.timeIntervalSince(t)) < abs($1.t.timeIntervalSince(t)) }
        guard let best, abs(best.t.timeIntervalSince(t)) <= 180 else { return nil }
        return best
    }

    /// Detail lines for one minute. First line is the title.
    static func tooltipLines(for s: Sample) -> [String] {
        let time = DateFormatter.localizedString(from: s.t.addingTimeInterval(-60), dateStyle: .none, timeStyle: .short)
        var lines = ["\(time) · \(s.state.text)"]
        lines.append(String(format: "Traffic peak %.1f · avg %.1f Mbps", s.rxPeakMbps, s.rxAvgMbps))
        lines.append(String(format: "Upload avg %.2f Mbps", s.txAvgMbps))
        if let b = s.burstMbps { lines.append(String(format: "Speed test %.1f Mbps", b)) }
        if s.burstFailed == true { lines.append("Speed test FAILED") }
        if let p = s.pingMs { lines.append("Ping \(Int(p)) ms") }
        if let lost = s.pingFails { lines.append("Lost pings \(lost)") }
        if s.pingMs == nil && s.pingFails == nil { lines.append("No ping this minute") }
        lines.append(s.link)
        lines.append("Data used \(s.bytesUsed / 1000) KB")
        return lines
    }

    func installHoverTracking() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        installHoverTracking()
    }

    override func mouseMoved(with event: NSEvent) { hoverX = convert(event.locationInWindow, from: nil).x }
    override func mouseEntered(with event: NSEvent) { hoverX = convert(event.locationInWindow, from: nil).x }
    override func mouseExited(with event: NSEvent) { hoverX = nil }

    /// Called at the end of draw(): guide line + detail box, kept inside the chart bounds.
    func drawHover() {
        guard let hx = hoverX, let s = sample(atX: hx) else { return }
        let sx = x(s.t)
        NSColor(white: 0.3, alpha: 0.6).setFill()
        NSRect(x: sx - 0.5, y: 0, width: 1, height: bounds.height).fill()

        let lines = Self.tooltipLines(for: s)
        let attrs = lines.enumerated().map { i, l in
            NSAttributedString(string: l, attributes: [.font: i == 0 ? Self.tipBold : Self.tipFont, .foregroundColor: NSColor.black])
        }
        let w = (attrs.map { $0.size().width }.max() ?? 0) + 2 * Self.tipPadding
        let h = CGFloat(lines.count) * Self.tipLine + 2 * Self.tipPadding
        let left = sx + 12 + w <= bounds.width ? sx + 12 : sx - 12 - w
        let box = NSRect(x: min(max(1, left), bounds.width - w - 1), y: max(1, (bounds.height - h) / 2), width: w, height: h)
        let path = NSBezierPath(roundedRect: box, xRadius: 10, yRadius: 10)
        NSColor.white.setFill()
        path.fill()
        NSColor(white: 0.8, alpha: 1).setStroke()
        path.stroke()
        for (i, a) in attrs.enumerated() {
            a.draw(at: NSPoint(x: box.minX + Self.tipPadding, y: box.minY + Self.tipPadding + CGFloat(i) * Self.tipLine))
        }
    }
}

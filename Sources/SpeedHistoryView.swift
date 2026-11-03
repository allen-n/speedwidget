import AppKit

/// One speed test result for the history strip. mbps nil = test failed.
struct TestResult: Equatable {
    let at: Date
    let mbps: Double?
}

/// Last N speed tests as bars: value above, time below, failed tests as a red "fail" bar.
final class SpeedHistoryView: NSView {
    static let maxBars = 6
    static let font = NSFont.systemFont(ofSize: 16)
    static let boldFont = NSFont.systemFont(ofSize: 16, weight: .semibold)
    static let textRow: CGFloat = 21

    var tests: [TestResult] = [] { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }

    /// Last `maxBars` tests, oldest first.
    static func recent(from samples: [Sample], pending: TestResult?) -> [TestResult] {
        var all = samples.compactMap { s -> TestResult? in
            if let m = s.burstMbps { return TestResult(at: s.t, mbps: m) }
            return s.burstFailed == true ? TestResult(at: s.t, mbps: nil) : nil
        }
        if let pending { all.append(pending) }
        return Array(all.suffix(maxBars))
    }

    /// The test whose bar slot contains x.
    func test(atX x: CGFloat) -> TestResult? {
        let i = Int(x / (bounds.width / CGFloat(Self.maxBars)))
        return tests.indices.contains(i) ? tests[i] : nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !tests.isEmpty else {
            label("No speed tests yet - click the card", at: NSPoint(x: 0, y: 0), font: Self.font, color: CardView.gray)
            return
        }
        let slot = bounds.width / CGFloat(Self.maxBars)
        let barTop = Self.textRow + 2, barBottom = bounds.height - Self.textRow - 2
        let top = ChartView.niceCeiling(tests.compactMap(\.mbps).max() ?? 1)
        NSColor(white: 0.85, alpha: 1).setFill()
        NSRect(x: 0, y: barBottom, width: bounds.width, height: 1).fill()
        for (i, t) in tests.enumerated() {
            let cx = slot * (CGFloat(i) + 0.5)
            let height = t.mbps.map { max(CGFloat($0 / top) * (barBottom - barTop), 3) } ?? (barBottom - barTop)
            let bar = NSRect(x: cx - slot * 0.3, y: barBottom - height, width: slot * 0.6, height: height)
            (t.mbps == nil ? NSColor.systemRed.withAlphaComponent(0.25) : CardView.blue.withAlphaComponent(i == tests.count - 1 ? 1 : 0.55)).setFill()
            NSBezierPath(roundedRect: bar, xRadius: 4, yRadius: 4).fill()
            let value = t.mbps.map { $0 >= 10 ? String(format: "%.0f", $0) : String(format: "%.1f", $0) } ?? "fail"
            centered(value, cx: cx, y: max(bar.minY - Self.textRow, 0), font: Self.boldFont, color: t.mbps == nil ? .systemRed : .black)
            let time = DateFormatter.localizedString(from: t.at, dateStyle: .none, timeStyle: .short)
            centered(time, cx: cx, y: barBottom + 3, font: Self.font, color: CardView.gray)
        }
    }

    private func centered(_ s: String, cx: CGFloat, y: CGFloat, font: NSFont, color: NSColor) {
        let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
        let w = a.size().width
        a.draw(at: NSPoint(x: min(max(cx - w / 2, 0), bounds.width - w), y: y))
    }

    private func label(_ s: String, at p: NSPoint, font: NSFont, color: NSColor) {
        NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color]).draw(at: p)
    }
}

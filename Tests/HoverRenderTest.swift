import AppKit
/// Renders ChartView with a hover position into build/hover-render.png and checks the tooltip content.
@main enum HoverRenderTest {
    static func makeSample(_ m: Int) -> Sample {
        let bad = m == 20
        let minute = Double(m)
        let ping: Double? = bad ? nil : 100 + Double(m % 7) * 40
        let burst: Double? = m % 6 == 0 ? 8.5 : nil
        return Sample(t: Date().addingTimeInterval(-minute * 60), state: bad ? .noInternet : .online,
                      pingMs: ping, rxPeakMbps: Double(m % 9) * 2, rxAvgMbps: Double(m % 5) * 0.3,
                      txAvgMbps: 0.12, burstMbps: burst, bytesUsed: 1250, link: "iPhone hotspot · metered",
                      burstFailed: bad ? true : nil, pingFails: bad ? 3 : nil)
    }

    static func main() {
        _ = NSApplication.shared
        let chart = ChartView(frame: NSRect(x: 0, y: 0, width: 376, height: 180))
        chart.span = 1800
        chart.samples = (1...29).map(makeSample)
        let target = chart.samples.first { $0.burstFailed == true }!
        chart.hoverX = chart.x(target.t)
        let found = chart.sample(atX: chart.hoverX!)
        let lines = found.map(ChartView.tooltipLines) ?? []
        print(lines.joined(separator: " | "))
        guard found?.t == target.t, lines.contains("Speed test FAILED"), lines.contains("Lost pings 3") else { print("FAIL hover lookup"); exit(1) }
        let rep = chart.bitmapImageRepForCachingDisplay(in: chart.bounds)!
        chart.cacheDisplay(in: chart.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/hover-render.png"))
        print("PASS hover finds the minute and lists its details (build/hover-render.png)")
    }
}

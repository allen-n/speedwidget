import AppKit

/// Renders the real widget with FICTIONAL data (documentation IP 203.0.113.7) to docs/widget.png for the README.
/// Run: see test.sh. Uses a throwaway data dir and no window, so nothing real is touched.
@main enum ReadmeRender {
    static func main() {
        setenv("SPEEDWIDGET_DIR", FileManager.default.temporaryDirectory.appendingPathComponent("speedwidget-readme").path, 1)
        setenv("SPEEDWIDGET_HEADLESS", "1", 1)
        _ = NSApplication.shared
        let controller = WidgetController(monitor: Monitor())
        let snap = FictionalData.snapshot()
        controller.render(snap)
        let card = controller.card
        card.layoutForHeight(ceil(card.fittingHeight))
        card.layoutSubtreeIfNeeded()
        let rep = card.bitmapImageRepForCachingDisplay(in: card.bounds)!
        card.cacheDisplay(in: card.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "docs/widget.png"))
        print("PASS rendered docs/widget.png (\(Int(card.bounds.width))x\(Int(card.bounds.height)) pt, fictional data)")
    }
}

import AppKit
/// Real CardView off-screen: hover over the ping number must show the ping tip; render to build/tip-render.png.
@main enum TipRenderTest {
    static func main() {
        _ = NSApplication.shared
        let card = CardView()
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: CardView.width, height: 900),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = card
        card.stateLabel.stringValue = "Online"
        card.speedNumber.stringValue = "31"; card.speedUnit.stringValue = "Mbps"; card.pingNumber.stringValue = "39 ms"
        card.publicRow.set("mappin.and.ellipse", "203.0.113.7 · VIE AT")
        card.layoutForHeight(ceil(card.fittingHeight))
        window.setContentSize(card.frame.size)
        card.layoutSubtreeIfNeeded()
        card.tips.set(card.pingBlock, InfoText.ping(39))
        card.tips.set(card.publicRow, InfoText.publicIP("203.0.113.7", location: "VIE AT"))
        let pingCenter = card.convert(NSPoint(x: card.pingBlock.bounds.midX, y: card.pingBlock.bounds.midY), from: card.pingBlock)
        let tip = card.tips.tip(at: pingCenter, in: card)
        let ipPoint = card.convert(NSPoint(x: 30, y: card.publicRow.bounds.midY), from: card.publicRow)
        let empty = card.tips.tip(at: NSPoint(x: 5, y: 5), in: card)
        guard tip?.first == "Ping: 39 ms · Good", card.tips.tip(at: ipPoint, in: card)?.last == "Click to copy the IP.", empty == nil else {
            print("FAIL tip lookup: \(String(describing: tip?.first))"); exit(1)
        }
        card.showTip(at: pingCenter)
        let rep = card.bitmapImageRepForCachingDisplay(in: card.bounds)!
        card.cacheDisplay(in: card.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/tip-render.png"))
        print("PASS hover tips: ping block -> ping tip, IP row -> copy hint, empty spot -> none (build/tip-render.png)")
    }
}

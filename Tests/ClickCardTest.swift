import AppKit
// Builds ClickCard into an off-screen borderless window and delivers a real left-click NSEvent.
@main enum ClickCardTest {
    static func main() {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 240, height: 128), styleMask: .borderless, backing: .buffered, defer: false)
        let card = ClickCard(frame: NSRect(x: 0, y: 0, width: 240, height: 128))
        card.addSubview(NSTextField(labelWithString: "41 Mbps"))
        var clicks = 0
        card.onClick = { _ in clicks += 1 }
        window.contentView = card
        window.orderFront(nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: 20, y: 20), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            window.sendEvent(e)
        }
        guard clicks == 1 else { print("FAIL clicks=\(clicks)"); exit(1) }
        print("PASS click on card (over a label) fires onClick once")
    }
}

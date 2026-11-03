import AppKit

/// Card view that takes every click inside it, even when the app is not active.
/// onClick gets the click point in the card's own coordinates (so parts of the card can react differently).
class ClickCard: NSView {
    var onClick: ((NSPoint) -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) { onClick?(convert(event.locationInWindow, from: nil)) }
}

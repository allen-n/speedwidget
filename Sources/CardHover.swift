import AppKit

/// Hover handling for the card: one tracking area over the whole card, tips from the HoverTips registry.
extension CardView {
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseMoved(with event: NSEvent) { showTip(at: convert(event.locationInWindow, from: nil)) }
    override func mouseExited(with event: NSEvent) { tipView.hide() }

    func showTip(at point: NSPoint) {
        guard let tip = tips.tip(at: point, in: self) else { return tipView.hide() }
        tipView.show(tip, near: point, in: bounds.insetBy(dx: 6, dy: 6))
    }

    /// Short confirmation in the tip box, hidden after 2 s.
    func flash(_ lines: InfoText.Tip, at point: NSPoint) {
        tipView.show(lines, near: point, in: bounds.insetBy(dx: 6, dy: 6))
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.tipView.hide() }
    }
}

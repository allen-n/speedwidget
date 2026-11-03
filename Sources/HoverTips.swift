import AppKit

/// White rounded box with wrapping 16 px text; first line bold. Drawn on top of the card.
final class TipView: NSView {
    static let width: CGFloat = 360
    static let padding: CGFloat = 12
    private let text = NSTextField(wrappingLabelWithString: "")

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.cgColor
        layer?.cornerRadius = 12
        layer?.borderWidth = 1
        layer?.borderColor = NSColor(white: 0.75, alpha: 1).cgColor
        layer?.shadowOpacity = 0.15
        text.preferredMaxLayoutWidth = Self.width - 2 * Self.padding
        text.maximumNumberOfLines = 0
        addSubview(text)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Shows the lines near `point` (card coordinates), kept fully inside `area`.
    func show(_ lines: InfoText.Tip, near point: NSPoint, in area: NSRect) {
        let body = NSMutableAttributedString()
        let para = NSMutableParagraphStyle()
        para.paragraphSpacing = 6
        for (i, line) in lines.enumerated() {
            let font = NSFont.systemFont(ofSize: 16, weight: i == 0 ? .bold : .regular)
            let color = i == 0 ? Self.verdictColor(line) : NSColor.black
            body.append(NSAttributedString(string: (i == 0 ? "" : "\n") + line,
                                           attributes: [.font: font, .foregroundColor: color, .paragraphStyle: para]))
        }
        text.attributedStringValue = body
        let size = text.sizeThatFits(NSSize(width: text.preferredMaxLayoutWidth, height: .greatestFiniteMagnitude))
        let box = NSSize(width: Self.width, height: ceil(size.height) + 2 * Self.padding)
        text.frame = NSRect(x: Self.padding, y: Self.padding, width: Self.width - 2 * Self.padding, height: ceil(size.height))
        var origin = NSPoint(x: point.x - box.width / 2, y: point.y - box.height - 18)
        if origin.y < area.minY { origin.y = point.y + 18 }
        origin.x = min(max(origin.x, area.minX), area.maxX - box.width)
        origin.y = min(max(origin.y, area.minY), area.maxY - box.height)
        frame = NSRect(origin: origin, size: box)
        isHidden = false
    }

    func hide() { isHidden = true }

    /// Title color from the verdict after the last " · ": good green, OK orange, bad red, none black.
    static func verdictColor(_ title: String) -> NSColor {
        let verdict = title.components(separatedBy: " · ").dropFirst().last ?? ""
        switch verdict {
        case "Good", "Very good", "Stable": return .systemGreen
        case "OK": return .systemOrange
        case "Bad", "Very bad", "Weak", "Unusable", "Unstable", "Down": return .systemRed
        default: return .black
        }
    }
}

/// Registry of hoverable views and the tip each one shows.
final class HoverTips {
    typealias Provider = (NSPoint) -> InfoText.Tip?
    private var entries: [(view: NSView, provider: Provider)] = []

    func set(_ view: NSView, _ tip: InfoText.Tip) { set(view) { _ in tip } }

    func set(_ view: NSView, provider: @escaping Provider) {
        entries.removeAll { $0.view === view }
        entries.append((view, provider))
    }

    /// Tip for a point in `root` coordinates (last registered wins on overlap).
    func tip(at point: NSPoint, in root: NSView) -> InfoText.Tip? {
        for entry in entries.reversed() where !entry.view.isHidden {
            let local = entry.view.convert(point, from: root)
            if entry.view.bounds.contains(local), let tip = entry.provider(local) { return tip }
        }
        return nil
    }
}

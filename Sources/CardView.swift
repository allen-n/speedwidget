import AppKit

/// Design B (design/codex-design-b.png), structured into sections: header, SPEED, STABILITY,
/// CONNECTION, HISTORY, footer. No text is ever truncated: labels wrap and the card grows.
final class CardView: ClickCard {
    static let width: CGFloat = 420
    static let padding: CGFloat = 22
    static let inner = width - 2 * padding
    static let blue = NSColor.systemBlue
    static let gray = NSColor(white: 0.42, alpha: 1)

    let dot = NSView()
    let stateLabel = CardView.label(26, .bold)
    let headerIcon = NSImageView()
    let eventLabel = CardView.label(16, .regular, color: gray)
    let speedNumber = CardView.label(60, .heavy, color: blue, wraps: false)
    let speedUnit = CardView.label(28, .bold, color: blue, wraps: false)
    let pingNumber = CardView.label(32, .bold, wraps: false)
    let speedCaption = CardView.label(16, .regular, color: gray)
    let speedHistory = SpeedHistoryView()
    let stabilityTitle = CardView.label(16, .semibold, color: gray, wraps: false)
    let stabilityBadge = CardView.label(16, .bold, wraps: false)
    let stabilityText = CardView.label(16, .regular)
    let stabilityGrid = StatGrid(rows: 3)
    let networkRow = IconRow()
    let radioRow = IconRow()
    let publicRow = IconRow()
    let historyTitle = CardView.label(16, .semibold, color: gray, wraps: false)
    let chart = ChartView()
    let footerRow = IconRow()
    private let main = NSStackView()
    /// Mouse-over texts for every number (see CardHover.swift, InfoText.swift)
    let tips = HoverTips()
    let tipView = TipView()
    private(set) var speedBlock = NSView()
    private(set) var pingBlock = NSView()
    private(set) var headerBlock = NSView()

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 600))
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedRed: 0.968, green: 0.977, blue: 0.992, alpha: 0.98).cgColor
        layer?.cornerRadius = 28
        layer?.borderWidth = 1
        layer?.borderColor = NSColor(white: 0.86, alpha: 1).cgColor
        build()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Height the content needs; the window is resized to this after each render.
    var fittingHeight: CGFloat { main.fittingSize.height + 2 * Self.padding }

    func layoutForHeight(_ h: CGFloat) {
        frame.size = NSSize(width: Self.width, height: h)
        main.frame = NSRect(x: Self.padding, y: Self.padding, width: Self.inner, height: h - 2 * Self.padding)
    }

    private func build() {
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 8
        headerIcon.symbolConfiguration = .init(pointSize: 22, weight: .semibold)
        headerIcon.contentTintColor = .black
        stabilityBadge.wantsLayer = true
        let pingCaption = Self.label(16, .regular, color: Self.gray, wraps: false)
        pingCaption.stringValue = "Ping"

        let header = Self.hstack([dot, stateLabel, NSView(), headerIcon], spacing: 10)
        let speed = Self.hstack([speedNumber, speedUnit], spacing: 6, alignment: .firstBaseline)
        let ping = Self.vstack([pingNumber, pingCaption], spacing: 0)
        let hero = Self.hstack([speed, NSView(), Self.divider(vertical: true), ping], spacing: 18)
        (speedBlock, pingBlock, headerBlock) = (speed, ping, header)
        let stabilityHead = Self.hstack([stabilityTitle, NSView(), stabilityBadge], spacing: 8)

        main.orientation = .vertical
        main.alignment = .leading
        main.spacing = 6
        for v in [header, eventLabel, section("SPEED"), hero, speedCaption, speedHistory, stabilityHead, stabilityText, stabilityGrid,
                  section("CONNECTION"), networkRow, radioRow, publicRow, historyTitle, chart,
                  Self.divider(vertical: false), footerRow] as [NSView] { main.addArrangedSubview(v) }
        for v in [eventLabel, speedHistory, stabilityGrid, publicRow] { main.setCustomSpacing(18, after: v) }
        addSubview(main)
        for v in main.arrangedSubviews { v.widthAnchor.constraint(equalToConstant: Self.inner).isActive = true }
        dot.widthAnchor.constraint(equalToConstant: 16).isActive = true
        dot.heightAnchor.constraint(equalToConstant: 16).isActive = true
        chart.heightAnchor.constraint(equalToConstant: 180).isActive = true
        speedHistory.heightAnchor.constraint(equalToConstant: 110).isActive = true
        addSubview(tipView)
    }

    private func section(_ title: String) -> NSTextField {
        let l = Self.label(16, .semibold, color: Self.gray, wraps: false)
        l.stringValue = title
        return l
    }

    static func hstack(_ v: [NSView], spacing: CGFloat, alignment: NSLayoutConstraint.Attribute = .centerY) -> NSStackView {
        let s = NSStackView(views: v)
        s.orientation = .horizontal
        s.spacing = spacing
        s.alignment = alignment
        return s
    }

    static func vstack(_ v: [NSView], spacing: CGFloat) -> NSStackView {
        let s = NSStackView(views: v)
        s.orientation = .vertical
        s.alignment = .leading
        s.spacing = spacing
        return s
    }

    static func divider(vertical: Bool) -> NSView {
        let line = NSBox()
        line.boxType = .separator
        if vertical { line.heightAnchor.constraint(equalToConstant: 56).isActive = true }
        return line
    }

    /// Wrapping labels never truncate; non-wrapping ones are only used for short fixed texts.
    static func label(_ size: CGFloat, _ weight: NSFont.Weight, color: NSColor = .black, wraps: Bool = true) -> NSTextField {
        let f = wraps ? NSTextField(wrappingLabelWithString: "") : NSTextField(labelWithString: "")
        f.font = .systemFont(ofSize: size, weight: weight)
        f.textColor = color
        if wraps {
            f.maximumNumberOfLines = 0
            f.preferredMaxLayoutWidth = inner - 34
            f.setContentCompressionResistancePriority(.required, for: .vertical)
        }
        return f
    }
}

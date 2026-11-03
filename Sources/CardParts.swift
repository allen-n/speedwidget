import AppKit

/// SF Symbol + one wrapping line of 16 px text.
final class IconRow: NSStackView {
    let icon = NSImageView()
    let text = CardView.label(16, .regular)

    init() {
        super.init(frame: .zero)
        orientation = .horizontal
        alignment = .top
        spacing = 10
        icon.symbolConfiguration = .init(pointSize: 17, weight: .regular)
        icon.contentTintColor = NSColor(white: 0.25, alpha: 1)
        icon.widthAnchor.constraint(equalToConstant: 24).isActive = true
        addArrangedSubview(icon)
        addArrangedSubview(text)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func set(_ symbol: String, _ value: String) {
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        text.stringValue = value
    }
}

/// Two columns of "label  value" pairs (16 px), e.g. Drops 1 | Down 1 min.
final class StatGrid: NSGridView {
    private(set) var cells: [(NSTextField, NSTextField)] = []

    init(rows: Int) {
        super.init(frame: .zero)
        rowSpacing = 4
        columnSpacing = 10
        for _ in 0..<rows {
            let pairs = (0..<2).map { _ in
                (CardView.label(16, .regular, color: CardView.gray, wraps: false), CardView.label(16, .semibold, wraps: false))
            }
            cells += pairs
            addRow(with: [pairs[0].0, pairs[0].1, NSView(), pairs[1].0, pairs[1].1])
        }
        column(at: 2).width = 14
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Fills cells row by row: [(label, value)].
    func set(_ items: [(String, String)]) {
        for (i, cell) in cells.enumerated() {
            cell.0.stringValue = i < items.count ? items[i].0 : ""
            cell.1.stringValue = i < items.count ? items[i].1 : ""
        }
    }
}

import AppKit

/// Лимиты Claude: свёрнуто — иконка-спидометр (цвет по загрузке),
/// по нажатию — «Сессия 42% ▰▰▱ ↻ 2:13   Неделя 18% ▰▱▱ ↻ пн 10:00».
final class ClaudeUsageWidget: NSObject, Widget {
    let identifier: NSTouchBarItem.Identifier = .widget("claude-usage")

    private let button = NSButton(title: "", target: nil, action: nil)
    private var card: TapCardView?
    private var rows: [(label: NSTextField, bar: UsageBarView, reset: NSTextField)] = []
    private let emptyLabel = NSTextField(labelWithString: "Нет данных — открой Claude Code")
    private var timer: Timer?
    private var isExpanded = false

    func makeItem() -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)

        button.image = NSImage(systemSymbolName: "gauge.with.needle.fill", accessibilityDescription: "Лимиты Claude")
        button.imagePosition = .imageOnly
        button.symbolConfiguration = .init(pointSize: 15, weight: .regular)
        button.target = self
        button.action = #selector(toggle)

        var views: [NSView] = []
        for _ in 0..<3 {
            let label = Self.label(size: 14, weight: .semibold)
            let bar = UsageBarView()
            let reset = Self.label(size: 12, weight: .medium, alpha: 0.7)
            let group = NSStackView(views: [label, bar, reset])
            group.orientation = .horizontal
            group.spacing = 6
            rows.append((label, bar, reset))
            views.append(group)
        }
        emptyLabel.font = .systemFont(ofSize: 13, weight: .medium)
        emptyLabel.textColor = NSColor.white.withAlphaComponent(0.7)
        views.append(emptyLabel)

        let card = TapCardView(views: views)
        card.content.spacing = 16
        card.onTap = { [weak self] in self?.toggle() }
        self.card = card

        let container = NSStackView(views: [button, card])
        container.orientation = .horizontal
        item.view = container
        item.customizationLabel = "Лимиты Claude"

        applyExpanded()
        update()
        if timer == nil {
            let t = Timer(timeInterval: 5, target: self, selector: #selector(update), userInfo: nil, repeats: true)
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
        return item
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    @objc private func toggle() {
        isExpanded.toggle()
        applyExpanded()
        update()
    }

    private func applyExpanded() {
        button.isHidden = isExpanded
        card?.isHidden = !isExpanded
    }

    @objc private func update() {
        let usage = ClaudeUsage.read()
        button.contentTintColor = usage.map { UsageBarView.color(for: $0.maxPercent) } ?? .white

        var windows: [(String, ClaudeUsage.Window)] = []
        if let w = usage?.fiveHour { windows.append(("Сессия", w)) }
        if let w = usage?.sevenDay { windows.append(("Неделя", w)) }
        if let w = usage?.spend {
            let title = usage?.spendUSD.map { String(format: "$%.0f из $%.0f", $0.used, $0.limit) } ?? "Расходы"
            windows.append((title, w))
        }

        emptyLabel.isHidden = !windows.isEmpty
        for (index, row) in rows.enumerated() {
            let group = row.label.superview
            guard index < windows.count else { group?.isHidden = true; continue }
            group?.isHidden = false
            let (title, window) = windows[index]
            row.label.stringValue = "\(title) \(ClaudeUsage.percent(window.usedPercent))"
            row.bar.percent = window.usedPercent
            row.reset.stringValue = ClaudeUsage.resetText(window.resetsAt) ?? ""
            row.reset.isHidden = row.reset.stringValue.isEmpty
        }
    }

    private static func label(size: CGFloat, weight: NSFont.Weight, alpha: CGFloat = 1) -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.font = .monospacedDigitSystemFont(ofSize: size, weight: weight)
        label.textColor = NSColor.white.withAlphaComponent(alpha)
        return label
    }
}

/// Полоска использования: зелёная → жёлтая → красная.
final class UsageBarView: NSView {
    var percent: Double = 0 { didSet { needsDisplay = true } }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 64, height: 8))
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 64).isActive = true
        heightAnchor.constraint(equalToConstant: 8).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) не используется") }

    static func color(for percent: Double) -> NSColor {
        switch percent {
        case ..<50: return .systemGreen
        case ..<80: return .systemYellow
        default: return .systemRed
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let track = NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4)
        NSColor(white: 1, alpha: 0.15).setFill()
        track.fill()
        let fraction = CGFloat(min(max(percent, 0), 100) / 100)
        guard fraction > 0 else { return }
        let fill = NSRect(x: 0, y: 0, width: max(bounds.width * fraction, 8), height: bounds.height)
        Self.color(for: percent).setFill()
        NSBezierPath(roundedRect: fill, xRadius: 4, yRadius: 4).fill()
    }
}

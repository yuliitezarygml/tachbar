import AppKit

/// Батарея: проценты, мощность батареи, потребление Мака и сколько осталось.
final class BatteryWidget: NSObject, Widget {
    let identifier: NSTouchBarItem.Identifier = .widget("battery")

    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var timer: Timer?

    func makeItem() -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)

        icon.symbolConfiguration = .init(pointSize: 16, weight: .regular)
        label.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
        label.lineBreakMode = .byClipping

        let stack = NSStackView(views: [icon, label])
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)
        item.view = stack
        item.customizationLabel = "Батарея"

        update()
        if timer == nil {
            let t = Timer(timeInterval: 2, target: self, selector: #selector(update), userInfo: nil, repeats: true)
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
        return item
    }

    @objc private func update() {
        guard let info = BatteryInfo.read() else {
            label.stringValue = "Батарея не найдена"
            icon.image = NSImage(systemSymbolName: "battery.0", accessibilityDescription: nil)
            return
        }

        icon.image = NSImage(systemSymbolName: Self.symbol(for: info), accessibilityDescription: "Батарея")
        icon.contentTintColor = Self.color(for: info)

        var parts = ["\(info.percent)%"]
        parts.append("батарея \(Self.watts(info.batteryWatts, signed: true))")
        parts.append("Мак \(Self.watts(info.systemWatts, signed: false))")
        parts.append(Self.timeText(for: info))
        label.stringValue = parts.joined(separator: "   ")
    }

    // MARK: - Форматирование

    private static func watts(_ value: Double, signed: Bool) -> String {
        let number = String(format: "%.1f", abs(value)).replacingOccurrences(of: ".", with: ",")
        guard signed, abs(value) >= 0.05 else { return "\(number) Вт" }
        return "\(value > 0 ? "+" : "−")\(number) Вт"
    }

    private static func timeText(for info: BatteryInfo) -> String {
        if info.isFull || (info.isPluggedIn && !info.isCharging) {
            return info.isFull ? "заряжена" : "от сети"
        }
        guard let minutes = info.minutesLeft else { return "считаю…" }
        let time = String(format: "%d:%02d", minutes / 60, minutes % 60)
        return info.isCharging ? "до 100%: \(time)" : "осталось \(time)"
    }

    private static func symbol(for info: BatteryInfo) -> String {
        if info.isCharging || info.isPluggedIn { return "battery.100percent.bolt" }
        switch info.percent {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    private static func color(for info: BatteryInfo) -> NSColor {
        if info.isCharging { return .systemGreen }
        if info.percent <= 20 { return .systemRed }
        return .white
    }
}

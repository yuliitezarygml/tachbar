import AppKit

/// Батарея: проценты, мощность батареи, потребление Мака и сколько осталось.
final class BatteryWidget: NSObject, Widget {
    let identifier: NSTouchBarItem.Identifier = .widget("battery")

    private let button = NSButton(title: "", target: nil, action: nil)
    private var timer: Timer?
    /// Свёрнуто: только иконка. Развёрнуто: вся информация.
    private var isExpanded = false

    func makeItem() -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)

        // Обычная кнопка Touch Bar: серая подложка, скруглённые края.
        button.target = self
        button.action = #selector(tapped)
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
        button.symbolConfiguration = .init(pointSize: 15, weight: .regular)
        item.view = button
        item.customizationLabel = "Батарея"

        update()
        if timer == nil {
            let t = Timer(timeInterval: 2, target: self, selector: #selector(update), userInfo: nil, repeats: true)
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
        return item
    }

    /// Нажатие разворачивает или сворачивает подробности.
    @objc private func tapped() {
        isExpanded.toggle()
        update()
    }

    @objc private func update() {
        guard let info = BatteryInfo.read() else {
            button.title = "Батарея не найдена"
            button.image = NSImage(systemSymbolName: "battery.0percent", accessibilityDescription: nil)
            return
        }

        button.image = NSImage(systemSymbolName: Self.symbol(for: info), accessibilityDescription: "Батарея")
        button.contentTintColor = Self.color(for: info)

        guard isExpanded else {
            button.imagePosition = .imageOnly
            button.attributedTitle = NSAttributedString(string: "")
            return
        }
        button.imagePosition = .imageLeading
        let parts = [
            "\(info.percent)%",
            "батарея \(Self.watts(info.batteryWatts, signed: true))",
            "Мак \(Self.watts(info.systemWatts, signed: false))",
            Self.timeText(for: info),
        ]
        // Цвет только у иконки, текст всегда белый.
        button.attributedTitle = NSAttributedString(string: parts.joined(separator: "   "), attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .medium),
            .foregroundColor: NSColor.white,
        ])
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

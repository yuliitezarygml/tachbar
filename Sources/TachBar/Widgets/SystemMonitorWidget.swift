import AppKit

/// CPU, ОЗУ и GPU. Свёрнуто: кнопка с иконкой. По нажатию: цифры и графики.
final class SystemMonitorWidget: NSObject, Widget {
    let identifier: NSTouchBarItem.Identifier = .widget("system-monitor")

    private struct Metric {
        let label = NSTextField(labelWithString: "")
        let graph: GraphView
        init(color: NSColor) { graph = GraphView(color: color) }
    }

    private let cpu = Metric(color: .systemGreen)
    private let ram = Metric(color: .systemYellow)
    private let gpu = Metric(color: .systemPurple)
    /// Какие показатели выводить: cpu, ram, gpu (в этом порядке).
    private let shown: [String]

    static let allMetrics = ["cpu", "ram", "gpu"]

    init(metrics: [String]? = nil) {
        let chosen = Self.allMetrics.filter { (metrics ?? Self.allMetrics).contains($0) }
        shown = chosen.isEmpty ? Self.allMetrics : chosen
    }

    private var metrics: [Metric] {
        shown.map { key in key == "cpu" ? cpu : key == "ram" ? ram : gpu }
    }

    private var card: TapCardView?
    private let button = NSButton(title: "", target: nil, action: nil)
    private var timer: Timer?
    private var isExpanded = false

    func makeItem() -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)

        var views: [NSView] = []
        for metric in metrics {
            metric.label.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
            metric.label.textColor = .white
            let group = NSStackView(views: [metric.label, metric.graph])
            group.orientation = .horizontal
            group.spacing = 5
            views.append(group)
        }

        let card = TapCardView(views: views)
        card.content.spacing = 12
        card.onTap = { [weak self] in self?.toggle() }
        self.card = card

        // Свёрнутый вид: обычная кнопка Touch Bar только с иконкой.
        button.image = NSImage(systemSymbolName: "cpu", accessibilityDescription: "Монитор системы")
        button.imagePosition = .imageOnly
        button.symbolConfiguration = .init(pointSize: 15, weight: .regular)
        button.target = self
        button.action = #selector(buttonTapped)

        let container = NSStackView(views: [button, card])
        container.orientation = .horizontal
        item.view = container
        item.customizationLabel = "Монитор системы"

        applyExpanded()
        update()
        if timer == nil {
            let t = Timer(timeInterval: 1, target: self, selector: #selector(update), userInfo: nil, repeats: true)
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
        return item
    }

    @objc private func buttonTapped() { toggle() }

    private func toggle() {
        isExpanded.toggle()
        applyExpanded()
        update()
    }

    private func applyExpanded() {
        button.isHidden = isExpanded
        card?.isHidden = !isExpanded
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Сбор данных идёт всегда, чтобы при раскрытии график уже был заполнен.
    @objc private func update() {
        if let load = SystemStats.cpuLoad() {
            cpu.graph.push(load)
            cpu.label.stringValue = "CPU \(Self.percent(load))"
        } else if cpu.label.stringValue.isEmpty {
            cpu.label.stringValue = "CPU …"
        }

        if let memory = SystemStats.memory() {
            ram.graph.push(memory.fraction)
            ram.label.stringValue = isExpanded
                ? "ОЗУ \(Self.gigabytes(memory.used))/\(Self.gigabytes(memory.total, decimals: 0)) ГБ"
                : "ОЗУ \(Self.percent(memory.fraction))"
        }

        if let load = SystemStats.gpuLoad() {
            gpu.graph.push(load)
            gpu.label.stringValue = "GPU \(Self.percent(load))"
        } else {
            gpu.label.stringValue = "GPU —"
        }
    }

    private static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private static func gigabytes(_ bytes: UInt64, decimals: Int = 1) -> String {
        String(format: "%.\(decimals)f", Double(bytes) / 1_073_741_824).replacingOccurrences(of: ".", with: ",")
    }
}

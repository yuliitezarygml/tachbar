import AppKit

/// Маленький график истории значений 0…1: заливка и линия.
final class GraphView: NSView {
    var color: NSColor = .systemGreen { didSet { needsDisplay = true } }
    private(set) var values: [Double] = []
    private let capacity: Int

    init(color: NSColor, capacity: Int = 60, size: NSSize = NSSize(width: 64, height: 22)) {
        self.color = color
        self.capacity = capacity
        super.init(frame: NSRect(origin: .zero, size: size))
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: size.width).isActive = true
        heightAnchor.constraint(equalToConstant: size.height).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) не используется") }

    func push(_ value: Double) {
        values.append(min(max(value, 0), 1))
        if values.count > capacity { values.removeFirst(values.count - capacity) }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds
        let background = NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3)
        NSColor.black.withAlphaComponent(0.35).setFill()
        background.fill()
        guard values.count > 1 else { return }

        NSGraphicsContext.saveGraphicsState()
        background.addClip()

        // Точки справа налево: новое значение у правого края.
        let step = rect.width / CGFloat(capacity - 1)
        let points = values.enumerated().map { index, value -> NSPoint in
            let x = rect.maxX - CGFloat(values.count - 1 - index) * step
            let y = rect.minY + 1 + CGFloat(value) * (rect.height - 2)
            return NSPoint(x: x, y: y)
        }

        let line = NSBezierPath()
        line.move(to: points[0])
        points.dropFirst().forEach { line.line(to: $0) }

        let fill = line.copy() as! NSBezierPath
        fill.line(to: NSPoint(x: points.last!.x, y: rect.minY))
        fill.line(to: NSPoint(x: points[0].x, y: rect.minY))
        fill.close()
        color.withAlphaComponent(0.35).setFill()
        fill.fill()

        color.setStroke()
        line.lineWidth = 1.2
        line.stroke()

        NSGraphicsContext.restoreGraphicsState()
    }
}

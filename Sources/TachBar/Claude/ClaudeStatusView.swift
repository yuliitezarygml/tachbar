import AppKit
import QuartzCore

/// Полноэкранный статус Claude на Touch Bar: «готов», «ждёт разрешения», «задал вопрос».
/// Сначала три вспышки, потом спокойное «дыхание» и мерцающие искорки.
/// Касание справа («Скрыть») — onDismiss, касание в любом другом месте — onOpen.
final class ClaudeStatusView: NSView {
    var onOpen: (() -> Void)?
    var onDismiss: (() -> Void)?
    var timeOverride: Double?

    private let event: ClaudeEvent
    private let startTime = CACurrentMediaTime()
    private var timer: Timer?
    private let dismissWidth: CGFloat = 92

    private struct Sparkle { var x: CGFloat; var y: CGFloat; var size: CGFloat; var phase: CGFloat; var speed: CGFloat }
    private let sparkles: [Sparkle] = (0..<26).map { _ in
        Sparkle(x: .random(in: 0...1), y: .random(in: 0.15...0.85), size: .random(in: 2...4.5),
                phase: .random(in: 0...(2 * .pi)), speed: .random(in: 1.2...2.8))
    }

    init(event: ClaudeEvent) {
        self.event = event
        super.init(frame: NSRect(x: 0, y: 0, width: TouchBarMetrics.overlayWidth, height: 30))
        wantsLayer = true
        allowedTouchTypes = [.direct]
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 30).isActive = true
        widthAnchor.constraint(greaterThanOrEqualToConstant: 400).isActive = true
        let wide = widthAnchor.constraint(equalToConstant: TouchBarMetrics.overlayWidth)
        wide.priority = .defaultLow
        wide.isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) не используется") }

    // MARK: Цвета и тексты

    private var accent: NSColor {
        switch event.kind {
        case .done: return NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)       // фирменный «коралловый»
        case .permission: return NSColor(srgbRed: 1.0, green: 0.72, blue: 0.2, alpha: 1)   // янтарный
        case .question, .clear: return NSColor(srgbRed: 0.55, green: 0.55, blue: 1.0, alpha: 1)
        }
    }

    private var title: String {
        switch event.kind {
        case .done: return "Claude готов"
        case .permission: return "Claude ждёт разрешения"
        case .question: return "Claude задал вопрос"
        case .clear: return "Claude"
        }
    }

    private var subtitle: String {
        var parts: [String] = []
        if !event.project.isEmpty { parts.append(event.project) }
        if !event.detail.isEmpty {
            let short = event.detail.count > 60 ? String(event.detail.prefix(59)) + "…" : event.detail
            parts.append(short)
        }
        if event.kind == .done { parts.append("нажми, чтобы открыть") }
        return parts.joined(separator: "  ·  ")
    }

    // MARK: Жизненный цикл

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stop() } else { start() }
    }

    @objc private func tick() { needsDisplay = true }

    override func touchesBegan(with event: NSEvent) {
        let x = event.touches(matching: .began, in: self).first?.location(in: self).x ?? 0
        if x > bounds.width - dismissWidth { onDismiss?() } else { onOpen?() }
    }

    // MARK: Рисование

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let t = timeOverride ?? (CACurrentMediaTime() - startTime)
        let w = bounds.width, h = bounds.height

        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: bounds)
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fill(bounds)

        // 1. Три вспышки за первые 1.5 с, потом мягкое «дыхание».
        let flash: CGFloat
        if t < 1.5 {
            let s = sin(CGFloat(t) / 1.5 * .pi * 3)
            flash = s * s
        } else {
            flash = 0.18 + 0.12 * (0.5 + 0.5 * sin(CGFloat(t - 1.5) * 2.2))
        }
        let colors = [accent.withAlphaComponent(0.55 * flash).cgColor, accent.withAlphaComponent(0.12 * flash).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: w, y: 0), options: [])
        }

        // 2. Медленная световая полоса бежит слева направо.
        let cycle = 3.2
        let p = CGFloat(t.truncatingRemainder(dividingBy: cycle) / cycle)
        let x = -150 + (w + 300) * p
        let streak = [accent.withAlphaComponent(0).cgColor, accent.withAlphaComponent(0.35).cgColor, accent.withAlphaComponent(0).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: streak, locations: [0, 0.5, 1]) {
            ctx.drawLinearGradient(gradient, start: CGPoint(x: x - 90, y: 0), end: CGPoint(x: x + 90, y: 0), options: [])
        }

        // 3. Мерцающие четырёхлучевые искорки — в свободной части полосы, не поверх текста.
        let freeStart = min(textEndX() + 24, w - dismissWidth - 60)
        let freeWidth = max(w - dismissWidth - 12 - freeStart, 40)
        for s in sparkles {
            let alpha = max(0, sin(CGFloat(t) * s.speed + s.phase)) * 0.9
            guard alpha > 0.05 else { continue }
            drawSparkle(ctx, center: CGPoint(x: freeStart + s.x * freeWidth, y: s.y * h), size: s.size * (0.6 + alpha * 0.5),
                        color: NSColor.white.blended(withFraction: 0.4, of: accent)!.withAlphaComponent(alpha))
        }

        // 4. Обводка цвета статуса.
        let border = CGPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.addPath(border)
        ctx.setStrokeColor(accent.withAlphaComponent(0.35 + 0.45 * flash).cgColor)
        ctx.setLineWidth(1.5)
        ctx.strokePath()

        drawContent(ctx, w: w, h: h, t: t)
        drawDismissPill(ctx, w: w, h: h)
    }

    /// Где заканчивается текст (иконка + заголовок + подпись).
    private func textEndX() -> CGFloat {
        let titleWidth = (title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 15, weight: .bold)]).width
        let subtitleWidth = (subtitle as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium)]).width
        return 14 + 22 + 10 + titleWidth + 14 + subtitleWidth
    }

    private func drawSparkle(_ ctx: CGContext, center: CGPoint, size: CGFloat, color: NSColor) {
        let path = CGMutablePath()
        let r = size, k = size * 0.22
        path.move(to: CGPoint(x: center.x, y: center.y + r))
        path.addQuadCurve(to: CGPoint(x: center.x + r, y: center.y), control: CGPoint(x: center.x + k, y: center.y + k))
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - r), control: CGPoint(x: center.x + k, y: center.y - k))
        path.addQuadCurve(to: CGPoint(x: center.x - r, y: center.y), control: CGPoint(x: center.x - k, y: center.y - k))
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y + r), control: CGPoint(x: center.x - k, y: center.y + k))
        ctx.addPath(path)
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()
    }

    private func drawContent(_ ctx: CGContext, w: CGFloat, h: CGFloat, t: Double) {
        let appear = CGFloat(min(t / 0.35, 1))
        let pulse = 1 + 0.08 * sin(CGFloat(t) * 3)
        var x: CGFloat = 14

        // Иконка Claude со свечением.
        let iconSize: CGFloat = 22 * pulse
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 10 * pulse, color: accent.withAlphaComponent(0.9).cgColor)
        let iconRect = NSRect(x: x, y: (h - iconSize) / 2, width: iconSize, height: iconSize)
        if let icon = AppIcons.claude {
            icon.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: appear)
        } else if let symbol = NSImage(systemSymbolName: "sparkle", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 16, weight: .bold).applying(.init(paletteColors: [accent]))) {
            symbol.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: appear)
        }
        ctx.restoreGState()
        x += 22 + 10

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.7)
        shadow.shadowBlurRadius = 3
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .bold),
            .foregroundColor: NSColor.white.withAlphaComponent(appear),
            .shadow: shadow,
        ]
        let subtitleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.75 * appear),
            .shadow: shadow,
        ]
        let titleSize = (title as NSString).size(withAttributes: titleAttrs)
        (title as NSString).draw(at: NSPoint(x: x, y: (h - titleSize.height) / 2), withAttributes: titleAttrs)
        x += titleSize.width + 14

        let available = w - dismissWidth - x - 12
        guard available > 40, !subtitle.isEmpty else { return }
        let subtitleSize = (subtitle as NSString).size(withAttributes: subtitleAttrs)
        let rect = NSRect(x: x, y: (h - subtitleSize.height) / 2, width: available, height: subtitleSize.height)
        (subtitle as NSString).draw(with: rect, options: [.truncatesLastVisibleLine, .usesLineFragmentOrigin], attributes: subtitleAttrs)
    }

    private func drawDismissPill(_ ctx: CGContext, w: CGFloat, h: CGFloat) {
        let rect = CGRect(x: w - dismissWidth + 8, y: 3, width: dismissWidth - 12, height: h - 6)
        let path = CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.addPath(path)
        ctx.setFillColor(NSColor(white: 0.25, alpha: 1).cgColor)
        ctx.fillPath()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.9),
        ]
        let text = "Скрыть" as NSString
        let size = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attrs)
    }
}

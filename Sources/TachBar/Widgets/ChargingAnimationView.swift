import AppKit
import QuartzCore

/// Размеры Touch Bar.
enum TouchBarMetrics {
    /// Максимальная ширина полноэкранного элемента (Touch Bar 1085 pt минус Esc).
    /// Подобрано на MacBook Pro 13" M2: при 1006+ система обрезает элемент.
    static let overlayWidth: CGFloat = 1004
}

/// Полноэкранная анимация зарядки для Touch Bar.
/// Вспышка «удара тока» → полоса наливается до текущего процента → живая волна, искры и блик.
/// Касание Touch Bar вызывает onTouch.
final class ChargingAnimationView: NSView {
    enum Style {
        case charging    // зелёная: заряжается
        case lowBattery  // красная: мало заряда
    }

    var onTouch: (() -> Void)?
    var style: Style = .charging
    /// Для снимков в разработке: фиксированное время анимации вместо реального.
    var timeOverride: Double?
    /// Для снимков в разработке: подставные данные батареи.
    var infoOverride: BatteryInfo?

    private let startTime = CACurrentMediaTime()
    private var timer: Timer?
    private var info: BatteryInfo?
    private var lastInfoUpdate: Double = -10

    private struct Particle {
        var x: CGFloat      // 0…1 вдоль заливки
        var y: CGFloat      // 0…1 по высоте
        var speed: CGFloat  // доля ширины заливки в секунду
        var size: CGFloat
        var phase: CGFloat
    }
    private let particles: [Particle] = (0..<46).map { _ in
        Particle(x: .random(in: 0...1), y: .random(in: 0.12...0.88), speed: .random(in: 0.08...0.32),
                 size: .random(in: 0.8...2.2), phase: .random(in: 0...(2 * .pi)))
    }

    // Цвета: край, середина, глубина. У низкого заряда — красные.
    private var mint: NSColor {
        style == .charging ? NSColor(srgbRed: 0.45, green: 1.0, blue: 0.72, alpha: 1) : NSColor(srgbRed: 1.0, green: 0.45, blue: 0.35, alpha: 1)
    }
    private var green: NSColor {
        style == .charging ? NSColor(srgbRed: 0.12, green: 0.78, blue: 0.38, alpha: 1) : NSColor(srgbRed: 0.9, green: 0.12, blue: 0.12, alpha: 1)
    }
    private var deepGreen: NSColor {
        style == .charging ? NSColor(srgbRed: 0.02, green: 0.28, blue: 0.14, alpha: 1) : NSColor(srgbRed: 0.3, green: 0.02, blue: 0.02, alpha: 1)
    }

    /// Сердцебиение для низкого заряда: два удара за 1.3 с.
    private func heartbeat(_ t: Double) -> CGFloat {
        let phase = t.truncatingRemainder(dividingBy: 1.3)
        func beat(_ center: Double) -> Double { exp(-pow((phase - center) / 0.07, 2)) }
        return CGFloat(beat(0.15) + 0.7 * beat(0.42))
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        allowedTouchTypes = [.direct]
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 30).isActive = true
        widthAnchor.constraint(greaterThanOrEqualToConstant: 300).isActive = true
        var preferred = TouchBarMetrics.overlayWidth
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["TACHBAR_OVERLAY_WIDTH"], let value = Double(raw) { preferred = value }
        #endif
        let wide = widthAnchor.constraint(equalToConstant: preferred)
        wide.priority = .defaultLow
        wide.isActive = true
    }

    convenience init() { self.init(frame: NSRect(x: 0, y: 0, width: TouchBarMetrics.overlayWidth, height: 30)) }

    required init?(coder: NSCoder) { fatalError("init(coder:) не используется") }

    // MARK: - Жизненный цикл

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
        onTouch?()
    }

    // MARK: - Рисование

    private var time: Double { timeOverride ?? (CACurrentMediaTime() - startTime) }

    private func refreshInfo(at t: Double) {
        if let infoOverride { info = infoOverride; return }
        // Ватты меняются быстро — обновляем раз в 2 секунды.
        if t - lastInfoUpdate > 2 || info == nil {
            info = BatteryInfo.read()
            lastInfoUpdate = t
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let t = time
        refreshInfo(at: t)

        let w = bounds.width, h = bounds.height
        let percent = CGFloat(info?.percent ?? 50) / 100

        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: bounds)
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fill(bounds)

        if style == .lowBattery {
            // Красное «сердцебиение» всего фона.
            let beat = heartbeat(t)
            ctx.setFillColor(NSColor.systemRed.withAlphaComponent(0.08 + 0.28 * beat).cgColor)
            ctx.fill(bounds)
        }

        // Уровень наливается за 1.6 с (плавное замедление в конце).
        let grow = CGFloat(min(max((t - 0.35) / 1.6, 0), 1))
        let eased = 1 - pow(1 - grow, 3)
        let fillWidth = max(w * percent * eased, 0)

        drawTrack(ctx, w: w, h: h)
        if fillWidth > 1 {
            let liquid = wavePath(fillWidth: fillWidth, h: h, t: t)
            drawLiquid(ctx, path: liquid, fillWidth: fillWidth, h: h, t: t)
            drawEdgeGlow(ctx, x: fillWidth, h: h, t: t)
        }
        if style == .charging { drawSurge(ctx, w: w, h: h, t: t) }
        drawLabel(w: w, h: h, t: t)
    }

    /// Тонкая «пустая батарея» на фоне.
    private func drawTrack(_ ctx: CGContext, w: CGFloat, h: CGFloat) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let path = CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.addPath(path)
        ctx.setFillColor(NSColor(white: 0.07, alpha: 1).cgColor)
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(NSColor(white: 1, alpha: 0.08).cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()
    }

    /// Заливка с живой волнистой правой границей.
    private func wavePath(fillWidth: CGFloat, h: CGFloat, t: Double) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0))
        var y: CGFloat = 0
        while y <= h {
            let phase = CGFloat(t) * (style == .lowBattery ? 0.45 : 1)
            let x = fillWidth
                + sin(y / h * .pi * 2.2 + phase * 4.2) * 3.2
                + sin(y / h * .pi * 5.0 - phase * 6.5) * 1.3
            path.addLine(to: CGPoint(x: max(x, 0), y: y))
            y += 1
        }
        path.addLine(to: CGPoint(x: 0, y: h))
        path.closeSubpath()
        return path
    }

    private func drawLiquid(_ ctx: CGContext, path: CGPath, fillWidth: CGFloat, h: CGFloat, t: Double) {
        ctx.saveGState()
        let clip = CGPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.addPath(clip)
        ctx.clip()
        ctx.addPath(path)
        ctx.clip()

        // Градиент: глубокий зелёный слева → яркий мятный у края.
        let colors = [deepGreen.cgColor, green.cgColor, mint.cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.7, 1]) {
            ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: fillWidth + 4, y: 0), options: [])
        }

        // Глянец сверху.
        let gloss = [NSColor(white: 1, alpha: 0.22).cgColor, NSColor(white: 1, alpha: 0).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: gloss, locations: [0, 1]) {
            ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: h * 0.45), options: [])
        }

        // Блик пробегает по заливке каждые 2.8 с.
        let cycle = 2.8
        let sweep = CGFloat((t.truncatingRemainder(dividingBy: cycle)) / cycle)
        let sheenX = -80 + (fillWidth + 160) * sweep
        let sheen = [NSColor(white: 1, alpha: 0).cgColor, NSColor(white: 1, alpha: 0.32).cgColor, NSColor(white: 1, alpha: 0).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: sheen, locations: [0, 0.5, 1]) {
            ctx.drawLinearGradient(gradient, start: CGPoint(x: sheenX - 40, y: 0), end: CGPoint(x: sheenX + 40, y: 0), options: [])
        }

        // Искры летят к краю заливки.
        for p in particles {
            let direction: CGFloat = style == .lowBattery ? -0.35 : 1
            var progress = (p.x + CGFloat(t) * p.speed * direction).truncatingRemainder(dividingBy: 1)
            if progress < 0 { progress += 1 }
            let x = progress * fillWidth
            let y = p.y * h + sin(CGFloat(t) * 2.4 + p.phase) * 2.2
            let flicker = 0.45 + 0.55 * (0.5 + 0.5 * sin(CGFloat(t) * 7 + p.phase))
            let alpha = flicker * min((style == .lowBattery ? 1 - progress : progress) * 3, 1) // появляются плавно
            ctx.setShadow(offset: .zero, blur: 4, color: mint.withAlphaComponent(alpha).cgColor)
            ctx.setFillColor(NSColor(white: 1, alpha: alpha * 0.9).cgColor)
            ctx.fillEllipse(in: CGRect(x: x - p.size / 2, y: y - p.size / 2, width: p.size, height: p.size))
        }
        ctx.restoreGState()
    }

    /// Пульсирующее свечение на границе заливки.
    private func drawEdgeGlow(_ ctx: CGContext, x: CGFloat, h: CGFloat, t: Double) {
        let pulse = 0.55 + 0.45 * (0.5 + 0.5 * sin(CGFloat(t) * 3.2))
        let colors = [mint.withAlphaComponent(0.75 * pulse).cgColor, mint.withAlphaComponent(0).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
        ctx.saveGState()
        ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: x, y: h / 2), startRadius: 0,
                               endCenter: CGPoint(x: x, y: h / 2), endRadius: 26, options: [])
        ctx.restoreGState()
    }

    /// Вспышка при подключении: яркая волна пробегает по всей полосе.
    private func drawSurge(_ ctx: CGContext, w: CGFloat, h: CGFloat, t: Double) {
        let duration = 0.9
        guard t < duration else { return }
        let p = CGFloat(t / duration)
        let eased = 1 - pow(1 - p, 2)
        let x = -120 + (w + 240) * eased
        let fade = 1 - p * 0.6
        let colors = [NSColor(white: 1, alpha: 0).cgColor,
                      mint.withAlphaComponent(0.55 * fade).cgColor,
                      NSColor(white: 1, alpha: 0.95 * fade).cgColor,
                      NSColor(white: 1, alpha: 0).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.6, 0.85, 1]) else { return }
        ctx.saveGState()
        ctx.drawLinearGradient(gradient, start: CGPoint(x: x - 140, y: 0), end: CGPoint(x: x + 20, y: 0), options: [])
        ctx.restoreGState()
    }

    /// Молния и текст по центру.
    private func drawLabel(w: CGFloat, h: CGFloat, t: Double) {
        let appear = CGFloat(min(max((t - 0.5) / 0.5, 0), 1))
        guard appear > 0 else { return }

        let percent = info?.percent ?? 0
        let title: String
        if style == .lowBattery {
            title = "Низкий заряд  \(percent)%"
        } else if info?.isFull == true || percent >= 100 {
            title = "Заряжено  100%"
        } else {
            title = "Заряжается  \(percent)%"
        }
        // Справа от процентов: ватты в батарею, ватты от зарядки, время до 100%.
        var details: [String] = []
        if style == .lowBattery {
            if let minutes = info?.minutesLeft, info?.isPluggedIn == false {
                details.append(String(format: "осталось %d:%02d", minutes / 60, minutes % 60))
            }
            if let info, info.systemWatts >= 0.5 {
                details.append("Мак ест \(BatteryWidget.watts(info.systemWatts, signed: false))")
            }
            details.append("подключи зарядку")
        } else if let info, info.batteryWatts >= 0.5 {
            details.append("\(BatteryWidget.watts(info.batteryWatts, signed: true)) в батарею")
        }
        if style == .charging, let info, info.adapterWatts >= 0.5 {
            details.append("от зарядки \(BatteryWidget.watts(info.adapterWatts, signed: false))")
        }
        if style == .charging, let minutes = info?.minutesLeft, info?.isCharging == true {
            details.append(String(format: "до 100%%: %d:%02d", minutes / 60, minutes % 60))
        }
        let detail = details.joined(separator: "  ·  ")

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.6)
        shadow.shadowBlurRadius = 3
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .bold),
            .foregroundColor: NSColor.white.withAlphaComponent(appear),
            .shadow: shadow,
        ]
        let detailAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.85 * appear),
            .shadow: shadow,
        ]
        let titleSize = (title as NSString).size(withAttributes: titleAttrs)
        let detailSize = detail.isEmpty ? .zero : (detail as NSString).size(withAttributes: detailAttrs)

        // Значок пульсирует (у низкого заряда — в такт сердцебиению).
        let pulse = style == .charging ? 1 + 0.12 * sin(CGFloat(t) * 4) : 1 + 0.18 * heartbeat(t)
        let boltSize = 16 * pulse
        let spacing: CGFloat = 8
        let total = boltSize + spacing + titleSize.width + (detail.isEmpty ? 0 : 14 + detailSize.width)
        var x = (w - total) / 2
        let slide = (1 - appear) * 6 // лёгкий подъём при появлении

        let symbolName = style == .charging ? "bolt.fill" : "exclamationmark.triangle.fill"
        let symbolColor: NSColor = style == .charging ? .systemYellow : NSColor(srgbRed: 1, green: 0.85, blue: 0.3, alpha: 1)
        let symbolWidth = style == .charging ? boltSize * 0.75 : boltSize * 1.05
        if let bolt = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .bold).applying(.init(paletteColors: [symbolColor]))) {
            NSGraphicsContext.current?.cgContext.setShadow(offset: .zero, blur: 8 * pulse,
                                                           color: symbolColor.withAlphaComponent(0.8 * appear).cgColor)
            bolt.draw(in: NSRect(x: x, y: (h - boltSize) / 2 - slide, width: symbolWidth, height: boltSize),
                      from: .zero, operation: .sourceOver, fraction: appear)
            NSGraphicsContext.current?.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
        }
        x += boltSize + spacing

        (title as NSString).draw(at: NSPoint(x: x, y: (h - titleSize.height) / 2 - slide), withAttributes: titleAttrs)
        x += titleSize.width + 14
        if !detail.isEmpty {
            (detail as NSString).draw(at: NSPoint(x: x, y: (h - detailSize.height) / 2 - slide), withAttributes: detailAttrs)
        }
    }
}

import AppKit
import QuartzCore

/// «Прыгун» — бесконечный раннер на весь Touch Bar.
/// Робот Бит бежит вправо: касание — прыжок, второе касание в воздухе — двойной прыжок.
/// Жуков и шипы перепрыгивай, под дронами не прыгай. Пока игра не начата — Бит бегает сам.
final class RunnerGameView: NSView {
    var onExit: (() -> Void)?

    private enum State { case ready, playing, over }
    private enum Kind { case bug, spike, drone }
    private struct Obstacle { var x: CGFloat; var y: CGFloat; var w: CGFloat; var h: CGFloat; var kind: Kind }
    private struct Dust { var x: CGFloat; var y: CGFloat; var vx: CGFloat; var vy: CGFloat; var life: CGFloat }
    private struct Star { var x: CGFloat; var y: CGFloat; var depth: CGFloat }

    // Мир (в точках Touch Bar, высота 30)
    private let ground: CGFloat = 4
    private let robotX: CGFloat = 46
    private let robotW: CGFloat = 12
    private let robotH: CGFloat = 13
    private let gravity: CGFloat = 900
    private let jumpVelocity: CGFloat = 165
    private let exitWidth: CGFloat = 84

    private var state: State = .ready
    private var robotY: CGFloat = 0
    private var vy: CGFloat = 0
    private var canDoubleJump = true
    private var speed: CGFloat = 220
    private var distance: CGFloat = 0
    private var obstacles: [Obstacle] = []
    private var nextSpawn: CGFloat = 260
    private var dust: [Dust] = []
    private var stars: [Star] = []
    private var flash: CGFloat = 0
    private var time: Double = 0
    private var overTime: Double = 0
    private var lastTick: CFTimeInterval = 0
    private var timer: Timer?

    private static let bestKey = "runnerBestScore"
    private var best = UserDefaults.standard.integer(forKey: RunnerGameView.bestKey)
    private var score: Int { Int(distance / 12) }
    private var playWidth: CGFloat { bounds.width - exitWidth }

    // Цвета
    private let cyan = NSColor(srgbRed: 0.35, green: 0.95, blue: 1.0, alpha: 1)
    private let bugRed = NSColor(srgbRed: 1.0, green: 0.3, blue: 0.35, alpha: 1)
    private let spikeOrange = NSColor(srgbRed: 1.0, green: 0.62, blue: 0.2, alpha: 1)
    private let dronePurple = NSColor(srgbRed: 0.72, green: 0.45, blue: 1.0, alpha: 1)

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: TouchBarMetrics.overlayWidth, height: 30))
        wantsLayer = true
        allowedTouchTypes = [.direct]
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 30).isActive = true
        widthAnchor.constraint(equalToConstant: TouchBarMetrics.overlayWidth).isActive = true
        stars = (0..<40).map { _ in
            Star(x: .random(in: 0...TouchBarMetrics.overlayWidth), y: .random(in: 8...28), depth: .random(in: 0.1...0.5))
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) не используется") }

    // MARK: - Цикл

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            lastTick = CACurrentMediaTime()
            let t = Timer(timeInterval: 1.0 / 60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    @objc private func tick() {
        let now = CACurrentMediaTime()
        let dt = CGFloat(min(now - lastTick, 1.0 / 30))
        lastTick = now
        step(dt)
        needsDisplay = true
    }

    /// Для проверки в разработке: прокрутить игру вперёд без экрана.
    func simulate(seconds: Double) {
        var left = seconds
        while left > 0 { step(1.0 / 60); left -= 1.0 / 60 }
    }

    private func step(_ dt: CGFloat) {
        time += Double(dt)
        flash = max(0, flash - dt * 2)

        for i in stars.indices {
            stars[i].x -= speed * stars[i].depth * 0.12 * dt
            if stars[i].x < 0 { stars[i].x += bounds.width }
        }
        updateDust(dt)
        guard state != .over else { return }

        if state == .playing { speed = min(speed + 7 * dt, 520) }
        distance += speed * dt

        // Препятствия
        for i in obstacles.indices { obstacles[i].x -= speed * dt }
        obstacles.removeAll { $0.x + $0.w < -4 }
        nextSpawn -= speed * dt
        if nextSpawn <= 0 { spawn() }

        if state == .ready { autopilot() }

        // Прыжок и гравитация
        if robotY > 0 || vy > 0 {
            vy -= gravity * dt
            robotY += vy * dt
            let ceiling = bounds.height - ground - robotH - 1
            if robotY > ceiling { robotY = ceiling; vy = min(vy, 0) }
            if robotY <= 0 {
                robotY = 0
                vy = 0
                canDoubleJump = true
                puff(count: 5)
            }
        }

        if state == .playing, hitsObstacle() {
            state = .over
            overTime = time
            flash = 1
            puff(count: 14)
            if score > best {
                best = score
                UserDefaults.standard.set(best, forKey: Self.bestKey)
            }
        }
    }

    private func spawn() {
        let x = playWidth + 8
        let roll = CGFloat.random(in: 0...1)
        if distance > 500, roll < 0.18 {
            // Дрон: летит на высоте прыжка — под ним нужно остаться на земле.
            obstacles.append(Obstacle(x: x, y: ground + 15, w: 16, h: 6, kind: .drone))
        } else if roll < 0.45 {
            let h = CGFloat.random(in: 6...11)
            obstacles.append(Obstacle(x: x, y: ground, w: CGFloat.random(in: 8...14), h: h, kind: .spike))
            if distance > 900, Bool.random() {
                obstacles.append(Obstacle(x: x + 13, y: ground, w: 9, h: 7, kind: .spike))
            }
        } else {
            obstacles.append(Obstacle(x: x, y: ground, w: 12, h: 8, kind: .bug))
        }
        let minGap = speed * 0.55 + 70
        nextSpawn = CGFloat.random(in: minGap...(minGap * 2.2))
    }

    /// Демо-режим: Бит прыгает сам.
    private func autopilot() {
        guard robotY == 0 else { return }
        // Прыжок в момент, когда до препятствия ~0.08 с: Бит над ним на пике траектории.
        let lookAhead = speed * 0.08 + 8
        let threat = obstacles.first { $0.kind != .drone && $0.x > robotX && $0.x - (robotX + robotW) < lookAhead }
        let airDistance = speed * 0.37 + robotW
        let droneNear = obstacles.contains { $0.kind == .drone && $0.x + $0.w > robotX && $0.x < robotX + airDistance }
        if threat != nil, !droneNear { jump() }
    }

    private func jump() {
        if robotY == 0 {
            vy = jumpVelocity
            canDoubleJump = true
            puff(count: 6)
        } else if canDoubleJump {
            vy = jumpVelocity * 0.85
            canDoubleJump = false
            puff(count: 4)
        }
    }

    private func hitsObstacle() -> Bool {
        let robot = CGRect(x: robotX + 2, y: ground + robotY + 1, width: robotW - 4, height: robotH - 3)
        return obstacles.contains { robot.intersects(CGRect(x: $0.x + 1, y: $0.y, width: $0.w - 2, height: $0.h - 1)) }
    }

    private func reset() {
        obstacles = []
        distance = 0
        speed = 220
        robotY = 0
        vy = 0
        nextSpawn = 220
        state = .playing
    }

    // MARK: - Касания

    override func touchesBegan(with event: NSEvent) {
        let x = event.touches(matching: .began, in: self).first?.location(in: self).x ?? 0
        if x > bounds.width - exitWidth {
            onExit?()
            return
        }
        switch state {
        case .ready:
            reset()
            jump()
        case .playing:
            jump()
        case .over:
            if time - overTime > 0.45 { reset() }
        }
    }

    // MARK: - Частицы

    private func puff(count: Int) {
        for _ in 0..<count {
            dust.append(Dust(x: robotX + robotW / 2, y: ground + robotY, vx: .random(in: -60...20),
                             vy: .random(in: 10...45), life: 1))
        }
    }

    private func updateDust(_ dt: CGFloat) {
        for i in dust.indices {
            dust[i].x += dust[i].vx * dt
            dust[i].y += dust[i].vy * dt
            dust[i].vy -= 120 * dt
            dust[i].life -= dt * 2.2
        }
        dust.removeAll { $0.life <= 0 }
    }

    // MARK: - Рисование

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let w = bounds.width, h = bounds.height
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: bounds)

        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fill(bounds)
        if flash > 0 {
            ctx.setFillColor(bugRed.withAlphaComponent(0.35 * flash).cgColor)
            ctx.fill(bounds)
        }

        // Звёзды
        for s in stars where s.x < playWidth {
            ctx.setFillColor(NSColor(white: 1, alpha: 0.15 + s.depth * 0.5).cgColor)
            ctx.fill(CGRect(x: s.x, y: s.y, width: 1, height: 1))
        }

        // Земля: бегущий пунктир
        let offset = distance.truncatingRemainder(dividingBy: 14)
        ctx.setFillColor(NSColor(white: 1, alpha: 0.28).cgColor)
        var x = -offset
        while x < playWidth {
            ctx.fill(CGRect(x: x, y: ground - 1.5, width: 7, height: 1))
            x += 14
        }

        obstacles.forEach { drawObstacle(ctx, $0) }
        drawRobot(ctx)

        for d in dust {
            ctx.setFillColor(cyan.withAlphaComponent(d.life * 0.7).cgColor)
            ctx.fill(CGRect(x: d.x, y: d.y, width: 1.5, height: 1.5))
        }

        drawHUD(w: w, h: h)
        drawExit(ctx, w: w, h: h)
    }

    private func drawRobot(_ ctx: CGContext) {
        let baseY = ground + robotY
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 6, color: cyan.withAlphaComponent(0.8).cgColor)

        // Ноги: на земле — шагают, в воздухе — вместе
        ctx.setFillColor(cyan.blended(withFraction: 0.35, of: .black)!.cgColor)
        let stepPhase = robotY == 0 && state != .over ? Int(time * 14) % 2 : 0
        ctx.fill(CGRect(x: robotX + 2, y: baseY, width: 3, height: stepPhase == 0 ? 3 : 1.5))
        ctx.fill(CGRect(x: robotX + robotW - 5, y: baseY, width: 3, height: stepPhase == 1 ? 3 : 1.5))

        // Корпус
        let body = CGRect(x: robotX, y: baseY + 2.5, width: robotW, height: robotH - 2.5)
        ctx.addPath(CGPath(roundedRect: body, cornerWidth: 3, cornerHeight: 3, transform: nil))
        ctx.setFillColor(cyan.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Визор и глаз
        let visor = CGRect(x: robotX + 3, y: baseY + 7, width: robotW - 4, height: 4)
        ctx.addPath(CGPath(roundedRect: visor, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
        ctx.setFillColor(NSColor(srgbRed: 0.02, green: 0.15, blue: 0.2, alpha: 1).cgColor)
        ctx.fillPath()
        let eyeColor = state == .over ? bugRed : NSColor.white
        ctx.setFillColor(eyeColor.cgColor)
        ctx.fill(CGRect(x: robotX + robotW - 5, y: baseY + 8, width: 2, height: 2))

        // Антенна с огоньком
        ctx.setFillColor(cyan.cgColor)
        ctx.fill(CGRect(x: robotX + 5.5, y: baseY + robotH, width: 1, height: 2))
        let blink = 0.5 + 0.5 * sin(time * 6)
        ctx.setFillColor(NSColor.systemYellow.withAlphaComponent(0.6 + 0.4 * blink).cgColor)
        ctx.fillEllipse(in: CGRect(x: robotX + 4.5, y: baseY + robotH + 1.5, width: 3, height: 3))
    }

    private func drawObstacle(_ ctx: CGContext, _ o: Obstacle) {
        ctx.saveGState()
        switch o.kind {
        case .spike:
            ctx.setShadow(offset: .zero, blur: 4, color: spikeOrange.withAlphaComponent(0.7).cgColor)
            ctx.setFillColor(spikeOrange.cgColor)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: o.x, y: o.y))
            path.addLine(to: CGPoint(x: o.x + o.w / 2, y: o.y + o.h))
            path.addLine(to: CGPoint(x: o.x + o.w, y: o.y))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.fillPath()
        case .bug:
            ctx.setShadow(offset: .zero, blur: 4, color: bugRed.withAlphaComponent(0.7).cgColor)
            ctx.setFillColor(bugRed.cgColor)
            ctx.fillEllipse(in: CGRect(x: o.x, y: o.y + 1, width: o.w, height: o.h - 1))
            // Лапки шевелятся
            let wiggle: CGFloat = Int(time * 12) % 2 == 0 ? 1 : 0
            ctx.setStrokeColor(bugRed.cgColor)
            ctx.setLineWidth(1)
            for i in 0..<3 {
                let lx = o.x + 2 + CGFloat(i) * 4
                ctx.move(to: CGPoint(x: lx, y: o.y + 2))
                ctx.addLine(to: CGPoint(x: lx - 1 + wiggle, y: o.y))
            }
            ctx.strokePath()
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fill(CGRect(x: o.x + 2, y: o.y + 4, width: 1.5, height: 1.5))
            ctx.fill(CGRect(x: o.x + 5, y: o.y + 4, width: 1.5, height: 1.5))
        case .drone:
            ctx.setShadow(offset: .zero, blur: 5, color: dronePurple.withAlphaComponent(0.8).cgColor)
            ctx.setFillColor(dronePurple.cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: o.x, y: o.y, width: o.w, height: o.h - 2),
                               cornerWidth: 2, cornerHeight: 2, transform: nil))
            ctx.fillPath()
            // Винты мигают
            let spin = Int(time * 20) % 2 == 0
            ctx.setFillColor(NSColor(white: 1, alpha: 0.8).cgColor)
            ctx.fill(CGRect(x: o.x - (spin ? 1 : 0), y: o.y + o.h - 1.5, width: spin ? 6 : 4, height: 1))
            ctx.fill(CGRect(x: o.x + o.w - (spin ? 5 : 4), y: o.y + o.h - 1.5, width: spin ? 6 : 4, height: 1))
            ctx.setFillColor(NSColor.systemRed.cgColor)
            ctx.fill(CGRect(x: o.x + o.w / 2 - 1, y: o.y + 1, width: 2, height: 2))
        }
        ctx.restoreGState()
    }

    private func drawHUD(w: CGFloat, h: CGFloat) {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black
        shadow.shadowBlurRadius = 3
        let scoreAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.85),
            .shadow: shadow,
        ]
        let scoreText = String(format: "%05d  ·  рекорд %05d", score, best) as NSString
        let scoreSize = scoreText.size(withAttributes: scoreAttrs)
        scoreText.draw(at: NSPoint(x: playWidth - scoreSize.width - 10, y: (h - scoreSize.height) / 2), withAttributes: scoreAttrs)

        let message: String?
        switch state {
        case .ready: message = "▶  Коснись — играть  ·  прыгай через жуков и шипы, под дронами не прыгай"
        case .over: message = "Бах!  Счёт \(score)\(score >= best && score > 0 ? " — новый рекорд!" : "")  ·  коснись — ещё раз"
        case .playing: message = nil
        }
        guard let message else { return }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .bold),
            .foregroundColor: NSColor.white,
            .shadow: shadow,
        ]
        let text = message as NSString
        let size = text.size(withAttributes: attrs)
        let pulse = state == .ready ? 0.75 + 0.25 * sin(time * 3) : 1
        var drawAttrs = attrs
        drawAttrs[.foregroundColor] = NSColor.white.withAlphaComponent(pulse)
        let x = max(robotX + 40, (playWidth - scoreSize.width - 20 - size.width) / 2 + 40)
        // Тёмная плашка под текстом, чтобы препятствия не путались с буквами.
        if let ctx = NSGraphicsContext.current?.cgContext {
            let plate = CGRect(x: x - 10, y: 4, width: size.width + 20, height: h - 8)
            ctx.addPath(CGPath(roundedRect: plate, cornerWidth: 5, cornerHeight: 5, transform: nil))
            ctx.setFillColor(NSColor(white: 0, alpha: 0.72).cgColor)
            ctx.fillPath()
        }
        text.draw(at: NSPoint(x: x, y: (h - size.height) / 2), withAttributes: drawAttrs)
    }

    private func drawExit(_ ctx: CGContext, w: CGFloat, h: CGFloat) {
        let rect = CGRect(x: w - exitWidth + 8, y: 3, width: exitWidth - 12, height: h - 6)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil))
        ctx.setFillColor(NSColor(white: 0.25, alpha: 1).cgColor)
        ctx.fillPath()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.9),
        ]
        let text = "Выйти" as NSString
        let size = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attrs)
    }
}

import AppKit
import SwiftUI

/// Окно настроек. Создаётся при первом открытии и потом просто показывается.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    let model: SettingsModel
    private var window: NSWindow?
    private var didSetIcon = false

    init(model: SettingsModel) {
        self.model = model
    }

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView(model: model))
            let window = NSWindow(contentViewController: hosting)
            window.title = "Настройки TachBar"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.toolbar = NSToolbar(identifier: "settings")
            window.toolbarStyle = .unified
            window.setContentSize(NSSize(width: 980, height: 680))
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            window.setFrameAutosaveName("TachBarSettings")
            self.window = window
        }
        // На время работы с окном показываем приложение в Dock и ⌘Tab.
        NSApp.setActivationPolicy(.regular)
        if !didSetIcon {
            let renderer = ImageRenderer(content: AppMark(size: 200).padding(28))
            renderer.scale = 2
            if let icon = renderer.nsImage { NSApp.applicationIconImage = icon }
            didSetIcon = true
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    #if DEBUG
    /// Только для разработки: сохраняет снимок окна настроек в PNG.
    /// Запуск: TachBar --settings --snapshot /путь/файл.png [--page general|about]
    func snapshot(to path: String) {
        guard let view = window?.contentView?.superview ?? window?.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    /// Только для разработки: кадры низкого заряда и статусов Claude в один PNG.
    static func snapshotOverlays(to path: String) {
        let low = BatteryInfo(percent: 8, batteryWatts: -11.6, systemWatts: 11.6, adapterWatts: 0,
                              isPluggedIn: false, isCharging: false, isFull: false, minutesLeft: 27)
        var views: [NSView] = []
        for t in [0.15, 0.6, 2.0] {
            let v = ChargingAnimationView(frame: NSRect(x: 0, y: 0, width: TouchBarMetrics.overlayWidth, height: 30))
            v.style = .lowBattery
            v.infoOverride = low
            v.timeOverride = t
            views.append(v)
        }
        let samples: [(ClaudeEvent.Kind, Double)] = [(.done, 0.25), (.done, 2.6), (.permission, 2.6), (.question, 2.6)]
        for (kind, t) in samples {
            var event = ClaudeStatusController.sample(kind)
            event.cwd = "/Users/me/tachbar"
            let v = ClaudeStatusView(event: event)
            v.frame = NSRect(x: 0, y: 0, width: TouchBarMetrics.overlayWidth, height: 30)
            v.timeOverride = t
            views.append(v)
        }
        let size = NSSize(width: TouchBarMetrics.overlayWidth, height: 30)
        let gap: CGFloat = 10
        let total = NSSize(width: size.width, height: (size.height + gap) * CGFloat(views.count))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(total.width * 2), pixelsHigh: Int(total.height * 2),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = total
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = context
        NSColor(white: 0.2, alpha: 1).setFill()
        NSRect(origin: .zero, size: total).fill()
        for (index, view) in views.enumerated() {
            context.cgContext.saveGState()
            context.cgContext.translateBy(x: 0, y: total.height - CGFloat(index + 1) * (size.height + gap) + gap / 2)
            view.draw(view.bounds)
            context.cgContext.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    /// Только для разработки: кнопка «Лимиты Claude» свёрнутая и раскрытая.
    static func snapshotUsage(to path: String) {
        let collapsed = ClaudeUsageWidget()
        let expanded = ClaudeUsageWidget()
        let views = [collapsed.makeItem().view!, expanded.makeItem().view!]
        expanded.perform(Selector(("toggle")))
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 90), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = .black
        window.contentView = stack
        window.orderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            guard let content = window.contentView,
                  let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return }
            content.cacheDisplay(in: content.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            window.orderOut(nil)
            _ = [collapsed, expanded]
        }
    }

    /// Только для разработки: снимок инспектора своей кнопки целиком (в высоком окне).
    static func snapshotCustomInspector(to path: String, group: Bool = false) {
        var config = WidgetConfig.custom(title: "Мой IP", symbol: "network", color: "teal", action: "terminal",
                                         value: "git status", inFinderFolder: true)
        config.showTitle = true
        let folder = GroupTemplates.all[1].make()
        let view = Form {
            if group { GroupOptions(config: .constant(folder)) } else { CustomButtonOptions(config: .constant(config)) }
        }
            .formStyle(.grouped)
            .frame(width: 700, height: 980)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 980), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: view)
        window.orderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard let content = window.contentView,
                  let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return }
            content.cacheDisplay(in: content.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            window.orderOut(nil)
        }
    }

    /// Только для разработки: кадры анимации зарядки (t = 0.4, 1.1, 2.4, 4.0 с) в один PNG, масштаб 2x.
    static func snapshotChargingAnimation(to path: String) {
        let times = [0.4, 1.1, 2.4, 4.0]
        let size = NSSize(width: TouchBarMetrics.overlayWidth, height: 30)
        let gap: CGFloat = 10
        let total = NSSize(width: size.width, height: (size.height + gap) * CGFloat(times.count))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(total.width * 2), pixelsHigh: Int(total.height * 2),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = total
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = context
        NSColor(white: 0.2, alpha: 1).setFill()
        NSRect(origin: .zero, size: total).fill()
        for (index, t) in times.enumerated() {
            let view = ChargingAnimationView(frame: NSRect(origin: .zero, size: size))
            view.timeOverride = t
            view.infoOverride = BatteryInfo(percent: 47, batteryWatts: 45.9, systemWatts: 11.6, adapterWatts: 57.5,
                                            isPluggedIn: true, isCharging: true, isFull: false, minutesLeft: 78)
            context.cgContext.saveGState()
            context.cgContext.translateBy(x: 0, y: total.height - CGFloat(index + 1) * (size.height + gap) + gap / 2)
            view.draw(view.bounds)
            context.cgContext.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
    #endif

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

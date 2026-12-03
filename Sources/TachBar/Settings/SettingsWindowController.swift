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

    /// Только для разработки: снимок инспектора своей кнопки целиком (в высоком окне).
    static func snapshotCustomInspector(to path: String) {
        var config = WidgetConfig.custom(title: "Мой IP", symbol: "network", color: "teal", action: "terminal",
                                         value: "git status", inFinderFolder: true)
        config.showTitle = true
        let view = Form { CustomButtonOptions(config: .constant(config)) }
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
    #endif

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

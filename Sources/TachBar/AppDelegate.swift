import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var touchBarController: TouchBarController!
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Здесь собирается панель: добавляй и убирай виджеты в этом списке.
        let widgets: [Widget] = [
            BatteryWidget(),
            SystemMonitorWidget(),
            ClaudeLauncherWidget(),
        ]

        touchBarController = TouchBarController(widgets: widgets, hideControlStrip: false)
        touchBarController.setup()
        touchBarController.present()

        setupStatusItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        touchBarController?.teardown()
    }

    // MARK: - Иконка в строке меню

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let image = NSImage(systemSymbolName: "menubar.rectangle", accessibilityDescription: "TachBar") {
            image.isTemplate = true
            statusItem.button?.image = image
        } else {
            statusItem.button?.title = "TB"
        }

        let menu = NSMenu()
        menu.addItem(withTitle: "Показать панель", action: #selector(showBar), keyEquivalent: "s").target = self
        menu.addItem(withTitle: "Скрыть панель", action: #selector(hideBar), keyEquivalent: "h").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Выход", action: #selector(quit), keyEquivalent: "q").target = self
        statusItem.menu = menu
    }

    @objc private func showBar() { touchBarController.present() }
    @objc private func hideBar() { touchBarController.minimize() }
    @objc private func quit() { NSApp.terminate(nil) }
}

import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let touchBarController = TouchBarController()
    private var statusItem: NSStatusItem!
    private var configWatchTimer: Timer?
    private var configDate: Date?
    private let settingsModel = SettingsModel()
    private lazy var settingsWindow = SettingsWindowController(model: settingsModel)

    func applicationDidFinishLaunching(_ notification: Notification) {
        touchBarController.setup()
        settingsModel.onSaved = { [weak self] in self?.reloadConfig(showErrors: false) }
        setupStatusItem()
        setupMainMenu()
        reloadConfig(showErrors: true)
        watchConfig()

        if CommandLine.arguments.contains("--settings") { settingsWindow.show() }
        #if DEBUG
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--page"), i + 1 < args.count, let page = SettingsPage(rawValue: args[i + 1]) {
            settingsModel.page = page
        }
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            let path = args[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.settingsWindow.snapshot(to: path) }
        }
        if let i = args.firstIndex(of: "--snapshot-inspector"), i + 1 < args.count {
            SettingsWindowController.snapshotCustomInspector(to: args[i + 1])
        }
        #endif
    }

    /// Повторный запуск (двойной клик по TachBar.app) открывает настройки.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settingsWindow.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        touchBarController.teardown()
    }

    // MARK: - Настройки

    /// Читает config.json и пересобирает панель. Кнопки задаются только в файле.
    private func reloadConfig(showErrors: Bool) {
        configDate = ConfigStore.modificationDate()
        let config: AppConfig
        do {
            config = try ConfigStore.load()
        } catch {
            NSLog("[TachBar] Ошибка в настройках: %@", ConfigStore.describe(error))
            if showErrors { showConfigError(error) }
            return // оставляем текущую панель
        }

        // Повторяющиеся типы пропускаем: у каждой кнопки свой идентификатор.
        var seen = Set<String>()
        let widgets = config.widgets
            .compactMap(WidgetFactory.make)
            .filter { seen.insert($0.identifier.rawValue).inserted }

        touchBarController.setWidgets(widgets, hideControlStrip: config.hideControlStrip)
        applyLaunchAtLogin(config.launchAtLogin)
        settingsModel.apply(config)
    }

    /// Следим за файлом: сохранил — панель обновилась.
    private func watchConfig() {
        let timer = Timer(timeInterval: 1.5, target: self, selector: #selector(checkConfigChanged), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        configWatchTimer = timer
    }

    @objc private func checkConfigChanged() {
        let date = ConfigStore.modificationDate()
        if date != configDate { reloadConfig(showErrors: true) }
    }

    private func showConfigError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Ошибка в настройках TachBar"
        alert.informativeText = "\(ConfigStore.describe(error))\n\nФайл: \(ConfigStore.url.path)\nПанель осталась прежней."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Открыть настройки")
        alert.addButton(withTitle: "ОК")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { openConfig() }
    }

    // MARK: - Автозапуск

    private func applyLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled, service.status != .enabled {
                try service.register()
            } else if !enabled, service.status == .enabled {
                try service.unregister()
            }
        } catch {
            NSLog("[TachBar] Автозапуск: %@", error.localizedDescription)
        }
    }

    // MARK: - Главное меню (нужно для ⌘C/⌘V/⌘Z в полях ввода окна настроек)

    private func setupMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Настройки…", action: #selector(openSettings), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Закрыть окно", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Выйти из TachBar", action: #selector(quit), keyEquivalent: "q").target = self
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Правка")
        editMenu.addItem(withTitle: "Отменить", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Повторить", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Вырезать", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Копировать", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Вставить", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Выбрать всё", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)

        NSApp.mainMenu = main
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
        menu.addItem(withTitle: "Настройки…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Открыть файл настроек (JSON)…", action: #selector(openConfig), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Применить настройки из файла", action: #selector(applyConfig), keyEquivalent: "r").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Выход", action: #selector(quit), keyEquivalent: "q").target = self
        statusItem.menu = menu
    }

    @objc private func openSettings() { settingsWindow.show() }
    @objc private func showBar() { touchBarController.present() }
    @objc private func hideBar() { touchBarController.minimize() }
    @objc private func applyConfig() { reloadConfig(showErrors: true) }
    @objc private func quit() { NSApp.terminate(nil) }

    /// Открывает config.json в текстовом редакторе.
    @objc private func openConfig() {
        ConfigStore.ensureExists()
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        let editor = NSWorkspace.shared.urlForApplication(toOpen: ConfigStore.url) ?? textEdit
        NSWorkspace.shared.open([ConfigStore.url], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration())
    }
}

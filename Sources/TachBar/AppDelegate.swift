import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let touchBarController = TouchBarController()
    private var statusItem: NSStatusItem!
    private var configWatchTimer: Timer?
    private var configDate: Date?
    private let settingsModel = SettingsModel()
    private let powerWatcher = PowerWatcher()
    private var chargingAnimationEnabled = true
    private var lowBatteryEnabled = true
    private var lowBatteryThreshold = 10
    /// Анимацию низкого заряда показываем один раз за разряд (снова — после зарядки).
    private var lowBatteryShown = false
    private lazy var claudeStatus = ClaudeStatusController(touchBar: touchBarController)
    /// Все кнопки панели с их фильтром по приложениям.
    private var entries: [(apps: [String]?, widget: Widget)] = []
    private var hideControlStripSetting = false
    private var shownIdentifiers: [String] = []
    private lazy var settingsWindow = SettingsWindowController(model: settingsModel)

    func applicationDidFinishLaunching(_ notification: Notification) {
        touchBarController.setup()
        settingsModel.onSaved = { [weak self] in self?.reloadConfig(showErrors: false) }
        settingsModel.onPreviewChargingAnimation = { [weak self] in self?.showChargingAnimation() }
        settingsModel.onPreviewLowBattery = { [weak self] in self?.showLowBatteryAnimation() }
        settingsModel.onPreviewClaude = { [weak self] kind in self?.claudeStatus.show(ClaudeStatusController.sample(kind)) }
        powerWatcher.onChange = { [weak self] pluggedIn in
            MainActor.assumeIsolated { self?.powerChanged(pluggedIn: pluggedIn) }
        }
        powerWatcher.onUpdate = { [weak self] in
            MainActor.assumeIsolated { self?.checkLowBattery() }
        }
        powerWatcher.start()
        _ = claudeStatus // начать слушать события хуков
        NotificationCenter.default.addObserver(self, selector: #selector(startGame), name: .tachBarStartGame, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontAppChanged(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(demoRequested(_:)), name: Notification.Name("local.tachbar.demo"),
            object: nil, suspensionBehavior: .deliverImmediately)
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
        if args.contains("--group-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.touchBarController.openFirstGroup() }
        }
        if args.contains("--charging-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.showChargingAnimation() }
        }
        if let i = args.firstIndex(of: "--snapshot-charging"), i + 1 < args.count {
            SettingsWindowController.snapshotChargingAnimation(to: args[i + 1])
        }
        if let i = args.firstIndex(of: "--snapshot-overlays"), i + 1 < args.count {
            SettingsWindowController.snapshotOverlays(to: args[i + 1])
        }
        if let i = args.firstIndex(of: "--snapshot-usage"), i + 1 < args.count {
            SettingsWindowController.snapshotUsage(to: args[i + 1])
        }
        if let i = args.firstIndex(of: "--snapshot-group"), i + 1 < args.count {
            SettingsWindowController.snapshotCustomInspector(to: args[i + 1], group: true)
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
        entries.forEach { $0.widget.stop() }
        entries = config.widgets.compactMap { item in
            guard let widget = WidgetFactory.make(item), seen.insert(widget.identifier.rawValue).inserted else { return nil }
            return (item.apps, widget)
        }
        hideControlStripSetting = config.hideControlStrip
        applyVisibleWidgets(force: true)
        applyLaunchAtLogin(config.launchAtLogin)
        chargingAnimationEnabled = config.chargingAnimation
        lowBatteryEnabled = config.lowBatteryAnimation
        lowBatteryThreshold = config.lowBatteryThreshold
        claudeStatus.isEnabled = config.claudeStatus
        claudeStatus.skipWhenFocused = config.claudeSkipWhenFocused
        settingsModel.apply(config)
    }

    /// Кнопки для текущего активного приложения (у кого задан список apps).
    private func applyVisibleWidgets(force: Bool = false) {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        // Своё окно настроек не меняет набор кнопок.
        if !force, front == Bundle.main.bundleIdentifier { return }
        let visible = entries.filter { $0.apps?.isEmpty ?? true || $0.apps!.contains(front) }.map(\.widget)
        let ids = visible.map(\.identifier.rawValue)
        guard force || ids != shownIdentifiers else { return }
        shownIdentifiers = ids
        touchBarController.setWidgets(visible, hideControlStrip: hideControlStripSetting)
    }

    @objc private func frontAppChanged(_ notification: Notification) {
        MainActor.assumeIsolated { applyVisibleWidgets() }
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

    // MARK: - Анимация зарядки

    private func powerChanged(pluggedIn: Bool) {
        if pluggedIn {
            lowBatteryShown = false
            touchBarController.hideOverlay(tag: "lowBattery")
            if chargingAnimationEnabled { showChargingAnimation() }
        } else {
            touchBarController.hideOverlay(tag: "charging")
            checkLowBattery()
        }
    }

    /// Анимация на весь Touch Bar до первого касания.
    @objc private func showChargingAnimation() {
        showBatteryOverlay(style: .charging, tag: "charging")
    }

    // MARK: - Игра

    @objc private func startGame() {
        let game = RunnerGameView()
        game.onExit = { [weak self] in self?.touchBarController.hideOverlay(tag: "game") }
        touchBarController.showOverlay(game, tag: "game")
    }

    // MARK: - Низкий заряд

    private func checkLowBattery() {
        guard let info = BatteryInfo.read() else { return }
        if info.isPluggedIn || info.percent > lowBatteryThreshold + 2 {
            lowBatteryShown = false
            return
        }
        guard lowBatteryEnabled, !lowBatteryShown, info.percent <= lowBatteryThreshold else { return }
        lowBatteryShown = true
        showLowBatteryAnimation()
    }

    @objc private func showLowBatteryAnimation() {
        showBatteryOverlay(style: .lowBattery, tag: "lowBattery")
    }

    private func showBatteryOverlay(style: ChargingAnimationView.Style, tag: String) {
        let view = ChargingAnimationView()
        view.style = style
        view.onTouch = { [weak self, weak view] in
            view?.stop()
            self?.touchBarController.hideOverlay(tag: tag)
        }
        touchBarController.showOverlay(view, tag: tag)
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
        let demos = NSMenuItem(title: "Показать анимацию", action: nil, keyEquivalent: "")
        let demoMenu = NSMenu()
        demoMenu.addItem(withTitle: "Зарядка", action: #selector(showChargingAnimation), keyEquivalent: "").target = self
        demoMenu.addItem(withTitle: "Низкий заряд", action: #selector(showLowBatteryAnimation), keyEquivalent: "").target = self
        demoMenu.addItem(withTitle: "Claude готов", action: #selector(demoClaudeDone), keyEquivalent: "").target = self
        demoMenu.addItem(withTitle: "Claude ждёт разрешения", action: #selector(demoClaudePermission), keyEquivalent: "").target = self
        demos.submenu = demoMenu
        menu.addItem(demos)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Настройки…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Открыть файл настроек (JSON)…", action: #selector(openConfig), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Применить настройки из файла", action: #selector(applyConfig), keyEquivalent: "r").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Выход", action: #selector(quit), keyEquivalent: "q").target = self
        statusItem.menu = menu
    }

    @objc private func openSettings() { settingsWindow.show() }
    /// Демо из терминала (`TachBar --demo …`).
    @objc private func demoRequested(_ notification: Notification) {
        let name = notification.userInfo?["name"] as? String ?? ""
        MainActor.assumeIsolated {
            switch name {
            case "charging": showChargingAnimation()
            case "lowBattery": showLowBatteryAnimation()
            case "claude-done": claudeStatus.show(ClaudeStatusController.sample(.done))
            case "claude-permission": claudeStatus.show(ClaudeStatusController.sample(.permission))
            case "claude-question": claudeStatus.show(ClaudeStatusController.sample(.question))
            case "game": startGame()
            case "group": touchBarController.openFirstGroup()
            case let other where other.hasPrefix("group:"):
                touchBarController.openFirstGroup(named: String(other.dropFirst("group:".count)))
            case "hide":
                touchBarController.hideOverlay()
                touchBarController.closeGroup()
            default: break
            }
        }
    }

    @objc private func demoClaudeDone() { claudeStatus.show(ClaudeStatusController.sample(.done)) }
    @objc private func demoClaudePermission() { claudeStatus.show(ClaudeStatusController.sample(.permission)) }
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

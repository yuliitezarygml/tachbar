import AppKit

/// Кнопка, которую пользователь собирает сам: название, иконка, цвет и действие.
final class CustomButtonWidget: NSObject, Widget {
    /// Что делает кнопка.
    enum Action: String, CaseIterable {
        case shell        // выполнить команду в фоне
        case terminal     // открыть Terminal с командой
        case app          // открыть приложение
        case open         // открыть ссылку, файл или папку
        case applescript  // выполнить AppleScript
        case output       // показать результат команды на кнопке (по нажатию)
    }

    let identifier: NSTouchBarItem.Identifier
    private let config: WidgetConfig
    private let button = NSButton(title: "", target: nil, action: nil)
    private var isExpanded = false
    private var isRunning = false

    init(config: WidgetConfig) {
        self.config = config
        identifier = .widget("custom.\(config.id ?? config.title ?? UUID().uuidString)")
    }

    var action: Action { Action(rawValue: config.action ?? "") ?? .shell }

    func makeItem() -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        button.target = self
        button.action = #selector(tapped)
        showCollapsed()
        item.view = button
        item.customizationLabel = config.title ?? "Своя кнопка"
        return item
    }

    // MARK: - Вид

    private var symbolImage: NSImage? { Self.symbolImage(config) }
    private var textIcon: String? { Self.textIcon(config) }

    private func showCollapsed() {
        Self.applyAppearance(to: button, config: config)
    }

    // MARK: - Общий вид (своя кнопка и папка)

    static func symbolImage(_ config: WidgetConfig) -> NSImage? {
        guard let symbol = config.symbol, !symbol.isEmpty else { return nil }
        return NSImage(systemSymbolName: symbol, accessibilityDescription: config.title)
    }

    /// Если в поле иконки не имя SF Symbol, а эмодзи или текст.
    static func textIcon(_ config: WidgetConfig) -> String? {
        guard let symbol = config.symbol, !symbol.isEmpty, symbolImage(config) == nil else { return nil }
        return symbol
    }

    /// Иконка/эмодзи, название (если включено) и цвет кнопки.
    static func applyAppearance(to button: NSButton, config: WidgetConfig) {
        button.bezelColor = ButtonColors.nsColor(config.color)
        button.symbolConfiguration = .init(pointSize: 15, weight: .regular)
        let image = symbolImage(config)
        let emoji = textIcon(config)
        let showTitle = (config.showTitle ?? false) || (image == nil && emoji == nil)
        button.image = image
        var text = [emoji, showTitle ? config.title : nil].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        if text.isEmpty && image == nil { text = "•" }
        button.title = text
        button.imagePosition = text.isEmpty ? .imageOnly : .imageLeading
    }

    private func showText(_ text: String) {
        button.image = symbolImage
        button.imagePosition = symbolImage == nil ? .noImage : .imageLeading
        let prefix = textIcon.map { "\($0) " } ?? ""
        button.title = prefix + text
    }

    // MARK: - Нажатие

    @objc private func tapped() {
        if action == .output {
            toggleOutput()
        } else {
            Self.perform(config)
        }
    }

    private func toggleOutput() {
        if isExpanded {
            isExpanded = false
            showCollapsed()
            return
        }
        guard !isRunning else { return }
        isRunning = true
        showText("…")
        MacActions.runShell(config.value ?? "") { [weak self] output, success in
            guard let self else { return }
            self.isRunning = false
            self.isExpanded = true
            self.showText(Self.shorten(output.isEmpty ? (success ? "готово" : "ошибка") : output))
        }
    }

    /// Первая строка результата, не длиннее 80 символов.
    static func shorten(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        return line.count > 80 ? String(line.prefix(79)) + "…" : line
    }

    /// Выполняет действие кнопки. Используется и Touch Bar, и кнопкой «Проверить» в настройках.
    static func perform(_ config: WidgetConfig, completion: ((String) -> Void)? = nil) {
        let value = config.value ?? ""
        switch Action(rawValue: config.action ?? "") ?? .shell {
        case .shell, .output:
            MacActions.runShell(value) { output, success in
                completion?(output.isEmpty ? (success ? "Готово" : "Команда завершилась с ошибкой") : output)
            }
        case .terminal:
            let folder = (config.inFinderFolder ?? false) ? (MacActions.frontFinderFolder() ?? NSHomeDirectory()) : nil
            MacActions.openTerminal(in: folder, running: value)
            completion?("Открыт Terminal")
        case .app:
            MacActions.openApplication(value)
            completion?("Приложение открыто")
        case .open:
            MacActions.open(value)
            completion?("Открыто")
        case .applescript:
            let result = MacActions.runAppleScript(value)
            completion?(result?.stringValue ?? "Готово")
        }
    }
}

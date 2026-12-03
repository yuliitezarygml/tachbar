import Foundation

/// Настройки из ~/.config/tachbar/config.json.
struct AppConfig: Codable, Equatable {
    /// Запускать TachBar при входе в систему.
    var launchAtLogin = true
    /// Панель на всю ширину Touch Bar (без Control Strip).
    var hideControlStrip = false
    /// Анимация на весь Touch Bar при подключении зарядки.
    var chargingAnimation = true
    /// Красная анимация при низком заряде.
    var lowBatteryAnimation = true
    /// Порог низкого заряда, %.
    var lowBatteryThreshold = 10
    /// Статус Claude Code на Touch Bar (через хуки).
    var claudeStatus = true
    /// Не показывать «Claude готов», если окно с этим Claude уже перед глазами.
    var claudeSkipWhenFocused = false
    /// Кнопки слева направо.
    var widgets: [WidgetConfig] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? true
        hideControlStrip = try c.decodeIfPresent(Bool.self, forKey: .hideControlStrip) ?? false
        chargingAnimation = try c.decodeIfPresent(Bool.self, forKey: .chargingAnimation) ?? true
        lowBatteryAnimation = try c.decodeIfPresent(Bool.self, forKey: .lowBatteryAnimation) ?? true
        lowBatteryThreshold = try c.decodeIfPresent(Int.self, forKey: .lowBatteryThreshold) ?? 10
        claudeStatus = try c.decodeIfPresent(Bool.self, forKey: .claudeStatus) ?? true
        claudeSkipWhenFocused = try c.decodeIfPresent(Bool.self, forKey: .claudeSkipWhenFocused) ?? false
        widgets = try c.decodeIfPresent([WidgetConfig].self, forKey: .widgets) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case launchAtLogin, hideControlStrip, chargingAnimation, lowBatteryAnimation, lowBatteryThreshold
        case claudeStatus, claudeSkipWhenFocused, widgets
    }
}

/// Одна кнопка в настройках. Поля, кроме type, необязательные.
struct WidgetConfig: Codable, Equatable {
    var type: String
    /// false — кнопка выключена, но остаётся в файле.
    var enabled: Bool?
    /// claude: команда после cd в папку (пустая строка — только открыть Terminal).
    var command: String?
    /// screenshot: "file" или "clipboard".
    var mode: String?
    /// battery: что показывать при раскрытии — percent, battery, system, time.
    var fields: [String]?
    /// systemMonitor: какие показатели — cpu, ram, gpu.
    var metrics: [String]?

    // Своя кнопка (type "custom")
    /// Уникальный id, чтобы своих кнопок могло быть много.
    var id: String?
    /// Название.
    var title: String?
    /// Имя SF Symbol (например "star.fill") или эмодзи.
    var symbol: String?
    /// Цвет: gray, blue, indigo, purple, pink, red, orange, yellow, green, teal.
    var color: String?
    /// Показывать название рядом с иконкой.
    var showTitle: Bool?
    /// shell, terminal, app, open, applescript, output.
    var action: String?
    /// Команда, путь к приложению, ссылка или текст AppleScript.
    var value: String?
    /// terminal: открыть в папке из Finder.
    var inFinderFolder: Bool?
    /// group: кнопки внутри папки.
    var items: [WidgetConfig]?
    /// Показывать только когда впереди одно из этих приложений (bundle id). Пусто — всегда.
    var apps: [String]?

    init(type: String, enabled: Bool? = nil, command: String? = nil, mode: String? = nil,
         fields: [String]? = nil, metrics: [String]? = nil) {
        self.type = type
        self.enabled = enabled
        self.command = command
        self.mode = mode
        self.fields = fields
        self.metrics = metrics
    }

    /// Новая папка.
    static func group(title: String, symbol: String = "folder.fill", color: String = "gray", items: [WidgetConfig] = []) -> WidgetConfig {
        var config = WidgetConfig(type: "group")
        config.id = UUID().uuidString.lowercased()
        config.title = title
        config.symbol = symbol
        config.color = color == "gray" ? nil : color
        config.showTitle = true
        config.items = items
        return config
    }

    /// Новая своя кнопка.
    static func custom(title: String, symbol: String, color: String, action: String, value: String,
                       showTitle: Bool = false, inFinderFolder: Bool? = nil) -> WidgetConfig {
        var config = WidgetConfig(type: "custom")
        config.id = UUID().uuidString.lowercased()
        config.title = title
        config.symbol = symbol
        config.color = color
        config.action = action
        config.value = value
        config.showTitle = showTitle ? true : nil
        config.inFinderFolder = inFinderFolder
        return config
    }
}

enum ConfigStore {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/tachbar/config.json")

    static let defaultJSON = """
    {
      "launchAtLogin": true,
      "hideControlStrip": false,
      "chargingAnimation": true,
      "widgets": [
        { "type": "battery" },
        { "type": "systemMonitor" },
        { "type": "claude", "command": "claude" },
        { "type": "screenshot", "mode": "file" }
      ]
    }

    """

    /// Создаёт файл с настройками по умолчанию, если его ещё нет.
    static func ensureExists() {
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try defaultJSON.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            NSLog("[TachBar] Не удалось создать настройки: %@", error.localizedDescription)
        }
    }

    static func load() throws -> AppConfig {
        ensureExists()
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(AppConfig.self, from: data)
    }

    /// Сохраняет настройки (их сразу подхватит слежение за файлом).
    static func save(_ config: AppConfig) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        var data = try encoder.encode(config)
        data.append(0x0A)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    static func modificationDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// Понятный текст ошибки JSON для человека.
    static func describe(_ error: Error) -> String {
        switch error {
        case DecodingError.dataCorrupted(let context):
            let underlying = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
            return "Файл не является правильным JSON. \(underlying ?? context.debugDescription)"
        case DecodingError.keyNotFound(let key, let context):
            return "Нет поля «\(key.stringValue)» в \(path(context.codingPath))."
        case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context):
            return "Неверное значение в \(path(context.codingPath)): \(context.debugDescription)"
        default:
            return error.localizedDescription
        }
    }

    private static func path(_ codingPath: [CodingKey]) -> String {
        let parts = codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }
        return parts.isEmpty ? "корне файла" : parts.joined(separator: ".")
    }
}

/// Превращает настройки в виджеты.
enum WidgetFactory {
    static func make(_ config: WidgetConfig) -> Widget? {
        guard config.enabled ?? true else { return nil }
        switch config.type {
        case "battery":
            return BatteryWidget(fields: config.fields)
        case "systemMonitor":
            return SystemMonitorWidget(metrics: config.metrics)
        case "claudeUsage":
            return ClaudeUsageWidget()
        case "game":
            return GameWidget()
        case "claude":
            return ClaudeLauncherWidget(command: config.command ?? "claude")
        case "screenshot":
            return ScreenshotWidget(mode: ScreenshotWidget.Mode(rawValue: config.mode ?? "") ?? .file)
        case "custom":
            return CustomButtonWidget(config: config)
        case "group":
            return GroupWidget(config: config)
        default:
            NSLog("[TachBar] Неизвестный тип кнопки в настройках: %@", config.type)
            return nil
        }
    }
}

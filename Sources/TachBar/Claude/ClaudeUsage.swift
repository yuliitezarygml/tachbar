import Foundation

/// Лимиты подписки Claude (из status line Claude Code: поле rate_limits).
struct ClaudeUsage {
    struct Window {
        var usedPercent: Double
        var resetsAt: Date?
    }

    /// Окно 5 часов («сессия»).
    var fiveHour: Window?
    /// Окно 7 дней («неделя»).
    var sevenDay: Window?
    /// Лимит расходов (только у корпоративных шлюзов).
    var spend: Window?
    var spendUSD: (used: Double, limit: Double)?
    /// Когда Claude Code последний раз прислал данные.
    var updated: Date

    static let fileURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/tachbar/claude-usage.json")

    static func read() -> ClaudeUsage? {
        guard let data = try? Data(contentsOf: fileURL),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let limits = json["rate_limits"] as? [String: Any] else { return nil }

        func window(_ key: String) -> Window? {
            guard let raw = limits[key] as? [String: Any],
                  let used = (raw["used_percentage"] as? NSNumber)?.doubleValue else { return nil }
            let resets = (raw["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            // Окно уже сбросилось — значит, сейчас использовано 0%.
            if let resets, resets < Date() { return Window(usedPercent: 0, resetsAt: nil) }
            return Window(usedPercent: used, resetsAt: resets)
        }

        var usage = ClaudeUsage(
            fiveHour: window("five_hour"),
            sevenDay: window("seven_day"),
            spend: window("spend_limit"),
            updated: Date(timeIntervalSince1970: (json["updated"] as? NSNumber)?.doubleValue ?? 0)
        )
        if let spend = limits["spend_limit"] as? [String: Any],
           let used = (spend["used_usd"] as? NSNumber)?.doubleValue,
           let limit = (spend["limit_usd"] as? NSNumber)?.doubleValue {
            usage.spendUSD = (used, limit)
        }
        return usage
    }

    /// Самое загруженное окно — для цвета иконки.
    var maxPercent: Double {
        [fiveHour, sevenDay, spend].compactMap { $0?.usedPercent }.max() ?? 0
    }

    // MARK: - Форматирование

    static func percent(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }

    /// «через 2:13» для ближайших сбросов, «пн 10:00» для дальних.
    static func resetText(_ date: Date?) -> String? {
        guard let date else { return nil }
        let seconds = date.timeIntervalSinceNow
        guard seconds > 0 else { return nil }
        if seconds < 24 * 3600 {
            let minutes = Int(seconds / 60)
            return String(format: "↻ %d:%02d", minutes / 60, minutes % 60)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "EE HH:mm"
        return "↻ " + formatter.string(from: date)
    }
}

/// Обёртка status line Claude Code: сохраняет rate_limits для TachBar и передаёт всё дальше
/// прежней команде status line (например, Orca), так что она продолжает работать как раньше.
enum ClaudeStatusLine {
    private static let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/tachbar")
    static let scriptURL = dir.appendingPathComponent("claude-statusline.sh")
    private static let originalCommandURL = dir.appendingPathComponent("statusline-original.sh")
    private static let originalSettingURL = dir.appendingPathComponent("statusline-original.json")
    private static let command = "/bin/sh \"$HOME/.config/tachbar/claude-statusline.sh\""

    private static let script = """
    #!/bin/sh
    # TachBar: сохраняет лимиты Claude (rate_limits) для Touch Bar и передаёт status line
    # дальше прежней команде (statusline-original.sh). Сама ничего не печатает.
    dir="$HOME/.config/tachbar"
    input=$(cat)
    limits=$(printf '%s' "$input" | plutil -extract rate_limits json -o - - 2>/dev/null)
    case "$limits" in
      "{"*) printf '{"updated":%s,"rate_limits":%s}' "$(date +%s)" "$limits" > "$dir/claude-usage.tmp" \\
              && mv -f "$dir/claude-usage.tmp" "$dir/claude-usage.json" ;;
    esac
    if [ -f "$dir/statusline-original.sh" ]; then
      printf '%s' "$input" | /bin/sh "$dir/statusline-original.sh"
    fi
    exit 0

    """

    static var isInstalled: Bool {
        let current = (try? ClaudeSettingsFile.load())?["statusLine"] as? [String: Any]
        return (current?["command"] as? String)?.contains("tachbar/claude-statusline.sh") == true
    }

    static func install() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        var settings = try ClaudeSettingsFile.load()
        let current = settings["statusLine"] as? [String: Any]
        if !isInstalled {
            // Запоминаем прежнюю status line, чтобы вызывать её и уметь вернуть.
            if let current {
                let data = try JSONSerialization.data(withJSONObject: current, options: [.prettyPrinted, .sortedKeys])
                try data.write(to: originalSettingURL, options: .atomic)
                if let original = current["command"] as? String {
                    try (original + "\n").write(to: originalCommandURL, atomically: true, encoding: .utf8)
                }
            } else {
                try? FileManager.default.removeItem(at: originalSettingURL)
                try? FileManager.default.removeItem(at: originalCommandURL)
            }
        }
        var line = current ?? [:]
        line["type"] = "command"
        line["command"] = command
        settings["statusLine"] = line
        try ClaudeSettingsFile.save(settings)
    }

    static func uninstall() throws {
        var settings = try ClaudeSettingsFile.load()
        if let data = try? Data(contentsOf: originalSettingURL),
           let original = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            settings["statusLine"] = original
        } else {
            settings["statusLine"] = nil
        }
        try ClaudeSettingsFile.save(settings)
        try? FileManager.default.removeItem(at: originalSettingURL)
        try? FileManager.default.removeItem(at: originalCommandURL)
    }
}

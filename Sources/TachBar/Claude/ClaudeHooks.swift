import Foundation
import Darwin

/// Событие от хука Claude Code. Передаётся из хука в приложение через DistributedNotificationCenter.
struct ClaudeEvent {
    enum Kind: String {
        case done        // Claude закончил отвечать (Stop)
        case permission  // ждёт разрешения (PermissionRequest)
        case question    // задал вопрос (AskUserQuestion)
        case clear       // пользователь ответил / Claude снова работает
    }

    var kind: Kind
    var session: String
    var cwd: String
    var tty: String       // например "ttys003"
    var host: String      // bundle id приложения, где запущен Claude (com.apple.Terminal, …)
    var detail: String    // что именно ждёт разрешения / какой вопрос

    static let notificationName = Notification.Name("local.tachbar.claude")

    var project: String { (cwd as NSString).lastPathComponent }

    var userInfo: [String: String] {
        ["kind": kind.rawValue, "session": session, "cwd": cwd, "tty": tty, "host": host, "detail": detail]
    }

    init?(userInfo: [AnyHashable: Any]?) {
        guard let info = userInfo as? [String: String],
              let kind = Kind(rawValue: info["kind"] ?? "") else { return nil }
        self.kind = kind
        session = info["session"] ?? ""
        cwd = info["cwd"] ?? ""
        tty = info["tty"] ?? ""
        host = info["host"] ?? ""
        detail = info["detail"] ?? ""
    }

    init(kind: Kind, session: String, cwd: String, tty: String, host: String, detail: String) {
        self.kind = kind
        self.session = session
        self.cwd = cwd
        self.tty = tty
        self.host = host
        self.detail = detail
    }
}

/// Режим командной строки: `TachBar --claude-hook done|permission|question|clear`.
/// Читает JSON хука из stdin, отправляет событие запущенному TachBar и сразу выходит.
enum ClaudeHookCLI {
    static func run(kindArgument: String) -> Never {
        guard let kind = ClaudeEvent.Kind(rawValue: kindArgument) else { exit(0) }
        let data = FileHandle.standardInput.readDataToEndOfFile()
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let env = ProcessInfo.processInfo.environment

        let event = ClaudeEvent(
            kind: kind,
            session: json["session_id"] as? String ?? "",
            cwd: json["cwd"] as? String ?? "",
            tty: controllingTTY() ?? "",
            host: env["__CFBundleIdentifier"] ?? "",
            detail: detail(from: json, kind: kind)
        )
        DistributedNotificationCenter.default().postNotificationName(
            ClaudeEvent.notificationName, object: nil, userInfo: event.userInfo, deliverImmediately: true)
        exit(0)
    }

    /// Терминал (tty) этой сессии Claude. У самого хука терминала нет (Claude Code запускает
    /// хуки без него), поэтому идём вверх по родителям до процесса с tty — это сам Claude.
    private static func controllingTTY() -> String? {
        var pid = getpid()
        for _ in 0..<15 {
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.stride
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
            guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
            let device = info.kp_eproc.e_tdev
            if device != -1, let name = devname(device, S_IFCHR) {
                let tty = String(cString: name)
                if tty.hasPrefix("tty") { return tty }
            }
            let parent = info.kp_eproc.e_ppid
            guard parent > 1 else { return nil }
            pid = parent
        }
        return nil
    }

    /// Короткое описание: какой инструмент просит разрешения или какой вопрос задан.
    private static func detail(from json: [String: Any], kind: ClaudeEvent.Kind) -> String {
        let input = json["tool_input"] as? [String: Any] ?? [:]
        switch kind {
        case .permission:
            if json["tool_name"] == nil, let message = json["message"] as? String { return message }
            let tool = json["tool_name"] as? String ?? ""
            let what = (input["command"] ?? input["file_path"] ?? input["url"] ?? input["description"]) as? String ?? ""
            let line = what.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            return [tool, line].filter { !$0.isEmpty }.joined(separator: ": ")
        case .question:
            let questions = input["questions"] as? [[String: Any]]
            return questions?.first?["question"] as? String ?? ""
        case .done, .clear:
            return ""
        }
    }
}

/// Чтение и запись ~/.claude/settings.json (с одной резервной копией до первого изменения).
enum ClaudeSettingsFile {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")

    static func load() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        let data = try Data(contentsOf: url)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "TachBar", code: 1, userInfo: [NSLocalizedDescriptionKey: "settings.json — не объект JSON"])
        }
        return object
    }

    static func save(_ settings: [String: Any]) throws {
        let backup = url.appendingPathExtension("tachbar-backup")
        if FileManager.default.fileExists(atPath: url.path), !FileManager.default.fileExists(atPath: backup.path) {
            try FileManager.default.copyItem(at: url, to: backup)
        }
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (data + Data("\n".utf8)).write(to: url, options: .atomic)
    }
}

/// Установка и удаление наших хуков в ~/.claude/settings.json. Чужие хуки не трогаем.
enum ClaudeHooks {
    static let settingsURL = ClaudeSettingsFile.url
    private static let marker = "--claude-hook"

    /// (событие Claude Code, matcher, наш аргумент)
    private static let plan: [(event: String, matcher: String?, kind: String)] = [
        ("Stop", nil, "done"),
        ("PermissionRequest", "*", "permission"),
        ("Notification", "permission_prompt", "permission"),
        ("PreToolUse", "AskUserQuestion", "question"),
        ("UserPromptSubmit", nil, "clear"),
        ("PostToolUse", "*", "clear"),
    ]

    /// Путь к исполняемому файлу TachBar (с $HOME, чтобы не зашивать имя пользователя).
    private static var binary: String {
        let path = Bundle.main.executablePath ?? "\(NSHomeDirectory())/Applications/TachBar.app/Contents/MacOS/TachBar"
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "$HOME" + path.dropFirst(home.count) : path
    }

    private static func command(_ kind: String) -> String {
        "\"\(binary)\" \(marker) \(kind) 2>/dev/null || true"
    }

    private static func isOurs(_ group: Any) -> Bool {
        let hooks = (group as? [String: Any])?["hooks"] as? [[String: Any]] ?? []
        return hooks.contains { ($0["command"] as? String)?.contains("TachBar") == true && ($0["command"] as? String)?.contains(marker) == true }
    }

    private static func load() throws -> [String: Any] { try ClaudeSettingsFile.load() }
    private static func save(_ settings: [String: Any]) throws { try ClaudeSettingsFile.save(settings) }

    static var isInstalled: Bool {
        guard let hooks = (try? load())?["hooks"] as? [String: Any] else { return false }
        return hooks.values.contains { ($0 as? [Any])?.contains(where: isOurs) == true }
    }

    static func install() throws {
        var settings = try load()
        var hooks = removingOurs(from: settings["hooks"] as? [String: Any] ?? [:])
        for step in plan {
            var group: [String: Any] = ["hooks": [["type": "command", "command": command(step.kind), "timeout": 5]]]
            if let matcher = step.matcher { group["matcher"] = matcher }
            var groups = hooks[step.event] as? [Any] ?? []
            groups.append(group)
            hooks[step.event] = groups
        }
        settings["hooks"] = hooks
        try save(settings)
    }

    static func uninstall() throws {
        var settings = try load()
        settings["hooks"] = removingOurs(from: settings["hooks"] as? [String: Any] ?? [:])
        try save(settings)
    }

    private static func removingOurs(from hooks: [String: Any]) -> [String: Any] {
        var result = hooks
        for (event, value) in hooks {
            guard let groups = value as? [Any] else { continue }
            let kept = groups.filter { !isOurs($0) }
            result[event] = kept.isEmpty ? nil : kept
        }
        return result
    }
}

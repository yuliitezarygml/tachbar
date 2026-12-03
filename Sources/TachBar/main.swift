import AppKit

let arguments = CommandLine.arguments

// Режимы командной строки (без запуска интерфейса).
if arguments.count >= 3, arguments[1] == "--claude-hook" {
    ClaudeHookCLI.run(kindArgument: arguments[2])
}
// Демо на настоящем Touch Bar: `TachBar --demo charging|lowBattery|claude-done|claude-permission|claude-question|hide`
if arguments.count >= 3, arguments[1] == "--demo" {
    DistributedNotificationCenter.default().postNotificationName(
        Notification.Name("local.tachbar.demo"), object: nil, userInfo: ["name": arguments[2]], deliverImmediately: true)
    exit(0)
}

let setupFlags = ["--install-claude-hooks", "--uninstall-claude-hooks", "--install-claude-statusline", "--uninstall-claude-statusline"]
if arguments.contains(where: setupFlags.contains) {
    do {
        if arguments.contains("--install-claude-hooks") {
            try ClaudeHooks.install()
            print("Хуки TachBar добавлены в \(ClaudeHooks.settingsURL.path)")
        }
        if arguments.contains("--uninstall-claude-hooks") {
            try ClaudeHooks.uninstall()
            print("Хуки TachBar удалены из \(ClaudeHooks.settingsURL.path)")
        }
        if arguments.contains("--install-claude-statusline") {
            try ClaudeStatusLine.install()
            print("Status line подключена: лимиты Claude сохраняются для TachBar, прежняя status line вызывается как раньше")
        }
        if arguments.contains("--uninstall-claude-statusline") {
            try ClaudeStatusLine.uninstall()
            print("Прежняя status line возвращена")
        }
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("Ошибка: \(error.localizedDescription)\n".utf8))
        exit(1)
    }
}

// Точка входа приложения. Без окна и без иконки в Dock (LSUIElement + .accessory).
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) {
        app.run()
    }
}

import AppKit

let arguments = CommandLine.arguments

// Режимы командной строки (без запуска интерфейса).
if arguments.count >= 3, arguments[1] == "--claude-hook" {
    ClaudeHookCLI.run(kindArgument: arguments[2])
}
if arguments.contains("--install-claude-hooks") || arguments.contains("--uninstall-claude-hooks") {
    do {
        if arguments.contains("--install-claude-hooks") {
            try ClaudeHooks.install()
            print("Хуки TachBar добавлены в \(ClaudeHooks.settingsURL.path)")
        } else {
            try ClaudeHooks.uninstall()
            print("Хуки TachBar удалены из \(ClaudeHooks.settingsURL.path)")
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

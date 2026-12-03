import AppKit

/// Действия, которые используют кнопки: Terminal, Finder, shell, AppleScript, открытие файлов.
enum MacActions {
    // MARK: Finder и Terminal

    /// Папка активного окна Finder; если окон нет, рабочий стол.
    static func frontFinderFolder() -> String? {
        let script = """
        tell application "Finder"
            try
                if (count of Finder windows) > 0 then
                    return POSIX path of (target of front Finder window as alias)
                end if
            end try
            return POSIX path of (desktop as alias)
        end tell
        """
        return runAppleScript(script)?.stringValue
    }

    /// Открывает новое окно Terminal (в папке, если указана) и выполняет команду.
    static func openTerminal(in folder: String?, running command: String) {
        var steps: [String] = []
        if let folder { steps.append("\"cd \" & quoted form of \(appleScriptString(folder))") }
        if !command.isEmpty { steps.append(appleScriptString(command)) }
        let shellCommand = steps.isEmpty ? "\"\"" : steps.joined(separator: " & \" && \" & ")

        let script = """
        set shellCommand to \(shellCommand)
        set wasRunning to application "Terminal" is running
        tell application "Terminal"
            activate
            if wasRunning then
                do script shellCommand
            else
                -- Terminal только что запустился и сам открыл окно: используем его, а не второе.
                repeat 50 times
                    if (exists window 1) then exit repeat
                    delay 0.1
                end repeat
                do script shellCommand in window 1
            end if
        end tell
        """
        runAppleScript(script)
    }

    // MARK: Shell

    /// Выполняет команду в zsh (с PATH как в Terminal) в фоне. completion — на главном потоке.
    static func runShell(_ command: String, completion: ((_ output: String, _ success: Bool) -> Void)? = nil) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", command]
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        process.terminationHandler = { finished in
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let success = finished.terminationStatus == 0
            DispatchQueue.main.async { completion?(output, success) }
        }
        do {
            try process.run()
        } catch {
            completion?("Ошибка запуска: \(error.localizedDescription)", false)
        }
    }

    // MARK: AppleScript

    @discardableResult
    static func runAppleScript(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            NSLog("[TachBar] AppleScript ошибка: %@", error)
        }
        return result
    }

    static func appleScriptString(_ string: String) -> String {
        let escaped = string.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    // MARK: Открыть

    /// Ссылка, файл или папка. Пути можно писать с ~.
    static func open(_ target: String) {
        let trimmed = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if trimmed.hasPrefix("/") || trimmed.hasPrefix("~") {
            NSWorkspace.shared.open(URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath))
        } else if let url = URL(string: trimmed), url.scheme != nil {
            NSWorkspace.shared.open(url)
        } else if let url = URL(string: "https://\(trimmed)") {
            NSWorkspace.shared.open(url)
        }
    }

    static func openApplication(_ path: String) {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let url = URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath)
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

/// Цвета кнопок. Хранятся в настройках по имени.
enum ButtonColors {
    static let names = ["gray", "blue", "indigo", "purple", "pink", "red", "orange", "yellow", "green", "teal"]

    static func nsColor(_ name: String?) -> NSColor? {
        switch name {
        case "blue": return .systemBlue
        case "indigo": return .systemIndigo
        case "purple": return .systemPurple
        case "pink": return .systemPink
        case "red": return .systemRed
        case "orange": return .systemOrange
        case "yellow": return .systemYellow
        case "green": return .systemGreen
        case "teal": return .systemTeal
        default: return nil // серый как у обычных кнопок Touch Bar
        }
    }
}

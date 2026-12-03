import AppKit
import ApplicationServices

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

    static let vscodeBundleID = "com.microsoft.VSCode"

    /// Папка, с которой работают кнопки: если впереди VS Code — его проект, иначе папка из Finder.
    static func projectFolder() -> String {
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == vscodeBundleID, let folder = vscodeFolder() {
            return folder
        }
        return frontFinderFolder() ?? NSHomeDirectory()
    }

    /// Проект в VS Code. Точно — по открытому файлу (нужен «Универсальный доступ»),
    /// иначе — последняя активная папка VS Code из его storage.json.
    static func vscodeFolder() -> String? {
        if AXIsProcessTrusted(),
           let app = NSRunningApplication.runningApplications(withBundleIdentifier: vscodeBundleID).first {
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            var window: CFTypeRef?
            if AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &window) == .success, let window {
                var document: CFTypeRef?
                // swiftlint:disable:next force_cast
                if AXUIElementCopyAttributeValue(window as! AXUIElement, kAXDocumentAttribute as CFString, &document) == .success,
                   let raw = document as? String, let url = URL(string: raw), url.isFileURL {
                    let dir = url.hasDirectoryPath ? url.path : url.deletingLastPathComponent().path
                    return gitRoot(of: dir) ?? dir
                }
            }
        }
        let storage = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Code/User/globalStorage/storage.json")
        guard let data = try? Data(contentsOf: storage),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let state = json["windowsState"] as? [String: Any],
              let last = state["lastActiveWindow"] as? [String: Any],
              let folder = last["folder"] as? String,
              let url = URL(string: folder), url.isFileURL else { return nil }
        return url.path
    }

    // MARK: VS Code: встроенные команды через палитру команд (⌘⇧P)

    /// Впереди VS Code — значит, команды для терминала идут во встроенный терминал VS Code.
    static var shouldUseVSCodeTerminal: Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == vscodeBundleID
    }

    /// Нажатия клавиш в VS Code требуют «Универсального доступа». Если его нет — macOS покажет запрос.
    static func ensureAccessibility() -> Bool {
        if AXIsProcessTrusted() { return true }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        return false
    }

    /// Встроенная команда VS Code по названию из палитры: «Git: Pull», «View: Show Source Control»…
    static func runVSCodeCommand(_ title: String, completion: ((Bool) -> Void)? = nil) {
        runInVSCode(paletteCommands: [title], typed: nil, completion: completion)
    }

    /// Команда во встроенном терминале VS Code: «Terminal: Create New Terminal», вставка команды, Enter.
    /// Новый терминал — чтобы не напечатать команду в уже работающую программу (например, Claude).
    static func runInVSCodeTerminal(_ command: String, completion: ((Bool) -> Void)? = nil) {
        runInVSCode(paletteCommands: ["Terminal: Create New Terminal"], typed: command, completion: completion)
    }

    private static let vscodeQueue = DispatchQueue(label: "local.tachbar.vscode")

    /// Активирует VS Code, выполняет команды палитры и (если есть) вставляет текст в терминал.
    /// Текст вставляется через буфер обмена (не зависит от раскладки), потом буфер восстанавливается.
    private static func runInVSCode(paletteCommands: [String], typed: String?, completion: ((Bool) -> Void)?) {
        guard ensureAccessibility() else { completion?(false); return }
        var lines = ["tell application id \"\(vscodeBundleID)\" to activate", "delay 0.25", "tell application \"System Events\""]
        for title in paletteCommands {
            lines += [
                "key code 35 using {command down, shift down}", // ⌘⇧P — палитра команд
                "delay 0.35",
                "set the clipboard to \(appleScriptString(title))",
                "key code 9 using command down",                  // ⌘V
                "delay 0.35",
                "key code 36",                                    // Enter
                "delay 0.3",
            ]
        }
        if let typed {
            lines += [
                "delay 0.8", // терминал запускается
                "set the clipboard to \(appleScriptString(typed))",
                "key code 9 using command down",
                "delay 0.25",
                "key code 36",
            ]
        }
        lines += ["end tell"]
        let script = lines.joined(separator: "\n")

        let saved = savePasteboard()
        vscodeQueue.async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            process.standardError = FileHandle.nullDevice
            let ok = (try? process.run()) != nil
            if ok { process.waitUntilExit() }
            Thread.sleep(forTimeInterval: 0.3)
            DispatchQueue.main.async {
                restorePasteboard(saved)
                completion?(ok && process.terminationStatus == 0)
            }
        }
    }

    private static func savePasteboard() -> [[NSPasteboard.PasteboardType: Data]] {
        (NSPasteboard.general.pasteboardItems ?? []).map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in item.data(forType: type).map { (type, $0) } })
        }
    }

    private static func restorePasteboard(_ saved: [[NSPasteboard.PasteboardType: Data]]) {
        guard !saved.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(saved.map { entry in
            let item = NSPasteboardItem()
            entry.forEach { item.setData($0.value, forType: $0.key) }
            return item
        })
    }

    /// Корень git-репозитория, в котором лежит папка.
    static func gitRoot(of folder: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", folder, "rev-parse", "--show-toplevel"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return out.isEmpty ? nil : out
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

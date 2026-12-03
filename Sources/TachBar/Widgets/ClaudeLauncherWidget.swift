import AppKit

/// Кнопка с иконкой Claude: открывает Terminal в папке активного окна Finder и запускает `claude`.
final class ClaudeLauncherWidget: NSObject, Widget {
    let identifier: NSTouchBarItem.Identifier = .widget("claude-launcher")

    /// Команда, которая запустится в Terminal после `cd`. Пустая строка: только открыть папку.
    private let command: String

    init(command: String = "claude") {
        self.command = command
    }

    func makeItem() -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let button = NSButton(image: Self.icon(), target: self, action: #selector(tapped))
        button.imagePosition = .imageOnly
        item.view = button
        item.customizationLabel = "Claude в папке Finder"
        return item
    }

    @objc private func tapped() {
        let folder = Self.frontFinderFolder() ?? NSHomeDirectory()
        Self.openTerminal(in: folder, running: command)
    }

    // MARK: - Иконка

    /// Иконка из установленного Claude.app; если его нет, символ SF Symbols.
    private static func icon() -> NSImage {
        let size = NSSize(width: 22, height: 22)
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop")
            ?? (FileManager.default.fileExists(atPath: "/Applications/Claude.app") ? URL(fileURLWithPath: "/Applications/Claude.app") : nil) {
            let image = NSWorkspace.shared.icon(forFile: url.path)
            image.size = size
            return image
        }
        let image = NSImage(systemSymbolName: "sparkle", accessibilityDescription: "Claude")!
        image.size = size
        return image
    }

    // MARK: - AppleScript

    /// Папка активного окна Finder; если окон нет, рабочий стол.
    private static func frontFinderFolder() -> String? {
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
        return run(script)?.stringValue
    }

    /// Открывает новое окно Terminal в папке и выполняет команду.
    private static func openTerminal(in folder: String, running command: String) {
        let path = appleScriptString(folder)
        let tail = command.isEmpty ? "" : " & \" && \(appleScriptEscape(command))\""
        let script = """
        set shellCommand to "cd " & quoted form of \(path)\(tail)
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
        run(script)
    }

    @discardableResult
    private static func run(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            NSLog("[TachBar] AppleScript ошибка: %@", error)
        }
        return result
    }

    private static func appleScriptEscape(_ string: String) -> String {
        string.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func appleScriptString(_ string: String) -> String {
        "\"\(appleScriptEscape(string))\""
    }
}

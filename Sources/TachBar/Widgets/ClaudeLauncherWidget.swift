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
        let folder = MacActions.frontFinderFolder() ?? NSHomeDirectory()
        MacActions.openTerminal(in: folder, running: command)
    }

    /// Иконка из установленного Claude.app; если его нет, символ SF Symbols.
    private static func icon() -> NSImage {
        let size = NSSize(width: 22, height: 22)
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop") {
            let image = NSWorkspace.shared.icon(forFile: url.path)
            image.size = size
            return image
        }
        let image = NSImage(systemSymbolName: "sparkle", accessibilityDescription: "Claude")!
        image.size = size
        return image
    }
}

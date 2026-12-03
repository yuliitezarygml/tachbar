import AppKit

/// Кнопка с иконкой Claude: открывает Terminal в папке активного окна Finder и запускает `claude`.
final class ClaudeLauncherWidget: NSObject, Widget {
    let identifier: NSTouchBarItem.Identifier = .widget("claude-launcher")

    /// Команда, которая запустится в Terminal после `cd`. Пустая строка: только открыть папку.
    private let command: String

    private let button = NSButton(title: "", target: nil, action: nil)
    private var state: ClaudeState?

    init(command: String = "claude") {
        self.command = command
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(stateChanged(_:)), name: .tachBarClaudeState, object: nil)
    }

    func makeItem() -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        button.image = Self.icon()
        button.target = self
        button.action = #selector(tapped)
        applyState()
        item.view = button
        item.customizationLabel = "Claude в папке Finder"
        return item
    }

    // MARK: - Статус Claude на кнопке

    @objc private func stateChanged(_ notification: Notification) {
        state = (notification.userInfo?["state"] as? String).flatMap(ClaudeState.init(rawValue:))
        applyState()
    }

    /// «работает…» (оранжевая), «готов» (зелёная), «ждёт» (янтарная).
    private func applyState() {
        switch state {
        case .working:
            button.title = "работает…"
            button.bezelColor = NSColor.systemOrange.withAlphaComponent(0.55)
        case .done:
            button.title = "готов"
            button.bezelColor = NSColor.systemGreen.withAlphaComponent(0.7)
        case .waiting:
            button.title = "ждёт"
            button.bezelColor = NSColor.systemYellow.withAlphaComponent(0.7)
        case nil:
            button.title = ""
            button.bezelColor = nil
        }
        button.imagePosition = button.title.isEmpty ? .imageOnly : .imageLeading
    }

    @objc private func tapped() {
        if MacActions.shouldUseVSCodeTerminal {
            // Впереди VS Code: новый встроенный терминал VS Code, и в нём claude.
            MacActions.runInVSCodeTerminal(command.isEmpty ? "pwd" : command)
            return
        }
        let folder = MacActions.projectFolder()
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

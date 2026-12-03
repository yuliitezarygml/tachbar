import AppKit
import os

private let log = Logger(subsystem: "local.tachbar", category: "claude")

/// Принимает события хуков Claude Code и показывает статус на Touch Bar.
/// Что сейчас делает Claude (для кнопки на панели).
enum ClaudeState: String {
    case working, done, waiting
}

extension Notification.Name {
    static let tachBarClaudeState = Notification.Name("local.tachbar.claudeState")
}

@MainActor
final class ClaudeStatusController: NSObject {
    private let touchBar: TouchBarController
    var isEnabled = true
    /// Не мигать, если окно с этим Claude уже перед глазами.
    var skipWhenFocused = false
    private var current: ClaudeEvent?

    init(touchBar: TouchBarController) {
        self.touchBar = touchBar
        super.init()
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(received(_:)), name: ClaudeEvent.notificationName,
            object: nil, suspensionBehavior: .deliverImmediately)
    }

    @objc private func received(_ notification: Notification) {
        guard let event = ClaudeEvent(userInfo: notification.userInfo) else { return }
        MainActor.assumeIsolated { handle(event) }
    }

    func handle(_ event: ClaudeEvent) {
        // Постоянный статус на кнопке Claude: clear = снова работает.
        let state: ClaudeState = event.kind == .done ? .done : event.kind == .clear ? .working : .waiting
        NotificationCenter.default.post(name: .tachBarClaudeState, object: nil, userInfo: ["state": state.rawValue])

        log.notice("событие \(event.kind.rawValue, privacy: .public) проект=\(event.project, privacy: .public) host=\(event.host, privacy: .public) tty=\(event.tty, privacy: .public)")
        if event.kind == .clear {
            // Пользователь ответил или Claude снова работает: убираем статус этой сессии.
            if current?.session == event.session, touchBar.overlayTag == "claude" {
                touchBar.hideOverlay(tag: "claude")
                current = nil
            }
            return
        }
        guard isEnabled else { log.notice("статус Claude выключен в настройках"); return }
        // Разрешения и вопросы показываем всегда: без ответа Claude стоит.
        // «Готов» — только если ты не смотришь на это окно.
        if event.kind == .done, skipWhenFocused, isFocused(event) {
            log.notice("пропуск: окно с Claude уже перед глазами")
            return
        }
        show(event)
        log.notice("показано на Touch Bar: \(event.kind.rawValue, privacy: .public)")
    }

    /// Показать статус (используется и для «примера» из настроек).
    func show(_ event: ClaudeEvent) {
        current = event
        let view = ClaudeStatusView(event: event)
        view.onOpen = { [weak self] in
            self?.focus(event)
            self?.dismiss()
        }
        view.onDismiss = { [weak self] in self?.dismiss() }
        touchBar.showOverlay(view, tag: "claude")
    }

    private func dismiss() {
        current = nil
        touchBar.hideOverlay(tag: "claude")
    }

    // MARK: - Окно с Claude

    /// Пользователь уже смотрит на эту сессию?
    private func isFocused(_ event: ClaudeEvent) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, front == event.host else { return false }
        guard event.host == "com.apple.Terminal", !event.tty.isEmpty else { return true }
        let tty = MacActions.runAppleScript("""
        tell application "Terminal" to get tty of selected tab of front window
        """)?.stringValue
        return tty == "/dev/\(event.tty)"
    }

    /// Открывает вкладку Terminal с этой сессией (или просто приложение, где запущен Claude).
    func focus(_ event: ClaudeEvent) {
        if event.host == "com.apple.Terminal" || event.host.isEmpty, !event.tty.isEmpty {
            let script = """
            tell application "Terminal"
                activate
                repeat with w in windows
                    repeat with t in tabs of w
                        if tty of t is "/dev/\(event.tty)" then
                            set selected of t to true
                            set index of w to 1
                            return
                        end if
                    end repeat
                end repeat
            end tell
            """
            MacActions.runAppleScript(script)
            return
        }
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: event.host).first {
            app.activate()
        }
    }

    /// Пример для кнопок в настройках.
    static func sample(_ kind: ClaudeEvent.Kind) -> ClaudeEvent {
        let detail: String
        switch kind {
        case .permission: detail = "Bash: git push origin main"
        case .question: detail = "Какой вариант дизайна оставить?"
        default: detail = ""
        }
        return ClaudeEvent(kind: kind, session: "sample", cwd: FileManager.default.currentDirectoryPath == "/" ? "~/tachbar" : "tachbar",
                           tty: "", host: "", detail: detail)
    }
}

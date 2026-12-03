import SwiftUI

/// Текст для предпросмотра «после нажатия».
enum ClaudeUsagePreviewText {
    static func make() -> String {
        guard let usage = ClaudeUsage.read() else { return "Нет данных — открой Claude Code" }
        var parts: [String] = []
        if let w = usage.fiveHour {
            parts.append(["Сессия \(ClaudeUsage.percent(w.usedPercent))", ClaudeUsage.resetText(w.resetsAt)].compactMap { $0 }.joined(separator: " "))
        }
        if let w = usage.sevenDay {
            parts.append(["Неделя \(ClaudeUsage.percent(w.usedPercent))", ClaudeUsage.resetText(w.resetsAt)].compactMap { $0 }.joined(separator: " "))
        }
        return parts.isEmpty ? "Нет данных — открой Claude Code" : parts.joined(separator: "   ")
    }
}

/// Откуда берутся лимиты и кнопка подключения.
struct ClaudeUsageSourceSection: View {
    @State private var installed = ClaudeStatusLine.isInstalled
    @State private var error: String?

    var body: some View {
        Section {
            HStack {
                Label(installed ? "Status line подключена" : "Status line не подключена",
                      systemImage: installed ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .foregroundStyle(installed ? Color.green : Color.orange)
                Spacer()
                Button(installed ? "Отключить" : "Подключить") {
                    do {
                        if installed { try ClaudeStatusLine.uninstall() } else { try ClaudeStatusLine.install() }
                        error = nil
                    } catch {
                        self.error = error.localizedDescription
                    }
                    installed = ClaudeStatusLine.isInstalled
                }
            }
            if let usage = ClaudeUsage.read() {
                LabeledContent("Последнее обновление") {
                    Text(usage.updated, style: .relative) + Text(" назад")
                }
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
        } header: {
            Text("Источник данных")
        } footer: {
            FooterText("Лимиты присылает сам Claude Code в status line (подписки Pro / Max). TachBar сохраняет только проценты и время сброса и передаёт status line дальше прежней команде. Данные обновляются, пока Claude Code открыт.")
        }
    }
}

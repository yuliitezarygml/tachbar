import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Описание действий для интерфейса

extension CustomButtonWidget.Action {
    var title: String {
        switch self {
        case .shell: return "Выполнить команду"
        case .terminal: return "Открыть в Terminal"
        case .app: return "Открыть приложение"
        case .open: return "Открыть сайт, файл или папку"
        case .applescript: return "Выполнить AppleScript"
        case .output: return "Показать результат команды"
        }
    }

    var symbol: String {
        switch self {
        case .shell: return "chevron.left.forwardslash.chevron.right"
        case .terminal: return "terminal"
        case .app: return "square.grid.2x2"
        case .open: return "link"
        case .applescript: return "scroll"
        case .output: return "text.bubble"
        }
    }

    var hint: String {
        switch self {
        case .shell: return "Команда выполнится в фоне через zsh, с тем же PATH, что в Terminal. Например: open ~/Downloads"
        case .terminal: return "Откроется новое окно Terminal, и там выполнится команда."
        case .app: return "Выбери любое приложение на Маке."
        case .open: return "Ссылка (https://…), файл или папка (~/Documents)."
        case .applescript: return "Например: tell application \"Music\" to playpause"
        case .output: return "Нажал — кнопка выполнит команду и покажет первую строку результата. Ещё раз — свернётся."
        }
    }
}

// MARK: - Шаблоны для меню «+»

struct CustomTemplate: Identifiable {
    let title: String
    let symbol: String
    let make: () -> WidgetConfig
    var id: String { title }

    static let all: [CustomTemplate] = [
        CustomTemplate(title: "Пустая кнопка", symbol: "plus.square.dashed") {
            .custom(title: "Моя кнопка", symbol: "star.fill", color: "blue", action: "shell", value: "open ~/Downloads")
        },
        CustomTemplate(title: "Открыть сайт", symbol: "globe") {
            .custom(title: "Claude", symbol: "globe", color: "orange", action: "open", value: "https://claude.ai", showTitle: true)
        },
        CustomTemplate(title: "Открыть приложение", symbol: "square.grid.2x2") {
            .custom(title: "Калькулятор", symbol: "plus.forwardslash.minus", color: "gray", action: "app",
                    value: "/System/Applications/Calculator.app")
        },
        CustomTemplate(title: "Команда в Terminal", symbol: "terminal") {
            .custom(title: "git status", symbol: "terminal.fill", color: "green", action: "terminal", value: "git status",
                    inFinderFolder: true)
        },
        CustomTemplate(title: "Показать результат команды", symbol: "text.bubble") {
            .custom(title: "Мой IP", symbol: "network", color: "teal", action: "output",
                    value: "ipconfig getifaddr en0 || echo нет сети")
        },
        CustomTemplate(title: "Музыка: пауза / играть", symbol: "playpause") {
            .custom(title: "Музыка", symbol: "playpause.fill", color: "pink", action: "applescript",
                    value: "tell application \"Music\" to playpause")
        },
        CustomTemplate(title: "Выключить экран", symbol: "moon") {
            .custom(title: "Экран", symbol: "moon.fill", color: "indigo", action: "shell", value: "pmset displaysleepnow")
        },
    ]
}

// MARK: - Инспектор своей кнопки

struct CustomButtonOptions: View {
    @Binding var config: WidgetConfig
    @State private var testResult: String?
    @State private var isTesting = false

    static let symbols = [
        "star.fill", "bolt.fill", "heart.fill", "flame.fill", "sparkles", "terminal.fill", "globe", "folder.fill",
        "doc.fill", "house.fill", "gearshape.fill", "music.note", "playpause.fill", "moon.fill", "sun.max.fill", "lock.fill",
        "bell.fill", "envelope.fill", "message.fill", "camera.fill", "mic.fill", "network", "wifi", "cup.and.saucer.fill",
        "gamecontroller.fill", "hammer.fill", "paperplane.fill", "cart.fill", "book.fill", "trash.fill",
    ]

    private var action: CustomButtonWidget.Action {
        CustomButtonWidget.Action(rawValue: config.action ?? "") ?? .shell
    }

    var body: some View {
        Section("Внешний вид") {
            TextField("Название", text: text(\.title), prompt: Text("Моя кнопка"))
            Toggle("Показывать название на кнопке", isOn: flag(\.showTitle))

            VStack(alignment: .leading, spacing: 8) {
                Text("Иконка")
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 10), alignment: .leading, spacing: 6) {
                    ForEach(Self.symbols, id: \.self) { symbol in
                        let selected = config.symbol == symbol
                        Button {
                            config.symbol = symbol
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 13))
                                .frame(width: 30, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(selected ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.06))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(symbol)
                    }
                }
                TextField("Своя иконка", text: text(\.symbol), prompt: Text("имя SF Symbol или эмодзи, например 🚀"))
            }
            .padding(.vertical, 2)

            HStack {
                Text("Цвет")
                Spacer()
                ForEach(ButtonColors.names, id: \.self) { name in
                    let selected = (config.color ?? "gray") == name
                    Circle()
                        .fill(Color(nsColor: ButtonColors.nsColor(name) ?? NSColor(white: 0.4, alpha: 1)))
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(.white, lineWidth: selected ? 2 : 0))
                        .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: selected ? 1 : 0).padding(-2))
                        .onTapGesture { config.color = name == "gray" ? nil : name }
                        .help(name)
                }
            }
        }

        Section {
            Picker("Действие", selection: Binding(
                get: { action.rawValue },
                set: { config.action = $0; testResult = nil }
            )) {
                ForEach(CustomButtonWidget.Action.allCases, id: \.self) { action in
                    Label(action.title, systemImage: action.symbol).tag(action.rawValue)
                }
            }

            valueEditor

            HStack(spacing: 10) {
                Button {
                    runTest()
                } label: {
                    Label("Проверить", systemImage: "play.fill")
                }
                .disabled(isTesting || (config.value ?? "").trimmingCharacters(in: .whitespaces).isEmpty)

                if isTesting { ProgressView().controlSize(.small) }
                if let testResult {
                    Text(testResult)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .textSelection(.enabled)
                }
            }
        } header: {
            Text("Что делает")
        } footer: {
            FooterText(action.hint)
        }
    }

    @ViewBuilder private var valueEditor: some View {
        switch action {
        case .shell, .terminal, .output, .applescript:
            VStack(alignment: .leading, spacing: 6) {
                Text(action == .applescript ? "Скрипт" : "Команда")
                TextEditor(text: text(\.value))
                    .font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 64, maxHeight: 120)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.1)))
            }
            if action == .terminal {
                Toggle("Открыть в папке из Finder", isOn: flag(\.inFinderFolder))
            }

        case .app:
            HStack(spacing: 10) {
                if let path = config.value, !path.isEmpty {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: (path as NSString).expandingTildeInPath))
                        .resizable()
                        .frame(width: 26, height: 26)
                    Text(FileManager.default.displayName(atPath: path))
                } else {
                    Text("Приложение не выбрано").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Выбрать…", action: chooseApp)
            }

        case .open:
            TextField("Адрес", text: text(\.value), prompt: Text("https://… или ~/Documents"))
        }
    }

    // MARK: - Помощники

    private func text(_ keyPath: WritableKeyPath<WidgetConfig, String?>) -> Binding<String> {
        Binding(get: { config[keyPath: keyPath] ?? "" }, set: { config[keyPath: keyPath] = $0 })
    }

    private func flag(_ keyPath: WritableKeyPath<WidgetConfig, Bool?>) -> Binding<Bool> {
        Binding(get: { config[keyPath: keyPath] ?? false }, set: { config[keyPath: keyPath] = $0 ? true : nil })
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Выбрать"
        if panel.runModal() == .OK, let url = panel.url {
            config.value = url.path
            if (config.title ?? "").isEmpty || config.title == "Моя кнопка" {
                config.title = FileManager.default.displayName(atPath: url.path)
                    .replacingOccurrences(of: ".app", with: "")
            }
        }
    }

    private func runTest() {
        isTesting = true
        testResult = nil
        CustomButtonWidget.perform(config) { result in
            isTesting = false
            testResult = CustomButtonWidget.shorten(result)
        }
    }
}

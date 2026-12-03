import SwiftUI
import AppKit

/// Окно настроек в стиле Системных настроек macOS: боковая панель + страницы.
struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        NavigationSplitView {
            List(selection: $model.page) {
                ForEach(SettingsPage.allCases) { page in
                    NavigationLink(value: page) {
                        Label {
                            Text(page.title)
                        } icon: {
                            SymbolTile(symbol: page.symbol, tint: page.tint, size: 20)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .top) { brand }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            ZStack(alignment: .bottom) {
                page
                if let error = model.saveError {
                    Label("Не удалось сохранить: \(error)", systemImage: "exclamationmark.triangle.fill")
                        .padding(10)
                        .background(.red.opacity(0.9), in: Capsule())
                        .foregroundStyle(.white)
                        .padding()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 900, minHeight: 620)
    }

    private var brand: some View {
        HStack(spacing: 10) {
            AppMark(size: 34)
            VStack(alignment: .leading, spacing: 0) {
                Text("TachBar").font(.system(size: 15, weight: .bold, design: .rounded))
                Text("Touch Bar по-своему").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder private var page: some View {
        switch model.page ?? .panel {
        case .panel: PanelPage(model: model)
        case .general: GeneralPage(model: model)
        case .about: AboutPage()
        }
    }
}

/// Значок приложения: градиент + полоска Touch Bar.
struct AppMark: View {
    var size: CGFloat = 64

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(
                LinearGradient(colors: [Color(red: 0.36, green: 0.42, blue: 1.0), Color(red: 0.72, green: 0.33, blue: 0.95)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.08, style: .continuous)
                    .fill(.black.opacity(0.85))
                    .frame(width: size * 0.74, height: size * 0.2)
                    .overlay(
                        HStack(spacing: size * 0.035) {
                            ForEach([Color.green, .blue, .orange, .purple], id: \.self) { color in
                                RoundedRectangle(cornerRadius: size * 0.02).fill(color).frame(width: size * 0.12, height: size * 0.09)
                            }
                        }
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 0.5)
            )
            .frame(width: size, height: size)
            .shadow(color: Color.purple.opacity(0.3), radius: size * 0.1, y: size * 0.05)
    }
}

// MARK: - Общие

struct GeneralPage: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Общие", subtitle: "Запуск, вид панели и разрешения.")
                .padding([.horizontal, .top], 24)

            Form {
                Section("Запуск") {
                    Toggle(isOn: $model.launchAtLogin) {
                        Text("Запускать при входе в систему")
                        Text("TachBar стартует сам после включения Мака")
                    }
                }

                Section("Touch Bar") {
                    Toggle(isOn: $model.hideControlStrip) {
                        Text("Панель на всю ширину")
                        Text("Скрывает Control Strip (яркость, громкость, Siri). Вернуть его можно крестиком слева на панели.")
                    }
                }

                Section {
                    HStack(spacing: 10) {
                        KindIcon(kind: .of("claude"), size: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Хуки Claude Code")
                            Text(model.claudeHooksInstalled ? "Подключены в ~/.claude/settings.json" : "Не подключены")
                                .font(.caption)
                                .foregroundStyle(model.claudeHooksInstalled ? Color.green : Color.secondary)
                        }
                        Spacer()
                        Button(model.claudeHooksInstalled ? "Отключить" : "Подключить") {
                            model.setClaudeHooks(installed: !model.claudeHooksInstalled)
                        }
                    }
                    HStack(spacing: 10) {
                        SymbolTile(symbol: "gauge.with.needle.fill", tint: .orange, size: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Лимиты Claude (status line)")
                            Text(model.claudeStatusLineInstalled ? "Подключено — прежняя status line работает как раньше" : "Не подключено")
                                .font(.caption)
                                .foregroundStyle(model.claudeStatusLineInstalled ? Color.green : Color.secondary)
                        }
                        Spacer()
                        Button(model.claudeStatusLineInstalled ? "Отключить" : "Подключить") {
                            model.setClaudeStatusLine(installed: !model.claudeStatusLineInstalled)
                        }
                    }
                    if let error = model.claudeHooksError {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                    Toggle(isOn: $model.claudeStatus) {
                        Text("Статус Claude на Touch Bar")
                        Text("«Claude готов», «ждёт разрешения», «задал вопрос». Нажал — открылась нужная вкладка Terminal.")
                    }
                    Toggle(isOn: $model.claudeSkipWhenFocused) {
                        Text("Не показывать «Claude готов», если окно с Claude уже перед глазами")
                        Text("Запросы разрешения и вопросы показываются всегда.")
                    }
                    HStack {
                        Spacer()
                        Button("Пример: готов") { model.onPreviewClaude?(.done) }
                        Button("Пример: ждёт разрешения") { model.onPreviewClaude?(.permission) }
                    }
                } header: {
                    Text("Claude Code")
                } footer: {
                    FooterText("Хуки добавляются рядом с уже существующими, чужие не трогаются. Перед первым изменением сохраняется копия settings.json.tachbar-backup.")
                }

                Section {
                    Toggle(isOn: $model.chargingAnimation) {
                        Text("Анимация при подключении зарядки")
                        Text("Живая полоса заряда на весь Touch Bar. Коснись Touch Bar — вернутся обычные кнопки.")
                    }
                    HStack {
                        Spacer()
                        Button {
                            model.onPreviewChargingAnimation?()
                        } label: {
                            Label("Показать сейчас", systemImage: "bolt.fill")
                        }
                    }
                } header: {
                    Text("Зарядка")
                }

                Section {
                    Toggle(isOn: $model.lowBatteryAnimation) {
                        Text("Анимация низкого заряда")
                        Text("Красное «сердцебиение» на весь Touch Bar, когда заряд падает до порога. Один раз за разряд.")
                    }
                    Stepper(value: $model.lowBatteryThreshold, in: 3...30) {
                        HStack {
                            Text("Порог")
                            Spacer()
                            Text("\(model.lowBatteryThreshold)%").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    HStack {
                        Spacer()
                        Button {
                            model.onPreviewLowBattery?()
                        } label: {
                            Label("Показать сейчас", systemImage: "exclamationmark.triangle.fill")
                        }
                    }
                } header: {
                    Text("Низкий заряд")
                }

                Section {
                    LabeledContent("Файл") {
                        Text(ConfigStore.url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    HStack {
                        Button("Открыть в редакторе") { openConfigInEditor() }
                        Button("Показать в Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([ConfigStore.url])
                        }
                    }
                } header: {
                    Text("Файл настроек")
                } footer: {
                    FooterText("Всё, что меняется здесь, сохраняется в этот JSON. Правки в самом файле тоже применяются сразу.")
                }

                Section {
                    permissionRow("Автоматизация", detail: "Finder и Terminal — для кнопки Claude",
                                  symbol: "gearshape.2.fill", tint: .gray, anchor: "Privacy_Automation")
                    permissionRow("Запись экрана", detail: "Для кнопки «Скриншот»",
                                  symbol: "record.circle", tint: .red, anchor: "Privacy_ScreenCapture")
                } header: {
                    Text("Разрешения")
                } footer: {
                    FooterText("macOS спрашивает их один раз при первом использовании. Здесь можно проверить или выдать вручную.")
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .onAppear {
                model.claudeHooksInstalled = ClaudeHooks.isInstalled
                model.claudeStatusLineInstalled = ClaudeStatusLine.isInstalled
            }
        }
    }

    private func permissionRow(_ title: String, detail: String, symbol: String, tint: Color, anchor: String) -> some View {
        HStack(spacing: 10) {
            SymbolTile(symbol: symbol, tint: tint, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Открыть…") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }

    private func openConfigInEditor() {
        ConfigStore.ensureExists()
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        let editor = NSWorkspace.shared.urlForApplication(toOpen: ConfigStore.url) ?? textEdit
        NSWorkspace.shared.open([ConfigStore.url], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration())
    }
}

// MARK: - О программе

struct AboutPage: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "Версия \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            AppMark(size: 96)
            Text("TachBar").font(.system(size: 30, weight: .bold, design: .rounded))
            Text(version).foregroundStyle(.secondary)
            Text("Своя панель для Touch Bar поверх любых приложений.\nSwift + AppKit + SwiftUI.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                ForEach(WidgetKind.all) { KindIcon(kind: $0, size: 30) }
            }
            .padding(.top, 6)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }
}

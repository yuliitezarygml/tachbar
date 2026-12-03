import SwiftUI

/// Страница «Панель»: предпросмотр, список кнопок и инспектор выбранной кнопки.
struct PanelPage: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(title: "Панель", subtitle: "Какие кнопки на Touch Bar и в каком порядке. Изменения применяются сразу.")

            TouchBarPreview(model: model)

            HStack(alignment: .top, spacing: 16) {
                WidgetListCard(model: model)
                    .frame(width: 300)
                InspectorCard(model: model)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(24)
    }
}

/// Пояснение под секцией формы: слева, приглушённым цветом.
struct FooterText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 26, weight: .bold, design: .rounded))
            Text(subtitle).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Список кнопок

struct WidgetListCard: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Кнопки").font(.headline)
                Spacer()
                Text("\(model.enabledItems.count) из \(model.items.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 6)

            List(selection: $model.selection) {
                ForEach($model.items) { $item in
                    WidgetRow(config: $item.config)
                        .tag(item.id)
                        .contextMenu {
                            Button("Удалить", role: .destructive) { model.remove(item.id) }
                        }
                }
                .onMove(perform: model.move)
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)

            Divider()

            HStack(spacing: 2) {
                Menu {
                    Section("Своя кнопка") {
                        ForEach(CustomTemplate.all) { template in
                            Button {
                                model.add(config: template.make())
                            } label: {
                                Label(template.title, systemImage: template.symbol)
                            }
                        }
                    }
                    Section("Папка") {
                        ForEach(GroupTemplates.all) { template in
                            Button {
                                model.add(config: template.make())
                            } label: {
                                Label(template.title, systemImage: template.symbol)
                            }
                        }
                    }
                    if !model.availableKinds.isEmpty {
                        Section("Встроенные") {
                            ForEach(model.availableKinds) { kind in
                                Button {
                                    model.add(kind)
                                } label: {
                                    Label(kind.title, systemImage: kind.symbol)
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 22, height: 18)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Добавить кнопку")

                Button {
                    if let id = model.selection { model.remove(id) }
                } label: {
                    Image(systemName: "minus").frame(width: 22, height: 18)
                }
                .buttonStyle(.borderless)
                .disabled(model.selection == nil)
                .help("Удалить выбранную кнопку")

                Spacer()

                Text("Перетаскивай, чтобы менять порядок")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
        .background(CardBackground())
    }
}

struct WidgetRow: View {
    @Binding var config: WidgetConfig

    var body: some View {
        let kind = WidgetKind.of(config)
        HStack(spacing: 10) {
            KindIcon(kind: kind, size: 26)
                .saturation(config.isEnabled ? 1 : 0)
            VStack(alignment: .leading, spacing: 1) {
                Text(kind.title).font(.system(size: 13, weight: .medium))
                Text(kind.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let apps = config.apps, !apps.isEmpty {
                    Label("только в: " + apps.map(AppFilterSection.name(of:)).joined(separator: ", "), systemImage: "app.badge")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Toggle("", isOn: $config.isEnabled)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
        .padding(.vertical, 4)
        .opacity(config.isEnabled ? 1 : 0.55)
    }
}

// MARK: - Инспектор

struct InspectorCard: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Group {
            if let id = model.selection, model.selectedIndex != nil {
                WidgetInspector(config: model.config(for: id), onRemove: { model.remove(id) })
                    .id(id)
                    .transition(.opacity)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "hand.tap")
                        .font(.system(size: 34, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text("Выбери кнопку слева или на предпросмотре")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(CardBackground())
        .animation(.easeInOut(duration: 0.15), value: model.selection)
    }
}

struct WidgetInspector: View {
    @Binding var config: WidgetConfig
    let onRemove: () -> Void

    private var kind: WidgetKind { .of(config) }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    KindIcon(kind: kind, size: 46)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(kind.title).font(.title2.weight(.semibold))
                        Text(kind.subtitle).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)

                Toggle("Показывать на Touch Bar", isOn: $config.isEnabled)
            }

            Section("После нажатия") {
                ExpandedPreview(config: config)
            }

            options

            AppFilterSection(config: $config)

            Section {
                Button(role: .destructive, action: onRemove) {
                    Label("Удалить с панели", systemImage: "trash")
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder private var options: some View {
        switch config.type {
        case "battery":
            Section("Что показывать при нажатии") {
                Toggle("Заряд в процентах", isOn: $config.contains("percent", in: \.fields, all: BatteryWidget.allFields))
                Toggle("Мощность батареи (+ заряд, − разряд)", isOn: $config.contains("battery", in: \.fields, all: BatteryWidget.allFields))
                Toggle("Сколько ест Мак", isOn: $config.contains("system", in: \.fields, all: BatteryWidget.allFields))
                Toggle("Сколько осталось / до 100%", isOn: $config.contains("time", in: \.fields, all: BatteryWidget.allFields))
            }

        case "systemMonitor":
            Section {
                metricToggle("CPU — процессор", key: "cpu")
                metricToggle("ОЗУ — память", key: "ram")
                metricToggle("GPU — видеоядро", key: "gpu")
            } header: {
                Text("Показатели")
            } footer: {
                FooterText("Хотя бы один показатель должен остаться включённым.")
            }

        case "claude":
            Section {
                TextField("Команда", text: Binding(
                    get: { config.command ?? "claude" },
                    set: { config.command = $0 }
                ), prompt: Text("пусто — только открыть Terminal"))
                .font(.system(.body, design: .monospaced))

                HStack(spacing: 6) {
                    presetButton("claude", "claude")
                    presetButton("продолжить", "claude --continue")
                    presetButton("только Terminal", "")
                }
            } header: {
                Text("Что запустить в Terminal")
            } footer: {
                FooterText("Откроется новое окно Terminal в папке переднего окна Finder (или на рабочем столе), и там выполнится эта команда.")
            }

        case "screenshot":
            Section("Куда сохранять") {
                Picker("Снимок", selection: Binding(
                    get: { config.mode ?? "file" },
                    set: { config.mode = $0 }
                )) {
                    Label("Файл (как ⌘⇧4)", systemImage: "doc.richtext").tag("file")
                    Label("Буфер обмена", systemImage: "doc.on.clipboard").tag("clipboard")
                }
                .pickerStyle(.radioGroup)
            }

        case "custom":
            CustomButtonOptions(config: $config)

        case "group":
            GroupOptions(config: $config)

        case "claudeUsage":
            ClaudeUsageSourceSection()

        default:
            EmptyView()
        }
    }

    private func metricToggle(_ title: String, key: String) -> some View {
        let binding = $config.contains(key, in: \.metrics, all: SystemMonitorWidget.allMetrics)
        let isLast = (config.metrics ?? SystemMonitorWidget.allMetrics) == [key]
        return Toggle(title, isOn: binding).disabled(isLast)
    }

    private func presetButton(_ title: String, _ command: String) -> some View {
        Button(title) { config.command = command }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint((config.command ?? "claude") == command ? .accentColor : .secondary)
    }
}

// MARK: - Как кнопка выглядит после нажатия

struct ExpandedPreview: View {
    let config: WidgetConfig

    var body: some View {
        HStack {
            content
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(white: 0.25)))
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.black))
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private var content: some View {
        switch config.type {
        case "battery":
            // Живые данные, обновляются раз в 2 секунды
            TimelineView(.periodic(from: .now, by: 2)) { _ in
                HStack(spacing: 6) {
                    Image(systemName: "battery.100percent.bolt").foregroundStyle(.green)
                    Text(BatteryInfo.read().map { BatteryWidget.expandedText(for: $0, fields: config.fields ?? BatteryWidget.allFields) }
                         ?? "Батарея не найдена")
                }
            }
            .font(.system(size: 13, weight: .medium).monospacedDigit())
            .foregroundStyle(.white)

        case "systemMonitor":
            HStack(spacing: 12) {
                ForEach(SystemMonitorWidget.allMetrics.filter { (config.metrics ?? SystemMonitorWidget.allMetrics).contains($0) }, id: \.self) { key in
                    HStack(spacing: 5) {
                        Text(key == "cpu" ? "CPU 16%" : key == "ram" ? "ОЗУ 17,1/24 ГБ" : "GPU 8%")
                        Sparkline(seed: key.count, color: key == "cpu" ? .green : key == "ram" ? .yellow : .purple)
                    }
                }
            }
            .font(.system(size: 13, weight: .medium).monospacedDigit())
            .foregroundStyle(.white)

        case "claude":
            Text("Terminal → cd «папка из Finder»\(config.command?.isEmpty == false ? " && \(config.command!)" : config.command == nil ? " && claude" : "")")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)

        case "screenshot":
            Label((config.mode ?? "file") == "clipboard" ? "Выдели область → в буфер обмена" : "Выдели область → файл в папку скриншотов",
                  systemImage: "camera.viewfinder")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)

        case "game":
            Label("Игра на весь Touch Bar: касание — прыжок, «Выйти» справа", systemImage: "gamecontroller.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)

        case "claudeUsage":
            TimelineView(.periodic(from: .now, by: 5)) { _ in
                Text(ClaudeUsagePreviewText.make())
            }
            .font(.system(size: 13, weight: .medium).monospacedDigit())
            .foregroundStyle(.white)

        case "group":
            Label("Откроется своя панель: «‹ \(WidgetKind.of(config).title)» и \(buttonsCount((config.items ?? []).filter(\.isEnabled).count))",
                  systemImage: "folder")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)

        case "custom":
            let action = CustomButtonWidget.Action(rawValue: config.action ?? "") ?? .shell
            Label(action == .output ? "Тут появится результат команды" : action.title,
                  systemImage: action.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)

        default:
            Text("—").foregroundStyle(.white)
        }
    }
}

/// Декоративный мини-график для предпросмотра монитора.
struct Sparkline: View {
    let seed: Int
    let color: Color

    private var values: [Double] {
        (0..<24).map { (i: Int) -> Double in
            let a: Double = sin(Double(i + seed * 3) / 2.3)
            let b: Double = sin(Double(i * seed) / 1.7)
            return 0.25 + 0.2 * a + 0.15 * b
        }
    }

    var body: some View {
        let values = self.values
        return Canvas { context, size in
            let step = size.width / CGFloat(values.count - 1)
            var line = Path()
            for (i, v) in values.enumerated() {
                let point = CGPoint(x: CGFloat(i) * step, y: size.height * (1 - CGFloat(v)))
                if i == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()
            context.fill(fill, with: .color(color.opacity(0.35)))
            context.stroke(line, with: .color(color), lineWidth: 1.2)
        }
        .frame(width: 56, height: 20)
        .background(RoundedRectangle(cornerRadius: 3).fill(.black.opacity(0.35)))
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

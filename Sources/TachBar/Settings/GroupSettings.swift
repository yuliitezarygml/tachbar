import SwiftUI

/// Шаблоны папок для меню «+».
enum GroupTemplates {
    static let all: [CustomTemplate] = [
        CustomTemplate(title: "Пустая папка", symbol: "folder.badge.plus") {
            .group(title: "Папка")
        },
        CustomTemplate(title: "Папка «Инструменты»", symbol: "wrench.and.screwdriver") {
            .group(title: "Инструменты", symbol: "wrench.and.screwdriver.fill", color: "indigo", items: [
                CustomTemplate.all[4].make(), // Мой IP
                CustomTemplate.all[5].make(), // Музыка
                CustomTemplate.all[6].make(), // Выключить экран
                WidgetConfig(type: "screenshot", mode: "clipboard"),
            ])
        },
    ]
}

/// «1 кнопка», «3 кнопки», «5 кнопок».
func buttonsCount(_ n: Int) -> String {
    let mod10 = n % 10, mod100 = n % 100
    let word = (mod10 == 1 && mod100 != 11) ? "кнопка"
        : (2...4).contains(mod10) && !(12...14).contains(mod100) ? "кнопки" : "кнопок"
    return "\(n) \(word)"
}

/// Настройки папки: внешний вид + кнопки внутри.
struct GroupOptions: View {
    @Binding var config: WidgetConfig
    @State private var editing: EditingIndex?

    struct EditingIndex: Identifiable { let id: Int }

    private var items: [WidgetConfig] { config.items ?? [] }

    var body: some View {
        AppearanceSection(config: $config)

        Section {
            GroupBarPreview(config: config)

            if items.isEmpty {
                Text("Папка пустая — добавь кнопки")
                    .foregroundStyle(.secondary)
            }

            ForEach(Array(items.indices), id: \.self) { index in
                HStack(spacing: 6) {
                    WidgetRow(config: child(index))
                    Menu {
                        Button("Настроить…") { editing = EditingIndex(id: index) }
                        Divider()
                        Button("Выше") { move(index, by: -1) }.disabled(index == 0)
                        Button("Ниже") { move(index, by: 1) }.disabled(index == items.count - 1)
                        Divider()
                        Button("Удалить", role: .destructive) { remove(index) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { editing = EditingIndex(id: index) }
            }

            Menu {
                Section("Своя кнопка") {
                    ForEach(CustomTemplate.all) { template in
                        Button { add(template.make()) } label: { Label(template.title, systemImage: template.symbol) }
                    }
                }
                Section("Встроенные") {
                    ForEach(WidgetKind.all) { kind in
                        Button { add(kind.defaultConfig) } label: { Label(kind.title, systemImage: kind.symbol) }
                    }
                }
                Section("Папка") {
                    Button { add(.group(title: "Папка")) } label: { Label("Папка внутри папки", systemImage: "folder.badge.plus") }
                }
            } label: {
                Label("Добавить кнопку в папку", systemImage: "plus.circle.fill")
            }
            .fixedSize()
        } header: {
            Text("Кнопки в папке")
        } footer: {
            FooterText("На Touch Bar папка открывается своей панелью с кнопкой «‹ назад». Двойной клик по кнопке — настроить, ⋯ — порядок и удаление.")
        }
        .sheet(item: $editing) { target in
            GroupChildEditor(config: child(target.id),
                             onRemove: { editing = nil; remove(target.id) },
                             onDone: { editing = nil })
        }
    }

    // MARK: - Изменения

    private func child(_ index: Int) -> Binding<WidgetConfig> {
        Binding(
            get: { index < items.count ? items[index] : WidgetConfig(type: "") },
            set: { newValue in
                guard index < items.count else { return }
                config.items?[index] = newValue
            }
        )
    }

    private func add(_ item: WidgetConfig) {
        var list = items
        list.append(item)
        config.items = list
    }

    private func remove(_ index: Int) {
        guard index < items.count else { return }
        var list = items
        list.remove(at: index)
        config.items = list
    }

    private func move(_ index: Int, by offset: Int) {
        let target = index + offset
        guard items.indices.contains(index), items.indices.contains(target) else { return }
        var list = items
        list.swapAt(index, target)
        config.items = list
    }
}

/// Как выглядит открытая папка на Touch Bar.
struct GroupBarPreview: View {
    let config: WidgetConfig

    var body: some View {
        let title = (config.title ?? "").isEmpty ? "Папка" : config.title!
        let enabled = (config.items ?? []).filter(\.isEnabled)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
                    Text(title).font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(white: 0.25)))

                ForEach(Array(enabled.enumerated()), id: \.offset) { _, item in
                    PreviewChip(config: item, isSelected: false)
                }
            }
            .padding(8)
        }
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.black))
        .environment(\.colorScheme, .dark)
    }
}

/// Окно настройки кнопки внутри папки.
struct GroupChildEditor: View {
    @Binding var config: WidgetConfig
    let onRemove: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            WidgetInspector(config: $config, onRemove: onRemove)
            Divider()
            HStack {
                Spacer()
                Button("Готово", action: onDone)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 580, height: 660)
    }
}

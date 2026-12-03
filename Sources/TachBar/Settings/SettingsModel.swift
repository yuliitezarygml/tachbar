import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable, Hashable {
    case panel, general, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .panel: return "Панель"
        case .general: return "Общие"
        case .about: return "О программе"
        }
    }

    var symbol: String {
        switch self {
        case .panel: return "rectangle.3.group.fill"
        case .general: return "gearshape.fill"
        case .about: return "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .panel: return .blue
        case .general: return .gray
        case .about: return .indigo
        }
    }
}

/// Состояние окна настроек. Любое изменение сохраняется в config.json и сразу применяется к Touch Bar.
final class SettingsModel: ObservableObject {
    struct Item: Identifiable, Equatable {
        let id = UUID()
        var config: WidgetConfig
    }

    @Published var launchAtLogin = true { didSet { changed() } }
    @Published var hideControlStrip = false { didSet { changed() } }
    @Published var chargingAnimation = true { didSet { changed() } }
    @Published var lowBatteryAnimation = true { didSet { changed() } }
    @Published var lowBatteryThreshold = 10 { didSet { changed() } }
    @Published var claudeStatus = true { didSet { changed() } }
    @Published var claudeSkipWhenFocused = false { didSet { changed() } }
    /// Установлены ли наши хуки в ~/.claude/settings.json (обновляется при открытии страницы).
    @Published var claudeHooksInstalled = ClaudeHooks.isInstalled
    @Published var claudeHooksError: String?
    /// Подключена ли обёртка status line (источник лимитов Claude).
    @Published var claudeStatusLineInstalled = ClaudeStatusLine.isInstalled
    @Published var items: [Item] = [] { didSet { changed() } }

    @Published var page: SettingsPage? = .panel
    @Published var selection: Item.ID?
    @Published var saveError: String?

    /// Вызывается после сохранения: приложение перечитывает настройки.
    var onSaved: (() -> Void)?
    /// Показать анимацию зарядки прямо сейчас (кнопка в настройках).
    var onPreviewChargingAnimation: (() -> Void)?
    var onPreviewLowBattery: (() -> Void)?
    var onPreviewClaude: ((ClaudeEvent.Kind) -> Void)?

    private var isApplying = false
    private var pendingSave: DispatchWorkItem?

    var config: AppConfig {
        var config = AppConfig()
        config.launchAtLogin = launchAtLogin
        config.hideControlStrip = hideControlStrip
        config.chargingAnimation = chargingAnimation
        config.lowBatteryAnimation = lowBatteryAnimation
        config.lowBatteryThreshold = lowBatteryThreshold
        config.claudeStatus = claudeStatus
        config.claudeSkipWhenFocused = claudeSkipWhenFocused
        config.widgets = items.map(\.config)
        return config
    }

    var selectedIndex: Int? {
        items.firstIndex { $0.id == selection }
    }

    var enabledItems: [Item] {
        items.filter { $0.config.enabled ?? true }
    }

    /// Типы, которых ещё нет на панели.
    var availableKinds: [WidgetKind] {
        WidgetKind.all.filter { kind in !items.contains { $0.config.type == kind.type } }
    }

    /// Подтягивает настройки из файла (например, если файл изменили руками).
    func apply(_ newConfig: AppConfig) {
        guard newConfig != config else { return }
        isApplying = true
        launchAtLogin = newConfig.launchAtLogin
        hideControlStrip = newConfig.hideControlStrip
        chargingAnimation = newConfig.chargingAnimation
        lowBatteryAnimation = newConfig.lowBatteryAnimation
        lowBatteryThreshold = newConfig.lowBatteryThreshold
        claudeStatus = newConfig.claudeStatus
        claudeSkipWhenFocused = newConfig.claudeSkipWhenFocused
        // Сохраняем id у тех же кнопок, чтобы не сбрасывать выделение.
        let old = items
        items = newConfig.widgets.enumerated().map { index, widget in
            if index < old.count, old[index].config.type == widget.type {
                var item = old[index]
                item.config = widget
                return item
            }
            return Item(config: widget)
        }
        isApplying = false
        if selectedIndex == nil { selection = items.first?.id }
    }

    // MARK: - Действия

    func add(_ kind: WidgetKind) {
        add(config: kind.defaultConfig)
    }

    func add(config: WidgetConfig) {
        let item = Item(config: config)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            items.append(item)
            selection = item.id
        }
    }

    func remove(_ id: Item.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            items.remove(at: index)
            selection = items.indices.contains(index) ? items[index].id : items.last?.id
        }
    }

    func move(from source: IndexSet, to destination: Int) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            items.move(fromOffsets: source, toOffset: destination)
        }
    }

    /// Привязка к настройкам кнопки по id.
    func config(for id: Item.ID) -> Binding<WidgetConfig> {
        Binding(
            get: { self.items.first { $0.id == id }?.config ?? WidgetConfig(type: "") },
            set: { newValue in
                if let index = self.items.firstIndex(where: { $0.id == id }) {
                    self.items[index].config = newValue
                }
            }
        )
    }

    // MARK: - Хуки Claude Code

    func setClaudeHooks(installed: Bool) {
        do {
            if installed { try ClaudeHooks.install() } else { try ClaudeHooks.uninstall() }
            claudeHooksError = nil
        } catch {
            claudeHooksError = error.localizedDescription
        }
        claudeHooksInstalled = ClaudeHooks.isInstalled
    }

    func setClaudeStatusLine(installed: Bool) {
        do {
            if installed { try ClaudeStatusLine.install() } else { try ClaudeStatusLine.uninstall() }
            claudeHooksError = nil
        } catch {
            claudeHooksError = error.localizedDescription
        }
        claudeStatusLineInstalled = ClaudeStatusLine.isInstalled
    }

    // MARK: - Сохранение

    private func changed() {
        guard !isApplying else { return }
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func saveNow() {
        do {
            try ConfigStore.save(config)
            saveError = nil
            onSaved?()
        } catch {
            saveError = error.localizedDescription
        }
    }
}

extension WidgetConfig {
    var isEnabled: Bool {
        get { enabled ?? true }
        set { enabled = newValue ? nil : false }
    }
}

extension Binding where Value == WidgetConfig {
    /// Переключатель «элемент есть в списке» для полей fields/metrics.
    /// Порядок всегда как в all; если выбрано всё — поле убирается из файла.
    func contains(_ value: String, in keyPath: WritableKeyPath<WidgetConfig, [String]?>, all: [String]) -> Binding<Bool> {
        Binding<Bool>(
            get: { (wrappedValue[keyPath: keyPath] ?? all).contains(value) },
            set: { isOn in
                var list = Set(wrappedValue[keyPath: keyPath] ?? all)
                if isOn { list.insert(value) } else { list.remove(value) }
                let ordered = all.filter(list.contains)
                wrappedValue[keyPath: keyPath] = ordered == all ? nil : ordered
            }
        )
    }
}

import AppKit

/// Кнопка-папка: по нажатию открывает свою панель с кнопками и «‹ назад».
final class GroupWidget: NSObject, Widget {
    let identifier: NSTouchBarItem.Identifier
    private let config: WidgetConfig

    init(config: WidgetConfig) {
        self.config = config
        identifier = .widget("group.\(config.id ?? config.title ?? UUID().uuidString)")
    }

    var title: String { (config.title ?? "").isEmpty ? "Папка" : config.title! }

    func makeItem() -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let button = NSButton(title: "", target: self, action: #selector(tapped))
        CustomButtonWidget.applyAppearance(to: button, config: config)
        item.view = button
        item.customizationLabel = title
        return item
    }

    /// Кнопки внутри папки (создаются заново при каждом открытии).
    func makeChildren() -> [Widget] {
        var seen = Set<String>()
        return (config.items ?? [])
            .compactMap(WidgetFactory.make)
            .filter { seen.insert($0.identifier.rawValue).inserted }
    }

    @objc private func tapped() {
        NotificationCenter.default.post(name: .tachBarOpenGroup, object: self)
    }
}

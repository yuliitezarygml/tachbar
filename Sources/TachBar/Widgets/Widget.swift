import AppKit

/// Один элемент на Touch Bar. Чтобы сделать новый виджет, реализуй этот протокол
/// и добавь его в список в AppDelegate.
protocol Widget: AnyObject {
    /// Уникальный идентификатор элемента.
    var identifier: NSTouchBarItem.Identifier { get }
    /// Создаёт элемент Touch Bar. Вызывается системой, когда панель строится.
    func makeItem() -> NSTouchBarItem
}

extension NSTouchBarItem.Identifier {
    /// Идентификатор виджета с общим префиксом приложения.
    static func widget(_ name: String) -> NSTouchBarItem.Identifier {
        NSTouchBarItem.Identifier("local.tachbar.widget.\(name)")
    }
}

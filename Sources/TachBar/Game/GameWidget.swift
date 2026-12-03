import AppKit

extension Notification.Name {
    /// Кнопка 🎮 просит запустить игру на весь Touch Bar.
    static let tachBarStartGame = Notification.Name("local.tachbar.startGame")
}

/// Кнопка запуска игры «Прыгун».
final class GameWidget: NSObject, Widget {
    let identifier: NSTouchBarItem.Identifier = .widget("game")

    func makeItem() -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let image = NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: "Игра")!
        let button = NSButton(image: image, target: self, action: #selector(tapped))
        button.imagePosition = .imageOnly
        button.symbolConfiguration = .init(pointSize: 15, weight: .regular)
        button.bezelColor = NSColor.systemPink.withAlphaComponent(0.6)
        item.view = button
        item.customizationLabel = "Игра «Прыгун»"
        return item
    }

    @objc private func tapped() {
        NotificationCenter.default.post(name: .tachBarStartGame, object: nil)
    }
}

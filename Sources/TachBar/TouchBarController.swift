import AppKit
import TouchBarPrivate

extension NSTouchBarItem.Identifier {
    /// Кнопка нашего приложения в Control Strip.
    static let tachBarControlStrip = NSTouchBarItem.Identifier("local.tachbar.controlstrip")
}

/// Управляет глобальной панелью: она видна поверх любых приложений.
final class TouchBarController: NSObject, NSTouchBarDelegate {
    private var widgets: [Widget] = []
    private var hideControlStrip = false
    private var touchBar: NSTouchBar?
    private var controlStripItem: NSCustomTouchBarItem?

    /// Ставит нашу кнопку в Control Strip. По нажатию открывается панель.
    func setup() {
        TBSetShowsCloseBox(true)

        let item = NSCustomTouchBarItem(identifier: .tachBarControlStrip)
        let image = NSImage(systemSymbolName: "star.fill", accessibilityDescription: "TachBar")
            ?? NSImage(named: NSImage.touchBarAddTemplateName)!
        item.view = NSButton(image: image, target: self, action: #selector(controlStripTapped))
        controlStripItem = item

        TBAddSystemTrayItem(item)
        TBSetControlStripPresence(item.identifier.rawValue, true)
    }

    /// Заменяет набор кнопок и заново показывает панель.
    func setWidgets(_ newWidgets: [Widget], hideControlStrip: Bool) {
        if let old = touchBar { TBDismissSystemModal(old) }
        widgets.forEach { $0.stop() }

        widgets = newWidgets
        self.hideControlStrip = hideControlStrip

        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = newWidgets.map(\.identifier)
        touchBar = bar
        present()
    }

    func teardown() {
        if let bar = touchBar { TBDismissSystemModal(bar) }
        widgets.forEach { $0.stop() }
        if let item = controlStripItem {
            TBSetControlStripPresence(item.identifier.rawValue, false)
            TBRemoveSystemTrayItem(item)
        }
    }

    func present() {
        guard let bar = touchBar else { return }
        TBPresentSystemModal(bar, NSTouchBarItem.Identifier.tachBarControlStrip.rawValue, hideControlStrip)
    }

    func minimize() {
        guard let bar = touchBar else { return }
        TBMinimizeSystemModal(bar)
    }

    @objc private func controlStripTapped() {
        present()
    }

    // MARK: - NSTouchBarDelegate

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        widgets.first { $0.identifier == identifier }?.makeItem()
    }
}

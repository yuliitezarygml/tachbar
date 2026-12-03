import AppKit
import TouchBarPrivate

extension NSTouchBarItem.Identifier {
    /// Кнопка нашего приложения в Control Strip.
    static let tachBarControlStrip = NSTouchBarItem.Identifier("local.tachbar.controlstrip")
}

/// Управляет глобальной панелью: она видна поверх любых приложений.
final class TouchBarController: NSObject, NSTouchBarDelegate {
    private let widgets: [Widget]
    private let hideControlStrip: Bool
    private var controlStripItem: NSCustomTouchBarItem?

    private lazy var touchBar: NSTouchBar = {
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = widgets.map(\.identifier)
        return bar
    }()

    init(widgets: [Widget], hideControlStrip: Bool) {
        self.widgets = widgets
        self.hideControlStrip = hideControlStrip
        super.init()
    }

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

    func teardown() {
        TBDismissSystemModal(touchBar)
        if let item = controlStripItem {
            TBSetControlStripPresence(item.identifier.rawValue, false)
            TBRemoveSystemTrayItem(item)
        }
    }

    func present() {
        TBPresentSystemModal(touchBar, NSTouchBarItem.Identifier.tachBarControlStrip.rawValue, hideControlStrip)
    }

    func minimize() {
        TBMinimizeSystemModal(touchBar)
    }

    @objc private func controlStripTapped() {
        present()
    }

    // MARK: - NSTouchBarDelegate

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        widgets.first { $0.identifier == identifier }?.makeItem()
    }
}

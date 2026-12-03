import AppKit
import TouchBarPrivate

extension NSTouchBarItem.Identifier {
    /// Кнопка нашего приложения в Control Strip.
    static let tachBarControlStrip = NSTouchBarItem.Identifier("local.tachbar.controlstrip")
    /// Временная полноэкранная панель (анимации, статус Claude).
    static let tachBarOverlay = NSTouchBarItem.Identifier("local.tachbar.overlay")
    /// Кнопка «назад» в открытой папке.
    static let tachBarGroupBack = NSTouchBarItem.Identifier("local.tachbar.group.back")
}

extension Notification.Name {
    /// Кнопка-папка просит открыть свою панель (object — GroupWidget).
    static let tachBarOpenGroup = Notification.Name("local.tachbar.openGroup")
}

/// Управляет глобальной панелью: она видна поверх любых приложений.
/// Слои снизу вверх: основные кнопки → открытая папка → полноэкранный оверлей.
final class TouchBarController: NSObject, NSTouchBarDelegate {
    private var widgets: [Widget] = []
    private var hideControlStrip = false
    private var touchBar: NSTouchBar?
    private var controlStripItem: NSCustomTouchBarItem?

    // Папка
    private var groupBar: NSTouchBar?
    private var groupWidgets: [Widget] = []
    private var groupTitle = ""

    // Оверлей
    private var overlayBar: NSTouchBar?
    private var overlayView: NSView?
    /// Метка текущего оверлея: "charging", "lowBattery", "claude".
    private(set) var overlayTag: String?

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(openGroupRequested(_:)), name: .tachBarOpenGroup, object: nil)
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

    /// Заменяет набор кнопок и заново показывает панель.
    func setWidgets(_ newWidgets: [Widget], hideControlStrip: Bool) {
        closeGroup(presentBase: false)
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
        if let bar = overlayBar { TBDismissSystemModal(bar) }
        closeGroup(presentBase: false)
        if let bar = touchBar { TBDismissSystemModal(bar) }
        widgets.forEach { $0.stop() }
        if let item = controlStripItem {
            TBSetControlStripPresence(item.identifier.rawValue, false)
            TBRemoveSystemTrayItem(item)
        }
    }

    /// Показывает верхний слой: оверлей, иначе папку, иначе основные кнопки.
    func present() {
        let tray = NSTouchBarItem.Identifier.tachBarControlStrip.rawValue
        if let bar = overlayBar {
            TBPresentSystemModal(bar, tray, true)
        } else if let bar = groupBar {
            TBPresentSystemModal(bar, tray, hideControlStrip)
        } else if let bar = touchBar {
            TBPresentSystemModal(bar, tray, hideControlStrip)
        }
    }

    func minimize() {
        guard let bar = overlayBar ?? groupBar ?? touchBar else { return }
        TBMinimizeSystemModal(bar)
    }

    @objc private func controlStripTapped() {
        // ⭐ всегда возвращает к основным кнопкам.
        closeGroup(presentBase: false)
        present()
    }

    // MARK: - Оверлей

    /// Показывает view на весь Touch Bar поверх всего (без крестика и Control Strip).
    func showOverlay(_ view: NSView, tag: String) {
        if let old = overlayBar { TBDismissSystemModal(old) }
        overlayView = view
        overlayTag = tag
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [.tachBarOverlay]
        overlayBar = bar
        TBSetShowsCloseBox(false)
        present()
    }

    /// Убирает оверлей (если tag указан — только оверлей с этой меткой).
    func hideOverlay(tag: String? = nil) {
        guard let bar = overlayBar else { return }
        if let tag, tag != overlayTag { return }
        TBDismissSystemModal(bar)
        overlayBar = nil
        overlayView = nil
        overlayTag = nil
        TBSetShowsCloseBox(true)
        present()
    }

    // MARK: - Папки

    @objc private func openGroupRequested(_ notification: Notification) {
        guard let group = notification.object as? GroupWidget else { return }
        openGroup(title: group.title, widgets: group.makeChildren())
    }

    func openGroup(title: String, widgets children: [Widget]) {
        closeGroup(presentBase: false)
        groupTitle = title
        groupWidgets = children
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [.tachBarGroupBack] + children.map(\.identifier)
        groupBar = bar
        if overlayBar == nil { present() }
    }

    func closeGroup(presentBase: Bool = true) {
        guard let bar = groupBar else { return }
        TBDismissSystemModal(bar)
        groupWidgets.forEach { $0.stop() }
        groupWidgets = []
        groupBar = nil
        if presentBase { present() }
    }

    #if DEBUG
    /// Только для разработки: открыть первую папку на панели.
    func debugOpenFirstGroup() {
        if let group = widgets.first(where: { $0 is GroupWidget }) as? GroupWidget {
            openGroup(title: group.title, widgets: group.makeChildren())
            FileHandle.standardError.write(Data("[debug] group opened: \(group.title), items: \(groupWidgets.count)\n".utf8))
        }
    }
    #endif

    @objc private func backTapped() {
        closeGroup()
    }

    // MARK: - NSTouchBarDelegate

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        if identifier == .tachBarOverlay, let view = overlayView {
            let item = NSCustomTouchBarItem(identifier: identifier)
            item.view = view
            return item
        }
        if identifier == .tachBarGroupBack {
            let item = NSCustomTouchBarItem(identifier: identifier)
            let image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Назад")!
            let button = NSButton(title: groupTitle, image: image, target: self, action: #selector(backTapped))
            button.imagePosition = .imageLeading
            item.view = button
            return item
        }
        let source = touchBar === groupBar ? groupWidgets : widgets
        return source.first { $0.identifier == identifier }?.makeItem()
    }
}

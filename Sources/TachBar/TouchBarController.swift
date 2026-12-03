import AppKit
import TouchBarPrivate

extension NSTouchBarItem.Identifier {
    /// Кнопка нашего приложения в Control Strip.
    static let tachBarControlStrip = NSTouchBarItem.Identifier("local.tachbar.controlstrip")
    /// Временная полноэкранная панель (анимации, статус Claude).
    static let tachBarOverlay = NSTouchBarItem.Identifier("local.tachbar.overlay")
    /// Кнопка «назад» в открытой папке.
    static let tachBarGroupBack = NSTouchBarItem.Identifier("local.tachbar.group.back")
    /// Прокручиваемая лента кнопок папки.
    static let tachBarGroupScroll = NSTouchBarItem.Identifier("local.tachbar.group.scroll")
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

    // Открытые папки (стек: папка внутри папки)
    private struct OpenGroup {
        let title: String
        let widgets: [Widget]
        let bar: NSTouchBar
        let strip: NSView
    }
    private var groups: [OpenGroup] = []
    private var groupBar: NSTouchBar? { groups.last?.bar }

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

    /// Открывает папку поверх текущей (из папки можно открыть вложенную).
    func openGroup(title: String, widgets children: [Widget]) {
        if let current = groupBar { TBDismissSystemModal(current) }
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [.tachBarGroupBack, .tachBarGroupScroll]
        let strip = makeScrollStrip(children.compactMap { $0.makeItem().view })
        groups.append(OpenGroup(title: title, widgets: children, bar: bar, strip: strip))
        if overlayBar == nil { present() }
    }

    /// «‹ назад»: закрывает верхнюю папку и возвращает к родительской (или к основным кнопкам).
    func closeTopGroup() {
        guard let top = groups.popLast() else { return }
        TBDismissSystemModal(top.bar)
        top.widgets.forEach { $0.stop() }
        if overlayBar == nil { present() }
    }

    /// Закрывает все открытые папки.
    func closeGroup(presentBase: Bool = true) {
        guard !groups.isEmpty else { return }
        while let top = groups.popLast() {
            TBDismissSystemModal(top.bar)
            top.widgets.forEach { $0.stop() }
        }
        if presentBase { present() }
    }

    /// Открыть папку на панели по названию (или первую) — для демо.
    func openFirstGroup(named name: String? = nil) {
        let candidates = widgets.compactMap { $0 as? GroupWidget }
        if let group = candidates.first(where: { name == nil || $0.title == name }) {
            openGroup(title: group.title, widgets: group.makeChildren())
        }
    }

    /// Кнопки папки в горизонтальной ленте: если не влезают, листаются пальцем.
    private func makeScrollStrip(_ views: [NSView]) -> NSView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = false
        scroll.hasVerticalScroller = false
        scroll.horizontalScrollElasticity = .allowed
        scroll.verticalScrollElasticity = .none
        scroll.allowedTouchTypes = [.direct]
        scroll.documentView = stack
        scroll.translatesAutoresizingMaskIntoConstraints = false

        // Сколько места остаётся справа от «‹ назад» (с Control Strip или без).
        let maxWidth: CGFloat = hideControlStrip ? 820 : 560
        stack.layoutSubtreeIfNeeded()
        let width = min(ceil(stack.fittingSize.width), maxWidth)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            stack.heightAnchor.constraint(equalToConstant: 30),
            scroll.heightAnchor.constraint(equalToConstant: 30),
            scroll.widthAnchor.constraint(equalToConstant: width),
        ])
        return scroll
    }

    @objc private func backTapped() {
        closeTopGroup()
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
            let title = groups.first { $0.bar === touchBar }?.title ?? ""
            let button = NSButton(title: title, image: image, target: self, action: #selector(backTapped))
            button.imagePosition = .imageLeading
            item.view = button
            return item
        }
        if identifier == .tachBarGroupScroll, let group = groups.first(where: { $0.bar === touchBar }) {
            let item = NSCustomTouchBarItem(identifier: identifier)
            item.view = group.strip
            return item
        }
        let source = groups.first { $0.bar === touchBar }?.widgets ?? widgets
        return source.first { $0.identifier == identifier }?.makeItem()
    }
}

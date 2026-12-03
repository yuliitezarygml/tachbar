import AppKit

/// Подложка как у кнопки Touch Bar: серый фон, скругление, реакция на нажатие.
/// В отличие от NSButton, внутрь можно положить любые view (например, графики).
final class TapCardView: NSView {
    var onTap: (() -> Void)?
    let content: NSStackView

    private let normalColor = NSColor(white: 0.26, alpha: 1)
    private let pressedColor = NSColor(white: 0.42, alpha: 1)

    init(views: [NSView]) {
        content = NSStackView(views: views)
        super.init(frame: .zero)

        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.backgroundColor = normalColor.cgColor

        content.orientation = .horizontal
        content.alignment = .centerY
        content.spacing = 8
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            content.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 30),
        ])

        let press = NSPressGestureRecognizer(target: self, action: #selector(pressed(_:)))
        press.allowedTouchTypes = .direct
        press.minimumPressDuration = 0
        addGestureRecognizer(press)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) не используется") }

    @objc private func pressed(_ recognizer: NSPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            layer?.backgroundColor = pressedColor.cgColor
        case .ended:
            layer?.backgroundColor = normalColor.cgColor
            // Срабатывает, только если палец отпустили над кнопкой.
            if bounds.contains(recognizer.location(in: self)) { onTap?() }
        default:
            layer?.backgroundColor = normalColor.cgColor
        }
    }
}

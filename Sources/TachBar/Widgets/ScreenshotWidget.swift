import AppKit

/// Скриншот выделенной области экрана (как ⌘⇧4).
final class ScreenshotWidget: NSObject, Widget {
    enum Mode: String {
        /// Сохранить файл туда же, куда macOS сохраняет скриншоты (обычно рабочий стол).
        case file
        /// Скопировать в буфер обмена.
        case clipboard
    }

    let identifier: NSTouchBarItem.Identifier = .widget("screenshot")
    private let mode: Mode
    private var process: Process?

    init(mode: Mode) {
        self.mode = mode
    }

    func makeItem() -> NSTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Скриншот")!
        let button = NSButton(image: image, target: self, action: #selector(tapped))
        button.imagePosition = .imageOnly
        button.symbolConfiguration = .init(pointSize: 15, weight: .regular)
        item.view = button
        item.customizationLabel = "Скриншот области"
        return item
    }

    @objc private func tapped() {
        guard process == nil else { return } // выделение уже идёт

        var arguments = ["-i"] // интерактивно: выделить область, пробел — окно, Esc — отмена
        switch mode {
        case .clipboard:
            arguments.append("-c")
        case .file:
            arguments.append(Self.newFilePath())
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = arguments
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.process = nil }
        }
        do {
            try process.run()
            self.process = process
        } catch {
            NSLog("[TachBar] Не удалось запустить screencapture: %@", error.localizedDescription)
        }
    }

    /// Путь к новому файлу в папке скриншотов macOS (настройка «Сохранять в» из ⌘⇧5).
    private static func newFilePath() -> String {
        var folder = (NSHomeDirectory() as NSString).appendingPathComponent("Desktop")
        if let custom = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") {
            let expanded = (custom as NSString).expandingTildeInPath
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory), isDirectory.boolValue {
                folder = expanded
            }
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'в' HH.mm.ss"
        let name = "Снимок экрана \(formatter.string(from: Date())).png"
        return (folder as NSString).appendingPathComponent(name)
    }
}

import AppKit

// Точка входа. Приложение без окна и без иконки в Dock (LSUIElement + .accessory).
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

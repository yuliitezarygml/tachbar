import Foundation
import IOKit.ps

/// Следит за питанием: сообщает, когда зарядку подключили или отключили.
final class PowerWatcher {
    /// true — зарядку подключили, false — отключили. Вызывается на главном потоке.
    var onChange: ((Bool) -> Void)?
    /// Любое изменение питания (в том числе процент заряда).
    var onUpdate: (() -> Void)?
    private(set) var isPluggedIn = PowerWatcher.currentlyPluggedIn()
    private var source: CFRunLoopSource?

    func start() {
        guard source == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        // Система вызывает это при любом изменении источников питания.
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<PowerWatcher>.fromOpaque(context).takeUnretainedValue().check()
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
    }

    private func check() {
        onUpdate?()
        let now = Self.currentlyPluggedIn()
        guard now != isPluggedIn else { return }
        isPluggedIn = now
        onChange?(now)
    }

    static func currentlyPluggedIn() -> Bool {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() else { return false }
        return (type as String) == "AC Power"
    }
}

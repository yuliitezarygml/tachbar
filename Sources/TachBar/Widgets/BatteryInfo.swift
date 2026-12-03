import Foundation
import IOKit

/// Снимок состояния батареи из IOKit (AppleSmartBattery).
struct BatteryInfo {
    /// Заряд в процентах.
    var percent: Int
    /// Мощность батареи в ваттах: «+» заряжается, «−» разряжается.
    var batteryWatts: Double
    /// Сколько ест весь Мак, в ваттах.
    var systemWatts: Double
    /// Сколько даёт зарядка (вход от сети), в ваттах; 0 — без зарядки.
    var adapterWatts: Double = 0
    /// Подключено зарядное устройство.
    var isPluggedIn: Bool
    /// Идёт зарядка.
    var isCharging: Bool
    /// Полностью заряжена.
    var isFull: Bool
    /// Минут до разрядки (на батарее) или до полной зарядки (на зарядке); nil — система ещё считает.
    var minutesLeft: Int?

    static func read() -> BatteryInfo? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var unmanaged: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &unmanaged, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = unmanaged?.takeRetainedValue() as? [String: Any] else { return nil }

        func int(_ key: String, in dict: [String: Any] = props) -> Int? {
            (dict[key] as? NSNumber).map { Int($0.int64Value) }
        }
        func bool(_ key: String) -> Bool {
            (props[key] as? NSNumber)?.boolValue ?? false
        }

        let percent = int("CurrentCapacity") ?? 0
        let voltage = Double(int("Voltage") ?? 0)                                   // мВ
        let amperage = Double(int("InstantAmperage") ?? int("Amperage") ?? 0)       // мА, со знаком
        let batteryWatts = voltage * amperage / 1_000_000

        // Потребление всего Мака: SystemLoad из телеметрии, иначе по разряду батареи.
        let telemetry = props["PowerTelemetryData"] as? [String: Any] ?? [:]
        var systemWatts = Double(int("SystemLoad", in: telemetry) ?? 0) / 1000
        if systemWatts <= 0 { systemWatts = max(0, -batteryWatts) }
        let adapterWatts = Double(int("SystemPowerIn", in: telemetry) ?? 0) / 1000

        let isPluggedIn = bool("ExternalConnected")
        let isCharging = bool("IsCharging")
        let isFull = bool("FullyCharged")

        // 65535 — «ещё считаю».
        let rawMinutes: Int?
        if isCharging {
            rawMinutes = int("AvgTimeToFull") ?? int("TimeRemaining")
        } else if !isPluggedIn {
            rawMinutes = int("TimeRemaining") ?? int("AvgTimeToEmpty")
        } else {
            rawMinutes = nil
        }
        let minutesLeft = rawMinutes.flatMap { $0 > 0 && $0 < 65535 ? $0 : nil }

        return BatteryInfo(
            percent: percent,
            batteryWatts: batteryWatts,
            systemWatts: systemWatts,
            adapterWatts: max(adapterWatts, 0),
            isPluggedIn: isPluggedIn,
            isCharging: isCharging,
            isFull: isFull,
            minutesLeft: minutesLeft
        )
    }
}

import SwiftUI
import AppKit

/// Описание типа кнопки для окна настроек: название, иконка, цвет, значения по умолчанию.
struct WidgetKind: Identifiable, Hashable {
    let type: String
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
    var id: String { type }

    static let all: [WidgetKind] = [
        WidgetKind(type: "battery", title: "Батарея",
                   subtitle: "Заряд, ватты, сколько ест Мак и сколько осталось",
                   symbol: "battery.100percent.bolt", tint: .green),
        WidgetKind(type: "systemMonitor", title: "Монитор",
                   subtitle: "Нагрузка CPU, ОЗУ и GPU с графиками",
                   symbol: "cpu", tint: .blue),
        WidgetKind(type: "claude", title: "Claude",
                   subtitle: "Terminal + claude в папке из Finder",
                   symbol: "sparkle", tint: .orange),
        WidgetKind(type: "claudeUsage", title: "Лимиты Claude",
                   subtitle: "Сессия (5 ч) и неделя: сколько использовано и когда сброс",
                   symbol: "gauge.with.needle.fill", tint: .orange),
        WidgetKind(type: "game", title: "Игра «Прыгун»",
                   subtitle: "Раннер на весь Touch Bar: робот Бит, жуки, шипы и дроны",
                   symbol: "gamecontroller.fill", tint: .pink),
        WidgetKind(type: "screenshot", title: "Скриншот",
                   subtitle: "Снимок выделенной области экрана",
                   symbol: "camera.viewfinder", tint: .purple),
    ]

    static func of(_ type: String) -> WidgetKind {
        all.first { $0.type == type }
            ?? WidgetKind(type: type, title: type, subtitle: "Неизвестный тип", symbol: "questionmark", tint: .gray)
    }

    /// Описание с учётом настроек: у своих кнопок своё название, иконка и цвет.
    static func of(_ config: WidgetConfig) -> WidgetKind {
        if config.type == "group" {
            let title = (config.title ?? "").isEmpty ? "Папка" : config.title!
            let tint = ButtonColors.nsColor(config.color).map { Color(nsColor: $0) } ?? Color(white: 0.45)
            return WidgetKind(type: "group", title: title, subtitle: "Папка · \(buttonsCount(config.items?.count ?? 0))",
                              symbol: (config.symbol ?? "").isEmpty ? "folder.fill" : config.symbol!, tint: tint)
        }
        guard config.type == "custom" else { return of(config.type) }
        let action = CustomButtonWidget.Action(rawValue: config.action ?? "") ?? .shell
        let value = (config.value ?? "").split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let title = (config.title ?? "").isEmpty ? "Своя кнопка" : config.title!
        let tint = ButtonColors.nsColor(config.color).map { Color(nsColor: $0) } ?? Color(white: 0.45)
        return WidgetKind(type: "custom", title: title,
                          subtitle: value.isEmpty ? action.title : "\(action.title) · \(value)",
                          symbol: (config.symbol ?? "").isEmpty ? "star.fill" : config.symbol!, tint: tint)
    }

    /// Новая кнопка этого типа с настройками по умолчанию.
    var defaultConfig: WidgetConfig {
        switch type {
        case "claude": return WidgetConfig(type: type, command: "claude")
        case "screenshot": return WidgetConfig(type: type, mode: "file")
        default: return WidgetConfig(type: type)
        }
    }
}

/// Иконка установленного Claude.app (если есть).
enum AppIcons {
    static let claude: NSImage? = {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop") else {
            return nil
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }()
}

/// Иконка в стиле Системных настроек: цветной скруглённый квадрат с символом.
struct KindIcon: View {
    let kind: WidgetKind
    var size: CGFloat = 28

    var body: some View {
        if kind.type == "claude", let icon = AppIcons.claude {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: size * 1.12, height: size * 1.12)
                .frame(width: size, height: size)
        } else {
            SymbolTile(symbol: kind.symbol, tint: kind.tint, size: size)
        }
    }
}

struct SymbolTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 28

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .top, endPoint: .bottom))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
            )
            .overlay(glyph)
            .frame(width: size, height: size)
            .shadow(color: tint.opacity(0.25), radius: size * 0.08, y: size * 0.04)
    }

    /// SF Symbol, а если такого нет — эмодзи/текст.
    @ViewBuilder private var glyph: some View {
        if NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil {
            Image(systemName: symbol)
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.15), radius: 0.5, y: 0.5)
        } else {
            Text(symbol).font(.system(size: size * 0.55)).lineLimit(1).minimumScaleFactor(0.5)
        }
    }
}

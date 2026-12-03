import SwiftUI

/// Живой макет Touch Bar: кнопки в том же порядке, что и на настоящей панели.
struct TouchBarPreview: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Предпросмотр")
                    .font(.headline)
                Spacer()
                Text("Нажми на кнопку, чтобы настроить")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            bar
        }
        .padding(16)
        .background(CardBackground())
    }

    private var bar: some View {
        HStack(spacing: 5) {
            // Крестик закрытия, его рисует система слева от нашей панели
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color(white: 0.22)).frame(width: 24, height: 24))

            ForEach(model.enabledItems) { item in
                PreviewChip(config: item.config, isSelected: model.selection == item.id)
                    .onTapGesture {
                        withAnimation(.snappy(duration: 0.2)) { model.selection = item.id }
                    }
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }

            if model.enabledItems.isEmpty {
                Text("Панель пустая — добавь кнопку ниже")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.leading, 6)
            }

            Spacer(minLength: 0)

            if !model.hideControlStrip {
                controlStrip
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 46)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.07), Color(white: 0.02)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: model.items)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: model.hideControlStrip)
    }

    /// Control Strip справа: стрелка, яркость, громкость, Siri и наша ⭐.
    private var controlStrip: some View {
        HStack(spacing: 3) {
            ForEach(["chevron.left", "sun.max.fill", "speaker.wave.2.fill", "mic.fill", "star.fill"], id: \.self) { symbol in
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(symbol == "star.fill" ? 0.95 : 0.6))
                    .frame(width: 32, height: 30)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(white: 0.17)))
            }
        }
    }
}

/// Кнопка в свёрнутом виде, как она выглядит на Touch Bar.
struct PreviewChip: View {
    let config: WidgetConfig
    let isSelected: Bool
    @State private var isHovered = false

    private var kind: WidgetKind { .of(config) }

    private var background: Color {
        if config.type == "custom" || config.type == "group", let color = ButtonColors.nsColor(config.color) {
            return Color(nsColor: color).opacity(isHovered ? 0.85 : 1)
        }
        return Color(white: isHovered ? 0.32 : 0.25)
    }

    var body: some View {
        icon
            .padding(.horizontal, 12)
            .frame(minWidth: 64)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(background))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: isSelected ? 2 : 0)
            )
            .shadow(color: isSelected ? Color.accentColor.opacity(0.6) : .clear, radius: 6)
            .scaleEffect(isSelected ? 1.04 : 1)
            .onHover { isHovered = $0 }
            .help(kind.title)
    }

    @ViewBuilder private var icon: some View {
        switch config.type {
        case "claude":
            if let image = AppIcons.claude {
                Image(nsImage: image).resizable().interpolation(.high).frame(width: 22, height: 22)
            } else {
                Image(systemName: "sparkle").foregroundStyle(.white)
            }
        case "custom", "group":
            let symbol = config.symbol ?? ""
            let isSymbol = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil
            let showTitle = (config.showTitle ?? false) || symbol.isEmpty
            HStack(spacing: 5) {
                if isSymbol {
                    Image(systemName: symbol).font(.system(size: 14))
                } else if !symbol.isEmpty {
                    Text(symbol).font(.system(size: 14))
                }
                if showTitle { Text(kind.title).font(.system(size: 13, weight: .medium)).lineLimit(1) }
            }
            .foregroundStyle(.white)
        default:
            Image(systemName: kind.symbol)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(config.type == "battery" ? Color.green : Color.white)
        }
    }
}

/// Фон карточки: материал + тонкая обводка.
struct CardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(.background.opacity(0.6))
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
    }
}

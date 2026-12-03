import SwiftUI
import AppKit

/// Название, иконка (SF Symbol или эмодзи), цвет — для своей кнопки и папки.
struct AppearanceSection: View {
    @Binding var config: WidgetConfig

    static let symbols = [
        "star.fill", "bolt.fill", "heart.fill", "flame.fill", "sparkles", "terminal.fill", "globe", "folder.fill",
        "doc.fill", "house.fill", "gearshape.fill", "music.note", "playpause.fill", "moon.fill", "sun.max.fill", "lock.fill",
        "bell.fill", "envelope.fill", "message.fill", "camera.fill", "mic.fill", "network", "wifi", "cup.and.saucer.fill",
        "gamecontroller.fill", "hammer.fill", "paperplane.fill", "cart.fill", "book.fill", "trash.fill",
    ]

    var body: some View {
        Section("Внешний вид") {
            TextField("Название", text: text(\.title), prompt: Text("Моя кнопка"))
            Toggle("Показывать название на кнопке", isOn: flag(\.showTitle))

            VStack(alignment: .leading, spacing: 8) {
                Text("Иконка")
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 10), alignment: .leading, spacing: 6) {
                    ForEach(Self.symbols, id: \.self) { symbol in
                        let selected = config.symbol == symbol
                        Button {
                            config.symbol = symbol
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 13))
                                .frame(width: 30, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(selected ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.06))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(symbol)
                    }
                }
                TextField("Своя иконка", text: text(\.symbol), prompt: Text("имя SF Symbol или эмодзи, например 🚀"))
            }
            .padding(.vertical, 2)

            HStack {
                Text("Цвет")
                Spacer()
                ForEach(ButtonColors.names, id: \.self) { name in
                    let selected = (config.color ?? "gray") == name
                    Circle()
                        .fill(Color(nsColor: ButtonColors.nsColor(name) ?? NSColor(white: 0.4, alpha: 1)))
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(.white, lineWidth: selected ? 2 : 0))
                        .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: selected ? 1 : 0).padding(-2))
                        .onTapGesture { config.color = name == "gray" ? nil : name }
                        .help(name)
                }
            }
        }

    }

    private func text(_ keyPath: WritableKeyPath<WidgetConfig, String?>) -> Binding<String> {
        Binding(get: { config[keyPath: keyPath] ?? "" }, set: { config[keyPath: keyPath] = $0 })
    }

    private func flag(_ keyPath: WritableKeyPath<WidgetConfig, Bool?>) -> Binding<Bool> {
        Binding(get: { config[keyPath: keyPath] ?? false }, set: { config[keyPath: keyPath] = $0 ? true : nil })
    }
}

import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// «Показывать только в приложениях»: кнопка видна, только когда впереди одно из выбранных приложений.
struct AppFilterSection: View {
    @Binding var config: WidgetConfig

    private var apps: [String] { config.apps ?? [] }

    var body: some View {
        Section {
            if apps.isEmpty {
                Text("Во всех приложениях").foregroundStyle(.secondary)
            }
            ForEach(apps, id: \.self) { bundleID in
                HStack(spacing: 10) {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22)
                    }
                    Text(Self.name(of: bundleID))
                    Spacer()
                    Button {
                        config.apps = apps.filter { $0 != bundleID }.nilIfEmpty
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)
                }
            }
            HStack {
                Button("Добавить приложение…", action: chooseApp)
                if !apps.contains(MacActions.vscodeBundleID),
                   NSWorkspace.shared.urlForApplication(withBundleIdentifier: MacActions.vscodeBundleID) != nil {
                    Button("Только VS Code") { config.apps = [MacActions.vscodeBundleID] }
                }
            }
        } header: {
            Text("Показывать только в приложениях")
        } footer: {
            FooterText("Переключился в выбранное приложение — кнопка появилась на Touch Bar, ушёл — исчезла.")
        }
    }

    static func name(of bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Добавить"
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier, !apps.contains(bundleID) else { return }
        config.apps = apps + [bundleID]
    }
}

extension Array {
    var nilIfEmpty: [Element]? { isEmpty ? nil : self }
}

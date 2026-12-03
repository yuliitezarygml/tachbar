// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "TachBar",
    platforms: [.macOS(.v13)],
    targets: [
        // Обёртка над приватным API Touch Bar (DFRFoundation + скрытые методы NSTouchBar)
        .target(
            name: "TouchBarPrivate",
            path: "Sources/TouchBarPrivate",
            linkerSettings: [.linkedFramework("AppKit")]
        ),
        // Само приложение
        .executableTarget(
            name: "TachBar",
            dependencies: ["TouchBarPrivate"],
            path: "Sources/TachBar"
        ),
    ]
)

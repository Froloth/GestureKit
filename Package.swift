// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "GestureKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "GestureCore", targets: ["GestureCore"]),
        .library(name: "SimBridge", targets: ["SimBridge"]),
        .library(name: "SimulatorEngine", targets: ["SimulatorEngine"]),
        .library(name: "PhysicalDeviceKit", targets: ["PhysicalDeviceKit"]),
        .library(name: "WebInspectorKit", targets: ["WebInspectorKit"]),
        .library(name: "SimulatorCoordination", targets: ["SimulatorCoordination"]),
        .library(name: "SimulatorTurbo", targets: ["SimulatorTurbo"]),
        .library(name: "GestureAutomationServer", targets: ["GestureAutomationServer"]),
        .library(name: "GestureKit", targets: ["GestureKit"]),
        .executable(name: "gesturectl", targets: ["gesturectl"]),
    ],
    targets: [
        .target(
            name: "SimBridge",
            path: "Sources/SimBridge",
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedFramework("AppKit"),
                .linkedFramework("IOSurface"),
            ]
        ),
        .target(
            name: "GestureCore",
            path: "Sources/GestureCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "PhysicalDeviceKit",
            dependencies: ["GestureCore"],
            path: "Sources/PhysicalDeviceKit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "WebInspectorKit",
            dependencies: ["GestureCore"],
            path: "Sources/WebInspectorKit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "SimulatorEngine",
            dependencies: ["GestureCore", "SimBridge"],
            path: "Sources/SimulatorEngine",
            resources: [.copy("Resources/SimHelper")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "SimulatorCoordination",
            dependencies: ["GestureCore", "SimBridge", "SimulatorEngine"],
            path: "Sources/SimulatorCoordination",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "SimulatorTurbo",
            dependencies: ["GestureCore", "SimBridge", "SimulatorEngine", "SimulatorCoordination"],
            path: "Sources/SimulatorTurbo",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "GestureAutomationServer",
            dependencies: [
                "GestureCore",
                "SimBridge",
                "SimulatorEngine",
                "SimulatorCoordination",
                "SimulatorTurbo",
                "PhysicalDeviceKit",
                "WebInspectorKit",
            ],
            path: "Sources/GestureAutomationServer",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "GestureKit",
            dependencies: [
                "GestureCore",
                "SimBridge",
                "SimulatorEngine",
                "PhysicalDeviceKit",
                "WebInspectorKit",
                "SimulatorCoordination",
                "SimulatorTurbo",
                "GestureAutomationServer",
            ],
            path: "Sources/GestureKit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "gesturectl",
            dependencies: ["GestureKit", "SimBridge"],
            path: "Sources/gesturectl",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "GestureKitTests",
            dependencies: [
                "GestureCore",
                "SimBridge",
                "SimulatorEngine",
                "PhysicalDeviceKit",
                "WebInspectorKit",
                "SimulatorCoordination",
                "SimulatorTurbo",
                "GestureAutomationServer",
                "GestureKit",
            ],
            path: "Tests/GestureKitTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)

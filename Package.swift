// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TouchControls",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "TouchControlsCore",
            targets: ["TouchControlsCore"]
        ),
        .executable(
            name: "TouchControls",
            targets: ["TouchControls"]
        )
    ],
    targets: [
        .target(
            name: "TouchControlsCore",
            path: "Sources/TouchControlsCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .executableTarget(
            name: "TouchControls",
            dependencies: ["TouchControlsCore"],
            path: "Sources/TouchControls"
        ),
        .testTarget(
            name: "TouchControlsTests",
            dependencies: ["TouchControlsCore"],
            path: "Tests/TouchControlsTests"
        )
    ]
)

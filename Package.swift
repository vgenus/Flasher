// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Flasher40Hz",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Flasher40Hz", targets: ["Flasher40Hz"])
    ],
    targets: [
        .target(
            name: "Flasher40HzCore",
            path: "Sources/Flasher40HzCore"
        ),
        .executableTarget(
            name: "Flasher40Hz",
            dependencies: ["Flasher40HzCore"],
            path: "Sources/Flasher40Hz",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Metal"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("Carbon"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "Flasher40HzTests",
            dependencies: ["Flasher40HzCore"],
            path: "Tests/Flasher40HzTests"
        )
    ]
)

// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "STOPit",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "STOPit", targets: ["StopItApp"]),
        .library(name: "StopItCore", targets: ["StopItCore"]),
    ],
    targets: [
        .target(
            name: "StopItCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "StopItApp",
            dependencies: ["StopItCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "StopItCoreTests",
            dependencies: ["StopItCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)

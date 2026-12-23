// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "ColorfulX",
    platforms: [
        .iOS(.v15),
        .macOS(.v12),
        .macCatalyst(.v15),
        .tvOS(.v15),
        .visionOS(.v1),
    ],
    products: [
        .library(name: "ColorfulX", targets: ["ColorfulX"]),
    ],
    dependencies: [
        .package(url: "https://github.com/Lakr233/SpringInterpolation.git", from: "3.0.2"),
        .package(url: "https://github.com/Lakr233/DisplayLink.git", from: "3.0.2"),
    ],
    targets: [
        .target(
            name: "ColorfulX",
            dependencies: [
                "SpringInterpolation",
                "DisplayLink",
            ],
            resources: [
                .process("MetalProgram.metal"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ],
        ),
        .testTarget(
            name: "ColorfulXTests",
            dependencies: [
                "ColorfulX",
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ],
        ),
    ],
)

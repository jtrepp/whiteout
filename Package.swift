// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Whiteout",
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v15)],
    products: [
        .library(name: "SkiTrackerKit", targets: ["SkiTrackerKit"]),
    ],
    targets: [
        .target(
            name: "SkiTrackerKit",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "SkiTrackerKitTests",
            dependencies: ["SkiTrackerKit"],
            resources: [
                .process("Fixtures"),
            ]
        ),
    ],
    swiftLanguageModes: [.v5]
)

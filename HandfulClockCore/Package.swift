// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "HandfulClockCore",
    platforms: [.iOS(.v17), .macOS(.v14), .watchOS(.v10)],
    products: [
        .library(name: "HandfulClockCore", targets: ["HandfulClockCore"]),
    ],
    targets: [
        .target(name: "HandfulClockCore"),
        .testTarget(name: "HandfulClockCoreTests", dependencies: ["HandfulClockCore"]),
    ]
)

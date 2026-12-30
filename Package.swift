// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "KeyboardStatistics",
    platforms: [.macOS(.v14)],
    products: [.library(name: "StatsCore", targets: ["StatsCore"])],
    targets: [
        .target(name: "StatsCore"),
        .executableTarget(name: "KeyboardStatistics", dependencies: ["StatsCore"]),
        .executableTarget(name: "StatsCoreChecks", dependencies: ["StatsCore"]),
    ]
)

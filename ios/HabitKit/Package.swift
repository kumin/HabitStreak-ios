// swift-tools-version: 6.0
import PackageDescription

// API client and screen state for the HabitStreak app. Foundation + Observation only,
// so it builds and tests with `swift test` even without Xcode (see scripts/test-ios.sh).
let package = Package(
    name: "HabitKit",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "HabitKit", targets: ["HabitKit"]),
    ],
    targets: [
        .target(name: "HabitKit"),
        .testTarget(name: "HabitKitTests", dependencies: ["HabitKit"]),
    ]
)

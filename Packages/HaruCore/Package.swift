// swift-tools-version: 6.0
// Foundation-only core of Haru: models, day keys, reminder plans and the pure math behind the screens.
// Nothing here may import SwiftUI, UIKit or HealthKit; `swift test` runs it in seconds, even on Linux.
import PackageDescription

let package = Package(
    name: "HaruCore",
    platforms: [.iOS(.v17), .macOS(.v14), .watchOS(.v10)],
    products: [.library(name: "HaruCore", targets: ["HaruCore"])],
    targets: [
        .target(name: "HaruCore"),
        .testTarget(name: "HaruCoreTests", dependencies: ["HaruCore"]),
    ]
)

// swift-tools-version:6.0
import PackageDescription

// The projection and calibration math, with no Apple frameworks, so `swift test` runs anywhere
// Swift does.
let package = Package(
    name: "DomeCore",
    products: [.library(name: "DomeCore", targets: ["DomeCore"])],
    targets: [
        .target(name: "DomeCore"),
        .testTarget(name: "DomeCoreTests", dependencies: ["DomeCore"]),
    ]
)

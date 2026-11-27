// swift-tools-version: 5.9
// Logic package for the Eventi app. Pure Swift (Foundation only):
// it must build and test on Linux with `swift test`.
import PackageDescription

let package = Package(
    name: "EventiCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "EventiCore", targets: ["EventiCore"])
    ],
    targets: [
        .target(name: "EventiCore", path: "Sources/EventiCore"),
        .testTarget(name: "EventiCoreTests", dependencies: ["EventiCore"], path: "Tests/EventiCoreTests")
    ]
)

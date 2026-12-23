// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "StepAway",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "StepAway"),
        .testTarget(name: "StepAwayTests", dependencies: ["StepAway"]),
    ],
    swiftLanguageModes: [.v5]
)

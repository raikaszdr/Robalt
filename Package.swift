// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Robalt",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "RobaltCore", targets: ["RobaltCore"]),
        .executable(name: "RobaltApp", targets: ["RobaltApp"]),
    ],
    targets: [
        .target(name: "RobaltCore"),
        .executableTarget(name: "RobaltApp", dependencies: ["RobaltCore"], resources: [.copy("Resources/Fonts")]),
        .executableTarget(name: "RobaltTests", dependencies: ["RobaltCore"], path: "Tests/RobaltTests"),
    ]
)

// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GymF1reCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymF1reCore", targets: ["GymF1reCore"])],
    targets: [
        .target(
            name: "GymF1reCore",
            path: "Sources/Core",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(name: "GymF1reCoreTests", dependencies: ["GymF1reCore"], path: "Tests")
    ]
)

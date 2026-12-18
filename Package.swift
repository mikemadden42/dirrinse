// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "dirrinse",
    platforms: [.macOS(.v12)],
    products: [
        .executable(name: "dr", targets: ["dirrinse"]),
    ],
    targets: [
        // The logic lives in a library so the tests can call it directly
        .target(name: "DirrinsePOSIX"),
        .target(name: "DirrinseCore", dependencies: ["DirrinsePOSIX"]),
        .executableTarget(name: "dirrinse", dependencies: ["DirrinseCore"]),
        .testTarget(name: "DirrinseCoreTests", dependencies: ["DirrinseCore"]),
    ]
)

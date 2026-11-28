// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "DPTCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "DPTCore", targets: ["DPTCore"]),
        .executable(name: "DPTCoreChecks", targets: ["DPTCoreChecks"])
    ],
    targets: [
        .target(name: "DPTCore"),
        .executableTarget(name: "DPTCoreChecks", dependencies: ["DPTCore"])
    ]
)

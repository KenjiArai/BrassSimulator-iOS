// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BrassCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "BrassCore", targets: ["BrassCore"])],
    targets: [
        .target(name: "BrassCore", path: "Domain"),
        .testTarget(name: "BrassCoreTests", dependencies: ["BrassCore"], path: "Tests"),
    ]
)

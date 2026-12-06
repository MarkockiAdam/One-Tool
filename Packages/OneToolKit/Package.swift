// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OneToolKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "OneToolKit", targets: ["OneToolKit"]),
    ],
    targets: [
        .target(name: "OneToolKit"),
        .testTarget(name: "OneToolKitTests", dependencies: ["OneToolKit"]),
    ]
)

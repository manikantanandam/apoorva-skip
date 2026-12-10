// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "ApoorvaAdminCore",
    // The admin console only ships on macOS. iOS is declared so `scripts/build.sh` and CI, which build every
    // library on an iOS simulator, can resolve the dependencies (all require iOS 17).
    platforms: [
        .iOS(.v17), .macOS(.v14)
    ],
    products: [
        .library(
            name: "ApoorvaAdminCore",
            targets: ["ApoorvaAdminCore"]
        )
    ],
    dependencies: [
        .package(path: "../ApoorvaModels"),
        .package(path: "../ApoorvaServices"),
        .package(path: "../ApoorvaEnvironment"),
        .package(url: "https://github.com/manikantanandam/ManiLogger.git", exact: "1.2.1")
    ],
    targets: [
        .target(
            name: "ApoorvaAdminCore",
            dependencies: [
                .product(name: "ApoorvaModels", package: "ApoorvaModels"),
                .product(name: "ApoorvaServices", package: "ApoorvaServices"),
                .product(name: "ApoorvaEnvironment", package: "ApoorvaEnvironment"),
                .product(name: "ManiLogger", package: "ManiLogger")
            ]
        ),
        .testTarget(
            name: "ApoorvaAdminCoreTests",
            dependencies: ["ApoorvaAdminCore"]
        )
    ],
    swiftLanguageModes: [.v6]
)

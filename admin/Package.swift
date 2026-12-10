// swift-tools-version: 6.2

import PackageDescription

// The macOS admin console (docs/decisions/admin-app.md). Open this folder (or `Package.swift`) in Xcode and
// run the `ApoorvaAdmin` scheme on "My Mac". It is deliberately separate from `app/`: no Skip plugin, no Android.
let package = Package(
    name: "ApoorvaAdmin",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ApoorvaAdmin", targets: ["ApoorvaAdmin"])
    ],
    dependencies: [
        .package(path: "../libraries/ApoorvaModels"),
        .package(path: "../libraries/ApoorvaServices"),
        .package(path: "../libraries/ApoorvaAdminCore"),
        .package(url: "https://github.com/manikantanandam/ManiLogger.git", exact: "1.2.1"),
        .package(url: "https://github.com/firebase/firebase-ios-sdk.git", exact: "12.19.2")
    ],
    targets: [
        .executableTarget(
            name: "ApoorvaAdmin",
            dependencies: [
                .product(name: "ApoorvaModels", package: "ApoorvaModels"),
                .product(name: "ApoorvaServices", package: "ApoorvaServices"),
                .product(name: "ApoorvaAdminCore", package: "ApoorvaAdminCore"),
                .product(name: "ManiLogger", package: "ManiLogger"),
                .product(name: "FirebaseCore", package: "firebase-ios-sdk"),
                .product(name: "FirebaseAuth", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFirestore", package: "firebase-ios-sdk")
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)

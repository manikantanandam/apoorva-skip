// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "ApoorvaFeatureFlags",
    platforms: [
        .iOS(.v17), .macOS(.v14)
    ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "ApoorvaFeatureFlags",
            targets: ["ApoorvaFeatureFlags"]
        )
    ],
    dependencies: [
        .package(path: "../ApoorvaModels"),
        .package(url: "https://github.com/manikantanandam/ManiLogger.git", exact: "1.2.1"),
        .package(url: "https://source.skip.tools/skip-firebase.git", "0.21.0"..<"2.0.0"),
        // Tests only: the app target reaches Firebase through skip-firebase (which re-exports it on Apple platforms).
        .package(url: "https://github.com/firebase/firebase-ios-sdk.git", exact: "12.19.2"),
        // For the Developer Settings "Feature flags" screen (FlagOverridesView/ViewModel).
        .package(url: "https://github.com/manikantanandam/ManiSwiftUIComponents.git", exact: "1.3.0"),
        .package(url: "https://github.com/skiptools/skip.git", from: "1.9.13"),
        .package(url: "https://github.com/skiptools/skip-fuse-ui.git", from: "1.0.0"),
        // Newer skip-ui releases fail to type-check ScrollPhase.swift on CI; keep in step with app/Package.resolved.
        .package(url: "https://github.com/skiptools/skip-ui.git", exact: "1.66.3")
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "ApoorvaFeatureFlags",
            dependencies: [
                // Only for `AppVersion` (version-gate comparison) — the flag catalogue and sync layer
                // otherwise need nothing else from ApoorvaModels.
                .product(name: "ApoorvaModels", package: "ApoorvaModels"),
                .product(name: "ManiLogger", package: "ManiLogger"),
                .product(name: "SkipFirebaseCore", package: "skip-firebase"),
                .product(name: "SkipFirebaseRemoteConfig", package: "skip-firebase"),
                .product(name: "ManiSwiftUIComponents", package: "ManiSwiftUIComponents"),
                // Unconditional (like the app target): skipstone resolves the Kotlin side's dependencies on the
                // host, so an Android-only condition leaves the generated bridge code without `skip.bridge`.
                .product(name: "SkipFuseUI", package: "skip-fuse-ui")
            ],
            // skipstone generates the SkipUIBridging conformance custom views need to render on Android;
            // without it they render as EmptyView (see docs/decisions/android-readiness.md).
            plugins: [.plugin(name: "skipstone", package: "skip")]
        ),
        .testTarget(
            name: "ApoorvaFeatureFlagsTests",
            dependencies: [
                "ApoorvaFeatureFlags",
                .product(name: "FirebaseCore", package: "firebase-ios-sdk")
            ]
        )

    ],
    swiftLanguageModes: [.v6]
)

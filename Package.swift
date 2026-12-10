// swift-tools-version: 6.2

import Foundation
import PackageDescription

/// PoolKit comes from its repository, at any 0.5 release from 0.5.2, the first that asks a setup whether its model is installed. POOL_KIT_PATH names a checkout to build against instead,
/// for work on PoolKit and this package together.
let poolKitPath = Context.environment["POOL_KIT_PATH"]
let poolKit: Package.Dependency = poolKitPath.map { .package(path: $0) }
    ?? .package(url: "https://github.com/ram-company/pool-kit", .upToNextMinor(from: "0.5.2"))
/// A path package is named for its folder.
let poolKitPackage = poolKitPath.map { URL(fileURLWithPath: $0).lastPathComponent.lowercased() } ?? "pool-kit"

let strict: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "PoolKitFaces",
    platforms: [.iOS(.v18), .macOS(.v15), .visionOS(.v2)],
    products: [
        .library(name: "PoolKitFaces", targets: ["PoolKitFaces"]),
        // The program `pool` runs when its settings file names it (`faceModels`).
        .executable(name: "pool-faces-desertant", targets: ["pool-faces-desertant"]),
    ],
    dependencies: [
        poolKit,
        .package(url: "https://github.com/Desert-Ant-Labs/desert-ant-core", from: "6.0.0"),
    ],
    targets: [
        .target(
            name: "PoolKitFaces",
            dependencies: [
                .product(name: "PoolKit", package: poolKitPackage),
                .product(name: "Face", package: "desert-ant-core"),
            ],
            swiftSettings: strict),
        .executableTarget(
            name: "pool-faces-desertant",
            dependencies: [
                "PoolKitFaces",
                .product(name: "PoolKit", package: poolKitPackage),
                .product(name: "Face", package: "desert-ant-core"),
            ],
            swiftSettings: strict),
        .testTarget(
            name: "PoolKitFacesTests",
            dependencies: [
                "PoolKitFaces",
                "pool-faces-desertant",
                .product(name: "PoolKit", package: poolKitPackage),
                .product(name: "PoolFaceGrouping", package: poolKitPackage),
                .product(name: "PoolFacesTesting", package: poolKitPackage),
                .product(name: "PoolSourcesTesting", package: poolKitPackage),
                .product(name: "PoolPeopleTesting", package: poolKitPackage),
                .product(name: "PoolIndexTesting", package: poolKitPackage),
                .product(name: "PoolModelsTesting", package: poolKitPackage),
                .product(name: "PoolPlacesTesting", package: poolKitPackage),
                .product(name: "PoolCategoriesTesting", package: poolKitPackage),
                .product(name: "PoolDownloadsTesting", package: poolKitPackage),
                .product(name: "Face", package: "desert-ant-core"),
            ],
            swiftSettings: strict),
    ]
)

// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Redchurn",
    platforms: [
        .iOS(.v15),
        .macOS(.v12)
    ],
    products: [
        .library(
            name: "Redchurn",
            targets: ["Redchurn"]
        ),
        // StoreKit variant: applies retention offers natively via StoreKit 2
        // (Promotional Offers, downgrades, manage-subscription) for apps that
        // do not use RevenueCat. Depends on the core `Redchurn` target.
        .library(
            name: "RedchurnStoreKit",
            targets: ["RedchurnStoreKit"]
        )
    ],
    targets: [
        .target(
            name: "Redchurn",
            path: "Sources/Redchurn"
        ),
        .target(
            name: "RedchurnStoreKit",
            dependencies: ["Redchurn"],
            path: "Sources/RedchurnStoreKit"
        ),
        .testTarget(
            name: "RedchurnTests",
            dependencies: ["Redchurn"],
            path: "Tests/RedchurnTests"
        ),
        .testTarget(
            name: "RedchurnStoreKitTests",
            dependencies: ["RedchurnStoreKit"],
            path: "Tests/RedchurnStoreKitTests"
        )
    ]
)

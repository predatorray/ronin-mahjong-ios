// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MahjongEngine",
    platforms: [.iOS(.v17), .macCatalyst(.v17), .macOS(.v14)],
    products: [
        .library(name: "MahjongEngine", targets: ["MahjongEngine"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/predatorray/swift-mental-poker-toolkit",
            revision: "4b23db37b3e4ee8136162c224de150b6eaca37f2"),
        .package(
            url: "https://github.com/predatorray/swift-dandelion-mesh",
            revision: "b7c85ae0e123a5ba9db087b26fdc8bcd3ca8ba12"),
        // CryptoKit for the tests on Linux
        .package(url: "https://github.com/apple/swift-crypto", "3.0.0"..<"5.0.0"),
    ],
    targets: [
        .target(
            name: "MahjongEngine",
            dependencies: [
                .product(name: "MentalPokerToolkit", package: "swift-mental-poker-toolkit"),
                .product(name: "DandelionMesh", package: "swift-dandelion-mesh"),
                .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux])),
            ]),
        .testTarget(name: "MahjongEngineTests", dependencies: ["MahjongEngine"]),
    ]
)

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
            url: "https://github.com/predatorray/swift-dandelion-mesh",
            revision: "b7c85ae0e123a5ba9db087b26fdc8bcd3ca8ba12"),
        .package(url: "https://github.com/attaswift/BigInt.git", from: "6.0.0"),
        // CryptoKit for the tests on Linux
        .package(url: "https://github.com/apple/swift-crypto", "3.0.0"..<"5.0.0"),
    ],
    targets: [
        .target(
            name: "MahjongEngine",
            dependencies: [
                "BigInt",
                .product(name: "DandelionMesh", package: "swift-dandelion-mesh"),
                .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux])),
            ]),
        .testTarget(name: "MahjongEngineTests", dependencies: ["MahjongEngine"]),
    ]
)

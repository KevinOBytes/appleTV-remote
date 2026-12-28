// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AppleTVRemote",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "AppleTVCore", targets: ["AppleTVCore"]),
        .library(name: "AppleTVRemoteUI", targets: ["AppleTVRemoteUI"]),
        .executable(name: "AppleTVRemoteApp", targets: ["AppleTVRemoteApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/adam-fowler/swift-srp.git", from: "2.4.1"),
        .package(url: "https://github.com/apple/swift-protobuf.git", from: "1.28.0"),
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts.git", from: "1.10.0")
    ],
    targets: [
        .target(
            name: "AppleTVCore",
            dependencies: [
                .product(name: "SRP", package: "swift-srp"),
                .product(name: "SwiftProtobuf", package: "swift-protobuf")
            ],
            path: "src/AppleTVCore",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "AppleTVRemoteUI",
            dependencies: [
                "AppleTVCore",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")
            ],
            path: "src/AppleTVRemoteUI",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .executableTarget(
            name: "AppleTVRemoteApp",
            dependencies: [
                "AppleTVCore",
                "AppleTVRemoteUI"
            ],
            path: "src/AppleTVRemoteApp",
            exclude: ["Resources"],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "AppleTVCoreTests",
            dependencies: [
                "AppleTVCore",
                .product(name: "SRP", package: "swift-srp")
            ],
            path: "src/AppleTVCoreTests",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "AppleTVRemoteUITests",
            dependencies: [
                "AppleTVCore",
                "AppleTVRemoteUI"
            ],
            path: "src/AppleTVRemoteUITests",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        )
    ]
)

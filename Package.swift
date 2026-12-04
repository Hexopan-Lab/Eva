// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Eva",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "Eva", targets: ["EvaApp"]),
        .executable(name: "evactl", targets: ["evactl"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/containerization.git", .upToNextMinor(from: "0.48.0")),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.6.0"),
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.80.0"),
        .package(url: "https://github.com/swift-server/async-http-client.git", from: "1.20.1"),
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
        // 1.11.x: later releases add Metal shaders, which need full Xcode to build.
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", .upToNextMinor(from: "1.11.2")),
    ],
    targets: [
        // Conversations, storage, keys, the local model catalog and the streaming model clients. No UI.
        .target(
            name: "EvaCore",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        // Eva's computer: an isolated Linux VM on Apple's Containerization framework.
        .target(
            name: "EvaRuntime",
            dependencies: [
                "EvaCore",
                .product(name: "Containerization", package: "containerization"),
                .product(name: "ContainerizationOCI", package: "containerization"),
                .product(name: "ContainerizationExtras", package: "containerization"),
                .product(name: "ContainerizationOS", package: "containerization"),
                .product(name: "ContainerizationEXT4", package: "containerization"),
                .product(name: "Logging", package: "swift-log"),
            ]
        ),
        // The two links between the Mac and Eva's computer: the model bridge the VM calls,
        // and the client the app uses to talk to Eva inside it.
        .target(
            name: "EvaBridge",
            dependencies: [
                "EvaCore",
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "NIOHTTP1", package: "swift-nio"),
                .product(name: "NIOFoundationCompat", package: "swift-nio"),
                .product(name: "AsyncHTTPClient", package: "async-http-client"),
            ]
        ),
        // The macOS app.
        .executableTarget(
            name: "EvaApp",
            dependencies: [
                "EvaCore",
                "EvaRuntime",
                "EvaBridge",
                // The developer-mode terminal into Eva's computer.
                .product(name: "SwiftTerm", package: "SwiftTerm"),
            ]
        ),
        // Developer CLI that drives Eva's computer without the app.
        .executableTarget(name: "evactl", dependencies: ["EvaCore", "EvaRuntime", "EvaBridge"]),
        .testTarget(name: "EvaCoreTests", dependencies: ["EvaCore", "EvaBridge"]),
    ]
)

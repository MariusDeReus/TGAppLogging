// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "TGAppLogging",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "TGAppLogging", targets: ["TGAppLogging"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-log.git", from: "1.11.0")
    ],
    targets: [
        .target(
            name: "TGAppLogging",
            dependencies: [.product(name: "Logging", package: "swift-log")]
        ),
        // Measures the cost of logging for the calling thread: `swift run -c release TGAppLoggingBenchmark`
        .executableTarget(
            name: "TGAppLoggingBenchmark",
            dependencies: ["TGAppLogging"]
        ),
        .testTarget(
            name: "TGAppLoggingTests",
            dependencies: ["TGAppLogging"]
        )
    ]
)

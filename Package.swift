// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "UsageDashboard",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "UsageDashboard", targets: ["UsageDashboard"])
    ],
    targets: [
        .executableTarget(
            name: "UsageDashboard",
            path: "Sources/UsageDashboard"
        )
    ]
)

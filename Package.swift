// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Totp",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "totp", targets: ["Totp"])
    ],
    targets: [
        .target(
            name: "TotpCore",
            path: "Sources/TotpCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "Totp",
            dependencies: ["TotpCore"],
            path: "Sources/Totp",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "TotpCoreTests",
            dependencies: ["TotpCore"],
            path: "Tests/TotpCoreTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)

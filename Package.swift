// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "pendoli",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "pendoli", targets: ["Pendoli"]),
    ],
    targets: [
        .executableTarget(
            name: "Pendoli",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "PendoliTests",
            dependencies: ["Pendoli"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)

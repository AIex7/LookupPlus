// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SpaceLookUp",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "SpaceLookUp", targets: ["SpaceLookUp"])
    ],
    targets: [
        .executableTarget(
            name: "SpaceLookUp",
            path: "Sources/SpaceLookUp"
        ),
        .testTarget(
            name: "SpaceLookUpTests",
            dependencies: ["SpaceLookUp"],
            path: "Tests/SpaceLookUpTests"
        )
    ]
)

// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Somebody",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "somebody", resources: [.copy("../../Assets")]),
        .testTarget(name: "SomebodyTests", dependencies: ["somebody"]),
    ],
    swiftLanguageModes: [.v6]
)

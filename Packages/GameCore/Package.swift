// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "GameCore",
  platforms: [
    .macOS(.v13),
    .iOS(.v26),
  ],
  products: [
    .library(name: "GameCore", targets: ["GameCore"])
  ],
  targets: [
    .target(
      name: "GameCore",
      swiftSettings: [
        .treatAllWarnings(as: .error)
      ]
    ),
    .testTarget(
      name: "GameCoreTests",
      dependencies: ["GameCore"],
      swiftSettings: [
        .treatAllWarnings(as: .error)
      ]
    ),
  ]
)

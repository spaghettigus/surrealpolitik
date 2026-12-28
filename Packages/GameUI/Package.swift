// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "GameUI",
  platforms: [
    .iOS(.v26)
  ],
  products: [
    .library(name: "GameUI", targets: ["GameUI"])
  ],
  dependencies: [
    .package(path: "../GameCore")
  ],
  targets: [
    .target(
      name: "GameUI",
      dependencies: ["GameCore"],
      resources: [
        .process("Resources")
      ],
      swiftSettings: [
        .defaultIsolation(MainActor.self),
        .treatAllWarnings(as: .error),
      ]
    ),
    .testTarget(
      name: "GameUITests",
      dependencies: ["GameUI", "GameCore"],
      swiftSettings: [
        .defaultIsolation(MainActor.self),
        .treatAllWarnings(as: .error),
      ]
    ),
  ]
)

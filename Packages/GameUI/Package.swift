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
    .package(path: "../GameCore"),
    .package(path: "../GameClient"),
    .package(url: "https://github.com/rive-app/rive-ios", from: "6.32.1"),
  ],
  targets: [
    .target(
      name: "GameUI",
      dependencies: [
        "GameCore",
        "GameClient",
        .product(name: "RiveRuntime", package: "rive-ios"),
      ],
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
      dependencies: ["GameUI", "GameCore", "GameClient"],
      swiftSettings: [
        .defaultIsolation(MainActor.self),
        .treatAllWarnings(as: .error),
      ]
    ),
  ]
)

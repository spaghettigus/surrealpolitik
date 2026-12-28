// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "GameClient",
  platforms: [
    .iOS(.v26),
    .macOS(.v15),
  ],
  products: [
    .library(name: "GameClient", targets: ["GameClient"])
  ],
  dependencies: [
    .package(path: "../GameCore"),
    .package(path: "../GameWire"),
  ],
  targets: [
    .target(
      name: "GameClient",
      dependencies: [
        .product(name: "GameCore", package: "GameCore"),
        .product(name: "GameWire", package: "GameWire"),
      ],
      swiftSettings: [
        .treatAllWarnings(as: .error)
      ]
    ),
    .testTarget(
      name: "GameClientTests",
      dependencies: [
        "GameClient",
        .product(name: "GameCore", package: "GameCore"),
        .product(name: "GameWire", package: "GameWire"),
      ],
      swiftSettings: [
        .treatAllWarnings(as: .error)
      ]
    ),
  ]
)

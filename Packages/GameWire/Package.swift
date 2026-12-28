// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "GameWire",
  platforms: [
    .macOS(.v13),
    .iOS(.v26),
  ],
  products: [
    .library(name: "GameWire", targets: ["GameWire"])
  ],
  dependencies: [
    .package(path: "../GameCore")
  ],
  targets: [
    .target(
      name: "GameWire",
      dependencies: [
        .product(name: "GameCore", package: "GameCore")
      ],
      swiftSettings: [
        .treatAllWarnings(as: .error)
      ]
    ),
    .testTarget(
      name: "GameWireTests",
      dependencies: [
        "GameWire",
        .product(name: "GameCore", package: "GameCore"),
      ],
      swiftSettings: [
        .treatAllWarnings(as: .error)
      ]
    ),
  ]
)

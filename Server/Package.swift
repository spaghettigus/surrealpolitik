// swift-tools-version: 6.2
import PackageDescription

let warnings: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
  name: "Server",
  platforms: [
    .macOS(.v15)
  ],
  dependencies: [
    .package(path: "../Packages/GameCore"),
    .package(path: "../Packages/GameWire"),
    // Minor-pinned: a plain `from:` could reach the Vapor 5 and PostgresNIO 1.34 betas.
    .package(url: "https://github.com/vapor/vapor.git", .upToNextMinor(from: "4.122.4")),
    .package(url: "https://github.com/vapor/fluent.git", from: "4.13.0"),
    .package(url: "https://github.com/vapor/fluent-postgres-driver.git", from: "2.14.1"),
    .package(url: "https://github.com/vapor/postgres-nio.git", .upToNextMinor(from: "1.33.3")),
    .package(url: "https://github.com/vapor/jwt.git", .upToNextMinor(from: "5.2.0")),
  ],
  targets: [
    .target(
      name: "App",
      dependencies: [
        .product(name: "GameCore", package: "GameCore"),
        .product(name: "GameWire", package: "GameWire"),
        .product(name: "Vapor", package: "vapor"),
        .product(name: "Fluent", package: "fluent"),
        .product(name: "FluentPostgresDriver", package: "fluent-postgres-driver"),
        .product(name: "PostgresNIO", package: "postgres-nio"),
        .product(name: "JWT", package: "jwt"),
      ],
      swiftSettings: warnings
    ),
    .executableTarget(
      name: "Run",
      dependencies: [
        "App",
        .product(name: "Vapor", package: "vapor"),
      ],
      swiftSettings: warnings
    ),
    .testTarget(
      name: "AppTests",
      dependencies: [
        "App",
        .product(name: "GameCore", package: "GameCore"),
        .product(name: "GameWire", package: "GameWire"),
        .product(name: "VaporTesting", package: "vapor"),
        .product(name: "JWT", package: "jwt"),
      ],
      swiftSettings: warnings
    ),
  ]
)

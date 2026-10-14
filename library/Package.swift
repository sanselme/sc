// swift-tools-version: 6.4

import PackageDescription

let settings: [SwiftSetting] = [
  .strictMemorySafety(),
  .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
  name: "swift-configuration-demo",
  platforms: [.macOS(.v15), .iOS(.v18)],
  products: [
    .library(name: "Command", targets: ["Command"])
  ],
  dependencies: [
    .package(url: "https://github.com/apple/swift-argument-parser", from: "1.6.1"),
    .package(
      url: "https://github.com/apple/swift-configuration",
      from: "1.2.2",
      traits: [.defaults, "Logging", "YAML"],
    ),
    .package(url: "https://github.com/apple/swift-log", from: "1.6.3"),
    .package(url: "https://github.com/apple/swift-system", from: "1.5.0"),
  ],
  targets: [
    .executableTarget(
      name: "sc",
      dependencies: [
        .target(name: "Command")
      ],
      path: "Sources/Demo",
      swiftSettings: settings,
    ),
    .target(
      name: "Command",
      dependencies: [
        .product(name: "ArgumentParser", package: "swift-argument-parser"),
        .product(name: "Configuration", package: "swift-configuration"),
        .product(name: "Logging", package: "swift-log"),
        .product(name: "SystemPackage", package: "swift-system"),
      ],
      swiftSettings: settings,
    ),
    .testTarget(
      name: "DemoTests",
      dependencies: [
        .target(name: "Command")
      ],
      path: "Tests",
      swiftSettings: settings,
    ),
  ],
)

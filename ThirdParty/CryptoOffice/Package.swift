// swift-tools-version:5.3
// The swift-tools-version declares the minimum version of Swift required to
// build this package.

import PackageDescription

let package = Package(
  name: "CryptoOffice",
  platforms: [
    .macOS(.v10_15),
    .iOS(.v13),
    .tvOS(.v13),
    .watchOS(.v6),
  ],
  products: [
    // Products define the executables and libraries produced by a package,
    // and make them visible to other packages.
    .library(
      name: "CryptoOffice",
      targets: ["CryptoOffice"]
    ),
  ],
  dependencies: [
    .package(path: "../swift-crypto"),
    .package(path: "../CryptoSwift"),
    .package(path: "../XMLCoder"),
    .package(path: "../OLEKit"),
    .package(path: "../ZIPFoundation"),
  ],
  targets: [
    // Targets are the basic building blocks of a package. A target can define
    // a module or a test suite.
    // Targets can depend on other targets in this package, and on products in
    // packages which this package depends on.
    .target(name: "CryptoOffice", dependencies: [
      .product(name: "Crypto", package: "swift-crypto"),
      .product(name: "CryptoSwift", package: "CryptoSwift"),
      .product(name: "OLEKit", package: "OLEKit"),
      .product(name: "XMLCoder", package: "XMLCoder"),
    ]),
    .testTarget(name: "CryptoOfficeTests", dependencies: ["CryptoOffice", "ZIPFoundation"]),
  ]
)

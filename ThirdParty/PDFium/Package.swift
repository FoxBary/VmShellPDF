// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "PDFium",
    platforms: [
        .iOS(.v13),
        .macOS(.v10_15),
        .macCatalyst(.v13)
    ],
    products: [
        .library(
            name: "PDFium",
            targets: ["PDFium"]
        )
    ],
    targets: [
        .binaryTarget(
            name: "PDFium",
            path: "PDFium.xcframework"
        )
    ]
)

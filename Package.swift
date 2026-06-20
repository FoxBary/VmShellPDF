// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "VmShellPDF",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "VmShellPDF", targets: ["VmShellPDF"])
    ],
    targets: [
        .executableTarget(
            name: "VmShellPDF",
            path: "Sources/VmShellPDF",
            resources: [
                .copy("Resources")
            ]
        )
    ]
)

// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "SwiftPageIndex",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "SwiftPageIndex",
            targets: ["SwiftPageIndex"]
        ),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "SwiftPageIndex",
            dependencies: []
        ),
        .testTarget(
            name: "SwiftPageIndexTests",
            dependencies: ["SwiftPageIndex"]
        ),
    ]
)

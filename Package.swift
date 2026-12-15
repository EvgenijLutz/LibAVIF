// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription


let package = Package(
    name: "LibAVIF",
    platforms: [
        .macOS(.v12),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v9),
        .visionOS(.v1),
    ],
    products: [
        .library(name: "libavif", targets: ["libavif"]),
        .library(name: "libdav1d", targets: ["libdav1d"]),
        .library(name: "libyuv", targets: ["libyuv"]),
        .library(name: "libaom", targets: ["libaom"]),
        .library(name: "LibAVIFSwift", targets: ["LibAVIFSwift"]),
    ],
    targets: [
        .binaryTarget(name: "libavif", path: "Binaries/libavif.xcframework"),
        .binaryTarget(name: "libdav1d", path: "Binaries/libdav1d.xcframework"),
        .binaryTarget(name: "libyuv", path: "Binaries/libyuv.xcframework"),
        .binaryTarget(name: "libaom", path: "Binaries/libaom.xcframework"),
        .target(
            name: "LibAVIFSwift",
            dependencies: [
                .target(name: "libavif"),
                .target(name: "libdav1d"),
                .target(name: "libyuv"),
                .target(name: "libaom"),
            ],
            linkerSettings: [
                .linkedLibrary("c++")
            ]
        ),

    ],
    cLanguageStandard: .c17,
    cxxLanguageStandard: .cxx20
)

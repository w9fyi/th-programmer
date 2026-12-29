// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TH-Programmer",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .target(
            name: "mbelib",
            path: "Sources/mbelib",
            exclude: ["LICENSES", "README.md"],
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("."),
                .headerSearchPath("src/internal"),
                .headerSearchPath("pffft"),
                .define("MBE_STATIC"),
                .define("PFFFT_STATIC_DEFINE"),
                .define("PFFFT_SIMD_DISABLE"),
            ]
        ),
        .target(
            name: "ambe_encoder",
            dependencies: ["mbelib"],
            path: "Sources/ambe_encoder",
            exclude: ["LICENSE.mbelib"],
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("."),
                .headerSearchPath("../mbelib/include"),
            ]
        ),
        .executableTarget(
            name: "TH-Programmer",
            dependencies: ["mbelib", "ambe_encoder"],
            path: "Sources/TH-Programmer",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AudioToolbox"),
            ]
        ),
        .testTarget(
            name: "TH-ProgrammerTests",
            dependencies: [.target(name: "TH-Programmer")],
            path: "Tests/TH-ProgrammerTests"
        )
    ]
)

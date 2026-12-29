// swift-tools-version: 6.0

import PackageDescription

// Swift Build in Swift 6.4 can stamp the deployment target as the linked SDK,
// putting SwiftUI in compatibility mode. Pass the active SDK to Clang too.
// https://github.com/swiftlang/swift-driver/issues/2240
private var appLinkerSettings: [LinkerSetting] {
    #if compiler(>=6.4) && compiler(<6.5)
    if let sdk = Context.environment["SDKROOT"], sdk.hasPrefix("/"), sdk.hasSuffix(".sdk") {
        return [.unsafeFlags(["-Xclang-linker", "-isysroot", "-Xclang-linker", sdk])]
    }
    #endif
    return []
}

let package = Package(
    name: "aswas",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "AswasCore", targets: ["AswasCore"]),
        .executable(name: "aswas", targets: ["AswasApp"]),
        .executable(name: "AswasFinderPoC", targets: ["AswasFinderPoC"])
    ],
    targets: [
        .target(
            name: "AswasCore",
            resources: [
                .process("Resources")
            ]
        ),
        .target(
            name: "AswasFinderPoCCore"
        ),
        .executableTarget(
            name: "AswasApp",
            dependencies: ["AswasCore"],
            linkerSettings: appLinkerSettings
        ),
        .executableTarget(
            name: "AswasFinderPoC",
            dependencies: ["AswasCore", "AswasFinderPoCCore"],
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "AswasFinderPoCCoreTests",
            dependencies: ["AswasFinderPoCCore"]
        ),
        .testTarget(
            name: "AswasCoreTests",
            dependencies: ["AswasCore"]
        )
    ]
)

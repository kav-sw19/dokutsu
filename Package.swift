// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Dokutsu",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Dokutsu", targets: ["Dokutsu"]),
        .executable(name: "notchctl", targets: ["notchctl"]),
        // Loaded inside /usr/bin/perl to reach MediaRemote.
        .library(name: "NIMediaBridge", type: .dynamic, targets: ["NIMediaBridge"]),
    ],
    dependencies: [
        // Automatic updates (EdDSA-signed appcast; see scripts/release.sh).
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .executableTarget(
            name: "Dokutsu",
            dependencies: ["NotchCore", .product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/Dokutsu",
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("EventKit"),
                .linkedFramework("CoreMediaIO"),
                // Sparkle.framework ships in Contents/Frameworks.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        .executableTarget(name: "notchctl", dependencies: ["NotchCore"], path: "Sources/notchctl"),
        // Pure logic with no AppKit, so it can be unit tested.
        .target(name: "NotchCore", path: "Sources/NotchCore"),
        .testTarget(name: "NotchCoreTests", dependencies: ["NotchCore"], path: "Tests/NotchCoreTests"),
        .testTarget(name: "DokutsuTests", dependencies: ["Dokutsu"]),
        .target(
            name: "NIMediaBridge",
            path: "Sources/NIMediaBridge",
            linkerSettings: [.linkedFramework("Foundation")]
        ),
    ]
)

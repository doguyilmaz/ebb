// swift-tools-version: 6.0
import PackageDescription

// Only distribution bundles embed the updater. Keep development builds offline.
let updates = Context.environment["EBB_NATIVE_RELEASE"] == "1"
let desktopDependencies: [Target.Dependency] = ["EbbCore", "EbbRuntime"]

let package = Package(
    name: "Ebb",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "EbbCore", targets: ["EbbCore"]),
        .library(name: "EbbRuntime", targets: ["EbbRuntime"]),
        .executable(name: "EbbDesktop", targets: ["EbbDesktop"]),
        .executable(name: "EbbNativeSmoke", targets: ["EbbNativeSmoke"]),
        .executable(name: "EbbBenchmark", targets: ["EbbBenchmark"]),
    ],
    targets: (updates ? [
        .binaryTarget(
            name: "Sparkle",
            url: "https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/Sparkle-for-Swift-Package-Manager.zip",
            checksum: "f5328479d1cc4474e22ee872b4bba05f1db736490aedf9edfa50cf07f98a6c15"
        )
    ] : []) + [
        .target(name: "EbbCore"),
        .target(name: "EbbRuntime", dependencies: ["EbbCore", "CEbbProcess"]),
        .target(name: "CEbbProcess"),
        .executableTarget(
            name: "EbbDesktop",
            dependencies: desktopDependencies + (updates ? ["Sparkle"] : []),
            swiftSettings: updates ? [.define("EBB_UPDATES")] : []
        ),
        .executableTarget(name: "EbbNativeSmoke", dependencies: ["EbbCore", "EbbRuntime"]),
        .target(name: "CEbbFilesystem"),
        .executableTarget(name: "EbbBenchmark", dependencies: ["CEbbFilesystem", "EbbCore"]),
        .testTarget(name: "EbbDesktopTests", dependencies: ["EbbDesktop", "EbbCore", "EbbRuntime"]),
        .testTarget(name: "EbbCoreTests", dependencies: ["EbbCore"]),
        .testTarget(name: "EbbRuntimeTests", dependencies: ["EbbCore", "EbbRuntime"]),
    ]
)

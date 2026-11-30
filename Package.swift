// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Craftberry",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "CraftberryCore", targets: ["CraftberryCore"]),
        .library(name: "CraftberryPro", targets: ["CraftberryPro"]),
        .executable(name: "GenerationServer", targets: ["GenerationServer"])
    ],
    targets: [
        .systemLibrary(name: "CSQLite", path: "Sources/CSQLite"),
        .target(name: "CraftberryCore", dependencies: ["CSQLite"], path: "Craftberry/Core"),
        // The chat matcher lives with the device harness because MinecraftStepExecutor uses it;
        // this target exists so `swift test` can unit-test the rule on the Mac.
        .target(name: "MinecraftChatMatching", path: "CraftberryUITests/Support/ChatMatching"),
        // The step models and the per-screen override merge live with the device harness; this
        // target exists so `swift test` can unit-test the merge on the Mac.
        .target(name: "MinecraftDeviceCalibration", path: "CraftberryUITests/Support/DeviceCalibration"),
        .target(name: "CraftberryPro", path: "Craftberry/Pro"),
        .testTarget(
            name: "CraftberryTests",
            dependencies: ["CraftberryCore", "CSQLite", "MinecraftChatMatching", "MinecraftDeviceCalibration"],
            path: "CraftberryTests",
            resources: [.copy("Fixtures/GenerationV1.json"), .copy("Fixtures/AppAttest")]
        ),
        .testTarget(
            name: "CraftberryProTests",
            dependencies: ["CraftberryPro"],
            path: "CraftberryProTests"
        ),
        .executableTarget(
            name: "GenerationServer",
            dependencies: ["CraftberryCore"],
            path: "Tools/GenerationServer",
            resources: [
                .copy("Resources/Apple_App_Attestation_Root_CA.pem"),
                .copy("Resources/AppleRootCA-G3.cer")
            ]
        ),
        .executableTarget(name: "MinecraftFixture", dependencies: ["CraftberryCore"], path: "Tools/MinecraftFixture"),
        .executableTarget(name: "SchemaFixture", dependencies: ["CraftberryCore"], path: "Tools/SchemaFixture"),
        .executableTarget(name: "IconPreview", dependencies: ["CraftberryCore"], path: "Tools/IconPreview")
    ]
)

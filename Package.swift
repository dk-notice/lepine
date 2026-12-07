// swift-tools-version: 6.2
// Lepine: one package, four modules. Each may import only the modules listed before it
// (CLAUDE.md, "Architecture (fixed)").
import PackageDescription

let package = Package(
    name: "Lepine",
    platforms: [.macOS("27.0")],
    products: [
        .executable(name: "Lepine", targets: ["LepineApp"]),
    ],
    targets: [
        .target(name: "Movement"),
        .target(name: "Geometry", dependencies: ["Movement"]),
        // Renderer uses Geometry's Mesh type only; it knows nothing of watch parts.
        // The studio image lighting the scene is copied into the module's bundle as it is.
        .target(name: "Renderer", dependencies: ["Geometry"],
                resources: [.copy("Resources/studio_small_09_2k.hdr")]),
        .executableTarget(name: "LepineApp", dependencies: ["Movement", "Geometry", "Renderer"]),
        .testTarget(name: "MovementTests", dependencies: ["Movement"]),
        .testTarget(name: "GeometryTests", dependencies: ["Geometry", "Movement"]),
        .testTarget(name: "RendererTests", dependencies: ["Renderer", "Geometry", "Movement"]),
        // Reference images of the whole scene, as the app builds it. The stored PNGs are read
        // from References/ by path, not bundled.
        .testTarget(name: "AppTests", dependencies: ["LepineApp", "Movement", "Renderer"],
                    exclude: ["References"]),
    ],
    swiftLanguageModes: [.v6]
)

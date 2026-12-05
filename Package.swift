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
        .target(name: "Renderer"),
        .executableTarget(name: "LepineApp", dependencies: ["Movement", "Geometry", "Renderer"]),
        .testTarget(name: "MovementTests", dependencies: ["Movement"]),
        .testTarget(name: "GeometryTests", dependencies: ["Geometry", "Movement"]),
        .testTarget(name: "RendererTests", dependencies: ["Renderer"]),
    ],
    swiftLanguageModes: [.v6]
)

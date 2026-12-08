import Metal
import Testing
import simd
@testable import Renderer

/// The structs Swift fills in for the shaders, and the constants both sides hold, must agree
/// field for field (step 12-1): each shader file's `layoutOf…` kernel (`LayoutCheck.h`) writes
/// the shader's sizes, offsets and constants, compared here with Swift's. A field added, moved or
/// resized on one side only fails here instead of quietly spoiling the picture.
@Suite struct LayoutCheckTests {
    /// A struct as the kernels write it: its stride, then each field's offset in the listed order.
    private static func layout<T>(_ type: T.Type, _ fields: PartialKeyPath<T>...) -> [UInt32] {
        [UInt32(MemoryLayout<T>.stride)] + fields.map { UInt32(MemoryLayout<T>.offset(of: $0)!) }
    }

    /// Runs one `layoutOf…` kernel and returns the first `count` values it wrote.
    private static func written(by kernel: String, count: Int) throws -> [UInt32] {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let library = try device.makeDefaultLibrary(bundle: Bundle.module)
        let function = try #require(library.makeFunction(name: kernel), "no kernel \(kernel)")
        let pipeline = try device.makeComputePipelineState(function: function)
        // One extra slot, left at a marker, shows a kernel that writes more than the test expects.
        let buffer = try #require(device.makeBuffer(length: (count + 1) * 4, options: .storageModeShared))
        let values = buffer.contents().bindMemory(to: UInt32.self, capacity: count + 1)
        for i in 0...count { values[i] = 0xDEAD_BEEF }
        let queue = try #require(device.makeCommandQueue())
        let commands = try #require(queue.makeCommandBuffer())
        let encoder = try #require(commands.makeComputeCommandEncoder())
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(buffer, offset: 0, index: 0)
        encoder.dispatchThreads(MTLSize(width: 1, height: 1, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        #expect(values[count] == 0xDEAD_BEEF, "\(kernel) writes more values than the test lists")
        return (0..<count).map { values[$0] }
    }

    private static func check(_ kernel: String, _ expected: [UInt32]) throws {
        #expect(try written(by: kernel, count: expected.count) == expected)
    }

    @Test func accumulationStructsMatchSwift() throws {
        try Self.check("layoutOfAccumulation",
                       Self.layout(AccumulationUniforms.self, \.reset, \.maxFrames, \.depthTolerance,
                                   \.fillsBackground, \.sceneChanged, \.longFrames, \.settleFrames,
                                   \.background))
    }

    @Test func antialiasingStructsMatchSwift() throws {
        try Self.check("layoutOfAntialiasing",
                       Self.layout(StillSampleUniforms.self, \.first, \.weight, \.background)
                       + Self.layout(AntialiasingUniforms.self, \.reset, \.currentWeight, \.clipWidth, \.background))
    }

    /// And the shadow lights' count, which sizes the shaders' arrays (step 13b-1).
    @Test func shadowMapStructsMatchSwift() throws {
        try Self.check("layoutOfShadowMaps",
                       Self.layout(ShadowLight.self, \.toMap, \.direction, \.spread, \.texelsPerMM, \.depthPerMM)
                       + Self.layout(ShadowUniforms.self, \.lights, \.seed, \.bias, \.strength)
                       + [UInt32(ShadowLights.count)])
    }

    @Test func ambientOcclusionStructsMatchSwift() throws {
        try Self.check("layoutOfAmbientOcclusion",
                       Self.layout(OcclusionUniforms.self, \.inverseViewProjection, \.cameraPosition, \.forward, \.right, \.up,
                                   \.tanHalfFieldOfView, \.radius,
                                   \.largestPixelRadius))
    }

    @Test func environmentStructsMatchSwift() throws {
        try Self.check("layoutOfEnvironment",
                       Self.layout(PrefilterParameters.self, \.roughness, \.sampleCount, \.sourceTexelSolidAngle))
    }

    /// The vertex (as `GPUMesh` interleaves it: position, then normal), the studio-lit passes'
    /// structs, and the constants `MeshShading.h` copies from `Material`.
    @Test func surfaceStructsAndConstantsMatchSwift() throws {
        let vertex: [UInt32] = [UInt32(GPUMesh.vertexStride), 0, UInt32(GPUMesh.vertexStride / 2)]
        let steel = Material.steel
        let constants = [steel.x, steel.y, steel.z].map(\.bitPattern)
            + [Material.Finish.plain, .cotesDeGeneve, .perlage, .circularGraining(center: .zero)].map(\.gpuCode)
        try Self.check("layoutOfShaders",
                       vertex
                       + Self.layout(FrameUniforms.self, \.viewProjection, \.cameraPosition, \.environmentTurn,
                                     \.lightTurn, \.prefilteredLevels)
                       + Self.layout(DrawUniforms.self, \.model, \.baseColor, \.metallic, \.roughness, \.reflectance,
                                     \.anisotropy, \.finish, \.filmThickness, \.finishCenter, \.absorption,
                                     \.fluorescence)
                       + Self.layout(ToneUniforms.self, \.exposure, \.background, \.carriesBackground)
                       + Self.layout(DepthOfFieldUniforms.self, \.focusDistance, \.blurScale, \.largestRadius,
                                     \.sampleDensity, \.carriesBackground, \.background)
                       + Self.layout(MotionUniforms.self, \.viewProjection, \.previousViewProjection,
                                     \.previousModel, \.targetSize)
                       + constants)
    }

    @Test func rayTracingStructsAndMaskMatchSwift() throws {
        try Self.check("layoutOfRayTracing",
                       Self.layout(InstanceData.self, \.model, \.baseColor, \.metallic, \.roughness, \.reflectance,
                                   \.mesh, \.anisotropy, \.finish, \.filmThickness, \.finishCenter, \.absorption,
                                   \.fluorescence)
                       + Self.layout(MeshReference.self, \.vertices, \.indices)
                       + Self.layout(TraceUniforms.self, \.cameraPosition, \.environmentTurn, \.lightTurn, \.prefilteredLevels,
                                     \.firstSample, \.sampleCount, \.totalSamples, \.sequenceOffset,
                                     \.fillsBackground, \.writesStudioLight, \.tracesReflections, \.lampCount, \.lampPower,
                                     \.movingCount, \.background)
                       + Self.layout(SweptCylinder.self, \.base, \.radius, \.axis, \.start, \.end)
                       + [SceneAccelerationStructures.opaqueMask])
    }
}

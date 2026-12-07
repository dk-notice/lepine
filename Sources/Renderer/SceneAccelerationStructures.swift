import Metal
import simd

/// What hardware ray tracing searches: one acceleration structure per uploaded mesh (its
/// triangles, in its own frame), built once, and one per frame placing the meshes drawn in
/// that frame by their transforms (instances). Rebuilding the per-frame one is cheap: it holds
/// only a few hundred boxes.
final class SceneAccelerationStructures {
    private let device: MTLDevice
    /// By mesh index; nil until built.
    private var meshStructures: [MTLAccelerationStructure?] = []
    /// Each mesh's vertex and index buffers by GPU address, for the trace kernel to read a hit
    /// triangle's normals; rebuilt when meshes are added.
    private(set) var meshReferences: MTLBuffer?

    init(device: MTLDevice) {
        self.device = device
    }

    /// Builds the structures of meshes uploaded since the last call, waiting for the GPU.
    func buildMissing(for meshes: [GPUMesh], queue: MTLCommandQueue) throws {
        guard meshStructures.count < meshes.count else { return }
        let new = meshStructures.count..<meshes.count
        let descriptors = new.map { index -> MTLPrimitiveAccelerationStructureDescriptor in
            let mesh = meshes[index]
            let geometry = MTLAccelerationStructureTriangleGeometryDescriptor()
            geometry.vertexBuffer = mesh.vertices
            geometry.vertexStride = GPUMesh.vertexStride
            geometry.vertexFormat = .float3
            geometry.indexBuffer = mesh.indices
            geometry.indexType = .uint32
            geometry.triangleCount = mesh.indexCount / 3
            geometry.opaque = true
            let descriptor = MTLPrimitiveAccelerationStructureDescriptor()
            descriptor.geometryDescriptors = [geometry]
            return descriptor
        }
        guard let commandBuffer = queue.makeCommandBuffer(),
              let encoder = commandBuffer.makeAccelerationStructureCommandEncoder() else {
            throw RendererError.setupFailed("acceleration structure encoder")
        }
        encoder.label = "Mesh acceleration structures"
        // Each build gets its own stretch of one scratch buffer, so builds may overlap.
        let sizes = descriptors.map { device.accelerationStructureSizes(descriptor: $0) }
        let offsets = sizes.reduce(into: [0]) { $0.append($0.last! + Self.aligned($1.buildScratchBufferSize)) }
        guard let scratch = device.makeBuffer(length: max(offsets.last!, 1), options: .storageModePrivate) else {
            throw RendererError.setupFailed("acceleration structure scratch buffer")
        }
        for (i, descriptor) in descriptors.enumerated() {
            guard let structure = device.makeAccelerationStructure(size: sizes[i].accelerationStructureSize) else {
                throw RendererError.setupFailed("acceleration structure")
            }
            encoder.build(accelerationStructure: structure, descriptor: descriptor,
                          scratchBuffer: scratch, scratchBufferOffset: offsets[i])
            meshStructures.append(structure)
        }
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        if let error = commandBuffer.error {
            throw RendererError.gpuFailed(error.localizedDescription)
        }

        let references = meshes.map { MeshReference(vertices: $0.vertices.gpuAddress, indices: $0.indices.gpuAddress) }
        guard let buffer = device.makeBuffer(bytes: references,
                                             length: MemoryLayout<MeshReference>.stride * references.count) else {
            throw RendererError.setupFailed("mesh reference buffer")
        }
        meshReferences = buffer
    }

    /// Everything one frame's rays need besides the meshes themselves.
    struct Frame {
        let structure: MTLAccelerationStructure
        /// `InstanceData` per item, in the items' order: the kernel's `instance_id`.
        let instances: MTLBuffer
    }

    /// Encodes the build of a frame's instance structure from `items` (at least one) into
    /// `commandBuffer`.
    /// New buffers each frame, so nothing an earlier frame still reads is rewritten.
    func encodeFrame(_ items: [DrawItem], into commandBuffer: MTLCommandBuffer,
                     timing: PassTimestamps? = nil) throws -> Frame {
        precondition(!items.isEmpty, "a frame's acceleration structure needs at least one item")
        let count = items.count
        var descriptors = [MTLAccelerationStructureInstanceDescriptor](
            repeating: MTLAccelerationStructureInstanceDescriptor(), count: count)
        var instances = [InstanceData](repeating: InstanceData(), count: count)
        for (i, item) in items.enumerated() {
            let m = item.transform
            descriptors[i].transformationMatrix = MTLPackedFloat4x3(columns: (
                MTLPackedFloat3Make(m.columns.0.x, m.columns.0.y, m.columns.0.z),
                MTLPackedFloat3Make(m.columns.1.x, m.columns.1.y, m.columns.1.z),
                MTLPackedFloat3Make(m.columns.2.x, m.columns.2.y, m.columns.2.z),
                MTLPackedFloat3Make(m.columns.3.x, m.columns.3.y, m.columns.3.z)))
            descriptors[i].options = .opaque
            // Shadow rays skip clear parts (`opaqueParts` in RayTracing.metal); others see both.
            descriptors[i].mask = item.material.absorption == .zero ? Self.opaqueMask : Self.clearMask
            descriptors[i].accelerationStructureIndex = UInt32(item.mesh.index)
            instances[i] = InstanceData(model: m, material: item.material, mesh: UInt32(item.mesh.index))
        }

        guard let descriptorBuffer = device.makeBuffer(
                  bytes: descriptors, length: MemoryLayout<MTLAccelerationStructureInstanceDescriptor>.stride * count),
              let instanceBuffer = device.makeBuffer(bytes: instances, length: MemoryLayout<InstanceData>.stride * count)
        else { throw RendererError.setupFailed("instance buffers") }
        let descriptor = MTLInstanceAccelerationStructureDescriptor()
        descriptor.instancedAccelerationStructures = meshStructures.compactMap { $0 }
        descriptor.instanceCount = count
        descriptor.instanceDescriptorBuffer = descriptorBuffer
        descriptor.instanceDescriptorType = .default
        let sizes = device.accelerationStructureSizes(descriptor: descriptor)
        guard let structure = device.makeAccelerationStructure(size: sizes.accelerationStructureSize),
              let scratch = device.makeBuffer(length: max(sizes.buildScratchBufferSize, 1), options: .storageModePrivate),
              let encoder = commandBuffer.makeAccelerationStructureCommandEncoder(.instances, timing: timing) else {
            throw RendererError.setupFailed("instance acceleration structure")
        }
        encoder.build(accelerationStructure: structure, descriptor: descriptor, scratchBuffer: scratch,
                      scratchBufferOffset: 0)
        encoder.endEncoding()
        return Frame(structure: structure, instances: instanceBuffer)
    }

    /// The meshes' structures, which the kernel reaches through the frame's and so must be made
    /// resident by hand.
    var builtStructures: [MTLAccelerationStructure] { meshStructures.compactMap { $0 } }

    /// Instance masks: bit 0 opaque parts, bit 1 clear ones (step 7c-3).
    static let opaqueMask: UInt32 = 1
    static let clearMask: UInt32 = 2

    private static func aligned(_ size: Int) -> Int { (size + 255) & ~255 }
}

/// Twins of the structs in RayTracing.metal; field order and types must match.
struct InstanceData {
    var model = matrix_identity_float4x4
    var baseColor: SIMD3<Float> = .zero
    var metallic: Float = 0
    var roughness: Float = 0
    var reflectance: Float = 0
    var mesh: UInt32 = 0
    var anisotropy: Float = 0
    var finish: UInt32 = 0
    var filmThickness: Float = 0
    var finishCenter: SIMD2<Float> = .zero
    var absorption: SIMD3<Float> = .zero
    var fluorescence: Float = 0

    init() {}

    init(model: simd_float4x4, material: Material, mesh: UInt32) {
        self.model = model
        baseColor = material.baseColor
        metallic = material.metallic
        roughness = material.roughness
        reflectance = material.reflectance
        self.mesh = mesh
        anisotropy = material.anisotropy
        finish = material.finish.gpuCode
        filmThickness = material.filmThickness
        finishCenter = material.finish.center
        absorption = material.absorption
        fluorescence = material.fluorescence
    }
}

struct MeshReference {
    var vertices: UInt64
    var indices: UInt64
}

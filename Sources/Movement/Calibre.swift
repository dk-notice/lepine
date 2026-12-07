import simd

/// One movement design the app can show, such as the ETA 6497: everything the app draws and the
/// tests check, as data, with the shared rules that move it (`GearTrain`, `LeverEscapement`).
/// Calibres differ in their numbers, not in code. The 6497's: `Calibre.eta6497`.
///
/// Where everything sits is a tree of frames (`Placement`): each arbor's frame turns with it,
/// fixed parts sit in the root (the main plate's frame), and the hairspring and the dial have
/// frames of their own.
public struct Calibre: Sendable {
    /// As a watchmaker would name it: "ETA 6497".
    public let name: String
    /// Every arbor: the geared ones (`train`), the pallet arbor and the balance staff.
    public let arbors: [Arbor]
    public let train: GearTrain
    public let escapement: LeverEscapement
    public let hairspring: HairspringLayout
    /// Every moving part, each on one of `arbors`.
    public let parts: [TrainPart]
    /// Everything fixed, the main plate first (`Frame`).
    public let frameParts: [FramePart]
    /// Parents before their children; the first is the root, where `frameParts` sit.
    public let placements: [Placement]
    /// The frame the hairspring's shapes are given in: on the balance's axis, not turning (its
    /// shape, not its angle, follows the balance: `HairspringLayout`).
    public let hairspringFrame: String
    /// The frame the dial is given in: its center at the origin, 12 o'clock along +Y.
    public let dialFrame: String
    /// How far 12 o'clock is turned from the plate's +Y, counterclockwise seen from the back: 0
    /// for the 6497, whose crown is at 12. The dial's frame and the hands
    /// (`Hand.part(in:dialAngle:)`) must both be turned by it; the calibre checks they are.
    public let dialAngle: Double
    /// The small-seconds subdial's center as seen from the dial (`Dial`: u to the right, v up
    /// towards 12), round the seconds hand's arbor.
    public let subdialCenter: SIMD2<Double>

    private let placementIndex: [String: Int]
    private let arborFrames: [Arbor: Int]

    public init(name: String, arbors: [Arbor], train: GearTrain, escapement: LeverEscapement,
                hairspring: HairspringLayout, parts: [TrainPart], frameParts: [FramePart],
                placements: [Placement], hairspringFrame: String, dialFrame: String, dialAngle: Double,
                subdialCenter: SIMD2<Double>) {
        self.name = name
        self.arbors = arbors
        self.train = train
        self.escapement = escapement
        self.hairspring = hairspring
        self.parts = parts
        self.frameParts = frameParts
        self.placements = placements
        self.hairspringFrame = hairspringFrame
        self.dialFrame = dialFrame
        self.dialAngle = dialAngle
        self.subdialCenter = subdialCenter

        var index: [String: Int] = [:], arborFrames: [Arbor: Int] = [:]
        for (i, p) in placements.enumerated() {
            precondition(index[p.name] == nil, "\(name): two frames named \(p.name)")
            precondition((p.parent == nil) == (i == 0), "\(name): only the first frame is the root")
            if let parent = p.parent {
                precondition(index[parent] != nil, "\(name): \(p.name)'s parent \(parent) must come before it")
            }
            index[p.name] = i
            if case .with(let arbor) = p.turning {
                precondition(arborFrames[arbor] == nil, "\(name): two frames turn with \(arbor)")
                arborFrames[arbor] = i
            }
        }
        placementIndex = index
        self.arborFrames = arborFrames
        for p in [hairspringFrame, dialFrame] { precondition(index[p] != nil, "\(name): no frame named \(p)") }
        for arbor in arbors {
            guard let i = arborFrames[arbor] else { preconditionFailure("\(name): \(arbor) has no frame") }
            let origin = placements[i].origin
            precondition(SIMD2(origin.x, origin.y) == axis(of: arbor) && origin.z == 0,
                         "\(name): \(arbor)'s frame must sit on its axis")
        }
        for arbor in arbors {
            precondition(train.arbors.contains(arbor) || arbor == escapement.fork.arbor || arbor == escapement.balance.arbor,
                         "\(name): \(arbor) is neither geared nor the fork or the balance")
        }
        for part in parts {
            precondition(arbors.contains(part.arbor), "\(name): \(part.name) is on no arbor of it")
            if case .hand = part.shape {
                precondition(part.mountingAngle == .pi / 2 + dialAngle - train.phase(of: part.arbor),
                             "\(name): \(part.name) must be mounted for the dial's angle (Hand.part(in:dialAngle:))")
            }
        }
        for part in frameParts where part.metal == .ruby {
            precondition(part.turning != nil || part.slabs.count == 1,
                         "\(name): \(part.name) is clear ruby stacked from slabs; turn it (FramePart.Turning), "
                         + "or its tracing meets faces inside it")
        }
        let spring = placements[index[hairspringFrame]!], balance = placements[arborFrames[escapement.balance.arbor]!]
        precondition(spring.turning == .fixed && spring.parent == balance.parent && spring.origin == balance.origin
                     && spring.orientation.vector == balance.orientation.vector,
                     "\(name): the hairspring's frame must sit where the balance's does, in the same parent")
        precondition(hairspring.amplitude == escapement.balanceAmplitude,
                     "\(name): the hairspring's shapes must span the balance's swing")
        let dial = placements[index[dialFrame]!]
        precondition(dial.turning == .fixed
                     && dial.orientation.vector == simd_quatd(angle: dialAngle, axis: [0, 0, 1]).vector,
                     "\(name): the dial's frame must be turned by the dial's angle")
    }

    /// The pairs of gears in mesh, in order of power flow.
    public var meshings: [Meshing] { train.meshings }

    /// Where the arbor's axis crosses its parent frame's XY plane: the main plate's for every
    /// arbor of the 6497.
    public func axis(of arbor: Arbor) -> SIMD2<Double> {
        Self.axis(of: arbor, train: train, escapement: escapement)
    }

    /// Also for putting a calibre's frame parts together before the calibre itself exists
    /// (`ETA6497.axis(of:)`).
    static func axis(of arbor: Arbor, train: GearTrain, escapement: LeverEscapement) -> SIMD2<Double> {
        switch arbor {
        case escapement.fork.arbor: escapement.fork.pivot
        case escapement.balance.arbor: escapement.balance.axis
        default: train.axis(of: arbor)
        }
    }

    // MARK: - Pose

    /// Every arbor's angle at one moment. During a beat, finding where the escape wheel stands
    /// takes a search against the stones (`LeverEscapement`); a pose does it once for all the
    /// parts.
    public struct Pose: Sendable {
        /// `LeverEscapement.trainBeats(at:)`
        public var trainBeats: Double
        public var forkAngle: Double
        /// `LeverEscapement.balanceAngle(at:)`: the swing from rest, which also picks the
        /// hairspring's shape (`HairspringLayout.shapeIndex(for:)`).
        public var balanceAngle: Double
        let angles: [Arbor: Double]

        /// Through the gear train, the fork's rocking or the balance's swing (from its rest
        /// angle).
        public func angle(of arbor: Arbor) -> Double {
            guard let angle = angles[arbor] else { preconditionFailure("\(arbor) is not in this calibre") }
            return angle
        }
    }

    public func pose(at time: WatchTime) -> Pose {
        let beats = escapement.trainBeats(at: time)
        let fork = escapement.forkAngle(at: time)
        let balance = escapement.balanceAngle(at: time)
        var angles: [Arbor: Double] = [:]
        for arbor in arbors {
            switch arbor {
            case escapement.fork.arbor: angles[arbor] = fork
            case escapement.balance.arbor: angles[arbor] = escapement.balance.restAngle + balance
            default: angles[arbor] = train.angle(of: arbor, beats: beats)
            }
        }
        return Pose(trainBeats: beats, forkAngle: fork, balanceAngle: balance, angles: angles)
    }

    // MARK: - Placing parts

    public func placement(named name: String) -> Placement {
        guard let i = placementIndex[name] else { preconditionFailure("\(self.name): no frame named \(name)") }
        return placements[i]
    }

    /// The frame that turns with `arbor`.
    public func placement(of arbor: Arbor) -> Placement {
        guard let i = arborFrames[arbor] else { preconditionFailure("\(name): \(arbor) has no frame") }
        return placements[i]
    }

    /// Where the frame named `name` is in the root's frame at `pose`, with `offset` added along
    /// its own axes: a point p in the frame is at transform × p.
    public func transform(of name: String, in pose: Pose, offset: SIMD3<Double> = .zero) -> simd_double4x4 {
        transform(of: placement(named: name), in: pose, turnedFurther: 0, offset: offset)
    }

    /// Where a part's own frame (`TrainPart`: its arbor's axis along Z, its faces at ±half its
    /// thickness) is in the root's frame at `pose`.
    public func transform(of part: TrainPart, in pose: Pose) -> simd_double4x4 {
        transform(of: placement(of: part.arbor), in: pose, turnedFurther: part.mountingAngle,
                  offset: [0, 0, (part.bottom + part.top) / 2])
    }

    private func transform(of p: Placement, in pose: Pose, turnedFurther extra: Double,
                           offset: SIMD3<Double>) -> simd_double4x4 {
        var angle = extra
        if case .with(let arbor) = p.turning { angle = pose.angle(of: arbor) + extra }
        let local = p.transform(turnedBy: angle, offset: offset)
        guard let parent = p.parent else { return local }
        return transform(of: placement(named: parent), in: pose, turnedFurther: 0, offset: .zero) * local
    }
}

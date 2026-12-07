import Foundation

/// The main plate: the round base (brass, drawn rhodium-plated) every other part is mounted on. The bridges sit on its
/// back face (z 0); the motion works and the dial are on its dial side. Its back face is cut
/// down in **sinks**, pockets the wheels turn in, and its dial side has **recesses** for the
/// motion works; each arbor passes through a hole where its jewel is set (`Jewels`).
///
/// **How it's built.** A stack of slabs (`FramePart`), one between each pair of heights where a
/// sink's floor or a recess's ceiling lies. Each slab is the plate's disc less the through holes,
/// the sinks whose floor is at or below the slab's bottom, and the recesses whose ceiling is at
/// or above its top.
///
/// **Sources.** Diameter: ETA's CT 6497-2 (Ø 36.60 mm). Thickness, the sinks' floors and radii,
/// the recesses and the hole radii: measured from the GrabCAD model (part 50 of its VRML export)
/// on height maps sampled every 0.1 mm, then drawn as circles and slots round the arbors' axes
/// rather than traced. Sinks the model gives several depths for are drawn at their deepest, which
/// only removes material. Where a radius had to be widened so a part of this model clears it, the
/// comment says so.
public enum MainPlate {
    /// ETA: Ø 36.60 mm. The model's plate measures 36.4 mm across its faces and 37.2 mm over a
    /// lip round the edge, which isn't drawn.
    public static let radius = 18.3
    /// Dial side and back face (measured).
    public static let bottom = -2.25, top = 0.0

    /// A pocket in the back face: `region` is cut down to `floor`.
    struct Sink {
        var region: FlatRegion
        var floor: Double
    }

    /// A pocket in the dial side: `region` is cut up to `ceiling`.
    struct Recess {
        var region: FlatRegion
        var ceiling: Double
    }

    static func axis(_ arbor: Arbor) -> SIMD2<Double> { Watch.axis(of: arbor) }

    /// Holes right through, at each arbor the plate holds (radii measured: 0.6 mm for the train's
    /// jewels, 0.5 for the pallet arbor's, 1.22 for the balance's shock setting, 1.0 round the
    /// center arbor). The minute wheel turns on a stud and needs none. The **barrel window** lets
    /// the barrel's teeth reach the center pinion: where the barrel's sink overlaps a circle of
    /// 4.6 mm round the center (measured).
    static let holes: [FlatRegion] = [
        .disc(axis(.barrel), 0.62),
        .disc(axis(.center), 1.0),
        .disc(axis(.third), 0.6),
        .disc(axis(.fourth), 0.6),
        .disc(axis(.escape), 0.6),
        .disc(axis(.palletFork), 0.5),
        .disc(axis(.balance), 1.22),
        .intersection([.disc(axis(.barrel), 8.17), .disc(axis(.center), 4.6)]),
    ]

    /// The fork's pocket: round its arbor for the arms and stones (which reach 3.1 mm), and a slot
    /// along the lever, which swings ±6.9° round 49.2°, out past the balance's axis. Drawn from
    /// this fork's parts, not measured: the model's pocket is shaped to its own fork. The pallet
    /// bridge's underside is cut away over it too (`Bridges.palletBridge`).
    static let forkPocket: FlatRegion = {
        let pivot = axis(.palletFork)
        let lever = (PalletFork.exitLockedAngle + PalletFork.entryLockedAngle) / 2
        return .union([
            .disc(pivot, 3.35),
            .slot(from: pivot, to: pivot + 4.0 * SIMD2(cos(lever), sin(lever)), radius: 1.35),
        ])
    }()

    static let sinks: [Sink] = [
        // Barrel: a shelf for its teeth (8.12 mm), a deep pocket for its drum (7.35 mm).
        Sink(region: .disc(axis(.barrel), 9.17), floor: -0.5),
        Sink(region: .disc(axis(.barrel), 8.17), floor: -1.65),
        // Center pinion (1.77 mm, down to −0.51).
        Sink(region: .disc(axis(.center), 2.4), floor: -0.67),
        // Third wheel (4.52 mm, down to −0.69). The model's pocket is irregular; a circle.
        Sink(region: .disc(axis(.third), 4.75), floor: -1.0),
        // Fourth wheel (4.42 mm, down to −0.15) and its pinion (0.73 mm, down to −1.45).
        Sink(region: .disc(axis(.fourth), 4.6), floor: -0.5),
        Sink(region: .disc(axis(.fourth), 1.0), floor: -1.65),
        // Escape wheel (its club teeth reach 3.25 mm, down to −1.35). The model's pocket is
        // shared with the fork's and irregular; a circle.
        Sink(region: .disc(axis(.escape), 3.4), floor: -1.65),
        Sink(region: forkPocket, floor: -1.65),
        // Balance: a shelf for its rim (6.67 mm, down to −0.3), a pocket for the pallet bridge,
        // and one for the rollers and impulse pin (1.42 mm, down to −1.5).
        Sink(region: .disc(axis(.balance), 7.42), floor: -0.5),
        Sink(region: .disc(axis(.balance), 6.08), floor: -1.0),
        Sink(region: .disc(axis(.balance), 1.85), floor: -1.65),
    ]

    static let recesses: [Recess] = [
        // Minute wheel (4.11 mm, up to −1.40). Radius measured.
        Recess(region: .disc(axis(.minuteWheel), 4.3), ceiling: -1.35),
        // Cannon pinion (1.52 mm, up to −1.41). The model's is 1.9 mm, up to −1.15.
        Recess(region: .disc(axis(.center), 1.9), ceiling: -1.35),
        // Hour wheel (4.36 mm, up to −1.90). The model's is 4.2 mm for its smaller wheel.
        Recess(region: .disc(axis(.hourWheel), 4.5), ceiling: -1.75),
    ]

    public static let part: FramePart = {
        let disc = FlatRegion.disc([0, 0], radius)
        let levels = Set([bottom, top] + sinks.map(\.floor) + recesses.map(\.ceiling)).sorted()
        let slabs = zip(levels, levels.dropFirst()).map { lower, upper in
            let cuts = holes + sinks.filter { $0.floor <= lower }.map(\.region)
                + recesses.filter { $0.ceiling >= upper }.map(\.region)
            return FramePart.Slab(.subtracting(disc, .union(cuts)), from: lower, to: upper)
        }
        return FramePart("main plate", slabs)
    }()
}

/// The ETA 6497-2, put together from its parts' numbers, which stay with the parts they describe
/// (`GoingTrain`, `MotionWorks`, `Escapement`, `PalletFork`, `Balance`, `Hairspring`, `Hand`,
/// `Frame`, `Dial`). Every arbor sits in the main plate's frame.
extension Calibre {
    public static let eta6497 = Calibre(
        name: "ETA 6497",
        arbors: ETA6497.arbors,
        train: ETA6497.train,
        escapement: ETA6497.escapement,
        hairspring: ETA6497.hairspring,
        parts: GoingTrain.parts + MotionWorks.parts + Hand.parts + PalletFork.parts + Balance.parts,
        frameParts: Frame.parts,
        placements: [Placement(ETA6497.plate, in: nil)]
            + ETA6497.arbors.map { Placement.arbor($0, in: ETA6497.plate, at: ETA6497.axis(of: $0)) }
            + [
                // Where the balance is, in the same frame, but not turning with it.
                Placement("hairspring", in: ETA6497.plate, at: SIMD3(Balance.axis.x, Balance.axis.y, 0)),
                Placement("dial", in: ETA6497.plate),
            ],
        hairspringFrame: "hairspring",
        dialFrame: "dial",
        dialAngle: 0,
        subdialCenter: Dial.subdialCenter)
}

/// The 6497's pieces that the shared rules are built from. Kept apart from `Calibre.eta6497` so
/// the parts' own numbers can use them (the escape wheel's mounting needs the train's phases,
/// the jewels need the axes) without waiting on the whole calibre.
enum ETA6497 {
    static let plate = "main plate"

    static let arbors: [Arbor] = [
        .barrel, .center, .third, .fourth, .escape, .minuteWheel, .hourWheel, .palletFork, .balance,
    ]

    static func axis(of arbor: Arbor) -> SIMD2<Double> {
        Calibre.axis(of: arbor, train: train, escapement: escapement)
    }

    static let train = GearTrain(
        meshings: GoingTrain.meshings + MotionWorks.meshings, axes: GoingTrain.axes,
        escape: .escape, escapeTeeth: GoingTrain.escapeWheel.toothCount, minuteArbor: .center)

    static let escapement = LeverEscapement(
        beatsPerSecond: GoingTrain.beatsPerSecond, liftAngle: Escapement.liftAngle, train: train,
        escapeArbor: .escape, escapeWheel: GoingTrain.escapeWheel,
        fork: .init(arbor: .palletFork, pivot: PalletFork.pivot, exitLockedAngle: PalletFork.exitLockedAngle,
                    entryLockedAngle: PalletFork.entryLockedAngle, entryStone: PalletFork.entryStone,
                    exitStone: PalletFork.exitStone),
        balance: .init(arbor: .balance, axis: Balance.axis, restAngle: Balance.restAngle,
                       impulsePinRadius: Balance.impulsePinRadius, amplitude: Escapement.balanceAmplitude),
        lockedToeAngle: Escapement.lockedToeAngle)

    static let hairspring = HairspringLayout(
        bottom: Hairspring.bottom, top: Hairspring.top, width: Hairspring.width,
        innerRadius: Hairspring.innerRadius, spiralEndRadius: Hairspring.spiralEndRadius,
        coilSpacing: Hairspring.coilSpacing, studRadius: Hairspring.studRadius, studAngle: Hairspring.studAngle,
        arcSpan: Hairspring.arcSpan, bendSpan: Hairspring.bendSpan, amplitude: Escapement.balanceAmplitude)
}

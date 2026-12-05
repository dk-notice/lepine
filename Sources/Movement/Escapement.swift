import Foundation

/// The ETA 6497-2's Swiss lever escapement: its numbers, and the shared rules that move it
/// (`LeverEscapement`, where the beat, the lift and the escape wheel's search against the stones
/// are explained) reached for the 6497 (`Calibre.eta6497.escapement`). The fork's and the
/// balance's own numbers: `PalletFork`, `Balance`.
public enum Escapement {
    /// Either side of center, a healthy swing for a wound mainspring (270–300° in the research
    /// brief, `reference/research/`).
    public static let balanceAmplitude = 280 * Double.pi / 180
    /// ETA CT 6497-2: 44°. The fork moves while the balance is within half of it of center.
    public static let liftAngle = 44 * Double.pi / 180

    /// Where, after beat 0, a toe stands as its heel rests on the exit stone's locking face:
    /// radians counterclockwise round the escape wheel's axis. Found by searching for that contact
    /// with the fork at its exit banking; `EscapementTests` checks it.
    static let lockedToeAngle = 22.1127 * Double.pi / 180

    // MARK: - The 6497's, through `LeverEscapement`

    /// One swing there and back per two beats: 3 Hz on the 6497-2.
    public static var balanceFrequency: Double { ETA6497.escapement.balanceFrequency }
    /// How long the balance takes to cross the lift angle, in seconds: 8.3 ms.
    public static var liftDuration: Double { ETA6497.escapement.liftDuration }

    public static func balanceAngle(at time: WatchTime) -> Double { ETA6497.escapement.balanceAngle(at: time) }

    public static func forkAngle(at time: WatchTime) -> Double { ETA6497.escapement.forkAngle(at: time) }

    public static func trainBeats(at time: WatchTime) -> Double { ETA6497.escapement.trainBeats(at: time) }

    static func banking(after beat: Double) -> Double { ETA6497.escapement.banking(after: beat) }

    /// The escape wheel turns half a tooth per beat: 12°.
    static var halfTooth: Double { ETA6497.escapement.halfTooth }

    /// Added to the escape arbor's angle to place the wheel's teeth (`LeverEscapement`).
    public static var wheelMounting: Double { ETA6497.escapement.wheelMounting }

    static func wheelAdvance(fromBeat beat: Double, forkAngle: Double) -> Double {
        ETA6497.escapement.wheelAdvance(fromBeat: beat, forkAngle: forkAngle)
    }
}

import Testing
@testable import LepineApp
import Movement
import Renderer

/// Which part gets which machined finish (step 7c-1), as a decorated 6497: perlage on the main
/// plate, Côtes de Genève on the bridges and cock, circular graining on the gilt wheels and the
/// winding works' wheels, and each finish only while it is switched on.
@Suite struct FinishAssignmentTests {
    let calibre = Calibre.eta6497

    func frameFinish(_ name: String, _ finishes: Finishes) throws -> Material.Finish {
        let part = try #require(calibre.frameParts.first { $0.name == name }, "\(name)")
        return MovementScene.material(of: part, in: calibre, finishes: finishes).finish
    }

    @Test func framePartsGetTheirFinishes() throws {
        #expect(try frameFinish("main plate", .all) == .perlage)
        for bridge in ["barrel bridge", "train-wheel bridge", "balance cock", "pallet bridge"] {
            #expect(try frameFinish(bridge, .all) == .cotesDeGeneve, "\(bridge)")
        }
        // Centered on each wheel's own axis, in the main plate's frame.
        let ratchet = try #require(calibre.frameParts.first { $0.name == "ratchet wheel" }?.wheelCenter)
        #expect(try frameFinish("ratchet wheel", .all) == .circularGraining(center: SIMD2<Float>(ratchet)))
        let crown = try #require(calibre.frameParts.first { $0.name == "crown wheel" }?.wheelCenter)
        #expect(try frameFinish("crown wheel", .all) == .circularGraining(center: SIMD2<Float>(crown)))
        // Screws, jewels and settings stay plain.
        for part in calibre.frameParts where part.metal != .brass && part.wheelCenter == nil {
            #expect(MovementScene.material(of: part, in: calibre, finishes: .all).finish == .plain, "\(part.name)")
        }
    }

    @Test func eachFinishCanBeSwitchedOffAlone() throws {
        #expect(try frameFinish("main plate", [.cotesDeGeneve, .circularGraining]) == .plain)
        #expect(try frameFinish("barrel bridge", [.perlage, .circularGraining]) == .plain)
        #expect(try frameFinish("ratchet wheel", [.cotesDeGeneve, .perlage]) == .plain)
        #expect(try frameFinish("barrel bridge", .cotesDeGeneve) == .cotesDeGeneve)
    }

    /// Switched off, a part's material is exactly what it was before finishes existed.
    @Test func noFinishesLeavesEveryMaterialPlain() {
        for part in calibre.frameParts {
            let m = MovementScene.material(of: part, in: calibre, finishes: [])
            #expect(m.finish == .plain && m.anisotropy == 0, "\(part.name)")
        }
        for part in calibre.parts {
            #expect(MovementScene.material(of: part, finishes: []) == MovementScene.material(of: part.metal, finishes: []), "\(part.name)")
        }
    }

    /// Blued steel (step 7c-2): every screw head, the hands and the hairspring under the oxide
    /// film with bluing on; with it off, the step 7a look: plain steel screws, light-blue hands.
    @Test func screwsHandsAndHairspringAreBlued() throws {
        let screws = calibre.frameParts.filter { part in Screws.all.contains { $0.name == part.name } }
        #expect(screws.count == 11)
        for part in screws {
            #expect(MovementScene.material(of: part, in: calibre, finishes: .all) == .bluedSteel(roughness: 0.15), "\(part.name)")
            #expect(MovementScene.material(of: part, in: calibre, finishes: []) == .metal(Material.steel, roughness: 0.15),
                    "\(part.name)")
        }
        let hands = calibre.parts.filter { if case .hand = $0.shape { true } else { false } }
        #expect(hands.count == 3)
        for part in hands {
            #expect(MovementScene.material(of: part, finishes: .bluing).filmThickness == Material.bluingFilmThickness)
            #expect(MovementScene.material(of: part, finishes: []) == MovementScene.unbluedHands)
        }
        // The hairspring is drawn from its metal.
        #expect(MovementScene.material(of: .bluedSteel, finishes: .bluing).filmThickness > 0)
        // Nothing else carries a film.
        let others = calibre.frameParts.filter { part in !screws.contains { $0.name == part.name } }
        for part in others {
            #expect(MovementScene.material(of: part, in: calibre, finishes: .all).filmThickness == 0, "\(part.name)")
        }
        for part in calibre.parts where !hands.contains(where: { $0.name == part.name }) {
            #expect(MovementScene.material(of: part, finishes: .all).filmThickness == 0, "\(part.name)")
        }
    }

    /// Graining on the toothed gilt wheels only: not on pinions, arbors, the balance or the hands.
    @Test func onlyGiltWheelsAreGrained() {
        for part in calibre.parts {
            let grained = MovementScene.material(of: part, finishes: .all).finish != .plain
            var toothed = false
            if case .toothed = part.shape { toothed = true }
            #expect(grained == (part.metal == .brass && toothed), "\(part.name)")
        }
    }
}

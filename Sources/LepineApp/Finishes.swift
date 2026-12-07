/// The machined finishes drawn (step 7c-1) and the bluing of steel parts (step 7c-2), each
/// switched on or off in Movement → Finishes and by `--render`'s `--finishes`; all on by default.
/// Which part gets which: `MovementScene.material`.
struct Finishes: OptionSet, Hashable, Sendable {
    let rawValue: Int

    init(rawValue: Int) { self.rawValue = rawValue }

    /// Stripes on the bridges and the balance cock.
    static let cotesDeGeneve = Finishes(rawValue: 1)
    /// Overlapping circles on the main plate.
    static let perlage = Finishes(rawValue: 2)
    /// Circles round the axis on the gilt wheels and the winding works' wheels.
    static let circularGraining = Finishes(rawValue: 4)
    /// The screws, hands and hairspring as blued steel, under an oxide film whose color shifts
    /// with the viewing angle; off, the step 7a look: polished steel screws, a plain light blue.
    static let bluing = Finishes(rawValue: 8)

    static let all: Finishes = [.cotesDeGeneve, .perlage, .circularGraining, .bluing]

    /// Their names for `--finishes`, in the order they are listed.
    static let names: [(name: String, finish: Finishes)] = [
        ("cotes", .cotesDeGeneve), ("perlage", .perlage), ("graining", .circularGraining), ("bluing", .bluing),
    ]

    /// `all`, `none`, or names joined by commas (`cotes,perlage`); nil for anything else.
    init?(argument: String) {
        switch argument {
        case "all": self = .all
        case "none": self = []
        default:
            var finishes: Finishes = []
            for name in argument.split(separator: ",", omittingEmptySubsequences: false) {
                guard let match = Self.names.first(where: { $0.name == name }) else { return nil }
                finishes.insert(match.finish)
            }
            self = finishes
        }
    }
}

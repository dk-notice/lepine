/// The turning axles of the going train, from the barrel (power) to the escape wheel. Each
/// carries a wheel and, except the barrel, a pinion.
public enum Arbor: CaseIterable, Sendable {
    case barrel, center, third, fourth, escape
}

/// The lens's aperture for depth of field (step 7d-2), chosen in Image → Depth of Field and by
/// `--render`'s `--depth-of-field`: off (everything sharp, the default, owner 2026-12-06) or an
/// f-number, focused on the point the camera turns round (`OrbitCamera.target`, the movement's
/// center until panned). A smaller f-number leaves less in focus: at f/8 from the default
/// distance about 2 to 3 mm of depth is sharp, the look of a macro photograph of a movement.
enum Aperture: String, CaseIterable, Sendable {
    case off
    case f16 = "f/16"
    case f8 = "f/8"
    case f4 = "f/4"

    /// Nil when off.
    var fNumber: Float? {
        switch self {
        case .off: nil
        case .f16: 16
        case .f8: 8
        case .f4: 4
        }
    }
}

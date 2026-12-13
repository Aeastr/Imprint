/// Raw values from one matched digitizer finger. Keep the original units in
/// the export. UIKit supplies the scale and location in screen points.
struct DigitizerReading: Codable, Equatable, Sendable {
    let major: Double
    let minor: Double
    let twist: Double
    let quality: Double
    let density: Double
    let irregularity: Double
    let accuracy: Double

    var usableAxes: Bool {
        major.isFinite && minor.isFinite && minor > 0 && minor <= major &&
        twist.isFinite && abs(twist) <= 360
    }
}

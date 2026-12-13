import Foundation

enum PressDetection: String, CaseIterable, Codable, Sendable {
    case smart, filtered, original
}

enum TestLabel: String, CaseIterable, Codable, Sendable {
    case none = "None"
    case tap = "Tap"
    case hold = "Light hold"
    case flat = "Flat landing"
    case peek = "Peek only"
    case gradual = "Gradual press"
    case quick = "Quick press"
    case roll = "Finger roll"
}

/// State for one continuous touch. Only real samples advance the detector.
struct PressFilter {
    static let movementLimit = 12.0

    private(set) var reference: Double?
    private var nextRadius = 0.0

    mutating func sample(radius: Double, tolerance: Double,
                         thresholds: Thresholds, previous: PressStage,
                         ignoredMovement: Bool, canPop: Bool) -> PressStage {
        guard radius > 0 else { return previous }
        guard let base = reference else {
            reference = radius
            return .rest
        }
        guard !ignoredMovement else { return .rest }
        let growth = 100 * (radius - base) / base
        let level = thresholds.stage(for: growth, previous: previous, canPop: canPop)
        // In Pop-only mode a deliberate increase is enough, without a second step.
        guard thresholds.peek != nil else { return level }

        if level == .rest { return .rest }
        if previous == .rest {
            nextRadius = radius + max(tolerance, radius * 0.05)
            return .peek
        }
        if previous == .pop {
            return level
        }

        // A single large jump can clear both lines. Pop needs a larger footprint.
        return level == .pop && radius >= nextRadius ? .pop : .peek
    }
}

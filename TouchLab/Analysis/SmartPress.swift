import Foundation

struct PressBlock: Codable, Sendable {
    enum Reason: String, Codable, Sendable {
        case multipleContacts, elongated, movement

        var description: String {
            switch self {
            case .multipleContacts: "Multiple contacts"
            case .elongated: "Long, narrow contact"
            case .movement: "Finger moved too far"
            }
        }
    }

    let reason: Reason
    let elapsed: TimeInterval
}

/// Use the same scale as Imprint Map. The ratio cancels the digitizer's units.
struct ContactShape {
    let major: Double
    let minor: Double
    let area: Double
    let aspect: Double
    let quality: Double
    let density: Double
    let twist: Double

    init?(radius: Double, reading: DigitizerReading?) {
        guard radius.isFinite, radius > 0, let reading, reading.usableAxes else { return nil }
        major = radius
        minor = radius * (reading.minor / reading.major)
        area = .pi * radius * minor
        aspect = radius / minor
        quality = reading.quality
        density = reading.density
        twist = reading.twist
    }

    var usable: Bool { area.isFinite && area > 0 && quality.isFinite && quality > 0 }
    var startsFlat: Bool { sqrt(area / .pi) >= 36 || aspect > 2.6 }

    /// A broad pad can land with only part of its footprint registered.
    /// A jump in both digitizer signals identifies the initial spread.
    func fillsIn(_ base: ContactShape) -> Bool {
        area > base.area && quality >= 2 * base.quality
            && base.density > 0 && density >= 1.5 * base.density
    }

    /// A fingertip roll travels across the pad or turns the contact as it
    /// moves. A nearly round contact has no reliable long axis.
    func looksLikeRoll(_ offset: CGPoint, from base: ContactShape) -> Bool {
        let distance = hypot(offset.x, offset.y)
        guard distance > 2, aspect >= 1.2 else { return false }
        let angle = twist * .pi / 180
        let along = offset.x * cos(angle) + offset.y * sin(angle)
        let across = offset.y * cos(angle) - offset.x * sin(angle)
        if abs(across) > abs(along) { return true }

        // As a pad widens, its long axis can turn even while the centre
        // moves along that axis. Keep the tighter limit for elongating rolls.
        let minorRadius = aspect < base.aspect ? minor : base.minor
        let rotation = abs((twist - base.twist).remainder(dividingBy: 180))
        return rotation > 15 && distance > minorRadius / 4
    }

    /// A flat finger's centre can shift as its pad spreads. At larger
    /// displacements require growth along a consistent axis.
    func supportsDrift(_ distance: CGFloat, from base: ContactShape) -> Bool {
        guard distance > 18 else { return true }
        let rotation = abs((twist - base.twist).remainder(dividingBy: 180))
        return distance <= major * 0.55 && distance <= 1.5 * (major - base.major)
            && (base.aspect < 1.2 || aspect < 1.2 || rotation <= 15)
    }

    // Both signals must rise. Reject a disproportionate density spike.
    private func pairedScore(fromQuality restingQuality: Double, density restingDensity: Double) -> Double {
        guard quality > restingQuality, restingDensity > 0, density > restingDensity else { return 0 }
        let ratio = density / restingDensity
        guard ratio <= quality / restingQuality else { return 0 }
        return 100 * min((quality - restingQuality) / (quality + restingQuality), ratio - 1)
    }

    // Rounded upper bounds from light thumb taps on the outer display.
    // These are lab calibration values, not force units.
    var outerThumbScore: Double { pairedScore(fromQuality: 0.8, density: 1.4) }

    func score(from base: ContactShape, opening: Bool) -> Double {
        // Convert area growth to equivalent radius growth, keeping the existing
        // sensitivity scale. Require independent evidence from quality.
        let growth = sqrt(area / base.area) - 1
        let gain = (quality - base.quality) / (0.5 * (quality + base.quality))
        guard gain > 0.05 else { return 0 }

        // Both axes can stay on their first step as the pad compresses.
        if opening { return pairedScore(fromQuality: base.quality, density: base.density) }
        guard growth > 0.01 else { return 0 }

        // Density moved in opposite directions for the thumb and index finger.
        // Limit its contribution to three points. It cannot activate on its own.
        let change = base.density > 0 && density > 0 ? abs(density / base.density - 1) : 0
        return 70 * growth + 30 * gain + min(3, 10 * change)
    }
}

/// One state machine per primary contact. Time is only used to log a stop.
struct SmartPress {
    private var reference: ContactShape?
    private var onInitialAxes = true
    private var firmStart = false
    private var flat = false
    private var peekScore = 0.0
    private var stagePeak: Reading?
    private var releasedLow: (score: Double, shape: ContactShape)?
    private(set) var block: PressBlock?
    private(set) var score: Double?

    mutating func stop(_ reason: PressBlock.Reason, at time: TimeInterval) {
        if block == nil { block = PressBlock(reason: reason, elapsed: time) }
        score = nil
    }

    mutating func sample(_ shape: ContactShape?, at time: TimeInterval, offset: CGPoint,
                         hasClicked: Bool, thresholds: Thresholds, display: TouchDisplay,
                         previous: PressStage, canPop: Bool) -> PressStage {
        score = nil
        guard block == nil else { return .rest }
        let drift = hypot(offset.x, offset.y)
        // Choose at touchdown. Rolling an upright finger flat later must
        // never grant it the extra movement allowance.
        if reference == nil, let shape, shape.usable { flat = shape.startsFlat }
        // The centre of a held press can travel within its own footprint.
        // A new press still has to meet the original movement limit.
        let heldRadius = previous == .pop ? stagePeak?.shape.major ?? 0 : 0
        let movementLimit = flat ? 72 : min(72, max(hasClicked ? 36 : 18, heldRadius))
        guard drift <= movementLimit else {
            stop(.movement, at: time)
            return .rest
        }
        guard let shape, shape.usable else { return previous }
        guard shape.aspect <= (flat ? 4.5 : 2.6) else {
            stop(.elongated, at: time)
            return .rest
        }

        if reference == nil {
            reference = shape
            // Only the initial contact can opt into the calibrated path.
            // Keep broad landings and later rolls on the relative detector.
            firmStart = display == .outer && thresholds == Sensitivity.light.thresholds(peekEnabled: false)
                && drift <= 2 && (36...50).contains(shape.major) && shape.aspect <= 2
                && shape.outerThumbScore >= thresholds.pop
        }
        guard let base = reference else { return .rest }
        if shape.major != base.major || shape.minor != base.minor { onInitialAxes = false }
        if flat && !hasClicked && shape.fillsIn(base) {
            reference = shape
            score = 0
            return .rest
        }
        let relative = shape.score(from: base, opening: onInitialAxes)
        let value = firmStart ? max(relative, shape.outerThumbScore) : relative
        score = value

        let first = thresholds.peek ?? thresholds.pop
        let light = value < 0.60 * first
        let current = Reading(score: value, shape: shape, offset: offset)
        if let peak = stagePeak, previous != .rest {
            if value > peak.score { stagePeak = current }
            if previous == .pop && !peak.shouldRelease(to: current, threshold: thresholds.pop) {
                return .pop
            }
            if (previous == .pop || light) && peak.isMovingHold(current, base: base) {
                return previous
            }
        }
        // Returning to a light touch fully resets the next press.
        if light {
            if firmStart {
                // Once the thumb actually relaxes, use that measured resting
                // contact for subsequent presses without requiring a lift.
                firmStart = false
                reference = shape
                onInitialAxes = true
            }
            stagePeak = nil
            releasedLow = nil
            return .rest
        }
        if previous == .pop {
            releasedLow = (value, shape)
            guard thresholds.peek != nil else { return .rest }
            stagePeak = current
            return .peek
        }
        let isSecond = previous == .peek
        var limit = isSecond ? max(thresholds.pop, peekScore + 5) : first
        if let low = releasedLow {
            // A relaxed finger can still be above the nominal Pop line.
            // Follow it down and require a fresh rise before clicking again.
            if value < low.score {
                releasedLow = (value, shape)
                return previous
            }
            guard shape.area > low.shape.area * 1.01 || shape.quality >= low.shape.quality * 1.25
            else { return previous }
            limit = max(thresholds.pop, low.score + max(isSecond ? 5 : 0, low.score * 0.10))
        }
        guard value >= limit, !isSecond || canPop else { return previous }
        if flat {
            guard firmStart || shape.quality >= base.quality * 1.15,
                  shape.supportsDrift(drift, from: base) else { return previous }
        } else if !hasClicked && shape.looksLikeRoll(offset, from: base) {
            return previous
        }
        stagePeak = current
        if !isSecond, thresholds.peek != nil {
            peekScore = value
            return .peek
        }
        releasedLow = nil
        return .pop
    }

    private struct Reading {
        let score: Double
        let shape: ContactShape
        let offset: CGPoint

        func shouldRelease(to sample: Reading, threshold: Double) -> Bool {
            if sample.score < threshold - min(3, threshold * 0.10) { return true }
            // The radii can stay on a high step as the finger relaxes.
            return sample.score <= score * 0.95 && sample.shape.quality <= shape.quality * 0.85
        }

        func isMovingHold(_ sample: Reading, base: ContactShape) -> Bool {
            // Ignore a small dip during a slide, but always allow a clear
            // retreat in area or quality or a return to light contact.
            guard sample.shape.area > shape.area * 0.75, sample.shape.quality > shape.quality * 0.60,
                  sample.shape.area >= base.area, sample.shape.quality > base.quality * 1.05 else { return false }

            let shift = hypot(sample.offset.x - offset.x, sample.offset.y - offset.y)
            // A shrinking pad can pull the centre back toward touchdown.
            // Only count the displacement that contraction cannot explain.
            let inward = hypot(offset.x, offset.y) - hypot(sample.offset.x, sample.offset.y)
            let retreat = max(0, min(inward, shape.major - sample.shape.major))
            let rotation = abs((sample.shape.twist - shape.twist).remainder(dividingBy: 180))
            return shift - retreat > shape.minor / 8 || (shift > 2 && rotation > 15)
        }
    }
}

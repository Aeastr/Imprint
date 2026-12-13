import Foundation
import Observation

struct Sample: Codable, Sendable {
    let elapsed: TimeInterval
    let radius: Double
    let tolerance: Double
    let dx: Double
    let dy: Double
    let growth: Double?
    let stage: PressStage
    let eventElapsed: TimeInterval?
    let reference: Double?
    let digitizer: DigitizerReading?
    let score: Double?

    var drift: Double { hypot(dx, dy) }
    var pressGrowth: Double? {
        guard let reference, reference > 0, radius > 0 else { return growth }
        return 100 * (radius - reference) / reference
    }
}

/// One finger from touchdown to lift. Only measured input is appended to samples.
@Observable
final class TouchTrace {
    let thresholds: Thresholds
    let display: TouchDisplay
    let startTime: TimeInterval
    let startedAt: Date
    let detection: PressDetection
    let testLabel: TestLabel
    private let origin: CGPoint
    @ObservationIgnored private var filter = PressFilter()
    @ObservationIgnored private var smart = SmartPress()
    private(set) var samples: [Sample] = []
    private(set) var usesGeometry = false
    private(set) var peakScore: Sample?
    private(set) var block: PressBlock?
    private(set) var secondContactTime: TimeInterval?
    private(set) var baseline: Double?
    private(set) var peak: Sample?
    private(set) var maxDrift = 0.0
    private(set) var stage = PressStage.rest
    private(set) var firstPeek: Sample?
    private(set) var firstPop: Sample?
    private var peekEvent: TimeInterval?
    private(set) var duration: TimeInterval?
    private(set) var cancelled = false

    var active: Bool { duration == nil }
    var latest: Sample? { samples.last }
    var displayed: Sample? { active ? latest : peak }
    var displayedStage: PressStage { active ? stage : firstPop?.stage ?? firstPeek?.stage ?? .rest }
    var pressBaseline: Double? { latest?.reference ?? baseline }
    var detectorName: String {
        if detection == .smart && !usesGeometry && baseline != nil { return "Smart (radius fallback)" }
        return detection.rawValue.capitalized
    }
    var ignoredMovement: Bool {
        detection != .original && !usesGeometry && firstPeek == nil && firstPop == nil
            && maxDrift > PressFilter.movementLimit
    }

    init(thresholds: Thresholds, startTime: TimeInterval, origin: CGPoint,
         display: TouchDisplay = .standard, startedAt: Date = .now,
         detection: PressDetection = .smart, testLabel: TestLabel = .none) {
        self.detection = detection
        self.testLabel = testLabel
        self.startedAt = startedAt
        self.display = display
        self.thresholds = thresholds
        self.startTime = startTime
        self.origin = origin
    }

    // Restore the original classifications even if detection changes later.
    convenience init(saved: TraceExport) {
        self.init(thresholds: saved.thresholds, startTime: 0, origin: CGPoint(x: 0, y: 0),
                  display: saved.display, startedAt: saved.startedAt,
                  detection: saved.detection ?? .original, testLabel: saved.testLabel ?? .none)
        samples = saved.samples
        usesGeometry = saved.usesGeometry == true
        block = saved.block
        secondContactTime = saved.secondContactTime
        baseline = samples.first { $0.radius > 0 }?.radius
        for sample in samples {
            updateSummary(with: sample)
            maxDrift = max(maxDrift, sample.drift)
        }
        stage = latest?.stage ?? .rest
        finish(time: saved.duration, cancelled: saved.cancelled)
    }

    /// A second contact can later merge back into the primary, making its
    /// radius jump. Latch the stop even if no primary sample accompanies it.
    func additionalContact(at time: TimeInterval) {
        guard active, detection == .smart, secondContactTime == nil else { return }
        let elapsed = max(0, time - startTime)
        secondContactTime = elapsed
        smart.stop(.multipleContacts, at: elapsed)
        block = smart.block
        stage = .rest
    }

    /// Returns the newly entered stage only for upward crossings.
    @discardableResult
    func record(time: TimeInterval, radius: Double, tolerance: Double, position: CGPoint,
                eventTime: TimeInterval? = nil, digitizer: DigitizerReading? = nil,
                lifting: Bool = false) -> PressStage? {
        let elapsed = time - startTime
        guard active, elapsed >= (latest?.elapsed ?? 0) else { return nil }

        let dx = position.x - origin.x
        let dy = position.y - origin.y
        if let last = latest, last.elapsed == elapsed, last.dx == dx, last.dy == dy,
           last.radius == radius, last.tolerance == tolerance, last.digitizer == digitizer { return nil }

        let previous = stage
        maxDrift = max(maxDrift, hypot(dx, dy))
        var growth: Double?
        // Some initial touches report zero. Preserve them in the trace and wait
        // for the first positive radius before computing a relative change.
        let shape = ContactShape(radius: radius, reading: digitizer)
        if radius > 0 {
            let start = baseline ?? radius
            if baseline == nil {
                baseline = start
                // Keep one source through lift. A late HID reading cannot
                // change the meaning of this touch's thresholds.
                usesGeometry = detection == .smart && shape?.usable == true
            }
            growth = 100 * (radius - start) / start
        }
        // Coalesced samples belong to one UIKit event. Peek and Pop must
        // always fire in separate events.
        let event = eventTime ?? time
        switch detection {
        case .original:
            if let growth {
                stage = thresholds.stage(for: growth, previous: previous, canPop: event != peekEvent)
            }
        case .smart where block != nil || lifting:
            break
        case .smart where usesGeometry:
            stage = smart.sample(shape, at: elapsed, offset: CGPoint(x: dx, y: dy),
                                 hasClicked: firstPeek != nil || firstPop != nil,
                                 thresholds: thresholds, display: display,
                                 previous: previous, canPop: event != peekEvent)
            if let reason = smart.block { block = reason }
        case .filtered, .smart:
            stage = filter.sample(radius: radius, tolerance: tolerance,
                                  thresholds: thresholds, previous: previous,
                                  ignoredMovement: ignoredMovement, canPop: event != peekEvent)
        }
        if stage == .peek && previous == .rest { peekEvent = event }
        let sample = Sample(elapsed: elapsed, radius: radius, tolerance: tolerance,
                            dx: dx, dy: dy, growth: growth, stage: stage,
                            eventElapsed: event - startTime, reference: filter.reference,
                            digitizer: digitizer, score: lifting ? nil : smart.score)
        samples.append(sample)
        updateSummary(with: sample)
        return stage != .rest && stage != previous && previous != .pop ? stage : nil
    }

    private func updateSummary(with sample: Sample) {
        if sample.radius > (peak?.radius ?? 0) { peak = sample }
        if let score = sample.score, score > (peakScore?.score ?? -1) { peakScore = sample }
        if sample.stage == .peek, firstPeek == nil { firstPeek = sample }
        if sample.stage == .pop, firstPop == nil { firstPop = sample }
    }

    func finish(time: TimeInterval, cancelled: Bool) {
        guard active else { return }
        self.cancelled = cancelled
        duration = max(latest?.elapsed ?? 0, time - startTime)
    }
}

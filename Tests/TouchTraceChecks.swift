import CoreGraphics
import Foundation

/// Standalone checks for the signal calculations. Run with the command in README.md.
@main
struct TouchTraceChecks {
    @MainActor static func main() throws {
        sensitivityPresets()
        popOnly()
        try filteredLanding()
        filteredMovement()
        filteredStages()
        try smartPress()
        firmTouchdown()
        pressWithoutTiming()
        wideningPress()
        fixedFootprint()
        movingHold()
        smartRelease()
        flatPresses()
        smartRejection()
        smartFallback()
        try legacyRecording()
        fastPress()
        stationaryPress()
        missedReadingsAndDrift()
        thresholdRearming()
        exportAndCancellation()
        try persistentHistory()
        try storageRetry()
        print("All Imprint Lab trace checks passed.")
    }

    static func sensitivityPresets() {
        precondition(TouchDisplay.inner.defaultSensitivity == .light)
        precondition(TouchDisplay.outer.defaultSensitivity == .medium)
        precondition(TouchDisplay.standard.defaultSensitivity == .medium)
        precondition(Sensitivity.medium.thresholds(peekEnabled: true) == Thresholds())
        precondition(Thresholds(popOnly: 35).sensitivity == nil)
        precondition(Thresholds(peek: 25, pop: 55).sensitivity == nil)
        var last = 0.0
        for preset in Sensitivity.allCases {
            let both = preset.thresholds(peekEnabled: true)
            let justPop = preset.thresholds(peekEnabled: false)
            precondition(both.sensitivity == preset && justPop.sensitivity == preset)
            precondition(justPop.peek == nil && justPop.pop == both.peek)
            precondition(last < justPop.pop && justPop.pop < both.pop)
            last = justPop.pop
        }
    }

    static func popOnly() {
        let levels = TouchDisplay.inner.defaultSensitivity.thresholds(peekEnabled: false)
        let trace = TouchTrace(thresholds: levels, startTime: 0, origin: .zero, display: .inner)
        let radii: [Double] = [20, 22, 23, 32, 22.8, 23, 22, 23, 20]
        let expected: [PressStage?] = [nil, nil, .pop, nil, nil, nil, nil, .pop, nil]
        for (index, radius) in radii.enumerated() {
            let impact = trace.record(time: Double(index), radius: radius, tolerance: 1, position: .zero)
            precondition(impact == expected[index] && trace.stage != .peek)
        }
        trace.finish(time: 9, cancelled: false)
        precondition(trace.displayedStage == .pop)
        let csv = TraceExport.columns + TraceExport(trace)!.rows(number: 1, since: trace.startedAt)
        precondition(csv.contains(",pop,,15.0,pop_only,Light,inner"))
        precondition(csv.split(whereSeparator: { $0.isNewline }).allSatisfy {
            $0.split(separator: ",", omittingEmptySubsequences: false).count == 36
        })
    }

    static func filteredLanding() throws {
        let trace = TouchTrace(thresholds: Thresholds(popOnly: 25), startTime: 0, origin: .zero,
                               detection: .filtered, testLabel: .flat)
        trace.record(time: 0, radius: 0, tolerance: 0, position: .zero)
        trace.record(time: 0.2, radius: 20, tolerance: 1, position: .zero)
        precondition(trace.record(time: 0.25, radius: 25, tolerance: 2,
                                  position: .zero, eventTime: 0.27) == .pop)
        trace.record(time: 0.27, radius: 16, tolerance: 2, position: .zero)
        trace.record(time: 0.4, radius: 20, tolerance: 2, position: .zero)
        precondition(trace.stage == .rest && trace.firstPop?.elapsed == 0.25)
        precondition(trace.baseline == 20 && trace.pressBaseline == 20)
        precondition(trace.latest?.growth == 0 && trace.latest?.pressGrowth == 0)
        precondition(trace.record(time: 0.5, radius: 25, tolerance: 2, position: .zero) == .pop)
        trace.finish(time: 0.6, cancelled: false)
        let saved = TraceExport(trace)!
        let data = try PropertyListEncoder().encode(saved)
        let restored = TouchTrace(saved: try PropertyListDecoder().decode(TraceExport.self, from: data))
        precondition(restored.detection == .filtered && restored.testLabel == .flat)
        precondition(restored.firstPeek == nil && restored.firstPop?.elapsed == 0.25)
        precondition(restored.pressBaseline == 20 && restored.peak?.pressGrowth == 25)
        let rows = saved.rows(number: 1, since: saved.startedAt).split(whereSeparator: { $0.isNewline })
        precondition(rows[0].contains(",filtered,Flat landing,0.0,,,radius,"))
        precondition(rows[2].contains(",filtered,Flat landing,0.27,20.0,25.0,radius,"))
        precondition(rows.last!.contains(",filtered,Flat landing,,,,radius,"))
    }

    static func filteredMovement() {
        for levels in [Thresholds(), Thresholds(popOnly: 25)] {
            let trace = TouchTrace(thresholds: levels, startTime: 0, origin: .zero, detection: .filtered)
            trace.record(time: 0, radius: 20, tolerance: 1, position: .zero)
            trace.record(time: 0.2, radius: 40, tolerance: 1, position: CGPoint(x: 5, y: 12))
            trace.record(time: 0.4, radius: 50, tolerance: 1, position: .zero)
            precondition(trace.ignoredMovement && trace.stage == .rest)
            precondition(trace.samples.count == 3 && trace.peak?.radius == 50 && trace.maxDrift == 13)
        }
    }

    static func filteredStages() {
        let trace = TouchTrace(thresholds: Thresholds(), startTime: 0, origin: .zero, detection: .filtered)
        func read(_ time: Double, _ radius: Double, event: Double? = nil) -> PressStage? {
            trace.record(time: time, radius: radius, tolerance: 3, position: .zero, eventTime: event)
        }
        precondition(read(0, 20) == nil && read(0.2, 40) == .peek)
        precondition(read(0.4, 40) == nil && read(0.5, 42) == nil)
        precondition(read(0.6, 43) == .pop && read(0.61, 44) == nil)
        precondition(read(0.8, 20) == nil && trace.stage == .rest)
        precondition(read(1, 25) == .peek && read(1.02, 32) == .pop)
        precondition(read(1.2, 20) == nil && read(1.3, 25, event: 1.5) == .peek)
        precondition(read(1.35, 32, event: 1.5) == nil && read(1.5, 32, event: 1.5) == nil)
        precondition(trace.stage == .peek && trace.firstPeek?.elapsed == 0.2 && trace.firstPop?.elapsed == 0.6)
    }

    private static func hid(_ ratio: Double = 1, _ quality: Double = 1, _ density: Double = 1) -> DigitizerReading {
        DigitizerReading(major: 1, minor: ratio, twist: 90, quality: quality, density: density,
                         irregularity: 0, accuracy: 0.01)
    }

    static func smartPress() throws {
        let trace = TouchTrace(thresholds: Thresholds(), startTime: 0, origin: .zero, testLabel: .gradual)
        func read(_ t: Double, _ radius: Double, _ reading: DigitizerReading?, event: Double? = nil) -> PressStage? {
            trace.record(time: t, radius: radius, tolerance: 1, position: .zero, eventTime: event, digitizer: reading)
        }
        precondition(read(0, 20, hid()) == nil)
        precondition(read(0.01, 20, hid(1, 2, 5)) == nil && trace.latest?.score == 0)
        precondition(read(0.02, 40, hid()) == nil && trace.latest?.score == 0)
        precondition(read(0.05, 30, hid(1, 1.5, 0.8), event: 0.30) == .peek)
        precondition(read(0.10, 30, hid(1, 1.5, 0.8), event: 0.30) == nil)
        precondition(read(0.20, 40, hid(1, 2), event: 0.30) == nil)
        precondition(read(0.30, 40, hid(1, 2), event: 0.30) == nil && trace.stage == .peek)
        precondition(read(0.31, 40, nil) == nil && trace.latest?.score == nil)
        precondition(read(0.32, 40, hid(1, 2)) == .pop)
        precondition(read(0.35, 40, hid(1, 2)) == nil)
        precondition(read(0.40, 20, hid()) == nil && trace.stage == .rest)
        precondition(read(0.50, 40, hid(1, 2)) == .peek && read(0.56, 40, hid(1, 2)) == nil)
        precondition(read(0.80, 40, hid(1, 2)) == nil && trace.stage == .peek)
        trace.additionalContact(at: 0.9)
        precondition(read(0.95, 70, hid(1, 3)) == nil && trace.stage == .rest)
        trace.finish(time: 1, cancelled: false)
        let export = TraceExport(trace)!
        let encoded = try PropertyListEncoder().encode(export)
        let saved = try PropertyListDecoder().decode(TraceExport.self, from: encoded)
        let restored = TouchTrace(saved: saved)
        precondition(restored.usesGeometry && restored.detection == .smart && restored.testLabel == .gradual)
        precondition(restored.firstPop?.elapsed == 0.32 && restored.peakScore?.score == 90)
        precondition(restored.latest?.digitizer == hid(1, 3) && restored.block?.reason == .multipleContacts)
        let rows = saved.rows(number: 1, since: trace.startedAt).split(whereSeparator: { $0.isNewline })
        let fields = rows.map { $0.split(separator: ",", omittingEmptySubsequences: false) }
        precondition(fields.allSatisfy { $0.count == 36 })
        precondition(fields[0][22] == "digitizer" && fields[0][23] == "20.0" && fields[0][33].isEmpty)
        precondition(fields[4][28] == "1.5" && fields[4][29] == "0.8" && fields[4][32] == "49.0")
        precondition(fields.last![33] == "multipleContacts" && fields.last![34] == "0.9")
        precondition(fields.last![35] == "0.9" && restored.secondContactTime == 0.9)
    }

    static func firmTouchdown() {
        let light = Sensitivity.light.thresholds(peekEnabled: false)
        func make(_ levels: Thresholds, _ display: TouchDisplay = .outer) -> TouchTrace {
            TouchTrace(thresholds: levels, startTime: 0, origin: .zero, display: display)
        }
        func read(_ trace: TouchTrace, _ t: Double, _ major: Double, _ minor: Double,
                  _ q: Double, _ d: Double) -> PressStage? {
            trace.record(time: t, radius: major, tolerance: 6, position: .zero,
                         digitizer: hid(minor / major, q, d))
        }

        // A firm press and a tap can both start at 36 x 24. A single sample
        // may be all the app gets until the thumb moves.
        let trace = make(light)
        precondition(read(trace, 0, 36, 24, 1.26, 1.70) == .pop)
        precondition(trace.firstPop?.elapsed == 0 && trace.latest?.growth == 0)
        precondition(trace.latest!.score! >= light.pop && trace.samples.count == 1)
        precondition(read(trace, 1.33, 60, 36, 3.10, 2.49) == nil && trace.stage == .pop)
        precondition(read(trace, 1.35, 36, 24, 0.52, 0.85) == nil && trace.stage == .rest)
        precondition(read(trace, 1.36, 48, 36, 1.25, 1.78) == .pop)

        let broad = make(light)
        precondition(read(broad, 0, 48, 36, 1.90, 2.08) == .pop)
        precondition(read(broad, 0.1, 48, 36, 1.90, 2.08) == nil && broad.stage == .pop)
        for (major, minor, quality, density) in [
            (36.0, 24.0, 0.74, 1.20), (24, 24, 0.76, 1.35), (48, 36, 2, 1.2),
            (36, 24, 0.75, 2), (72, 48, 2, 2), (48, 12, 2, 2)
        ] {
            precondition(read(make(light), 0, major, minor, quality, density) == nil)
        }
        for other in [make(light, .inner), make(light, .standard),
                      make(Thresholds(popOnly: 25)), make(Thresholds(peek: 15, pop: 40))] {
            precondition(read(other, 0, 48, 36, 2.25, 2.14) == nil && other.latest?.score == 0)
        }
        let split = make(light)
        split.additionalContact(at: 0)
        precondition(read(split, 0, 48, 36, 2.25, 2.14) == nil)
    }

    static func pressWithoutTiming() {
        for step in [0.0001, 0.01, 4.654] {
            // Same geometry as #105. The first 48 pt reading qualifies.
            let trace = TouchTrace(thresholds: Thresholds(popOnly: 15), startTime: 0, origin: .zero)
            trace.record(time: 0, radius: 36, tolerance: 6, position: .zero,
                         digitizer: hid(2.0 / 3, 0.50, 0.72))
            let pressed = hid(0.75, 2.48, 2.39)
            precondition(trace.record(time: step, radius: 48, tolerance: 6,
                                      position: CGPoint(x: 1.67, y: -0.33), digitizer: pressed) == .pop)
            precondition(trace.record(time: 2 * step, radius: 48, tolerance: 6,
                                      position: .zero, digitizer: pressed) == nil)
            precondition(trace.firstPop?.radius == 48 && trace.samples.count == 3)

            for detector in [PressDetection.smart, .filtered] {
                let both = TouchTrace(thresholds: Thresholds(), startTime: 0, origin: .zero, detection: detector)
                for (index, radius) in [20.0, 30, 40, 20, 30, 40].enumerated() {
                    let impact = both.record(time: Double(index) * step, radius: radius, tolerance: 1,
                                             position: .zero, digitizer: hid(1, radius / 20))
                    let expected: [PressStage?] = [nil, .peek, .pop]
                    precondition(impact == expected[index % 3])
                }
            }
        }
    }

    static func wideningPress() {
        // #144 crossed Light on the short axis alone. The contact turned
        // 21 degrees and its centre moved along the finger.
        func reading(_ minor: Double, _ angle: Double, _ quality: Double, _ density: Double) -> DigitizerReading {
            DigitizerReading(major: 48, minor: minor, twist: angle, quality: quality,
                             density: density, irregularity: 0, accuracy: 0.01)
        }
        let start = reading(24, 168, 0.76, 0.87)
        let wider = reading(36, 147, 2.64, 2.38)
        func press(at position: CGPoint) -> TouchTrace {
            let trace = TouchTrace(thresholds: Thresholds(popOnly: 15), startTime: 0, origin: .zero)
            trace.record(time: 0, radius: 48, tolerance: 6, position: .zero, digitizer: start)
            trace.record(time: 0.063, radius: 48, tolerance: 6, position: position, digitizer: wider)
            return trace
        }
        let along = press(at: CGPoint(x: 5.67, y: -3.33))
        precondition(along.firstPop?.elapsed == 0.063 && along.latest?.growth == 0)
        let sideways = press(at: CGPoint(x: 3.33, y: 5.67))
        precondition(sideways.firstPop == nil && sideways.latest?.score == along.latest?.score)
        precondition(press(at: CGPoint(x: 9, y: -5)).firstPop == nil)

        // #37 grew longer faster than it widened. Keep the original roll limit.
        let tip = ContactShape(radius: 12, reading: reading(48, 87, 0.26, 0.90))!
        let rolled = ContactShape(radius: 36, reading: reading(32, 108, 0.73, 1.09))!
        precondition(rolled.looksLikeRoll(CGPoint(x: 0.67, y: 4), from: tip))
    }

    static func fixedFootprint() {
        // #181 stayed on 48 x 36 as both digitizer signals rose.
        for sensitivity in [Sensitivity.light, .medium] {
            let trace = TouchTrace(thresholds: sensitivity.thresholds(peekEnabled: false),
                                   startTime: 0, origin: .zero)
            func read(_ time: Double, _ quality: Double, _ density: Double,
                      y: Double = 0, angle: Double = 132) -> PressStage? {
                let signal = DigitizerReading(major: 48, minor: 36, twist: angle, quality: quality,
                                              density: density, irregularity: 0, accuracy: 0.01)
                return trace.record(time: time, radius: 48, tolerance: 6,
                                    position: CGPoint(x: 0, y: y), digitizer: signal)
            }
            precondition(read(0, 1.93, 2.13) == nil)
            precondition(read(0.02, 2.73, 2.13) == nil && trace.latest?.score == 0)
            precondition(read(0.03, 1.93, 2.48) == nil && trace.latest?.score == 0)
            let hit = read(0.621, 2.73, 2.48, y: -1.67)
            precondition(hit == (sensitivity == .light ? .pop : nil))
            precondition(trace.latest?.growth == 0 && (16...17).contains(trace.latest!.score!))
            precondition(read(0.763, 2.60, 2.40, y: -4.33, angle: 90) == nil)
            precondition(trace.stage == (sensitivity == .light ? .pop : .rest))
            precondition(read(0.85, 1.93, 2.13, y: -6) == nil && trace.stage == .rest)
        }
    }

    static func movingHold() {
        let trace = TouchTrace(thresholds: Thresholds(popOnly: 15), startTime: 0, origin: .zero)
        func read(_ t: Double, _ major: Double, _ minor: Double,
                  _ quality: Double, _ density: Double, _ y: Double) -> PressStage? {
            trace.record(time: t, radius: major, tolerance: 6, position: CGPoint(x: 0, y: y),
                         digitizer: hid(minor / major, quality, density))
        }
        precondition(read(0, 36, 24, 0.52, 0.81, 0) == nil)
        precondition(read(0.1, 60, 36, 3.06, 2.57, 5) == .pop)
        // #180–183: one step down while moving, followed by a rebound.
        precondition(read(0.2, 48, 36, 2.55, 2.38, 12) == nil && trace.stage == .pop)
        precondition(read(0.3, 60, 36, 3.02, 2.54, 40) == nil && trace.block == nil)
        precondition(read(0.4, 48, 36, 2.24, 2.30, 25) == nil && trace.stage == .pop)
        precondition(read(0.5, 60, 36, 2.95, 2.50, 10) == nil)
        // A real relaxation to the opening axes rearms a second press.
        precondition(read(0.6, 36, 24, 1.50, 1.90, 16) == nil && trace.stage == .rest)
        precondition(trace.latest?.score == 0)
        precondition(read(0.7, 48, 36, 2.69, 2.40, 16) == .pop)
        // #19: shrinking toward touchdown is a release, even though its
        // displacement is similar to the sideways motion above.
        precondition(read(0.8, 72, 36, 3.70, 2.73, 23) == nil)
        precondition(read(0.9, 60, 36, 3.10, 2.60, 17) == nil && trace.stage == .rest)
    }

    static func smartRelease() {
        func read(_ trace: TouchTrace, _ time: Double, _ radius: Double, _ quality: Double) -> PressStage? {
            trace.record(time: time, radius: radius, tolerance: 1, position: .zero,
                         digitizer: hid(1, quality))
        }
        let single = TouchTrace(thresholds: Thresholds(popOnly: 25), startTime: 0, origin: .zero)
        _ = read(single, 0, 20, 1)
        precondition(read(single, 0.05, 26, 1.2) == .pop)
        precondition(read(single, 0.10, 26, 1.2) == nil)
        // Just below activation, then across the new release line, still above 15.
        precondition(read(single, 0.12, 25, 1.2) == nil && single.stage == .pop)
        precondition(read(single, 0.14, 24.6, 1.2) == nil && single.stage == .rest)
        precondition(single.latest!.score! > 15)
        precondition(read(single, 0.16, 26, 1.2) == .pop)
        precondition(read(single, 0.21, 26, 1.2) == nil)
        precondition(read(single, 0.22, 24.6, 1.2) == nil)
        precondition(read(single, 0.24, 26, 1.2) == .pop)
        precondition(read(single, 0.31, 26, 1.2) == nil)

        // A firm press can ease off while both radii stay on the same step.
        _ = read(single, 0.40, 40, 2)
        _ = read(single, 0.42, 40, 1.6)
        precondition(single.stage == .rest && single.latest!.score! > 25)
        for t in [0.60, 0.70, 0.80] {
            precondition(read(single, t, 40, 1.6) == nil && single.stage == .rest)
        }
        precondition(read(single, 0.85, 30, 1.5) == nil)
        precondition(read(single, 0.90, 36, 1.9) == .pop)
        precondition(read(single, 0.97, 36, 1.9) == nil)

        let both = TouchTrace(thresholds: Thresholds(), startTime: 0, origin: .zero)
        _ = read(both, 0, 20, 1)
        precondition(read(both, 0.05, 26, 1.2) == .peek)
        precondition(read(both, 0.20, 35, 1.4) == .pop)
        precondition(read(both, 0.27, 34, 1.4) == nil && both.stage == .pop)
        precondition(read(both, 0.28, 33, 1.4) == nil && both.stage == .peek)
        _ = read(both, 0.30, 30, 1.4)
        precondition(read(both, 0.38, 35, 1.4) == .pop)
        precondition(read(both, 0.48, 20, 1) == nil && both.stage == .rest)
    }

    static func flatPresses() {
        // A broad thumb starts flat. Its centre moves as both axes expand.
        let thumb = TouchTrace(thresholds: Thresholds(popOnly: 25), startTime: 0, origin: .zero)
        func contact(_ t: Double, _ major: Double, _ minor: Double,
                     _ quality: Double, _ drift: Double, angle: Double = 152,
                     density: Double = 2.5) -> PressStage? {
            let hid = DigitizerReading(major: major, minor: minor, twist: angle, quality: quality,
                                       density: density, irregularity: 0, accuracy: 0.01)
            return thumb.record(time: t, radius: major, tolerance: 6,
                                position: CGPoint(x: drift, y: 0), digitizer: hid)
        }
        _ = contact(0, 72, 36, 1.6, 0, density: 1.34)
        precondition(contact(0.4, 84, 36, 3.6, 3) == nil && thumb.latest?.score == 0)
        // A slide and a roll can both exceed the score threshold.
        for t in [0.5, 0.6] { _ = contact(t, 96, 48, 6, 30) }
        precondition(thumb.latest!.score! > 25 && thumb.firstPop == nil)
        for t in [0.7, 0.8] { _ = contact(t, 109, 48, 6, 30, angle: 110) }
        precondition(thumb.firstPop == nil && thumb.block == nil)
        precondition(contact(0.9, 109, 48, 6, 30) == .pop)
        precondition(contact(0.97, 109, 48, 6.5, 31) == nil)
        _ = contact(1.1, 84, 36, 3.6, 14)
        precondition(thumb.stage == .rest)
        precondition(contact(1.2, 109, 60, 7, 32) == .pop)
        precondition(contact(1.27, 109, 60, 7, 33) == nil)
        thumb.additionalContact(at: 1.3)
        precondition(contact(1.4, 144, 60, 8, 40) == nil && thumb.block?.reason == .multipleContacts)

        let long = TouchTrace(thresholds: Thresholds(popOnly: 25), startTime: 0, origin: .zero)
        for (time, radius, quality, drift) in [(0.0, 36.0, 0.5, 0.0), (0.2, 72, 2.6, 5),
                                                (0.4, 108, 5, 36), (0.5, 108, 5, 38)] {
            long.record(time: time, radius: radius, tolerance: 6, position: CGPoint(x: drift, y: 0),
                        digitizer: hid(1.0 / 3, quality, time == 0 ? 0.72 : 2.26))
        }
        precondition(long.firstPop?.elapsed == 0.4)
        long.record(time: 0.6, radius: 144, tolerance: 6, position: CGPoint(x: 90, y: 0),
                    digitizer: hid(1.0 / 3, 6))
        precondition(long.block?.reason == .movement && long.stage == .rest)
    }

    static func smartRejection() {
        for reason in [PressBlock.Reason.multipleContacts, .elongated, .movement] {
            let trace = TouchTrace(thresholds: Thresholds(popOnly: 15), startTime: 0, origin: .zero)
            trace.record(time: 0, radius: 20, tolerance: 1, position: .zero, digitizer: hid())
            if reason == .multipleContacts { trace.additionalContact(at: 0.08) }
            trace.record(time: 0.1, radius: 60, tolerance: 1,
                         position: CGPoint(x: reason == .movement ? 20 : 0, y: 0),
                         digitizer: hid(reason == .elongated ? 0.2 : 1, 3))
            for t in [0.2, 0.3] {
                trace.record(time: t, radius: 45, tolerance: 1, position: .zero, digitizer: hid(1, 2))
            }
            precondition(trace.firstPop == nil && trace.block?.reason == reason && trace.samples.count == 4)
            trace.additionalContact(at: 0.31)
            precondition(trace.block?.reason == reason)
            precondition(trace.secondContactTime == (reason == .multipleContacts ? 0.08 : 0.31))
        }
        let wide = TouchTrace(thresholds: Thresholds(popOnly: 15), startTime: 0, origin: .zero)
        wide.record(time: 0, radius: 60, tolerance: 1, position: .zero, digitizer: hid())
        for t in [0.7, 0.75, 0.8] {
            wide.record(time: t, radius: 90, tolerance: 1, position: .zero, digitizer: hid(1, 2, 1.6))
        }
        precondition(wide.firstPop == nil && wide.latest?.score == 0)

        let roll = TouchTrace(thresholds: Thresholds(popOnly: 15), startTime: 0, origin: .zero)
        roll.record(time: 0, radius: 36, tolerance: 6, position: .zero, digitizer: hid(2.0 / 3, 0.4, 0.6))
        for x in [3.0, 9, 14, 19] {
            roll.record(time: x, radius: 48, tolerance: 6, position: CGPoint(x: x, y: 0),
                        digitizer: hid(0.75, 1.9, 2))
        }
        precondition(roll.firstPop == nil && roll.block?.reason == .movement)

        let single = TouchTrace(thresholds: Thresholds(popOnly: 25), startTime: 0, origin: .zero)
        single.record(time: 0, radius: 20, tolerance: 1, position: .zero, digitizer: hid())
        for t in [0.02, 0.08, 0.09, 0.12, 0.18, 0.25] {
            let released = t == 0.09 || t == 0.18
            single.record(time: t, radius: released ? 20 : 30, tolerance: 1, position: .zero,
                          digitizer: released ? hid() : hid(1, 1.5), lifting: t == 0.25)
        }
        precondition(single.firstPeek == nil && single.firstPop?.elapsed == 0.02)
        precondition(single.samples.map(\.stage) == [.rest, .pop, .pop, .rest, .pop, .rest, .rest])
    }

    static func smartFallback() {
        let trace = TouchTrace(thresholds: Thresholds(popOnly: 25), startTime: 0, origin: .zero)
        trace.record(time: 0, radius: 20, tolerance: 1, position: .zero, digitizer: hid(0, 0))
        trace.record(time: 0.2, radius: 26, tolerance: 1, position: .zero, digitizer: hid())
        precondition(!trace.usesGeometry && trace.firstPop?.elapsed == 0.2 && trace.latest?.score == nil)
        trace.additionalContact(at: 0.3)
        precondition(trace.stage == .rest && trace.block?.reason == .multipleContacts)
    }

    static func legacyRecording() throws {
        let trace = TouchTrace(thresholds: Thresholds(), startTime: 0, origin: .zero, detection: .original)
        trace.record(time: 0, radius: 20, tolerance: 1, position: .zero)
        trace.record(time: 0.01, radius: 40, tolerance: 1, position: .zero)
        trace.record(time: 0.02, radius: 40, tolerance: 1, position: .zero)
        trace.finish(time: 0.1, cancelled: false)
        // Reproduce the on-disk keys of an existing, unlabelled recording.
        let data = try PropertyListEncoder().encode(TraceExport(trace)!)
        var plist = try PropertyListSerialization.propertyList(from: data, format: nil) as! [String: Any]
        plist["detection"] = nil
        plist["testLabel"] = nil
        plist["usesGeometry"] = nil
        plist["samples"] = (plist["samples"] as! [[String: Any]]).map {
            $0.filter { $0.key != "eventElapsed" && $0.key != "reference" }
        }
        let legacy = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        let restored = TouchTrace(saved: try PropertyListDecoder().decode(TraceExport.self, from: legacy))
        precondition(restored.detection == .original && restored.testLabel == .none)
        precondition(restored.firstPeek?.elapsed == 0.01 && restored.firstPop?.elapsed == 0.02)
        precondition(restored.pressBaseline == 20 && restored.peak?.pressGrowth == 100)
        precondition(restored.latest?.eventElapsed == nil && restored.displayedStage == .pop)
    }

    static func fastPress() {
        let trace = TouchTrace(thresholds: Thresholds(), startTime: 0, origin: .zero,
                               detection: .original)
        trace.record(time: 0, radius: 10, tolerance: 1, position: .zero)
        // A fast press crosses both lines in one event. Pop waits for another
        // event even when the first event contains multiple large samples.
        precondition(trace.record(time: 0.01, radius: 19, tolerance: 1, position: .zero, eventTime: 0.02) == .peek)
        precondition(trace.record(time: 0.02, radius: 18, tolerance: 1, position: .zero, eventTime: 0.02) == nil)
        precondition(trace.stage == .peek)
        precondition(trace.record(time: 0.03, radius: 17, tolerance: 1, position: .zero) == .pop)
        trace.finish(time: 0.1, cancelled: false)
        precondition(trace.peak?.radius == 19 && trace.displayedStage == .pop)
    }

    static func stationaryPress() {
        let trace = TouchTrace(thresholds: Thresholds(), startTime: 80, origin: .zero,
                               detection: .original)
        trace.record(time: 80, radius: 20, tolerance: 2, position: .zero)
        precondition(trace.latest?.growth == 0 && trace.stage == .rest)
        precondition(trace.record(time: 80.5, radius: 25, tolerance: 2, position: .zero) == .peek)
        precondition(trace.record(time: 81, radius: 32, tolerance: 3, position: .zero) == .pop)
        trace.record(time: 81.25, radius: 18, tolerance: 1, position: .zero)
        precondition(trace.displayed?.growth == -10 && trace.stage == .rest)
        precondition(TraceExport(trace) == nil)
        trace.finish(time: 83, cancelled: false)
        precondition(trace.duration == 3 && trace.samples.count == 4 && trace.maxDrift == 0)
        precondition(trace.displayed?.growth == 60 && trace.displayed?.tolerance == 3)
        precondition(trace.displayedStage == .pop && trace.latest?.radius == 18)
    }

    static func missedReadingsAndDrift() {
        let trace = TouchTrace(thresholds: Thresholds(), startTime: 0, origin: CGPoint(x: 3, y: 4))
        trace.record(time: 0, radius: 0, tolerance: 0, position: CGPoint(x: 3, y: 4))
        precondition(trace.baseline == nil && trace.peak == nil && trace.latest?.growth == nil)
        trace.record(time: 0.1, radius: 10, tolerance: 1, position: .zero)
        precondition(trace.baseline == 10 && trace.maxDrift == 5 && trace.latest?.growth == 0)
        trace.record(time: 0.1, radius: 10, tolerance: 1, position: .zero)
        trace.record(time: 0.05, radius: 50, tolerance: 1, position: .zero)
        trace.record(time: 0.2, radius: 0, tolerance: 0, position: CGPoint(x: 3, y: 4))
        precondition(trace.samples.count == 3 && trace.latest?.growth == nil)
        precondition(trace.peak?.radius == 10 && trace.maxDrift == 5 && trace.latest?.drift == 0)
    }

    static func thresholdRearming() {
        let trace = TouchTrace(thresholds: Thresholds(peek: 10, pop: 30), startTime: 0, origin: .zero,
                               detection: .original)
        let radii: [Double] = [100, 110, 109, 110, 130, 129, 130, 124, 130, 100, 135, 135]
        let expected: [PressStage?] = [nil, .peek, nil, nil, .pop, nil, nil, nil, .pop, nil, .peek, .pop]
        for (i, radius) in radii.enumerated() {
            let impact = trace.record(time: Double(i), radius: radius, tolerance: 1, position: .zero)
            precondition(impact == expected[i])
        }
    }

    static func exportAndCancellation() {
        let trace = TouchTrace(thresholds: Thresholds(), startTime: 1, origin: .zero)
        trace.record(time: 1, radius: 0, tolerance: 0, position: .zero)
        trace.record(time: 2, radius: 12.5, tolerance: 1.5, position: CGPoint(x: 3, y: -4))
        trace.finish(time: 3, cancelled: true)
        trace.finish(time: 4, cancelled: false)
        trace.record(time: 5, radius: 20, tolerance: 2, position: .zero)
        precondition(trace.cancelled && trace.duration == 2)
        let csv = TraceExport.columns + TraceExport(trace)!.rows(number: 1, since: trace.startedAt)
        let rows = csv.split(whereSeparator: { $0.isNewline })
        precondition(rows.count == 4 && rows.last!.hasPrefix("cancelled,2.0,"))
        precondition(rows.allSatisfy { $0.split(separator: ",", omittingEmptySubsequences: false).count == 36 })
        precondition(rows[1].hasPrefix("sample,0.0,0.0,0.0,,"))
        precondition(rows[2].hasPrefix("sample,1.0,12.5,1.5,0.0,3.0,-4.0,5.0,rest,25.0,60.0,peek_and_pop,Medium,standard,1,"))
    }

    @MainActor static func persistentHistory() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let history = TouchHistory(directory: directory)
        precondition(history.entries.isEmpty && history.problem == nil)
        for i in 0..<12 {
            let trace = TouchTrace(thresholds: Thresholds(peek: 15, pop: 40), startTime: 0, origin: .zero,
                                   display: i == 0 ? .inner : .outer, startedAt: start.addingTimeInterval(Double(i * 5)),
                                   detection: .original)
            trace.record(time: 0, radius: 20, tolerance: 1, position: .zero)
            trace.record(time: 0.07, radius: 30, tolerance: 1, position: .zero)
            trace.record(time: 0.08, radius: 28, tolerance: 2, position: CGPoint(x: 3, y: 4))
            trace.finish(time: 1, cancelled: i == 1)
            let number = history.append(TraceExport(trace)!)
            precondition(number == i + 1 && history.problem == nil)
        }
        let relaunched = TouchHistory(directory: directory)
        precondition(relaunched.entries.map(\.id) == Array(1...12))
        let replay = TouchTrace(saved: try relaunched.entries[0].load())
        precondition(replay.startedAt == start && replay.display == .inner && replay.duration == 1)
        precondition(replay.baseline == 20 && replay.peak?.radius == 30 && replay.latest?.tolerance == 2)
        precondition(replay.maxDrift == 5 && replay.samples.count == 3)
        precondition(replay.peak?.stage == .peek && replay.displayedStage == .pop)
        let second = try relaunched.entries[1].load()
        precondition(second.cancelled && second.display == .outer)
        let next = relaunched.append(second)
        precondition(next == 13)
        let exportURL = directory.appending(path: "run.csv")
        try HistoryExport(entries: history.entries).write(to: exportURL)
        let contents = try String(contentsOf: exportURL, encoding: .utf8)
        let rows = contents.split(whereSeparator: { $0.isNewline })
        precondition(rows.count == 1 + 12 * 4 && rows[8].hasPrefix("cancelled,"))
        precondition(rows[1].contains(",1,2023-11-14T22:13:20.000Z,0.0,original,None,"))
        precondition(rows.last!.contains(",12,2023-11-14T22:14:15.000Z,56.0,original,None,"))
        try HistoryExport(entries: Array(history.entries.suffix(2))).write(to: exportURL)
        let subset = try String(contentsOf: exportURL, encoding: .utf8)
        let excerpt = subset.split(whereSeparator: { $0.isNewline })
        precondition(excerpt.count == 9 && excerpt[1].contains(",11,2023-11-14T22:14:10.000Z,0.0,original,None,"))
        precondition(excerpt.last!.contains(",12,2023-11-14T22:14:15.000Z,6.0,original,None,"))

        try relaunched.delete(ids: [4])
        precondition(!FileManager.default.fileExists(atPath: directory.appending(path: "4.plist").path))
        try relaunched.delete(ids: Set(relaunched.entries.prefix { $0.id < 11 }.map(\.id)))
        precondition(relaunched.entries.map(\.id) == [11, 12, 13])
        try relaunched.delete(ids: [13])
        let afterDeletion = TouchHistory(directory: directory)
        precondition(afterDeletion.entries.map(\.id) == [11, 12])
        let toClear = Set(afterDeletion.entries.map(\.id))
        precondition(afterDeletion.append(second) == 14)
        try afterDeletion.delete(ids: toClear)
        precondition(afterDeletion.entries.map(\.id) == [14])
        try afterDeletion.delete(ids: [14])
        let cleared = TouchHistory(directory: directory)
        precondition(cleared.entries.isEmpty && cleared.append(second) == 15)
        precondition(FileManager.default.fileExists(atPath: exportURL.path))
    }

    @MainActor static func storageRetry() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data().write(to: directory)
        let history = TouchHistory(directory: directory)
        let trace = TouchTrace(thresholds: Thresholds(popOnly: 25), startTime: 0, origin: .zero)
        trace.record(time: 0, radius: 18, tolerance: 1, position: .zero)
        trace.finish(time: 1, cancelled: false)
        history.append(TraceExport(trace)!)
        let buffered = try history.entries[0].load()
        precondition(history.problem != nil && buffered.samples.count == 1)
        try FileManager.default.removeItem(at: directory)
        history.retry()
        precondition(history.problem == nil && history.entries.count == 1)
        let restored = try TouchHistory(directory: directory).entries[0].load()
        precondition(restored.thresholds.peek == nil && restored.samples[0].radius == 18)
    }
}

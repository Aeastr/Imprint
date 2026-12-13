enum TouchDisplay: String, Codable, Sendable {
    case standard, outer, inner

    var defaultSensitivity: Sensitivity { self == .inner ? .light : .medium }
}

enum Sensitivity: String, CaseIterable, Sendable {
    case light = "Light"
    case medium = "Medium"
    case firm = "Firm"

    // Starting points for comparing real traces. With Peek off, move the
    // Pop action down to the easier threshold.
    var levels: (first: Double, pop: Double) {
        switch self {
        case .light: (15, 40)
        case .medium: (25, 60)
        case .firm: (40, 80)
        }
    }

    func thresholds(peekEnabled: Bool) -> Thresholds {
        peekEnabled ? Thresholds(peek: levels.first, pop: levels.pop) : Thresholds(popOnly: levels.first)
    }
}

enum PressStage: String, Codable, Sendable {
    case rest, peek, pop
}

/// Percent growth from the detector's reference radius.
struct Thresholds: Equatable, Codable, Sendable {
    let peek: Double?
    let pop: Double

    init(popOnly: Double) {
        peek = nil
        pop = popOnly
    }

    init(peek: Double = 25, pop: Double = 60) {
        self.peek = peek
        self.pop = pop
    }

    var sensitivity: Sensitivity? {
        Sensitivity.allCases.first { $0.thresholds(peekEnabled: peek != nil) == self }
    }

    func stage(for growth: Double, previous: PressStage, canPop: Bool) -> PressStage {
        // Require a small retreat before rearming a click near its boundary.
        func reached(_ threshold: Double, holding: Bool) -> Bool {
            let release = threshold - min(5, threshold * 0.2)
            return growth >= threshold || (holding && growth >= release)
        }
        if let peek {
            guard reached(peek, holding: previous != .rest) else { return .rest }
            if previous == .rest || !canPop { return .peek }
        }
        if reached(pop, holding: previous == .pop) { return .pop }
        return peek == nil ? .rest : .peek
    }
}

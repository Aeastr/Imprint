import SwiftUI

extension Ink {
    static func color(for stage: PressStage) -> Color {
        switch stage {
        case .rest: signal
        case .peek: peek
        case .pop: pop
        }
    }
}

struct ContactPad: View {
    let trace: TouchTrace?
    let testLabel: TestLabel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var active: Bool { trace?.active == true }
    private var stage: PressStage { active ? trace?.stage ?? .rest : .rest }
    private var progress: Double {
        guard let trace, trace.active, trace.block == nil, !trace.ignoredMovement,
              let growth = trace.usesGeometry ? trace.latest?.score : trace.latest?.pressGrowth else { return 0 }
        return min(1, max(0, growth / trace.thresholds.pop))
    }

    private var prompt: String {
        if !active, testLabel != .none, trace?.cancelled != true {
            return "Next touch · " + testLabel.rawValue
        }
        guard let trace else { return "Touch lightly, then press harder" }
        if !trace.active {
            if trace.cancelled { return "Touch interrupted. Try again." }
            if trace.peak == nil { return "No radius reading. Try another touch." }
            return "Touch again to start a new trace"
        }
        if let block = trace.block { return block.reason.description + ". Lift to try again." }
        if trace.ignoredMovement { return "Finger moved. Lift to try again." }
        if trace.latest?.growth == nil { return "Waiting for a radius reading…" }
        if trace.testLabel != .none {
            return trace.testLabel.rawValue + " · " + stage.rawValue.capitalized
        }
        switch stage {
        case .rest: return "Keep your finger still and press harder"
        case .peek: return "Peek reached. Press further for Pop."
        case .pop: return "Pop! Ease off to try again."
        }
    }

    var body: some View {
        let color = Ink.color(for: stage)
        VStack(spacing: 10) {
            ZStack {
                ContactRings(progress: progress, color: color)
                if active {
                    Circle().fill(color).frame(width: 14, height: 14)
                } else {
                    Image(systemName: "hand.tap")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(Ink.signal)
                        .accessibilityHidden(true)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: progress)
            Text(prompt)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(active ? color : Ink.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        }
    }
}

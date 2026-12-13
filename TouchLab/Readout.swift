import SwiftUI

struct Readout: View {
    let trace: TouchTrace?
    let thresholds: Thresholds
    let compact: Bool
    let number: Int?
    @State private var showRadius = false

    private var sample: Sample? { trace?.displayed }
    private var filtered: Bool { trace?.detection == .filtered || (trace?.detection == .smart && !smart) }
    private var smart: Bool { trace?.usesGeometry == true }
    private var showScore: Bool { smart && !showRadius }
    private var completed: Bool { trace?.active == false }
    private var stage: PressStage { trace?.displayedStage ?? .rest }

    private func number(_ value: Double?) -> String {
        guard let value else { return "—" }
        return value.formatted(.number.precision(.fractionLength(1)))
    }

    private var change: String {
        if showScore {
            let value = completed ? trace?.peakScore?.score : trace?.latest?.score
            return value.map { "\(Int($0.rounded()))%" } ?? "—"
        }
        guard let growth = sample?.pressGrowth else { return "—" }
        let rounded = Int(growth.rounded())
        return (rounded > 0 ? "+" : "") + "\(rounded)%"
    }

    var body: some View {
        VStack(spacing: compact ? 10 : 15) {
            headline
                .padding(.horizontal, 6)

            VStack(spacing: compact ? 10 : 14) {
                RadiusPlot(trace: trace, showScore: showScore)
                HStack(spacing: 26) {
                    let levels = trace?.thresholds ?? thresholds
                    if let peek = levels.peek {
                        levelKey("Peek", value: peek, stage: .peek)
                    }
                    levelKey("Pop", value: levels.pop, stage: .pop)
                }
            }
            .padding(compact ? 14 : 17)
            .background(Ink.panel, in: RoundedRectangle(cornerRadius: 22))

            HStack(spacing: 0) {
                metric(filtered ? "Rest" : "Start", value: trace?.pressBaseline)
                metric(completed ? "Last" : "Peak", value: completed ? trace?.latest?.radius : trace?.peak?.radius)
                metric("Max drift", value: trace?.maxDrift)
            }
        }
        .monospacedDigit()
    }

    private var headline: some View {
        VStack(spacing: 2) {
            HStack {
                Text(completed ? "Peak radius" : "Contact radius")
                Spacer()
                if trace == nil, let number {
                    Text("Last touch #\(number)")
                } else if smart {
                    Button {
                        showRadius.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Text(showScore ? (completed ? "Peak score" : "Press score") : "From start")
                            Image(systemName: "arrow.left.arrow.right").font(.caption)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(showScore ? "Show radius graph" : "Show press score graph")
                } else if trace?.detection == .smart, trace?.baseline != nil {
                    Text("Radius fallback")
                } else {
                    Text(filtered ? "From rest" : "From start")
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Ink.muted)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                let radius = sample.flatMap { $0.radius > 0 ? $0.radius : nil }
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(number(radius))
                        .font(.system(size: compact ? 46 : 54, weight: .medium, design: .rounded))
                    if let sample, radius != nil {
                        Text("pt").font(.headline).foregroundStyle(Ink.muted)
                        Text("± \(number(sample.tolerance))")
                            .font(.subheadline)
                            .foregroundStyle(Ink.muted)
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                Text(change)
                    .font(.system(size: compact ? 28 : 34, weight: .semibold, design: .rounded))
                    .foregroundStyle(Ink.color(for: stage))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.55)
    }

    private func metric(_ name: String, value: Double?) -> some View {
        VStack(spacing: 3) {
            Text(name).font(.caption).foregroundStyle(Ink.muted)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(number(value)).font(.headline)
                if value != nil { Text("pt").font(.caption).foregroundStyle(Ink.muted) }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func levelKey(_ name: String, value: Double, stage: PressStage) -> some View {
        let reached = trace?.displayedStage == stage || trace?.displayedStage == .pop
        let color = Ink.color(for: stage)
        return HStack(spacing: 6) {
            if reached {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(color)
                    .frame(width: 18)
            } else {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 2))
                    path.addLine(to: CGPoint(x: 18, y: 2))
                }
                .stroke(color, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                .frame(width: 18, height: 4)
            }
            Text(smart ? (showScore ? "\(name) \(Int(value))%" : name) : "\(name) +\(Int(value))%")
                .foregroundStyle(reached ? color : Ink.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(.footnote.weight(.medium).monospacedDigit())
        .accessibilityElement(children: .combine)
        .accessibilityValue(reached ? "Reached" : "")
    }
}

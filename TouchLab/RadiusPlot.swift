import SwiftUI

struct RadiusPlot: View {
    let trace: TouchTrace?
    let showScore: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: trace?.active != true)) { _ in
            let elapsed = trace.map {
                $0.duration ?? max(0, ProcessInfo.processInfo.systemUptime - $0.startTime)
            } ?? 0
            let count = trace?.samples.count ?? 0
            let end = trace?.active == true ? max(1, elapsed) : max(0.01, elapsed)
            let scale = trace == nil ? 1 : end
            VStack(spacing: 5) {
                HStack(spacing: 9) {
                    let maximum = ceiling
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(Int(maximum))" + (showScore ? "%" : ""))
                        Spacer(minLength: 0)
                        Text("\(Int(maximum / 2))")
                        Spacer(minLength: 0)
                        Text("0")
                    }
                    .frame(minWidth: 19, alignment: .trailing)
                    .opacity(trace == nil ? 0 : 1)

                    // Read the sample array outside the Canvas callback so observation
                    // also invalidates the graph when an interrupted trace freezes.
                    let samples = trace?.samples ?? []
                    Canvas { context, size in
                        plot(samples, scale: scale, maximum: maximum, in: &context, size: size)
                    }
                    .padding(.vertical, 6)
                }

                HStack {
                    Text("0 s")
                    Spacer()
                    Text(count == 1 ? "1 sample" : "\(count) samples")
                    Spacer()
                    Text("\(scale, specifier: "%.2f") s")
                }
                .padding(.leading, 28)
                .opacity(trace == nil ? 0 : 1)
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(Color.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(showScore ? "Press score over time" : "Contact radius over time")
            .accessibilityValue("\(count) samples over \(elapsed, specifier: "%.2f") seconds")
            .accessibilityHidden(trace == nil)
        }
    }

    private var ceiling: Double {
        if showScore {
            let high = max(trace?.thresholds.pop ?? 0, trace?.peakScore?.score ?? 0)
            return max(100, ceil(high * 1.08 / 20) * 20)
        }
        let target = (trace?.pressBaseline ?? 0) * (1 + (trace?.thresholds.pop ?? 0) / 100)
        let maximum = max(target, trace?.peak?.radius ?? 0)
        return max(40, ceil(maximum * 1.08 / 10) * 10)
    }

    private func plot(_ samples: [Sample], scale: Double, maximum: Double,
                      in context: inout GraphicsContext, size: CGSize) {
        func point(_ sample: Sample) -> CGPoint? {
            guard let value = showScore ? sample.score : (sample.radius > 0 ? sample.radius : nil) else { return nil }
            return CGPoint(x: size.width * sample.elapsed / scale, y: size.height * (1 - value / maximum))
        }
        func rule(_ fraction: Double, color: Color, dash: [CGFloat] = []) {
            let y = size.height * (1 - fraction)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1, dash: dash))
        }
        for tick in 0...4 {
            rule(Double(tick) / 4, color: .primary.opacity(tick.isMultiple(of: 2) ? 0.14 : 0.065))
            var line = Path()
            let x = Double(tick) * size.width / 4
            line.move(to: CGPoint(x: x, y: 0))
            line.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(line, with: .color(.primary.opacity(0.07)), lineWidth: 1)
        }
        guard let trace, let start = trace.pressBaseline else { return }
        if showScore || !trace.usesGeometry {
            func fraction(_ value: Double) -> Double {
                (showScore ? value : start * (1 + value / 100)) / maximum
            }
            if let peek = trace.thresholds.peek {
                rule(fraction(peek), color: Ink.peek.opacity(0.8), dash: [5, 4])
            }
            rule(fraction(trace.thresholds.pop), color: Ink.pop.opacity(0.8), dash: [5, 4])
        }

        var signal = Path()
        var dots = Path()
        var previous: Sample?
        for sample in samples {
            guard let p = point(sample) else { previous = nil; continue }
            if let previous, sample.elapsed - previous.elapsed <= 0.1 {
                signal.addLine(to: p)
            } else {
                signal.move(to: p)
            }
            dots.addEllipse(in: CGRect(x: p.x - 1.2, y: p.y - 1.2, width: 2.4, height: 2.4))
            previous = sample
        }
        context.stroke(signal, with: .color(Ink.signal), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        context.fill(dots, with: .color(Ink.signal))
        let highlighted = showScore && !trace.active ? trace.peakScore : trace.displayed
        if let highlighted, let p = point(highlighted) {
            for r in [7.0, 3.5] {
                let dot = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                context.fill(dot, with: .color(Ink.signal.opacity(r == 7 ? 0.23 : 1)))
            }
        }
        for sample in [trace.firstPeek, trace.firstPop].compactMap({ $0 }) {
            guard let p = point(sample) else { continue }
            let marker = Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
            context.fill(marker, with: .color(Ink.color(for: sample.stage)))
            context.stroke(marker, with: .color(Color(uiColor: .systemBackground)), lineWidth: 1)
        }
    }
}

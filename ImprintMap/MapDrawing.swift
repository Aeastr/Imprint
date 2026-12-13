import SwiftUI

extension Ink {
    static func contact(_ id: Int) -> Color {
        let palette: [Color] = [signal, peek, pop, .cyan, .pink, .yellow, .green, .indigo, .red, .mint]
        return palette[(id - 1) % palette.count]
    }
}

struct MapGrid: View {
    var body: some View {
        Canvas { context, size in
            var dots = Path()
            for x in stride(from: 12.0, through: size.width, by: 24) {
                for y in stride(from: 12.0, through: size.height, by: 24) {
                    dots.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                }
            }
            context.fill(dots, with: .color(Ink.muted.opacity(0.19)))
        }
        .background(Ink.background)
        .accessibilityHidden(true)
    }
}

/// The live map and touch surface share a coordinate space. The same drawing
/// also powers the separate magnifier and the scaled history preview.
struct PrintCanvas: View {
    let marks: [PrintMark]
    var coverage: [FingerTrack] = []
    var recordedSize: CGSize?
    var magnified = false

    var body: some View {
        Canvas { context, size in
            let scale = recordedSize.map { min(size.width / $0.width, size.height / $0.height) } ?? 1
            if let recordedSize {
                context.translateBy(x: (size.width - recordedSize.width * scale) / 2,
                                    y: (size.height - recordedSize.height * scale) / 2)
            }
            for track in coverage {
                let sweep = Path(track.coverage(scale: scale))
                context.fill(sweep, with: .color(Ink.contact(track.id).opacity(0.62)))
            }
            for mark in marks {
                let sample = mark.sample
                let center = magnified ? CGPoint(x: size.width / 2, y: size.height / 2)
                    : CGPoint(x: sample.center.x * scale, y: sample.center.y * scale)
                let color = Ink.contact(mark.id)
                if let shape = sample.printShape, coverage.isEmpty {
                    let zoom = magnified ? min(2, (min(size.width, size.height) - 4) /
                                               (2 * (shape.major + max(0, sample.tolerance)))) : scale
                    if sample.tolerance > 0 {
                        var band = Path(shape.outline(at: center, scale: zoom, adjustment: sample.tolerance))
                        band.addPath(Path(shape.outline(at: center, scale: zoom, adjustment: -sample.tolerance)))
                        context.fill(band, with: .color(color.opacity(0.20)), style: FillStyle(eoFill: true))
                    }
                    let path = Path(shape.outline(at: center, scale: zoom))
                    context.fill(path, with: .color(color.opacity(0.52)))
                    context.stroke(path, with: .color(color), lineWidth: 1.4)
                }
                var cross = Path()
                cross.move(to: CGPoint(x: center.x - 3, y: center.y))
                cross.addLine(to: CGPoint(x: center.x + 3, y: center.y))
                cross.move(to: CGPoint(x: center.x, y: center.y - 3))
                cross.addLine(to: CGPoint(x: center.x, y: center.y + 3))
                context.stroke(cross, with: .color(.white), lineWidth: 1)
                if marks.count > 1, scale == 1 {
                    let offset = max(0, sample.radius) + max(0, sample.tolerance) + 13
                    let label = Text("#\(mark.id)").font(.caption.bold().monospacedDigit()).foregroundColor(color)
                    context.draw(label, at: CGPoint(x: min(max(18, center.x), size.width - 18),
                                                     y: center.y > offset + 16 ? center.y - offset : center.y + offset))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct ContactDetail: View {
    let mark: PrintMark

    private func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    var body: some View {
        let color = Ink.contact(mark.id)
        let sample = mark.sample
        HStack(spacing: 16) {
            PrintCanvas(marks: [mark], magnified: true)
                .frame(width: 88, height: 88)
                .background(Ink.background, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                if let shape = sample.printShape {
                    Text(shape.usesDigitizer ? "#\(mark.id) · Digitizer estimate" : "#\(mark.id) · Radius estimate")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Ink.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(shape.area, format: .number.precision(.fractionLength(0)))
                            .font(.system(size: 34, weight: .medium, design: .rounded))
                            .foregroundStyle(color)
                        Text("pt²").font(.headline).foregroundStyle(Ink.muted)
                    }
                    if shape.usesDigitizer {
                        Text("\(format(2 * shape.major)) × \(format(2 * shape.minor)) pt · \(format(shape.degrees))°")
                    } else {
                        Text("Radius \(format(shape.major)) ± \(format(sample.tolerance)) pt")
                    }
                } else {
                    Text("Contact #\(mark.id)").font(.headline)
                    Text("Position only").foregroundStyle(Ink.muted)
                }
            }
            .font(.footnote)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}

struct MapReadout: View {
    let marks: [PrintMark]

    var body: some View {
        Group {
            if let first = marks.first, marks.count == 1 {
                ContactDetail(mark: first)
            } else {
                VStack(spacing: 7) {
                    HStack {
                        Text("\(marks.count) contacts")
                        Spacer()
                        Text("Est. area (pt²)")
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Ink.muted)
                    HStack(spacing: 3) {
                        ForEach(marks.prefix(5)) { mark in
                            VStack(spacing: 3) {
                                PrintCanvas(marks: [mark], magnified: true)
                                    .frame(height: 54)
                                HStack(spacing: 4) {
                                    Text("#\(mark.id)").foregroundStyle(Ink.contact(mark.id))
                                    if let shape = mark.sample.printShape {
                                        Text(shape.area, format: .number.precision(.fractionLength(0)))
                                    } else {
                                        Text("—")
                                    }
                                }
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .lineLimit(1).minimumScaleFactor(0.6)
                            }
                            .frame(maxWidth: .infinity)
                            .accessibilityElement(children: .combine)
                        }
                        if marks.count > 5 {
                            Text("+\(marks.count - 5)").font(.caption)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(Ink.panel, in: RoundedRectangle(cornerRadius: 22))
        .frame(maxWidth: 440)
    }
}

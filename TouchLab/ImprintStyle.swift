import SwiftUI

enum Ink {
    static let background = Color(red: 0.035, green: 0.052, blue: 0.075)
    static let panel = Color(red: 0.071, green: 0.096, blue: 0.125)
    static let muted = Color(red: 0.63, green: 0.69, blue: 0.75)
    static let signal = Color(red: 0.35, green: 0.96, blue: 0.82)
    static let peek = Color(red: 0.70, green: 0.64, blue: 1)
    static let pop = Color(red: 1, green: 0.68, blue: 0.38)
}

/// The inner contour opens as the contact grows.
nonisolated struct ContactRings: View, Animatable {
    var progress: Double
    var color: Color

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: side / 256, y: side / 256)
            let inner = 39.0 + 34 * progress
            let outer = 108.0
            let gradient = Gradient(colors: [color, color.opacity(0.92), .blue.opacity(0.85)])
            let paint = GraphicsContext.Shading.linearGradient(
                gradient, startPoint: CGPoint(x: -64, y: -70), endPoint: CGPoint(x: 74, y: 96)
            )

            let count = 19
            for index in 0..<count {
                let t = Double(index) / Double(count - 1)
                let bend = sin(t * .pi)
                let radius = inner + (outer - inner) * t
                let w = radius + bend * 7
                let h = radius - bend * 11
                let angle = t * 1.8 + progress * 0.65 - 0.65
                let path = Path(ellipseIn: CGRect(x: -w, y: -h, width: w * 2, height: h * 2))
                    .applying(CGAffineTransform(rotationAngle: angle))
                context.opacity = 0.88 - t * 0.62 + progress * 0.22
                context.stroke(path, with: paint, lineWidth: 1.2)
            }
            context.opacity = 1
            let disk = Path(ellipseIn: CGRect(x: -inner, y: -inner, width: inner * 2, height: inner * 2))
            context.fill(disk, with: .color(color.opacity(0.08 + progress * 0.27)))
        }
        .accessibilityHidden(true)
    }
}

import SwiftUI
import UIKit

/// A transparent UIKit surface keeps the full touch stream underneath the SwiftUI readouts.
struct TouchSurface: UIViewRepresentable {
    let thresholds: Thresholds
    let display: TouchDisplay
    let detection: PressDetection
    let testLabel: TestLabel
    let haptics: Bool
    @Binding var trace: TouchTrace?
    let didFinish: (TraceExport) -> Void

    func makeUIView(context: Context) -> SurfaceView {
        let view = SurfaceView()
        view.isExclusiveTouch = true
        view.isMultipleTouchEnabled = true
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Touch pad"
        view.accessibilityHint = "Touch lightly, then press harder without lifting your finger."
        view.accessibilityTraits = .allowsDirectInteraction
        return view
    }

    func updateUIView(_ view: SurfaceView, context: Context) {
        view.thresholds = thresholds
        view.display = display
        view.detection = detection
        view.testLabel = testLabel
        view.haptics = haptics
        view.didBegin = { trace = $0 }
        view.didFinish = didFinish
    }

    final class SurfaceView: UIView {
        var thresholds = Thresholds()
        var display = TouchDisplay.standard
        var detection = PressDetection.smart
        var testLabel = TestLabel.none
        var haptics = true
        var didBegin: ((TouchTrace) -> Void)?
        var didFinish: ((TraceExport) -> Void)?
        private var contact: TouchTrace?
        private var primary: ObjectIdentifier?
        private var fingers: Set<ObjectIdentifier> = []
        private lazy var peek = UIImpactFeedbackGenerator(style: .light, view: self)
        private lazy var click = UIImpactFeedbackGenerator(style: .rigid, view: self)

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            let incoming = touches.filter { $0.type == .direct }.sorted {
                if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
                return $0.preciseLocation(in: self).y < $1.preciseLocation(in: self).y
            }
            guard let finger = incoming.first else { return }
            let wasEmpty = fingers.isEmpty
            fingers.formUnion(incoming.map(ObjectIdentifier.init))
            guard wasEmpty else {
                contact?.additionalContact(at: finger.timestamp)
                return
            }
            primary = ObjectIdentifier(finger)
            let readings = readings(for: finger, in: event)
            let first = readings.first ?? finger
            let startedAt = Date(timeIntervalSinceNow: first.timestamp - ProcessInfo.processInfo.systemUptime)
            let trace = TouchTrace(thresholds: thresholds, startTime: first.timestamp,
                                   origin: first.preciseLocation(in: nil), display: display, startedAt: startedAt,
                                   detection: detection, testLabel: testLabel)
            contact = trace
            if incoming.count > 1 { trace.additionalContact(at: incoming[1].timestamp) }
            if haptics {
                if thresholds.peek != nil { peek.prepare() }
                click.prepare()
            }
            record(readings, finger: finger, event: event)
            didBegin?(trace)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let finger = touches.first(where: { ObjectIdentifier($0) == primary }) else { return }
            record(readings(for: finger, in: event), finger: finger, event: event)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            fingers.subtract(touches.map(ObjectIdentifier.init))
            guard let finger = touches.first(where: { ObjectIdentifier($0) == primary }) else { return }
            // A final batch can contain movements from just before liftoff.
            record(readings(for: finger, in: event).filter { $0.phase == .moved },
                   finger: finger, event: nil, feedback: false)
            finish(at: finger.timestamp, cancelled: false)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            fingers.subtract(touches.map(ObjectIdentifier.init))
            guard let finger = touches.first(where: { ObjectIdentifier($0) == primary }) else { return }
            finish(at: finger.timestamp, cancelled: true)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                fingers.removeAll()
                finish(at: ProcessInfo.processInfo.systemUptime, cancelled: true)
            }
        }

        private func finish(at time: TimeInterval, cancelled: Bool) {
            guard let finished = contact else { return }
            primary = nil
            contact = nil
            finished.finish(time: time, cancelled: cancelled)
            if let recording = TraceExport(finished) { didFinish?(recording) }
        }

        private func readings(for touch: UITouch, in event: UIEvent?) -> [UITouch] {
            guard var batch = event?.coalescedTouches(for: touch), !batch.isEmpty else { return [touch] }
            // The original current touch retains its own HID association.
            batch[batch.count - 1] = touch
            return batch
        }

        private func record(_ readings: [UITouch], finger: UITouch, event: UIEvent?, feedback: Bool = true) {
            guard let contact, let eventTime = readings.last?.timestamp else { return }
            var impact: PressStage?
            for reading in readings {
                let hid = contact.detection == .smart
                    ? Digitizer.shared?.reading(for: reading, event: reading === finger ? event : nil) : nil
                let crossed = contact.record(time: reading.timestamp, radius: reading.majorRadius,
                                             tolerance: reading.majorRadiusTolerance,
                                             position: reading.preciseLocation(in: nil), eventTime: eventTime,
                                             digitizer: hid, lifting: !feedback)
                if impact == nil { impact = crossed }
            }
            guard haptics, feedback, contact.block == nil, let impact else { return }
            let generator = impact == .peek ? peek : click
            generator.impactOccurred()
            generator.prepare()
        }
    }
}

import SwiftUI
import UIKit

struct MapSurface: UIViewRepresentable {
    let didChange: ([PrintMark]) -> Void
    let didFinish: (FingerMap) -> Void

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isMultipleTouchEnabled = true
        view.isExclusiveTouch = true
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Contact map"
        view.accessibilityHint = "Place one or more fingers on the screen. Lift to save."
        view.accessibilityTraits = .allowsDirectInteraction
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        view.didChange = didChange
        view.didFinish = didFinish
    }

    final class Surface: UIView {
        var didChange: (([PrintMark]) -> Void)?
        var didFinish: ((FingerMap) -> Void)?
        private var capture: MapCapture?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            let fingers = touches.filter { $0.type == .direct }.sorted {
                if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
                return $0.preciseLocation(in: self).x < $1.preciseLocation(in: self).x
            }
            guard !fingers.isEmpty else { return }
            let batches = fingers.map { ($0, readings($0, event)) }
            if capture == nil, let origin = batches.compactMap({ $0.1.first?.timestamp }).min() {
                let date = Date(timeIntervalSinceNow: origin - ProcessInfo.processInfo.systemUptime)
                capture = MapCapture(origin: origin, date: date, size: bounds.size, scale: traitCollection.displayScale)
            }
            for (finger, batch) in batches {
                capture?.begin(ObjectIdentifier(finger))
                record(finger, batch: batch, event: event)
            }
            publish()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for finger in touches where finger.type == .direct {
                record(finger, batch: readings(finger, event), event: event)
            }
            publish()
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            finish(touches, event: event, cancelled: false)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            finish(touches, event: event, cancelled: true)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { interrupt() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if capture != nil, capture?.size != bounds.size { interrupt() }
        }

        private func interrupt() {
            capture?.interrupt(at: ProcessInfo.processInfo.systemUptime)
            publish()
        }

        private func finish(_ touches: Set<UITouch>, event: UIEvent?, cancelled: Bool) {
            for finger in touches where finger.type == .direct {
                // UIKit can include real movements in the final batch. The
                // lift itself is an endpoint, never a zero-sized footprint.
                let moves = readings(finger, event).filter { $0.phase == .moved }
                record(finger, batch: moves, event: nil)
                capture?.end(ObjectIdentifier(finger), at: finger.timestamp, cancelled: cancelled)
            }
            publish()
        }

        private func readings(_ touch: UITouch, _ event: UIEvent?) -> [UITouch] {
            guard var batch = event?.coalescedTouches(for: touch), !batch.isEmpty else { return [touch] }
            // Use the original current UITouch for its associated HID event.
            batch[batch.count - 1] = touch
            return batch
        }

        private func record(_ finger: UITouch, batch: [UITouch], event: UIEvent?) {
            for reading in batch {
                let hid = Digitizer.shared?.reading(for: reading, event: reading === finger ? event : nil)
                capture?.record(ObjectIdentifier(finger), at: reading.timestamp, center: reading.preciseLocation(in: self),
                                radius: reading.majorRadius, tolerance: reading.majorRadiusTolerance, digitizer: hid)
            }
        }

        private func publish() {
            if let map = capture?.finished {
                capture = nil
                didFinish?(map)
            } else if let capture {
                didChange?(capture.marks)
            }
        }
    }
}

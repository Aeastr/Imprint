import Foundation

/// One recording spans the first touchdown through the last lift. Object
/// identities are transient and never enter saved maps or exported data.
struct MapCapture {
    private let origin: TimeInterval
    private var recording: FingerMap
    private var active: [ObjectIdentifier: Int] = [:]

    init(origin: TimeInterval, date: Date, size: CGSize, scale: Double) {
        self.origin = origin
        recording = FingerMap(startedAt: date, size: size, scale: scale)
    }

    var size: CGSize { recording.size }

    var marks: [PrintMark] {
        active.values.sorted().compactMap {
            let track = recording.tracks[$0]
            guard let sample = track.samples.last else { return nil }
            return PrintMark(id: track.id, sample: sample)
        }
    }

    var finished: FingerMap? { active.isEmpty && !recording.tracks.isEmpty ? recording : nil }

    mutating func begin(_ key: ObjectIdentifier) {
        guard active[key] == nil else { return }
        let index = recording.tracks.count
        active[key] = index
        recording.tracks.append(FingerTrack(id: index + 1))
    }

    mutating func record(_ key: ObjectIdentifier, at time: TimeInterval, center: CGPoint,
                         radius: Double, tolerance: Double, digitizer: DigitizerReading?) {
        guard let index = active[key], time.isFinite, center.x.isFinite, center.y.isFinite else { return }
        let elapsed = time - origin
        let previous = recording.tracks[index].samples.last
        guard elapsed >= (previous?.time ?? 0) else { return }
        let sample = MapSample(time: elapsed, center: center, radius: radius.isFinite ? radius : 0,
                               tolerance: tolerance.isFinite ? tolerance : 0, digitizer: digitizer)
        if sample != previous { recording.tracks[index].samples.append(sample) }
    }

    mutating func end(_ key: ObjectIdentifier, at time: TimeInterval, cancelled: Bool) {
        guard let index = active.removeValue(forKey: key) else { return }
        let last = recording.tracks[index].samples.last?.time ?? 0
        recording.tracks[index].end = max(last, time - origin)
        recording.tracks[index].cancelled = cancelled
    }

    mutating func interrupt(at time: TimeInterval) {
        for key in active.keys { end(key, at: time, cancelled: true) }
    }
}

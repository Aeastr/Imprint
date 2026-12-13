import CoreGraphics
import Foundation

struct Footprint: Sendable {
    let major: Double
    let minor: Double
    let degrees: Double
    let usesDigitizer: Bool

    var area: Double { .pi * major * minor }

    init?(radius: Double, digitizer: DigitizerReading?) {
        guard radius.isFinite, radius > 0 else { return nil }
        major = radius
        // Avoid assuming any particular HID unit or display pixel density.
        if let digitizer, digitizer.usableAxes {
            minor = radius * (digitizer.minor / digitizer.major)
            degrees = digitizer.twist
            usesDigitizer = true
        } else {
            minor = radius
            degrees = 0
            usesDigitizer = false
        }
    }

    func outline(at center: CGPoint, scale: CGFloat = 1, adjustment: Double = 0) -> CGPath {
        let a = max(0, major + adjustment) * scale
        let b = a * minor / major
        var transform = CGAffineTransform(translationX: center.x, y: center.y)
            .rotated(by: degrees * .pi / 180)
        return CGPath(ellipseIn: CGRect(x: -a, y: -b, width: 2 * a, height: 2 * b), transform: &transform)
    }
}

struct MapSample: Codable, Equatable, Sendable {
    let time: TimeInterval
    let center: CGPoint
    let radius: Double
    let tolerance: Double
    let digitizer: DigitizerReading?

    var printShape: Footprint? { Footprint(radius: radius, digitizer: digitizer) }
}

struct PrintMark: Identifiable, Sendable {
    let id: Int
    let sample: MapSample
}

struct FingerTrack: Codable, Identifiable, Sendable {
    let id: Int
    var samples: [MapSample] = []
    var end: TimeInterval?
    var cancelled = false

    var lastPrint: MapSample? { samples.last { $0.printShape != nil } ?? samples.last }
    var peak: MapSample? {
        samples.max { ($0.printShape?.area ?? 0) < ($1.printShape?.area ?? 0) }
    }

    /// A single nonzero fill gives all sampled footprints equal weight and
    /// preserves gaps between them. Never draw across an unsampled interval.
    func coverage(scale: CGFloat) -> CGPath {
        let sweep = CGMutablePath()
        for sample in samples {
            guard let shape = sample.printShape else { continue }
            let center = CGPoint(x: sample.center.x * scale, y: sample.center.y * scale)
            sweep.addPath(shape.outline(at: center, scale: scale))
        }
        return sweep
    }

    func sample(at time: TimeInterval) -> MapSample? {
        guard let first = samples.first, time >= first.time, time <= (end ?? .infinity) else { return nil }
        // Scrub to the most recent measurement without interpolating a shape.
        var low = 0
        var high = samples.count
        while low < high {
            let middle = (low + high) / 2
            if samples[middle].time <= time { low = middle + 1 } else { high = middle }
        }
        return samples[low - 1]
    }
}

struct FingerMap: Recording {
    let startedAt: Date
    let size: CGSize
    let scale: Double
    var tracks: [FingerTrack] = []

    var duration: TimeInterval { tracks.compactMap(\.end).max() ?? 0 }
    var interrupted: Bool { tracks.contains(where: \.cancelled) }
    var sampleCount: Int { tracks.reduce(0) { $0 + $1.samples.count } }

    func marks(_ select: (FingerTrack) -> MapSample?) -> [PrintMark] {
        tracks.compactMap { track in select(track).map { PrintMark(id: track.id, sample: $0) } }
    }

    static let csvName = "Imprint Map.csv"
    static let noun = "map"
    static let plural = "maps"
    static let columns = "map_id,contact_id,started_at_utc,width_pt,height_pt,scale,event,time_s,session_time_s,"
        + "x_pt,y_pt,radius_pt,tolerance_pt,source,minor_pt,rotation_deg,estimated_area_pt2,"
        + "hid_major,hid_minor,hid_twist,hid_quality,hid_density,hid_irregularity,hid_accuracy\r\n"

    func rows(number: Int, since start: Date) -> String {
        let timestamp = startedAt.ISO8601Format(.init(includingFractionalSeconds: true))
        let offset = startedAt.timeIntervalSince(start)
        var output = ""
        for track in tracks {
            let metadata = "\(number),\(track.id),\(timestamp),\(size.width),\(size.height),\(scale)"
            for (i, sample) in track.samples.enumerated() {
                let shape = sample.printShape
                let hid = sample.digitizer
                let source = shape.map { $0.usesDigitizer ? "digitizer" : "uikit" } ?? "position"
                let event = i == 0 ? "began" : "sample"
                output += "\(metadata),\(event),\(sample.time),\(offset + sample.time),"
                output += "\(sample.center.x),\(sample.center.y),\(sample.radius),\(sample.tolerance),\(source),"
                let values = [shape?.minor, shape?.degrees, shape?.area,
                              hid?.major, hid?.minor, hid?.twist, hid?.quality,
                              hid?.density, hid?.irregularity, hid?.accuracy]
                output += values.map { $0.map { String($0) } ?? "" }.joined(separator: ",") + "\r\n"
            }
            if let end = track.end {
                output += "\(metadata),\(track.cancelled ? "cancelled" : "ended"),\(end),\(offset + end)"
                output += String(repeating: ",", count: 15) + "\r\n"
            }
        }
        return output
    }
}

typealias MapHistory = RecordingHistory<FingerMap>
typealias SavedMap = SavedRecording<FingerMap>

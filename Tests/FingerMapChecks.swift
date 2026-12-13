import CoreGraphics
import Foundation

@main
struct FingerMapChecks {
    static let oval = DigitizerReading(major: 5, minor: 3, twist: 75, quality: 1.5,
                                       density: 1.3, irregularity: 0.02, accuracy: 0.5)
    static let date = Date(timeIntervalSince1970: 1_700_000_000)
    static let size = CGSize(width: 390, height: 844)

    @MainActor static func main() throws {
        footprints()
        drawnArea()
        let map = multiTouch()
        singleTouch()
        try persistence(map)
        print("All Imprint Map checks passed.")
    }

    static func drawnArea() {
        let vertical = DigitizerReading(major: 5, minor: 3, twist: 90, quality: 1,
                                        density: 1, irregularity: 0, accuracy: 0)
        let center = CGPoint(x: 100.5, y: 205.25)
        let printShape = Footprint(radius: 20, digitizer: vertical)!
        let bounds = printShape.outline(at: center).boundingBoxOfPath
        precondition(abs(bounds.midX - center.x) < 0.001 && abs(bounds.midY - center.y) < 0.001)
        precondition(abs(bounds.width - 24) < 0.001 && abs(bounds.height - 40) < 0.001)

        let points = [CGPoint(x: 20, y: 20), CGPoint(x: 35, y: 20),
                      CGPoint(x: 35, y: 35), CGPoint(x: 120, y: 120)]
        let samples = points.enumerated().map { i, point in
            MapSample(time: Double(i), center: point, radius: 10, tolerance: 2, digitizer: nil)
        }
        let track = FingerTrack(id: 1, samples: samples)
        let coverage = track.coverage(scale: 1)
        precondition(coverage.contains(CGPoint(x: 28, y: 20))) // Overlap stays filled.
        precondition(!coverage.contains(CGPoint(x: 20, y: 35))) // Inside the bend.
        precondition(!coverage.contains(CGPoint(x: 80, y: 80))) // Unsampled jump.
        precondition(!coverage.contains(CGPoint(x: 9, y: 20))) // Tolerance stays separate.
        precondition(track.coverage(scale: 0.5).contains(CGPoint(x: 60, y: 60)))
    }

    static func footprints() {
        let printShape = Footprint(radius: 20, digitizer: oval)!
        precondition(printShape.major == 20 && printShape.minor == 12 && printShape.usesDigitizer)
        precondition(printShape.degrees == 75 && abs(printShape.area - 240 * .pi) < 0.0001)
        precondition(Footprint(radius: 0, digitizer: oval) == nil)
        precondition(Footprint(radius: .nan, digitizer: oval) == nil)
        for (minor, angle) in [(0.0, 0.0), (6, 0), (.nan, 0), (3, .infinity), (4, 361)] {
            let invalid = DigitizerReading(major: 5, minor: minor, twist: angle, quality: 0,
                                           density: 0, irregularity: 0, accuracy: 0)
            let shape = Footprint(radius: 10, digitizer: invalid)!
            precondition(!shape.usesDigitizer && shape.minor == 10 && shape.degrees == 0)
            precondition(abs(shape.area - 100 * .pi) < 0.0001)
        }
    }

    static func multiTouch() -> FingerMap {
        let one = NSObject(), two = NSObject()
        let a = ObjectIdentifier(one), b = ObjectIdentifier(two)
        var capture = MapCapture(origin: 10, date: date, size: size, scale: 3)
        let left = CGPoint(x: 42.5, y: 110)
        let right = CGPoint(x: 261, y: 486)
        capture.begin(a)
        capture.record(a, at: 10, center: left, radius: 0, tolerance: 0, digitizer: nil)
        capture.record(a, at: 10.25, center: left, radius: 20, tolerance: 1, digitizer: oval)
        capture.record(a, at: 10.25, center: left, radius: 20, tolerance: 1, digitizer: oval)
        capture.record(a, at: 10.125, center: left, radius: 45, tolerance: 1, digitizer: nil)
        capture.begin(b)
        capture.record(b, at: 10.5, center: right, radius: 15, tolerance: 1, digitizer: nil)
        capture.record(a, at: 10.75, center: right, radius: 12, tolerance: 2, digitizer: oval)
        capture.record(b, at: 10.75, center: left, radius: 16, tolerance: 1, digitizer: nil)
        precondition(capture.marks.map(\.id) == [1, 2])
        precondition(capture.marks.map(\.sample.center) == [right, left])
        capture.end(a, at: 11, cancelled: false)
        capture.record(a, at: 11.125, center: left, radius: 32, tolerance: 1, digitizer: nil)
        precondition(capture.finished == nil && capture.marks.map(\.id) == [2])
        capture.begin(a) // A new contact may reuse a released UITouch address.
        capture.record(a, at: 11.25, center: left, radius: 8, tolerance: 1, digitizer: nil)
        precondition(capture.marks.map(\.id) == [2, 3])
        capture.interrupt(at: 12)
        let map = capture.finished!
        precondition(map.duration == 2 && map.sampleCount == 6 && map.interrupted)
        precondition(map.tracks.map(\.cancelled) == [false, true, true])
        precondition(map.marks { $0.peak }.map(\.sample.radius) == [20, 16, 8])
        precondition(map.marks { $0.lastPrint }.map(\.sample.radius) == [12, 16, 8])
        precondition(map.marks { $0.sample(at: 0.4) }.map(\.id) == [1])
        precondition(map.marks { $0.sample(at: 0.6) }.map(\.sample.center) == [left, right])
        precondition(map.marks { $0.sample(at: 1.25) }.map(\.id) == [2, 3])
        return map
    }

    static func singleTouch() {
        let finger = NSObject()
        let key = ObjectIdentifier(finger)
        var capture = MapCapture(origin: 1, date: date, size: size, scale: 2)
        capture.begin(key)
        capture.record(key, at: 1, center: .zero, radius: 19, tolerance: 1, digitizer: oval)
        capture.record(key, at: 1.5, center: .zero, radius: 16, tolerance: 1, digitizer: nil)
        capture.record(key, at: 2, center: .zero, radius: 0, tolerance: 0, digitizer: nil)
        capture.end(key, at: 1.75, cancelled: false)
        let map = capture.finished!
        precondition(!map.interrupted && map.duration == 1 && map.tracks.count == 1)
        let track = map.tracks[0]
        precondition(track.samples.count == 3 && track.lastPrint?.radius == 16)
        precondition(track.peak?.radius == 16) // Largest area can have a smaller major radius.
        precondition(track.sample(at: 1)?.printShape == nil)
    }

    @MainActor static func persistence(_ map: FingerMap) throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let history = MapHistory(directory: folder)
        precondition(history.append(map) == 1 && history.problem == nil)
        let reloaded = MapHistory(directory: folder)
        let saved = try reloaded.entries[0].load()
        precondition(saved.size == size && saved.scale == 3 && saved.startedAt == date)
        precondition(saved.tracks[0].samples == map.tracks[0].samples)
        let url = folder.appending(path: "maps.csv")
        try RecordingExport(entries: reloaded.entries).write(to: url)
        let text = try String(contentsOf: url, encoding: .utf8)
        let rows = text.split(whereSeparator: \.isNewline).map { $0.split(separator: ",", omittingEmptySubsequences: false) }
        precondition(rows.count == 10 && rows.allSatisfy { $0.count == 24 })
        precondition(rows[1][13] == "position" && rows[1][16].isEmpty)
        precondition(rows[2][13] == "digitizer" && rows[2][14] == "12.0" && rows[2][19] == "75.0")
        precondition(rows[4][6] == "ended" && rows[4][7] == "1.0" && rows[4][9].isEmpty)
        precondition(rows[5][1] == "2" && rows[5][7] == "0.5" && rows[5][13] == "uikit")
        precondition(rows[7][6] == "cancelled" && rows[9][6] == "cancelled")
        try reloaded.delete(ids: [1])
        precondition(MapHistory(directory: folder).entries.isEmpty)
    }
}

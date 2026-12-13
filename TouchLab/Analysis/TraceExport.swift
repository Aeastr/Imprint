import Foundation

struct TraceExport: Codable, Sendable {
    let startedAt: Date
    let samples: [Sample]
    let thresholds: Thresholds
    let display: TouchDisplay
    let duration: TimeInterval
    let cancelled: Bool
    // Existing on-device recordings predate the filter and trial labels.
    let detection: PressDetection?
    let testLabel: TestLabel?
    let usesGeometry: Bool?
    let block: PressBlock?
    let secondContactTime: TimeInterval?

    init?(_ trace: TouchTrace?) {
        guard let trace, let duration = trace.duration else { return nil }
        self.startedAt = trace.startedAt
        self.samples = trace.samples
        self.thresholds = trace.thresholds
        self.display = trace.display
        self.duration = duration
        self.cancelled = trace.cancelled
        self.detection = trace.detection
        self.testLabel = trace.testLabel
        self.usesGeometry = trace.usesGeometry
        self.block = trace.block
        self.secondContactTime = trace.secondContactTime
    }

    static let columns = "event,time_s,radius_pt,tolerance_pt,change_pct,dx_pt,dy_pt,drift_pt,stage,"
        + "peek_pct,pop_pct,mode,sensitivity,display,touch_id,started_at_utc,session_time_s,"
        + "detector,test_label,event_time_s,press_baseline_pt,press_change_pct,"
        + "input,minor_pt,estimated_area_pt2,hid_major,hid_minor,hid_twist,hid_quality,hid_density,"
        + "hid_irregularity,hid_accuracy,score_pct,blocked_by,blocked_at_s,second_contact_s\r\n"

    // The time column resets on every touchdown. Session time includes the
    // pauses between touches, relative to the first touch in this export.
    func rows(number: Int, since start: Date) -> String {
        let timestamp = startedAt.ISO8601Format(.init(includingFractionalSeconds: true))
        let offset = startedAt.timeIntervalSince(start)
        let mode = thresholds.peek == nil ? "pop_only" : "peek_and_pop"
        let peek = thresholds.peek.map { String($0) } ?? ""
        let preset = thresholds.sensitivity?.rawValue ?? "Custom"
        let settings = "\(peek),\(thresholds.pop),\(mode),\(preset),\(display.rawValue)"
        let metadata = "\(settings),\(number),\(timestamp)"
        let trial = "\((detection ?? .original).rawValue),\((testLabel ?? .none).rawValue)"
        let input = usesGeometry == true ? "digitizer" : "radius"
        let stop = block.map { "\($0.reason.rawValue),\($0.elapsed)" } ?? ","
        let second = secondContactTime.map { String($0) } ?? ""
        var startRadius: Double?
        var output = ""
        for sample in samples {
            if startRadius == nil, sample.radius > 0 { startRadius = sample.radius }
            let change = sample.growth.map { String($0) } ?? ""
            let stage = sample.growth == nil ? "" : sample.stage.rawValue
            let event = sample.eventElapsed.map { String($0) } ?? ""
            let baseline = (sample.reference ?? startRadius).map { String($0) } ?? ""
            let pressChange = sample.pressGrowth.map { String($0) } ?? ""
            output += "sample,\(sample.elapsed),\(sample.radius),\(sample.tolerance),\(change),"
            output += "\(sample.dx),\(sample.dy),\(sample.drift),\(stage),\(metadata),\(offset + sample.elapsed),"
            output += "\(trial),\(event),\(baseline),\(pressChange),\(input),"
            let hid = sample.digitizer
            let shape = ContactShape(radius: sample.radius, reading: hid)
            let fields = [shape?.minor, shape?.area, hid?.major, hid?.minor, hid?.twist,
                          hid?.quality, hid?.density, hid?.irregularity, hid?.accuracy, sample.score]
            output += fields.map { $0.map { String($0) } ?? "" }.joined(separator: ",")
            let stopped = block.map { sample.elapsed >= $0.elapsed } ?? false
            let overlapped = secondContactTime.map { sample.elapsed >= $0 } ?? false
            output += ",\(stopped ? stop : ","),\(overlapped ? second : "")\r\n"
        }
        output += "\(cancelled ? "cancelled" : "ended"),\(duration),,,,,,,,\(metadata),\(offset + duration),\(trial),,,,\(input)"
        output += String(repeating: ",", count: 11) + stop + "," + second + "\r\n"
        return output
    }
}

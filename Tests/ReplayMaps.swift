import CoreGraphics
import Foundation

/// Replay the unquoted CSVs from Imprint Map and Imprint Lab. Map samples
/// lack event timestamps. Lab exports preserve UIKit batching and overlap.
@main
struct ReplayMaps {
    struct Row {
        let contact: Int
        let time: Double
        let event: String
        let fields: [String: String]

        func number(_ key: String) throws -> Double {
            guard let value = Double(fields[key] ?? ""), value.isFinite else { throw InvalidMap() }
            return value
        }

        var position: CGPoint {
            get throws {
                if fields["touch_id"] != nil { return try CGPoint(x: number("dx_pt"), y: number("dy_pt")) }
                return try CGPoint(x: number("x_pt"), y: number("y_pt"))
            }
        }

        var reading: DigitizerReading? {
            get throws {
                guard fields["hid_major"]?.isEmpty == false else { return nil }
                return try DigitizerReading(major: number("hid_major"), minor: number("hid_minor"),
                                            twist: number("hid_twist"), quality: number("hid_quality"),
                                            density: number("hid_density"), irregularity: number("hid_irregularity"),
                                            accuracy: number("hid_accuracy"))
            }
        }

        func thresholds(peek: Bool) throws -> Thresholds {
            let preset = Sensitivity(rawValue: fields["sensitivity"] ?? "") ?? .medium
            guard fields["touch_id"] != nil else { return preset.thresholds(peekEnabled: peek) }
            let pop = try number("pop_pct")
            let light = Double(fields["peek_pct"] ?? "")
            if !peek { return Thresholds(popOnly: light ?? pop) }
            if let light { return Thresholds(peek: light, pop: pop) }
            return Thresholds(peek: pop, pop: max(pop + 5, preset.levels.pop))
        }
    }

    struct InvalidMap: Error {}

    static func main() throws {
        guard CommandLine.arguments.count > 1 else {
            print("Pass one or more Imprint Map or Imprint Lab exports.")
            return
        }
        for path in CommandLine.arguments.dropFirst() {
            let url = URL(fileURLWithPath: path)
            let contents = try String(contentsOf: url, encoding: .utf8)
            let lines = contents.split(whereSeparator: { $0.isNewline })
            guard let header = lines.first else { throw InvalidMap() }
            let keys = header.split(separator: ",").map(String.init)
            guard Set(keys).count == keys.count else { throw InvalidMap() }
            let isLab = keys.contains("touch_id")
            var groups: [Int: [Row]] = [:]
            for line in lines.dropFirst() {
                let values = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
                guard values.count == keys.count else { throw InvalidMap() }
                let fields = Dictionary(uniqueKeysWithValues: zip(keys, values))
                guard let id = Int(fields[isLab ? "touch_id" : "map_id"] ?? ""),
                      let contact = Int(isLab ? "1" : fields["contact_id"] ?? ""),
                      let time = Double(fields["time_s"] ?? ""), let event = fields["event"] else {
                    throw InvalidMap()
                }
                groups[id, default: []].append(Row(contact: contact, time: time, event: event, fields: fields))
            }
            print(url.lastPathComponent, "•", groups.count, isLab ? "touches" : "maps")
            print("ID | Filtered Pop only | Smart Pop only | Smart Peek and Pop | Smart stop")
            for id in groups.keys.sorted() {
                guard let rows = groups[id] else { continue }
                let original = try replay(rows, peek: false, detection: .filtered)
                let single = try replay(rows, peek: false, detection: .smart)
                let both = try replay(rows, peek: true, detection: .smart)
                print(id, "|", original.clicks, "|", single.clicks, "|", both.clicks, "|", single.stop)
            }
        }
    }

    static func replay(_ rows: [Row], peek: Bool, detection: PressDetection) throws -> (clicks: String, stop: String) {
        let primary = rows.filter { $0.contact == 1 }
        guard let first = primary.first, first.event == "began" || first.event == "sample" else { throw InvalidMap() }
        var overlap = rows.compactMap { row -> Double? in
            if row.contact != 1 && row.event == "began" { return row.time }
            return Double(row.fields["second_contact_s"] ?? "")
        }.min()
        let trace = TouchTrace(thresholds: try first.thresholds(peek: peek),
                               startTime: first.time, origin: try first.position,
                               display: TouchDisplay(rawValue: first.fields["display"] ?? "") ?? .standard,
                               detection: detection)
        var clicks: [String] = []
        for row in primary {
            if let start = overlap, row.time >= start {
                trace.additionalContact(at: start)
                overlap = nil
            }
            if row.event == "ended" || row.event == "cancelled" {
                trace.finish(time: row.time, cancelled: row.event == "cancelled")
                continue
            }
            let wasPop = trace.stage == .pop
            let millis = Int((row.time * 1000).rounded())
            if let stage = try trace.record(time: row.time, radius: row.number("radius_pt"),
                                            tolerance: row.number("tolerance_pt"), position: row.position,
                                            eventTime: Double(row.fields["event_time_s"] ?? ""), digitizer: row.reading) {
                clicks.append("\(stage.rawValue)@\(millis)")
            } else if wasPop && trace.stage != .pop && trace.block == nil {
                clicks.append("release@\(millis)")
            }
        }
        guard !trace.active else { throw InvalidMap() }
        return (clicks.isEmpty ? "–" : clicks.joined(separator: " "),
                trace.block?.reason.rawValue ?? (trace.usesGeometry ? "–" : "radius"))
    }
}

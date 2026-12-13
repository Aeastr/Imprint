import Foundation

extension TraceExport: Recording {
    static let csvName = "Imprint Lab.csv"
    static let noun = "touch"
    static let plural = "touches"
}

typealias SavedTouch = SavedRecording<TraceExport>
typealias TouchHistory = RecordingHistory<TraceExport>
typealias HistoryExport = RecordingExport<TraceExport>

extension RecordingHistory where Value == TraceExport {
    convenience init() {
        self.init(directory: URL.applicationSupportDirectory.appending(path: "TouchHistory"))
    }
}

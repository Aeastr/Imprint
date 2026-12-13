import Foundation
import Observation

protocol Recording: Codable, Sendable {
    static var noun: String { get }
    static var plural: String { get }
    static var csvName: String { get }
    static var columns: String { get }
    var startedAt: Date { get }
    func rows(number: Int, since start: Date) -> String
}

/// Only filenames are indexed at launch. Full samples are loaded for the
/// visible history rows, the selected trace or one CSV block at a time.
struct SavedRecording<Value: Recording>: Identifiable, Sendable {
    let id: Int
    let url: URL
    fileprivate var pending: Value?

    func load() throws -> Value {
        if let pending { return pending }
        return try PropertyListDecoder().decode(Value.self, from: Data(contentsOf: url))
    }

    fileprivate mutating func save() throws {
        guard let pending else { return }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(pending).write(to: url, options: .atomic)
        self.pending = nil
    }
}

@MainActor
@Observable
final class RecordingHistory<Value: Recording> {
    private let directory: URL
    private(set) var entries: [SavedRecording<Value>] = []
    private var opened = false
    private var lastNumber = 0
    private var counterURL: URL { directory.appending(path: "last-number") }
    var problem: String?

    init(directory: URL) {
        self.directory = directory
        open()
    }

    private func open() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            let stored = files.compactMap { url -> SavedRecording<Value>? in
                guard url.pathExtension == "plist",
                      let id = Int(url.deletingPathExtension().lastPathComponent) else { return nil }
                return SavedRecording<Value>(id: id, url: url)
            }.sorted { $0.id < $1.id }
            lastNumber = stored.last?.id ?? 0
            if FileManager.default.fileExists(atPath: counterURL.path) {
                let retired = try String(contentsOf: counterURL, encoding: .utf8)
                lastNumber = max(Int(retired) ?? 0, lastNumber)
            }
            let waiting = entries.compactMap(\.pending)
            entries = stored
            opened = true
            for recording in waiting { append(recording) }
        } catch {
            problem = "History couldn’t open. New \(Value.plural) will stay in memory until you retry."
        }
    }

    @discardableResult
    func append(_ recording: Value) -> Int {
        lastNumber += 1
        let id = lastNumber
        var item = SavedRecording<Value>(id: id, url: directory.appending(path: "\(id).plist"), pending: recording)
        if opened {
            do { try item.save() }
            catch { problem = "\(Value.noun.capitalized) #\(id) is in memory. Retry saving or share it before closing the app." }
        }
        entries.append(item)
        return id
    }

    /// Delete only the recordings named when the confirmation was presented.
    /// Never reuse a number that may already appear in an exported run.
    func delete(ids: Set<Int>) throws {
        guard !ids.isEmpty else { return }
        if opened, ids.contains(lastNumber) {
            try String(lastNumber).write(to: counterURL, atomically: true, encoding: .utf8)
        }
        var removed = Set<Int>()
        defer { entries.removeAll { removed.contains($0.id) } }
        for item in entries where ids.contains(item.id) {
            if item.pending == nil {
                do { try FileManager.default.removeItem(at: item.url) }
                catch CocoaError.fileNoSuchFile { /* Already gone. */ }
            }
            removed.insert(item.id)
        }
    }

    func retry() {
        problem = nil
        guard opened else { open(); return }
        do {
            for i in entries.indices where entries[i].pending != nil { try entries[i].save() }
        } catch {
            problem = "Some \(Value.plural) are still in memory. Retry saving or share them before closing the app."
        }
    }
}

struct RecordingExport<Value: Recording>: Sendable {
    let entries: [SavedRecording<Value>]

    func write(to url: URL) throws {
        try Data(Value.columns.utf8).write(to: url)
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        try file.seekToEnd()
        var start: Date?
        for entry in entries {
            try Task.checkCancellation()
            let trace = try entry.load()
            if start == nil { start = trace.startedAt }
            let rows = trace.rows(number: entry.id, since: start ?? trace.startedAt)
            try file.write(contentsOf: Data(rows.utf8))
        }
    }
}

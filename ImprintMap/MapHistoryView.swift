import SwiftUI

struct ShareMaps: View {
    let entries: [SavedMap]
    let title: String

    var body: some View {
        ShareLink(item: RecordingExport(entries: entries), preview: SharePreview(FingerMap.csvName)) {
            Label(title, systemImage: "square.and.arrow.up")
        }
    }
}

struct MapHistoryView: View {
    let history: MapHistory
    @Environment(\.dismiss) private var dismiss
    @State private var deleting: Set<Int> = []
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(history.entries.reversed()) { entry in
                    NavigationLink {
                        MapReview(entry: entry)
                    } label: {
                        MapRow(entry: entry)
                    }
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Delete", systemImage: "trash", role: .destructive) { deleting = [entry.id] }
                    }
                }
            }
            .overlay {
                if history.entries.isEmpty {
                    ContentUnavailableView("No maps yet", systemImage: "hand.tap",
                                           description: Text("Touch the screen and lift to save a map."))
                }
            }
            .navigationTitle("Map history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !history.entries.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        ShareMaps(entries: history.entries, title: "Share all maps")
                    }
                    ToolbarItem(placement: .bottomBar) {
                        Button("Clear All Maps", systemImage: "trash", role: .destructive) {
                            deleting = Set(history.entries.map(\.id))
                        }
                        .labelStyle(.titleAndIcon)
                        .tint(.red)
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .alert(deleting.count == 1 ? "Delete this map?" : "Delete \(deleting.count) maps?",
                   isPresented: Binding(get: { !deleting.isEmpty }, set: { if !$0 { deleting = [] } }),
                   presenting: deleting) { ids in
                Button("Delete", role: .destructive) {
                    do { try history.delete(ids: ids) } catch { failed = true }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Couldn’t delete maps", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: { Text("Check the remaining maps and try again.") }
        }
        .preferredColorScheme(.dark)
    }
}

private struct MapRow: View {
    let entry: SavedMap
    @State private var date: Date?
    @State private var details = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Map #\(entry.id)").font(.headline)
                Spacer()
                if let date {
                    Text(date.formatted(date: .abbreviated, time: .standard))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Text(details).font(.subheadline).foregroundStyle(Ink.muted)
        }
        .padding(.vertical, 3)
        .monospacedDigit()
        .task(id: entry.id) {
            guard let map = try? entry.load() else { details = "Recording unavailable"; return }
            date = map.startedAt
            let n = map.tracks.count
            let contacts = n == 1 ? "1 contact" : "\(n) contacts"
            let duration = map.duration.formatted(.number.precision(.fractionLength(2)))
            details = "\(contacts) · \(duration) s" + (map.interrupted ? " · Interrupted" : "")
        }
    }
}

private struct MapReview: View {
    let entry: SavedMap
    @State private var map: FingerMap?
    @State private var time: TimeInterval = 0
    @State private var failed = false

    var body: some View {
        ScrollView {
            if let map {
                let marks = map.marks { $0.sample(at: time) }
                VStack(spacing: 14) {
                    ZStack {
                        MapGrid()
                        PrintCanvas(marks: marks, recordedSize: map.size)
                    }
                    .aspectRatio(map.size, contentMode: .fit)
                    .frame(maxHeight: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Ink.muted.opacity(0.35)))

                    VStack(spacing: 3) {
                        Slider(value: $time, in: 0...max(0.001, map.duration)) { Text("Recording time") }
                            .disabled(map.duration == 0)
                        HStack {
                            Text("\(time, specifier: "%.3f") s").foregroundStyle(Ink.signal)
                            Spacer()
                            Text("\(map.sampleCount) samples")
                            Spacer()
                            Text("\(map.duration, specifier: "%.3f") s")
                        }
                        .font(.footnote).foregroundStyle(Ink.muted)
                    }
                    ForEach(marks) { mark in
                        let sample = mark.sample
                        VStack(spacing: 10) {
                            ContactDetail(mark: mark)
                            Divider()
                            LabeledContent("Centre") {
                                Text("\(sample.center.x, specifier: "%.1f"), \(sample.center.y, specifier: "%.1f") pt")
                            }
                            if sample.printShape != nil {
                                LabeledContent("Radius") {
                                    Text("\(sample.radius, specifier: "%.1f") ± \(sample.tolerance, specifier: "%.1f") pt")
                                }
                            }
                            if let hid = sample.digitizer {
                                LabeledContent("Raw radii") {
                                    Text("\(hid.major, specifier: "%.3f") × \(hid.minor, specifier: "%.3f")")
                                }
                                LabeledContent("Raw twist") { Text("\(hid.twist, specifier: "%.2f")") }
                            }
                        }
                        .font(.subheadline)
                        .padding(14)
                        .background(Ink.panel, in: RoundedRectangle(cornerRadius: 22))
                    }
                }
                .monospacedDigit()
                .padding(18)
            } else if failed {
                ContentUnavailableView("Couldn’t open this map", systemImage: "exclamationmark.triangle")
            }
        }
        .background(Ink.background.ignoresSafeArea())
        .navigationTitle("Map #\(entry.id)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareMaps(entries: [entry], title: "Share this map")
            }
        }
        .task(id: entry.id) {
            do { map = try entry.load() } catch { failed = true }
        }
    }
}

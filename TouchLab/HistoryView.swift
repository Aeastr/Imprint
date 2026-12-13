import SwiftUI

struct ShareTouches: View {
    let entries: [SavedTouch]
    let title: String

    var body: some View {
        ShareLink(item: HistoryExport(entries: entries), preview: SharePreview("Imprint Lab.csv")) {
            Label(title, systemImage: "square.and.arrow.up")
        }
    }
}

struct HistoryView: View {
    let history: TouchHistory
    @Environment(\.dismiss) private var dismiss
    @State private var deletion: HistoryDeletion?

    var body: some View {
        NavigationStack {
            List {
                ForEach(history.entries.reversed()) { entry in
                    NavigationLink {
                        SavedTouchView(entry: entry, history: history)
                    } label: {
                        HistoryRow(entry: entry)
                    }
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            deletion = .one(entry)
                        }
                    }
                }
            }
            .overlay {
                if history.entries.isEmpty {
                    ContentUnavailableView("No touches yet", systemImage: "hand.tap",
                                           description: Text("Touch the pad to save your first recording."))
                }
            }
            .confirmDeletion($deletion, in: history)
            .navigationTitle("Touch history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !history.entries.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        ShareTouches(entries: history.entries, title: "Share all touches")
                    }
                    ToolbarItem(placement: .bottomBar) {
                        Button("Clear All History", systemImage: "trash", role: .destructive) {
                            deletion = HistoryDeletion(title: "Clear all touch history?",
                                                       ids: Set(history.entries.map(\.id)))
                        }
                        .labelStyle(.titleAndIcon)
                        .tint(.red)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(Ink.signal)
        .preferredColorScheme(.dark)
    }
}

private struct HistoryRow: View {
    let entry: SavedTouch
    @State private var summary: Summary?

    private struct Summary {
        let time: Date
        let result: String
        let stage: PressStage
        let details: String

        init(_ saved: TraceExport) {
            let trace = TouchTrace(saved: saved)
            time = saved.startedAt
            stage = trace.displayedStage
            result = saved.cancelled ? "Interrupted" : stage.rawValue.capitalized
            let display = saved.display == .standard ? "" : " · " + saved.display.rawValue.capitalized
            let growth = trace.usesGeometry
                ? trace.peakScore?.score.map { "Score \(Int($0.rounded()))% · " } ?? ""
                : trace.peak?.pressGrowth.map { "+\(Int($0.rounded()))% · " } ?? ""
            let label = trace.testLabel == .none ? "" : " · " + trace.testLabel.rawValue
            details = growth + saved.duration.formatted(.number.precision(.fractionLength(2))) + " s" + display + label
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("#\(entry.id)").font(.headline)
                if let summary {
                    Text(summary.result).foregroundStyle(Ink.color(for: summary.stage))
                    Spacer()
                    Text(summary.time.formatted(date: .omitted, time: .standard))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            if let summary {
                Text(summary.time.formatted(date: .abbreviated, time: .omitted) + " · " + summary.details)
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Recording unavailable").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .padding(.vertical, 3)
        .task(id: entry.id) {
            if let saved = try? entry.load() { summary = Summary(saved) }
        }
    }
}

private struct SavedTouchView: View {
    let entry: SavedTouch
    let history: TouchHistory
    @State private var trace: TouchTrace?
    @State private var failed = false
    @State private var deletion: HistoryDeletion?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            if let trace {
                VStack(spacing: 24) {
                    Readout(trace: trace, thresholds: trace.thresholds, compact: false, number: nil)
                        .frame(height: 380)
                    VStack(spacing: 12) {
                        LabeledContent("Recorded", value: trace.startedAt.formatted(date: .abbreviated, time: .standard))
                        LabeledContent("Display", value: trace.display.rawValue.capitalized)
                        LabeledContent("Sensitivity", value: trace.thresholds.sensitivity?.rawValue ?? "Custom")
                        LabeledContent("Detector", value: trace.detectorName)
                        if let block = trace.block {
                            LabeledContent("Detection stopped", value: block.reason.description)
                        }
                        if let second = trace.secondContactTime {
                            LabeledContent("Second contact", value: "\(Int((second * 1000).rounded())) ms")
                        }
                        if trace.testLabel != .none {
                            LabeledContent("Test label", value: trace.testLabel.rawValue)
                        }
                        if trace.ignoredMovement {
                            LabeledContent("Movement", value: "Exceeded the press limit")
                        }
                        LabeledContent("Result", value: trace.cancelled ? "Interrupted" : trace.displayedStage.rawValue.capitalized)
                        if let peek = trace.firstPeek {
                            LabeledContent("First Peek", value: "\(Int((peek.elapsed * 1000).rounded())) ms")
                        }
                        if let pop = trace.firstPop {
                            LabeledContent("First Pop", value: "\(Int((pop.elapsed * 1000).rounded())) ms")
                        }
                    }
                    .font(.subheadline)
                    VStack(spacing: 16) {
                        ShareTouches(entries: [entry], title: "Share this touch")
                        if let last = history.entries.last, last.id > entry.id {
                            ShareTouches(entries: history.entries.filter { $0.id >= entry.id },
                                         title: "Share touches #\(entry.id)–#\(last.id)")
                        }
                    }
                }
                .padding(20)
            } else if failed {
                ContentUnavailableView("Couldn’t load this touch", systemImage: "exclamationmark.triangle")
            }
        }
        .background(Ink.background.ignoresSafeArea())
        .navigationTitle("Touch #\(entry.id)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Delete touches", systemImage: "trash") {
                    Button("Delete This Touch", role: .destructive) { deletion = .one(entry) }
                    if let first = history.entries.first, first.id < entry.id {
                        Button("Delete Earlier Touches", role: .destructive) {
                            let earlier = history.entries.prefix { $0.id < entry.id }
                            deletion = HistoryDeletion(title: "Delete touches before #\(entry.id)?",
                                                       ids: Set(earlier.map(\.id)))
                        }
                    }
                }
            }
        }
        .confirmDeletion($deletion, in: history)
        .onChange(of: history.entries.count) {
            if !history.entries.contains(where: { $0.id == entry.id }) { dismiss() }
        }
        .task(id: entry.id) {
            do { trace = TouchTrace(saved: try entry.load()) }
            catch { failed = true }
        }
    }
}

private struct HistoryDeletion {
    let title: String
    let ids: Set<Int>

    static func one(_ entry: SavedTouch) -> Self {
        Self(title: "Delete touch #\(entry.id)?", ids: [entry.id])
    }
}

private struct DeletionConfirmation: ViewModifier {
    @Binding var request: HistoryDeletion?
    let history: TouchHistory
    @State private var failed = false

    func body(content: Content) -> some View {
        content
            .alert(request?.title ?? "", isPresented: Binding(
                get: { request != nil },
                set: { if !$0 { request = nil } }
            ), presenting: request) { deletion in
                Button("Delete", role: .destructive) {
                    do { try history.delete(ids: deletion.ids) }
                    catch { failed = true }
                }
                Button("Cancel", role: .cancel) {}
            } message: { deletion in
                if deletion.ids.count == 1 {
                    Text("This recording will be permanently deleted.")
                } else {
                    Text("\(deletion.ids.count) recordings will be permanently deleted.")
                }
            }
            .alert("Couldn’t finish deleting", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Review the remaining touches and try again.")
            }
    }
}

private extension View {
    func confirmDeletion(_ request: Binding<HistoryDeletion?>, in history: TouchHistory) -> some View {
        modifier(DeletionConfirmation(request: request, history: history))
    }
}

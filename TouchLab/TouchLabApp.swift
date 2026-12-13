import SwiftUI

@main
struct TouchLabApp: App {
    @State private var history = TouchHistory()

    var body: some Scene {
        WindowGroup {
            LabView(history: history)
                .preferredColorScheme(.dark)
        }
    }
}

struct LabView: View {
    let history: TouchHistory
    @State private var showingHistory = false
    @State private var number: Int?
    @State private var trace: TouchTrace?
    @State private var tuning = false
    @State private var display = TouchDisplay.standard
    @State private var testLabel = TestLabel.none
    @AppStorage("pressDetection") private var detection: PressDetection =
        (UserDefaults.standard.object(forKey: "filterPresses") as? Bool) == false ? .original : .smart
    @AppStorage("peekEnabled") private var peekEnabled = false
    @AppStorage("haptics") private var haptics = true

    // Preserve existing Peek and Pop adjustments and keep each mode independent.
    @AppStorage("popOnly") private var popOnly = TouchDisplay.standard.defaultSensitivity.levels.first
    @AppStorage("peek") private var peek = TouchDisplay.standard.defaultSensitivity.levels.first
    @AppStorage("pop") private var pop = TouchDisplay.standard.defaultSensitivity.levels.pop
    @AppStorage("innerPopOnly") private var innerPopOnly = TouchDisplay.inner.defaultSensitivity.levels.first
    @AppStorage("innerPeek") private var innerPeek = TouchDisplay.inner.defaultSensitivity.levels.first
    @AppStorage("innerPop") private var innerPop = TouchDisplay.inner.defaultSensitivity.levels.pop

    private var isInner: Bool { display == .inner }
    private var thresholds: Thresholds {
        if peekEnabled {
            return Thresholds(peek: isInner ? innerPeek : peek, pop: isInner ? innerPop : pop)
        }
        return Thresholds(popOnly: isInner ? innerPopOnly : popOnly)
    }
    private var active: Bool { trace?.active == true }

    @ViewBuilder
    var body: some View {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            lab.onHingeChange { _, context in
                switch context.hinge?.status {
                case .fullyOpen, .partiallyOpen: display = .inner
                case .closed: display = .outer
                default: display = .standard
                }
            }
        } else {
            lab
        }
        #else
        lab
        #endif
    }

    private var lab: some View {
        NavigationStack {
            GeometryReader { proxy in
                let compact = proxy.size.height < 660
                VStack(spacing: compact ? 14 : 22) {
                    Readout(trace: active ? trace : nil, thresholds: thresholds, compact: compact, number: number)
                        .frame(height: min(416, max(275, proxy.size.height * 0.53)))
                    ContactPad(trace: trace, testLabel: testLabel)
                        .overlay {
                            TouchSurface(thresholds: thresholds, display: display,
                                         detection: detection,
                                         testLabel: testLabel, haptics: haptics, trace: $trace) {
                                number = history.append($0)
                            }
                        }
                }
                .padding(.horizontal, compact ? 16 : 20)
                .padding(.top, compact ? 8 : 16)
                .padding(.bottom, compact ? 10 : 14)
            }
            .background(Ink.background.ignoresSafeArea())
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Touch history", systemImage: "clock.arrow.circlepath") { showingHistory = true }
                        .disabled(active)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let latest = history.entries.last {
                        Menu("Share", systemImage: "square.and.arrow.up") {
                            ShareTouches(entries: history.entries, title: "All touches (\(history.entries.count))")
                            ShareTouches(entries: [latest], title: "Latest touch #\(latest.id)")
                        }
                        .disabled(active)
                    }
                    Button("Press settings", systemImage: "slider.horizontal.3") { tuning = true }
                        .disabled(active)
                }
            }
        }
        .onChange(of: history.entries.count) {
            guard !active, let number, !history.entries.contains(where: { $0.id == number }) else { return }
            trace = nil
            self.number = nil
        }
        .sheet(isPresented: $showingHistory) {
            HistoryView(history: history)
        }
        .alert("Touch history", isPresented: Binding(
            get: { history.problem != nil },
            set: { if !$0 { history.problem = nil } }
        )) {
            Button("Retry") { history.retry() }
            Button("Close", role: .cancel) {}
        } message: {
            Text(history.problem ?? "")
        }
        .sheet(isPresented: $tuning) {
            TuningView(display: display, peekEnabled: $peekEnabled, haptics: $haptics,
                       detection: $detection, testLabel: $testLabel,
                       popOnly: isInner ? $innerPopOnly : $popOnly,
                       peek: isInner ? $innerPeek : $peek,
                       pop: isInner ? $innerPop : $pop)
        }
    }
}

import SwiftUI

@main
struct ImprintMapApp: App {
    @State private var history = MapHistory(directory: URL.applicationSupportDirectory.appending(path: "FingerMaps"))

    var body: some Scene {
        WindowGroup {
            FingerMapView(history: history)
        }
    }
}

private enum PrintMode: String, CaseIterable {
    case last = "Last prints"
    case peak = "Largest prints"
    case coverage = "Coverage"
}

private struct FingerMapView: View {
    let history: MapHistory
    @State private var live: [PrintMark] = []
    @State private var saved: FingerMap?
    @State private var number: Int?
    @State private var mode = PrintMode.last
    @State private var showingHistory = false
    @State private var showingGuide = false

    private var active: Bool { !live.isEmpty }
    private var marks: [PrintMark] {
        if active { return live }
        return saved?.marks { mode == .peak ? $0.peak : $0.lastPrint } ?? []
    }

    var body: some View {
        NavigationStack {
            surface
                .navigationTitle(number.map { "\(mode.rawValue) #\($0)" } ?? "Imprint Map")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { controls }
                .toolbar(active ? .hidden : .visible, for: .navigationBar)
        }
    }

    private var surface: some View {
        let prints = marks
        return ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            if prints.isEmpty {
                welcome
                    .allowsHitTesting(false)
            } else if active || mode != .coverage {
                GeometryReader { proxy in
                    let top = prints.filter { $0.sample.center.y < proxy.size.height / 2 + proxy.safeAreaInsets.top }
                    let atBottom = top.count * 2 > prints.count
                    MapReadout(marks: prints)
                        .padding(.horizontal, 18)
                        .padding(.top, 12)
                        .padding(.bottom, 14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: atBottom ? .bottom : .top)
                }
                .allowsHitTesting(false)
            }

            // The measured area and the transparent UIKit view occupy the
            // same full-screen frame, including the margins around the UI.
            ZStack {
                PrintCanvas(marks: prints, coverage: !active && mode == .coverage ? saved?.tracks ?? [] : [],
                            recordedSize: active ? nil : saved?.size)
                    .allowsHitTesting(false)
                MapSurface { marks in
                    live = marks
                } didFinish: { map in
                    live = []
                    saved = map
                    mode = .last
                    number = history.append(map)
                }
            }
            .ignoresSafeArea()
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .sheet(isPresented: $showingHistory) { MapHistoryView(history: history) }
        .sheet(isPresented: $showingGuide) { guide }
        .onChange(of: history.entries.count) {
            if let number, !history.entries.contains(where: { $0.id == number }) {
                saved = nil
                self.number = nil
            }
        }
        .alert("Map history", isPresented: Binding(
            get: { history.problem != nil },
            set: { if !$0 { history.problem = nil } }
        )) {
            Button("Retry") { history.retry() }
            Button("Close", role: .cancel) {}
        } message: { Text(history.problem ?? "") }
    }

    private var welcome: some View {
        ContentUnavailableView("Touch the screen", systemImage: "hand.tap",
                               description: Text("Use one or more fingers. Lift to save your map."))
    }

    @ToolbarContentBuilder
    private var controls: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Map history", systemImage: "clock.arrow.circlepath") { showingHistory = true }
        }
        if number != nil {
            ToolbarTitleMenu {
                Picker("Show", selection: $mode) {
                    ForEach(PrintMode.allCases, id: \.self) { mode in Text(mode.rawValue) }
                }
                Button("Clear screen", systemImage: "eraser") {
                    saved = nil
                    number = nil
                }
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if let latest = history.entries.last {
                Menu("Share maps", systemImage: "square.and.arrow.up") {
                    ShareMaps(entries: [latest], title: "Latest map #\(latest.id)")
                    ShareMaps(entries: history.entries, title: "All maps (\(history.entries.count))")
                }
            }
            Button("Reading the map", systemImage: "info.circle") { showingGuide = true }
        }
    }

    private var guide: some View {
        NavigationStack {
            List {
                Section("Contact area") {
                    Text("The bright outline shows the estimated contact area at screen scale. The faint band shows the radius tolerance. A cross alone marks a position with no radius reading.")
                    Text("The panel gives you a closer look while your fingers cover the screen. Each colour follows one contact until you lift.")
                }
                Section("Shape") {
                    Text("When the screen reports two radii, the map uses their ratio and the reported twist to estimate an oval. With one radius, it draws a circle.")
                }
                Section("After you lift") {
                    Text("Tap the map title to switch between the last prints, the largest prints and all the areas you touched. Open history to scrub through a recording or share the data.")
                }
            }
            .navigationTitle("Reading the map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingGuide = false }
                }
            }
        }
    }
}

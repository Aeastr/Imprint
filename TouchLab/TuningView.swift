import SwiftUI

struct TuningView: View {
    let display: TouchDisplay
    @Binding var peekEnabled: Bool
    @Binding var haptics: Bool
    @Binding var detection: PressDetection
    @Binding var testLabel: TestLabel
    @Binding var popOnly: Double
    @Binding var peek: Double
    @Binding var pop: Double
    @Environment(\.dismiss) private var dismiss

    private var levels: Thresholds {
        peekEnabled ? Thresholds(peek: peek, pop: pop) : Thresholds(popOnly: popOnly)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Detector", selection: $detection) {
                        ForEach(PressDetection.allCases, id: \.self) { detector in
                            Text(detector.rawValue.capitalized).tag(detector)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Detector")
                } footer: {
                    Text(detectorHint)
                }

                Section {
                    Toggle("Enable Peek", isOn: $peekEnabled)
                    Toggle("Haptic feedback", isOn: $haptics)
                } footer: {
                    Text(peekEnabled
                         ? "Peek comes first. Turn off Peek to go straight to Pop."
                         : "One press triggers Pop. Ease off to press again.")
                }

                Section {
                    ForEach(Sensitivity.allCases, id: \.self) { preset in
                        let selected = levels.sensitivity == preset
                        Button {
                            if peekEnabled {
                                peek = preset.levels.first
                                pop = preset.levels.pop
                            } else {
                                popOnly = preset.levels.first
                            }
                        } label: {
                            HStack {
                                Text(preset.rawValue).foregroundStyle(.primary)
                                Spacer()
                                if selected {
                                    Image(systemName: "checkmark")
                                        .fontWeight(.semibold)
                                        .foregroundStyle(Ink.signal)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .tint(.primary)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }

                    DisclosureGroup {
                        if peekEnabled {
                            slider("Peek", value: $peek, range: 5...195, color: Ink.peek)
                                .onChange(of: peek) { _, value in
                                    if pop < value + 5 { pop = value + 5 }
                                }
                            slider("Pop", value: $pop, range: 10...200, color: Ink.pop)
                                .onChange(of: pop) { _, value in
                                    if peek > value - 5 { peek = value - 5 }
                                }
                        } else {
                            slider("Pop", value: $popOnly, range: 5...200, color: Ink.pop)
                        }
                    } label: {
                        LabeledContent("Advanced", value: levels.sensitivity == nil ? "Custom" : "")
                    }
                } header: {
                    HStack {
                        Text("Sensitivity")
                        Spacer()
                        if display == .inner { Text("Inner display") }
                        if display == .outer { Text("Outer display") }
                    }
                } footer: {
                    Text("Light takes the least effort. Changes apply to your next touch.")
                }

                Section {
                    Picker("Test label", selection: $testLabel) {
                        ForEach(TestLabel.allCases, id: \.self) { label in
                            Text(label.rawValue).tag(label)
                        }
                    }
                } footer: {
                    Text("Label what you plan to try. Each new touch keeps that label until you change it or restart the app.")
                }

                Section {
                    DisclosureGroup("How to test") {
                        Text("Touch lightly, press a little harder, then ease off without lifting. Compare the peak with a light hold.")
                        Text("Max drift shows how far your finger moved. The ± value is the radius tolerance in points. Gaps show pauses in readings.")
                        Text("Lift to save each touch. Open History to revisit the graph or share several touches together.")
                    }
                    Button("Restore defaults") {
                        let defaults = display.defaultSensitivity.levels
                        popOnly = defaults.first
                        peek = defaults.first
                        pop = defaults.pop
                        peekEnabled = false
                        haptics = true
                        detection = .smart
                        testLabel = .none
                    }
                }
            }
            .navigationTitle("Press settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(Ink.signal)
        .preferredColorScheme(.dark)
    }

    private var detectorHint: String {
        switch detection {
        case .smart:
            "Smart scores changes in contact area and signal quality. Keep one fingertip on the pad."
        case .filtered:
            "Measure radius growth from the first reading. Sliding more than 12 pt before a press stops detection."
        case .original:
            "Measure radius growth from the first reading."
        }
    }

    private func slider(_ title: String, value: Binding<Double>,
                        range: ClosedRange<Double>, color: Color) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Text("+\(Int(value.wrappedValue))%").monospacedDigit().foregroundStyle(color)
            }
            Slider(value: value, in: range, step: 5) { Text(title) }
                .tint(color)
                .accessibilityValue("Plus \(Int(value.wrappedValue)) percent")
        }
    }
}

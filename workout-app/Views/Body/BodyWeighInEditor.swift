import SwiftUI

enum BodyWeighInRequest: Identifiable {
    case new
    case edit(BodyRawSample)

    var id: String { reading?.id.uuidString ?? "new" }

    var reading: BodyRawSample? {
        if case .edit(let sample) = self { return sample }
        return nil
    }
}

struct BodyWeighInEditor: View {
    let request: BodyWeighInRequest
    var onSave: (Date) -> Void

    @EnvironmentObject private var store: BodyStore
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var timestamp: Date
    @State private var errorMessage: String?
    @State private var confirmingRemoval = false
    @State private var confirmingRestore = false
    @FocusState private var weightFocused: Bool

    init(request: BodyWeighInRequest, onSave: @escaping (Date) -> Void = { _ in }) {
        self.request = request
        self.onSave = onSave
        _text = State(initialValue: Self.initialWeight(request.reading))
        _timestamp = State(initialValue: request.reading?.timestamp ?? Date())
    }

    private var savedEntry: BodyWeighIn? {
        request.reading.flatMap { store.savedWeighIn(id: $0.id) }
    }

    private var isHealthCorrection: Bool {
        savedEntry?.isHealthCorrection ?? (request.reading != nil)
    }

    private var pounds: Double? {
        if let reading = request.reading, text == Self.initialWeight(reading) {
            return reading.value
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(trimmed.replacingOccurrences(of: ",", with: ".")),
              BodyTrendEngine.isPlausible(value, kind: .weight) else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
                            TextField("Weight", text: $text)
                                .keyboardType(.decimalPad)
                                .font(Theme.Typography.metricLarge)
                                .multilineTextAlignment(.trailing)
                                .minimumScaleFactor(0.55)
                                .focused($weightFocused)
                                .accessibilityLabel("Weight in pounds")
                                .accessibilityIdentifier("body-weigh-in-value")
                            Text("lb")
                                .font(Theme.Typography.title3)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .padding(.trailing, Theme.Spacing.sm)
                        .padding(.vertical, Theme.Spacing.xs)
                        if let pounds {
                            Stepper(
                                "Adjust by 0.1 lb",
                                onIncrement: { adjust(pounds, by: 0.1) },
                                onDecrement: { adjust(pounds, by: -0.1) }
                            )
                            .font(Theme.Typography.subheadlineStrong)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .accessibilityValue(BodyFormat.weight(pounds))
                        } else if text.isEmpty, let latest = store.weight.readings.last, request.reading == nil {
                            Button {
                                text = Self.initialWeight(latest)
                                Haptics.selection()
                            } label: {
                                Label("Use last weight · \(BodyFormat.weight(latest.value))", systemImage: "arrow.uturn.backward")
                                    .font(Theme.Typography.subheadlineStrong)
                                    .frame(minHeight: Theme.Layout.minimumTapTarget)
                            }
                            .buttonStyle(.borderless)
                        }
                    }

                    DatePicker("Date and time", selection: $timestamp, in: ...Date())
                        .font(Theme.Typography.callout)
                        .accessibilityIdentifier("body-weigh-in-date")
                } footer: {
                    if isHealthCorrection {
                        Text("This correction applies in your workout app.")
                    }
                }

                .listRowBackground(Theme.Colors.panel)

                if !text.isEmpty, pounds == nil {
                    Text("Enter a weight between 20 and 1,000 lb.")
                        .font(Theme.Typography.callout)
                        .foregroundStyle(Theme.Colors.error)
                        .listRowBackground(Theme.Colors.panel)
                }

                if let reading = request.reading {
                    Section {
                        if savedEntry?.overridesHealthReading == true {
                            Button("Restore Apple Health reading") { confirmingRestore = true }
                                .confirmationDialog("Restore Apple Health reading", isPresented: $confirmingRestore, titleVisibility: .visible) {
                                    Button("Restore Apple Health reading", role: .destructive) { restore(reading) }
                                }
                        }
                        Button("Delete weigh-in", role: .destructive) { confirmingRemoval = true }
                            .confirmationDialog("Delete weigh-in?", isPresented: $confirmingRemoval, titleVisibility: .visible) {
                                Button("Delete weigh-in", role: .destructive) { delete(reading) }
                            } message: {
                                if isHealthCorrection { Text("The original will stay in Apple Health.") }
                            }
                    }
                    .listRowBackground(Theme.Colors.panel)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AdaptiveBackground())
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(request.reading == nil ? "Log weight" : "Edit weigh-in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .cancellationAction) {
                    AppToolbarButton(title: "Cancel", systemImage: "xmark", variant: .subtle) { dismiss() }
                }
                AppToolbarItem(placement: .confirmationAction) {
                    AppToolbarButton(title: "Save", systemImage: "checkmark", variant: .accent, action: save)
                        .disabled(pounds == nil)
                        .accessibilityIdentifier("body-save-weigh-in")
                }
            }
            .alert("Couldn’t update the weigh-in", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .task {
                if request.reading == nil { weightFocused = true }
            }
        }
    }

    private static func initialWeight(_ reading: BodyRawSample?) -> String {
        reading?.value.formatted(.number.grouping(.never).precision(.fractionLength(0...3))) ?? ""
    }

    private func adjust(_ value: Double, by increment: Double) {
        let next = value + increment
        guard BodyTrendEngine.isPlausible(next, kind: .weight) else { return }
        text = next.formatted(.number.grouping(.never).precision(.fractionLength(1...3)))
        Haptics.selection()
    }

    private func save() {
        guard let pounds else { return }
        do {
            try store.saveWeighIn(pounds: pounds, at: timestamp, editing: request.reading)
            onSave(timestamp)
            Haptics.notify(.success)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ reading: BodyRawSample) {
        do {
            try store.deleteWeighIn(reading)
            Haptics.notify(.success)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func restore(_ reading: BodyRawSample) {
        do {
            try store.restoreHealthWeighIn(id: reading.id)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

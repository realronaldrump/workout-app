import Combine
import SwiftUI

struct WorkoutHealthInsightsView: View {
    let workout: Workout

    @EnvironmentObject var healthManager: HealthKitManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var showHeartRateSamples = false
    @State private var showHRVSamples = false
    @State private var showBloodOxygenSamples = false
    @State private var isLoadingRawSamples = false
    @State private var rawSampleError: String?
    @State private var rawSampleSnapshot = WorkoutRawSampleSnapshot(data: nil)
    @State private var rawSampleRevision = 0
    @State private var rawSampleRows = WorkoutRawSampleRows.empty

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    header

                    if let data = healthManager.getHealthData(for: workout.id) {
                        HealthDataView(healthData: data)

                        rawSamplesSection(data: data)
                    } else {
                        EmptyStateCard(
                            title: "No health data",
                            message: "Sync Apple Health for this workout."
                        )
                    }
                }
                .padding(.top, Theme.Spacing.sm)
                .padding(.bottom, Theme.Spacing.xxl)
                .padding(.horizontal, Theme.Layout.screenGutter)
                .contentColumn()
            }
        }
        .collapsingTitle("Health")
        .onReceive(healthManager.$healthDataStore.map { store in
            WorkoutRawSampleSnapshot(data: store[workout.id])
        }.removeDuplicates()) { snapshot in
            guard snapshot != rawSampleSnapshot else { return }
            rawSampleSnapshot = snapshot
            rawSampleRevision &+= 1
        }
        .task(id: rawSampleRevision) {
            await refreshRawSampleRows()
        }
    }

    private var header: some View {
        StatsPageHeader(
            eyebrow: "Workout health",
            title: workout.name,
            subtitle: workout.date.formatted(date: .complete, time: .shortened),
            systemImage: "heart.fill"
        )
    }

    @ViewBuilder
    private func rawSamplesSection(data: WorkoutHealthData) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(
                title: "Measurements",
                help: "Shows the most recent 40 readings for each available measurement from Apple Health, newest first."
            )

            if data.heartRateSamples.isEmpty, data.hrvSamples.isEmpty, data.bloodOxygenSamples.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    Text("Measurements haven’t been loaded for this workout.")
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.textSecondary)

                    Button {
                        loadRawSamples()
                    } label: {
                        HStack(spacing: Theme.Spacing.sm) {
                            if isLoadingRawSamples {
                                ProgressView()
                                    .tint(Theme.Colors.onAccent)
                            } else {
                                Image(systemName: "waveform.path.ecg")
                                    .font(Theme.Typography.subheadlineStrong)
                            }

                            Text(isLoadingRawSamples ? "Loading measurements" : "Load measurements")
                                .font(Theme.Typography.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: Theme.Layout.primaryControlHeight)
                    }
                    .buttonStyle(BrandPrimaryButtonStyle())
                    .disabled(isLoadingRawSamples)

                    if let rawSampleError {
                        Text(rawSampleError)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.error)
                    }
                }
            } else {
                if !data.heartRateSamples.isEmpty {
                    samplesList("Heart rate", count: data.heartRateSamples.count,
                                rows: rawSampleRows.heartRate, expanded: $showHeartRateSamples)
                }
                if !data.hrvSamples.isEmpty {
                    samplesList("Heart rate variability", count: data.hrvSamples.count,
                                rows: rawSampleRows.hrv, expanded: $showHRVSamples)
                }
                if !data.bloodOxygenSamples.isEmpty {
                    samplesList("Blood oxygen", count: data.bloodOxygenSamples.count,
                                rows: rawSampleRows.bloodOxygen, expanded: $showBloodOxygenSamples)
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .softCard()
    }

    private func samplesList(
        _ title: String,
        count: Int,
        rows: [(Date, String)],
        expanded: Binding<Bool>
    ) -> some View {
        DisclosureGroup(isExpanded: expanded) {
            if rows.isEmpty {
                ProgressView("Loading readings…")
            } else {
                if count > rows.count {
                    Text("Latest \(rows.count) of \(count.formatted()) readings")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                        : AnyLayout(HStackLayout(spacing: Theme.Spacing.sm))
                    layout {
                        Text(row.0.formatted(.dateTime.month(.abbreviated).day().hour().minute().second()))
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.textSecondary)
                        if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        Text(row.1)
                            .font(Theme.Typography.calloutStrong)
                            .foregroundStyle(Theme.Colors.textPrimary)
                    }
                    .monospacedDigit()
                    .ledgerRow(verticalPadding: Theme.Spacing.sm)
                    .accessibilityElement(children: .combine)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(SharedFormatters.count(count, "reading"))
                    .font(Theme.Typography.captionStrong)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .frame(minHeight: Theme.Layout.minimumTapTarget)
        }
        .tint(Theme.Colors.accent)
    }

    private func loadRawSamples() {
        guard !isLoadingRawSamples else { return }

        rawSampleError = nil
        isLoadingRawSamples = true

        Task {
            do {
                _ = try await healthManager.loadDetailedSamplesIfNeeded(for: workout.id, force: true)
            } catch {
                rawSampleError = error.localizedDescription
            }
            isLoadingRawSamples = false
        }
    }

    private func refreshRawSampleRows() async {
        let snapshot = rawSampleSnapshot
        let revision = rawSampleRevision
        let task = Task.detached(priority: .userInitiated) {
            snapshot.rows()
        }
        let rows = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        guard !Task.isCancelled, revision == rawSampleRevision else { return }
        rawSampleRows = rows
    }
}

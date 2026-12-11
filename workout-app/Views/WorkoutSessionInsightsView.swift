import SwiftUI

struct WorkoutSessionInsightsView: View {
    let workout: Workout

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var healthManager: HealthKitManager
    @EnvironmentObject var dataManager: WorkoutDataManager
    @EnvironmentObject var annotationsManager: WorkoutAnnotationsManager
    @EnvironmentObject var gymProfilesManager: GymProfilesManager
    @State private var rankBySets = false
    @State private var selectedExercise: ExerciseSelection?

    var body: some View {
        let exercises = ExerciseAggregation.aggregateExercises(in: workout, resolver: ExerciseIdentityResolver.current)
        let volume = exercises.reduce(0.0) { $0 + $1.totalVolume }
        let sets = exercises.reduce(0) { $0 + $1.sets.count }
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    StatsPageHeader(
                        eyebrow: "Session breakdown",
                        title: workout.name,
                        subtitle: workout.date.formatted(date: .complete, time: .shortened),
                        systemImage: "chart.bar.doc.horizontal"
                    )

                    if exercises.isEmpty {
                        EmptyStateCard(title: "No exercises", message: "This session has no recorded exercises.")
                    } else {
                        breakdown(exercises, volume: volume, sets: sets)
                    }

                    healthSnapshotSection
                }
                .padding(.top, Theme.Spacing.sm)
                .padding(.bottom, Theme.Spacing.xxl)
                .padding(.horizontal, Theme.Layout.screenGutter)
                .contentColumn()
            }
        }
        .collapsingTitle("Session")
        .navigationDestination(item: $selectedExercise) { selection in
            ExerciseDetailView(
                exerciseName: selection.id,
                dataManager: dataManager,
                annotationsManager: annotationsManager,
                gymProfilesManager: gymProfilesManager
            )
        }
    }

    /// A single, navigable ranking keeps long exercise names readable and includes
    /// unweighted movements. The bars measure each movement's share of the total.
    private func breakdown(_ exercises: [Exercise], volume: Double, sets: Int) -> some View {
        let bySets = rankBySets || volume <= 0
        let total = bySets ? Double(sets) : volume
        let rows = exercises.map { exercise in
            (name: exercise.name, value: bySets ? Double(exercise.sets.count) : exercise.totalVolume)
        }.sorted { lhs, rhs in
            if lhs.value == rhs.value { return lhs.name < rhs.name }
            return lhs.value > rhs.value
        }
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.md))
            : AnyLayout(StatColumns())
        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            layout {
                if volume > 0 {
                    DisplayStat(value: SharedFormatters.volumeCompact(volume), label: "lb lifted",
                                tint: bySets ? Theme.Colors.textPrimary : Theme.Colors.accent)
                }
                DisplayStat(value: sets.formatted(), label: "total sets",
                            tint: bySets ? Theme.Colors.accent : Theme.Colors.textPrimary)
                DisplayStat(value: exercises.count.formatted(), label: "exercises")
            }
            if volume > 0 {
                AppSegmentedPicker(
                    title: "Rank exercises by",
                    selection: $rankBySets,
                    options: [("Volume", false), ("Sets", true)]
                )
                .accessibilityIdentifier("session-breakdown-mode")
            }

            VStack(spacing: 0) {
                ForEach(rows, id: \.name) { row in
                    rankingRow(name: row.name, value: row.value, total: total, bySets: bySets)
                }
            }
            .animation(reduceMotion ? nil : Theme.Animation.smooth, value: bySets)
        }
        .padding(Theme.Spacing.lg)
        .softCard()
    }

    private func rankingRow(name: String, value: Double, total: Double, bySets: Bool) -> some View {
        let fraction = total > 0 ? min(1, max(value / total, 0)) : 0
        let amount = bySets
            ? SharedFormatters.count(Int(value), "set")
            : SharedFormatters.volumeWithUnit(value)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm))
        return Button {
            Haptics.selection()
            selectedExercise = ExerciseSelection(id: name)
        } label: {
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                layout {
                    Text(name)
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    HStack(spacing: 5) {
                        Text(amount)
                            .font(Theme.Typography.footnoteStrong)
                            .foregroundStyle(Theme.Colors.textSecondary)
                        Image(systemName: "chevron.right")
                            .font(Theme.Iconography.small)
                            .foregroundStyle(Theme.Colors.accent)
                    }
                    .layoutPriority(1)
                }
                GeometryReader { proxy in
                    Capsule().fill(Theme.Colors.panelStrong)
                        .overlay(alignment: .leading) {
                            Capsule().fill(Theme.Colors.accent.gradient)
                                .frame(width: proxy.size.width * CGFloat(fraction))
                        }
                }
                .frame(height: 7)
            }
            .padding(.vertical, Theme.Spacing.sm)
            .frame(minHeight: Theme.Layout.minimumTapTarget)
            .contentShape(.rect)
        }
        .buttonStyle(AppInteractionButtonStyle())
        .accessibilityLabel(name)
        .accessibilityValue("\(amount), \(fraction.formatted(.percent.precision(.fractionLength(0)))) of session")
        .accessibilityHint("Opens exercise history")
    }

    private var healthSnapshotSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            if let data = healthManager.getHealthData(for: workout.id) {
                SectionHeading(title: "Health snapshot") {
                    NavigationLink {
                        WorkoutHealthInsightsView(workout: workout)
                    } label: {
                        TextLinkLabel(title: "Details")
                    }
                    .buttonStyle(AppInteractionButtonStyle())
                }
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.md))
                    : AnyLayout(StatColumns())
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    if data.avgHeartRate != nil || data.maxHeartRate != nil || data.activeCalories != nil {
                        layout {
                            if let avg = data.avgHeartRate {
                                DisplayStat(value: "\(Int(avg))", label: "avg bpm")
                            }
                            if let maxHR = data.maxHeartRate {
                                DisplayStat(value: "\(Int(maxHR))", label: "max bpm")
                            }
                            if let calories = data.activeCalories {
                                DisplayStat(value: "\(Int(calories))", label: "active cal")
                            }
                        }
                    } else if data.heartRateSamples.isEmpty {
                        Text("No heart rate or active energy for this workout.")
                            .font(Theme.Typography.subheadline)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    if !data.heartRateSamples.isEmpty {
                        WorkoutHRChart(samples: data.heartRateSamples)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Spacing.lg)
                .softCard()
            } else {
                SectionHeading(title: "Health snapshot")
                Text("No health data synced for this workout.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
    }
}

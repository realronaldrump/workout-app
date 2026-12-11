import SwiftUI

struct WorkoutSimilarityComparisonSelection: Identifiable, Hashable {
    let selectedWorkoutId: UUID
    let priorWorkoutId: UUID

    var id: String {
        WorkoutSimilarityEngine.comparisonKey(
            selectedWorkoutId: selectedWorkoutId,
            priorWorkoutId: priorWorkoutId
        )
    }
}

struct WorkoutSimilarityCompareView: View {
    let selection: WorkoutSimilarityComparisonSelection

    @EnvironmentObject private var dataManager: WorkoutDataManager
    @EnvironmentObject private var similarityEngine: WorkoutSimilarityEngine

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var changesOnly = false

    private var selectedWorkout: Workout? {
        dataManager.workouts.first(where: { $0.id == selection.selectedWorkoutId })
    }

    private var priorWorkout: Workout? {
        dataManager.workouts.first(where: { $0.id == selection.priorWorkoutId })
    }

    private var comparison: WorkoutSimilarityComparison? {
        similarityEngine.comparison(
            selectedWorkoutId: selection.selectedWorkoutId,
            priorWorkoutId: selection.priorWorkoutId
        )
    }

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    if let selectedWorkout, let priorWorkout, let comparison {
                        header(selectedWorkout: selectedWorkout, priorWorkout: priorWorkout)
                        summarySection(comparison: comparison)
                        comparisonRowsSection(rows: comparison.rows)
                    } else {
                        unavailableState
                    }
                }
                .padding(.top, Theme.Spacing.sm)
                .padding(.bottom, Theme.Spacing.xxl)
                .padding(.horizontal, Theme.Layout.screenGutter)
                .contentColumn()
            }
        }
        .collapsingTitle("Workout match")
    }

    private func header(selectedWorkout: Workout, priorWorkout: Workout) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            StatsPageHeader(
                eyebrow: "Workout match",
                title: "Compare sessions",
                systemImage: "arrow.left.arrow.right"
            )

            VStack(alignment: .leading, spacing: 0) {
                workoutHeader(title: "Prior", workout: priorWorkout, tint: Theme.Colors.textSecondary)
                Divider().overlay(Theme.Colors.rule)
                workoutHeader(title: "Selected", workout: selectedWorkout, tint: Theme.Colors.accent)
            }
            .padding(.horizontal, Theme.Spacing.lg)
            .softCard()
        }
    }

    private func workoutHeader(title: String, workout: Workout, tint: Color) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.md))
        return NavigationLink {
            WorkoutDetailView(workout: workout)
        } label: {
            layout {
                Text(title)
                    .font(Theme.Typography.footnoteStrong)
                    .foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.name)
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text(workout.date.formatted(date: .abbreviated, time: .shortened))
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(Theme.Iconography.small)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Theme.Spacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(AppInteractionButtonStyle())
    }

    private func summarySection(comparison: WorkoutSimilarityComparison) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
            : AnyLayout(StatColumns())
        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Label(comparison.kind.title, systemImage: comparison.kind.iconName)
                .font(Theme.Typography.headline)
                .foregroundStyle(Theme.Colors.accent)

            layout {
                DisplayStat(value: comparison.sharedExerciseCount.formatted(), label: "shared")
                DisplayStat(value: comparison.samePositionCount.formatted(), label: "same position")
                DisplayStat(value: (comparison.rows.count - comparison.samePositionCount).formatted(),
                            label: "changes")
            }
        }
    }

    private func comparisonRowsSection(rows: [WorkoutSimilarityComparisonRow]) -> some View {
        let changes = rows.filter { $0.kind != .samePosition }
        let canFilter = !changes.isEmpty && changes.count < rows.count
        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(title: "Exercise order")
            if rows.isEmpty {
                unavailableState
            } else {
                if canFilter {
                    AppSegmentedPicker(title: "Exercise order", selection: $changesOnly,
                                       options: [("All exercises", false), ("Changes only", true)])
                }

                VStack(spacing: 0) {
                    ForEach(changesOnly && canFilter ? changes : rows) { row in
                        WorkoutSimilarityComparisonRowCard(row: row)
                    }
                }
                .animation(reduceMotion ? nil : Theme.Animation.quick, value: changesOnly)
            }
        }
    }

    private var unavailableState: some View {
        EmptyStateCard(title: "Comparison unavailable", message: "This workout match is no longer available.")
    }
}

private struct WorkoutSimilarityComparisonRowCard: View {
    let row: WorkoutSimilarityComparisonRow
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var tint: Color {
        switch row.kind {
        case .samePosition: return Theme.Colors.success
        case .moved: return Theme.Colors.accent
        case .onlyInSelected: return Theme.Colors.warning
        case .onlyInPrior: return Theme.Colors.textSecondary
        }
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.md))
        layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.selectedExerciseName ?? row.priorExerciseName ?? "Exercise")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                if let prior = row.priorExerciseName, let selected = row.selectedExerciseName,
                   prior != selected {
                    Text("Previously \(prior)")
                        .font(Theme.Typography.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                Text(row.kind.title)
                    .font(Theme.Typography.footnoteStrong)
                    .foregroundStyle(tint)
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            HStack(spacing: Theme.Spacing.sm) {
                if let prior = row.priorPosition {
                    Text("#\(prior)")
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityLabel("Prior position \(prior)")
                }
                if row.selectedPosition != nil && row.priorPosition != nil {
                    Image(systemName: "arrow.forward")
                        .font(Theme.Iconography.mediumStrong)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityHidden(true)
                }
                if let current = row.selectedPosition {
                    Text("#\(current)")
                        .foregroundStyle(Theme.Colors.accent)
                        .accessibilityLabel("Selected position \(current)")
                }
            }
            .font(Theme.Typography.numberSmall)
            .layoutPriority(1)
        }
        .ledgerRow()
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI

struct WorkoutSimilaritySection: View {
    let review: WorkoutSimilarityReview
    var onCompare: (WorkoutSimilarityMatch) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(
                title: "Similar workouts",
                help: "Matches earlier workouts by shared exercises and exercise order."
            )

            if let bestMatch = review.bestMatch {
                MetricTileButton(
                    chevronPlacement: .none,
                    action: { onCompare(bestMatch) },
                    content: { WorkoutSimilarityBestMatchCard(match: bestMatch) }
                )
            } else {
                WorkoutSimilarityEmptyState()
            }

            if !review.exactOrderMatches.isEmpty {
                WorkoutSimilarityMatchList(
                    title: "Same exercises, same order",
                    matches: review.exactOrderMatches,
                    onCompare: onCompare
                )
            }

            if !review.reorderedExerciseMatches.isEmpty {
                WorkoutSimilarityMatchList(
                    title: "Same exercises, different order",
                    matches: review.reorderedExerciseMatches,
                    onCompare: onCompare
                )
            }
        }
    }
}

private struct WorkoutSimilarityBestMatchCard: View {
    let match: WorkoutSimilarityMatch
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Closest earlier workout")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                Text(SharedFormatters.workoutTitleParts(match.priorWorkoutName).title)
                    .font(Theme.Typography.title3)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(match.priorWorkoutDate.formatted(date: .abbreviated, time: .shortened))
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
                : AnyLayout(StatColumns())
            layout {
                DisplayStat(value: "\(match.sharedExerciseCount)", label: "shared", tint: Theme.Colors.accent)
                DisplayStat(value: "\(match.samePositionCount)", label: "same position")
                DisplayStat(value: "\(match.priorExerciseCount)", label: "prior exercises")
            }
            Label("Compare sessions", systemImage: "arrow.left.arrow.right")
                .font(Theme.Typography.subheadlineStrong)
                .foregroundStyle(Theme.Colors.accent)
        }
        .padding(Theme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard()
    }

}

private struct WorkoutSimilarityMatchList: View {
    let title: String
    let matches: [WorkoutSimilarityMatch]
    let onCompare: (WorkoutSimilarityMatch) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(title)
                .font(Theme.Typography.subheadlineStrong)
                .foregroundStyle(Theme.Colors.textPrimary)

            VStack(spacing: 0) {
                ForEach(matches) { match in
                    MetricTileButton(
                        chevronPlacement: .none,
                        action: { onCompare(match) },
                        content: { WorkoutSimilarityMatchRow(match: match) }
                    )
                }
            }
        }
    }
}

private struct WorkoutSimilarityMatchRow: View {
    let match: WorkoutSimilarityMatch
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.md))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(match.priorWorkoutDate.formatted(date: .abbreviated, time: .shortened))
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text("\(match.sharedExerciseCount) shared, \(match.samePositionCount) in the same spot")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text("Compare")
                .font(Theme.Typography.subheadlineStrong)
                .foregroundStyle(Theme.Colors.accent)
        }
        .ledgerRow()
    }
}

private struct WorkoutSimilarityEmptyState: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Nothing like this one in your history yet.")
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .ledgerRow()
    }
}

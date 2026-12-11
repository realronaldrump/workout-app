import SwiftUI

struct WorkoutsInRangeView: View {
    let rangeLabel: String
    private let sortedWorkouts: [Workout]

    init(workouts: [Workout], rangeLabel: String) {
        self.rangeLabel = rangeLabel
        sortedWorkouts = workouts.sorted { $0.date > $1.date }
    }

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    StatsPageHeader(
                        eyebrow: rangeLabel,
                        title: "Workouts",
                        subtitle: SharedFormatters.count(sortedWorkouts.count, "session"),
                        systemImage: "calendar"
                    )
                    .padding(.bottom, Theme.Spacing.lg)

                    if sortedWorkouts.isEmpty {
                        EmptyStateCard(
                            title: "No sessions in this range",
                            message: "Choose a different date range in Workout health.",
                            icon: "calendar",
                            tint: Theme.Colors.accent
                        )
                    } else {
                        ForEach(Array(sortedWorkouts.enumerated()), id: \.element.id) { index, workout in
                            WorkoutHistoryRow(
                                workout: workout,
                                showsRule: index > 0,
                                continuesTimeline: index < sortedWorkouts.count - 1
                            )
                        }
                    }
                }
                .padding(.top, Theme.Spacing.md)
                .padding(.bottom, Theme.Spacing.xxl)
                .padding(.horizontal, Theme.Layout.screenGutter)
                .contentColumn()
            }
        }
        .collapsingTitle("Workouts")
    }
}

import SwiftUI

struct PerformanceLabVariantSection: View {
    let patterns: [WorkoutVariantPattern]
    let onSelectWorkout: (Workout) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(
                title: "Workout variants",
                help: "Compares similar sessions by exercise order, duration, time and gym."
            ) {
                NavigationLink {
                    WorkoutVariantReviewView()
                } label: {
                    TextLinkLabel(title: "See all")
                }
                .buttonStyle(AppInteractionButtonStyle())
            }

            if patterns.isEmpty {
                Text("Variants need at least 4 workouts with the same exercises.")
                    .font(Theme.Typography.body)
                    .foregroundColor(Theme.Colors.textSecondary)
                    .padding(Theme.Spacing.lg)
                    .softCard(elevation: 2)
            } else {
                VStack(spacing: Theme.Spacing.md) {
                    ForEach(patterns) { pattern in
                        MetricTileButton(
                            chevronPlacement: .bottomTrailing,
                            action: { onSelectWorkout(pattern.representativeWorkout) },
                            content: {
                                WorkoutVariantPatternCard(pattern: pattern, maxEvidence: 1)
                            }
                        )
                    }
                }
            }
        }
    }
}

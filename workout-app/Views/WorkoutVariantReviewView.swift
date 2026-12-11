import SwiftUI

struct WorkoutVariantReviewView: View {
    var focusWorkoutId: UUID?

    @EnvironmentObject private var variantEngine: WorkoutVariantEngine
    @State private var selectedWorkout: Workout?

    @State private var allPatternsVisible = false

    private var focusedReview: WorkoutVariantWorkoutReview? {
        guard let focusWorkoutId else { return nil }
        return variantEngine.review(for: focusWorkoutId)
    }

    private var standoutPatterns: [WorkoutVariantPattern] {
        let patterns = variantEngine.library.standoutPatterns
        return allPatternsVisible ? patterns : Array(patterns.prefix(3))
    }

    private var recentReviews: [WorkoutVariantWorkoutReview] {
        variantEngine.library.recentReviews.filter { $0.id != focusWorkoutId }
    }

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    header

                    if variantEngine.isAnalyzing && variantEngine.library.recentReviews.isEmpty && variantEngine.library.standoutPatterns.isEmpty {
                        LoadingCard()
                    } else if standoutPatterns.isEmpty && recentReviews.isEmpty && focusedReview == nil {
                        emptyState
                    } else {
                        if let focusedReview {
                            focusedWorkoutSection(focusedReview)
                        }

                        if !standoutPatterns.isEmpty {
                            standoutPatternsSection
                        }

                        if !recentReviews.isEmpty {
                            recentReviewsSection
                        }
                    }
                }
                .padding(.top, Theme.Spacing.sm)
                .padding(.bottom, Theme.Spacing.xxl)
                .padding(.horizontal, Theme.Layout.screenGutter)
                .contentColumn()
            }
        }
        .collapsingTitle("Workout variants")
        .navigationDestination(item: $selectedWorkout) { workout in
            WorkoutDetailView(workout: workout)
        }
    }

    private var header: some View {
        StatsPageHeader(
            eyebrow: "Variants",
            title: "Workout variants",
            systemImage: "square.3.layers.3d",
            help: "Compares similar workouts by exercise order, duration, time, and gym. Differences do not establish cause."
        )
    }

    private func focusedWorkoutSection(_ review: WorkoutVariantWorkoutReview) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(title: "This workout")
            WorkoutVariantSummaryCard(review: review, maxDifferences: 0)

            VStack(spacing: Theme.Spacing.md) {
                ForEach(review.differences) { difference in
                    WorkoutVariantDetailCard(difference: difference)
                }
            }
        }
    }

    private var standoutPatternsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(title: "Standout patterns") {
                let count = variantEngine.library.standoutPatterns.count
                if count > 3 {
                    Button {
                        allPatternsVisible.toggle()
                        Haptics.selection()
                    } label: {
                        TextLinkLabel(title: allPatternsVisible ? "Show fewer" : "All \(count)", showsChevron: false)
                    }
                    .buttonStyle(AppInteractionButtonStyle())
                }
            }

            ForEach(standoutPatterns) { pattern in
                MetricTileButton(
                    chevronPlacement: .bottomTrailing,
                    action: { selectedWorkout = pattern.representativeWorkout },
                    content: {
                        WorkoutVariantPatternCard(pattern: pattern)
                    }
                )
            }
        }
    }

    private var recentReviewsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(title: "Recent sessions")

            ForEach(recentReviews) { review in
                MetricTileButton(
                    chevronPlacement: .bottomTrailing,
                    action: { selectedWorkout = review.workout },
                    content: {
                        WorkoutVariantSummaryCard(review: review, maxDifferences: 1)
                    }
                )
            }
        }
    }

    private var emptyState: some View {
        EmptyStateCard(
            title: "Not enough similar workouts",
            message: "Once you repeat a routine, this view can compare changes in exercise order, timing and location."
        )
    }
}

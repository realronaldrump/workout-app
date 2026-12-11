import SwiftUI

struct MuscleBalanceDetailView: View {
    @ObservedObject var dataManager: WorkoutDataManager
    let dateRange: DateInterval
    var rangeLabel: String?

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    StatsPageHeader(
                        eyebrow: rangeLabel ?? "Muscles",
                        title: "Muscle balance",
                        systemImage: "figure.strengthtraining.traditional"
                    )

                    MuscleHeatmapView(
                        dataManager: dataManager,
                        dateRange: dateRange
                    )
                }
                .padding(.vertical, Theme.Spacing.xl)
                .padding(.horizontal, Theme.Spacing.lg)
                .contentColumn()
            }
        }
        .collapsingTitle("Muscle balance")
    }
}

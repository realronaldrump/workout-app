import SwiftUI

struct EmptyFrequencyWindowState: View {
    let selectedWindow: FrequencyInsightWindow
    let showAllTime: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("No muscle data in this range")
                .font(Theme.Typography.bodyBold)
                .foregroundColor(Theme.Colors.textPrimary)

            if selectedWindow == .allTime {
                Text("Assign muscle roles to your exercises to see coverage.")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
            } else {
                AppPillButton(title: "Show all time", systemImage: "calendar", action: showAllTime)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.md)
        .softCard(elevation: 1)
    }
}

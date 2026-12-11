import SwiftUI

/// Short windows preserve the sequence of hits, gaps and saved breaks.
struct FrequencyCoverageLeaderboard: View {
    let insights: [FrequencyInsight]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let first = insights.first, first.windowWeeks <= 52 {
                Text("Each block is a week, oldest first. Blue marks training. A dash marks a break.")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .padding(.top, Theme.Spacing.md)
            }
            ForEach(Array(insights.enumerated()), id: \.element.id) { index, insight in
                FrequencyCoverageRow(insight: insight)
                    .ledgerRow(showsRule: index > 0)
            }
        }
        .padding(.horizontal, Theme.Spacing.md)
        .softCard()
    }
}

private struct FrequencyCoverageRow: View {
    let insight: FrequencyInsight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm))
            layout {
                Text(insight.muscleGroup)
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text(insight.coverageSummary)
                    .font(Theme.Typography.subheadlineStrong)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .monospacedDigit()
            }
            if insight.windowWeeks <= 52 {
                let states = insight.weeklyStates
                HStack(spacing: states.count > 24 ? 2 : 3) {
                    ForEach(states.indices, id: \.self) { index in
                        let state = states[index]
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(state == .trained ? Theme.Colors.accent : Theme.Colors.panelStrong)
                            .frame(height: 13)
                            .overlay {
                                if state == .excused {
                                    Capsule().fill(Theme.Colors.textSecondary)
                                        .frame(height: 2)
                                        .padding(.horizontal, 1)
                                }
                            }
                    }
                }
                .accessibilityHidden(true)
            } else {
                ProgressView(value: insight.coverageRatio)
                    .tint(Theme.Colors.accent)
                    .accessibilityHidden(true)
            }
            Text(insight.recencyDescription)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

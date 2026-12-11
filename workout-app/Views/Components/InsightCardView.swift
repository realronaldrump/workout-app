import SwiftUI

struct InsightCardView: View {
    let insight: Insight
    var onTap: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if let onTap {
                Button(
                    action: {
                        Haptics.selection()
                        onTap()
                    },
                    label: { card(showsChevron: true) }
                )
                .buttonStyle(PressableCardButtonStyle())
            } else {
                // Without an action this is information, not a control, so it should
                // not announce itself as a button or swallow taps.
                card(showsChevron: false)
            }
        }
    }

    private func card(showsChevron: Bool) -> some View {
        HStack(alignment: .top, spacing: Theme.Spacing.md) {
            if !typeSize.isAccessibilitySize {
                IconTile(systemImage: insight.type.iconName, tint: SharedFormatters.highlightTint(for: insight.type))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(insight.title)
                    .font(Theme.Typography.headline)
                    .foregroundColor(Theme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(insight.message)
                    .font(Theme.Typography.subheadline)
                    .foregroundColor(Theme.Colors.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Text(insight.date.formatted(.relative(presentation: .named)))
                    .font(Theme.Typography.caption)
                    .foregroundColor(Theme.Colors.textTertiary)
            }

            Spacer(minLength: 0)

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(Theme.Typography.captionStrong)
                    .foregroundColor(Theme.Colors.textTertiary)
                    .padding(.top, Theme.Spacing.xs)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(Theme.Spacing.md)
        .softCard()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ZStack {
        Theme.Colors.background.ignoresSafeArea()

        ScrollView {
            VStack(spacing: 20) {
                InsightCardView(insight: Insight(
                    id: UUID(),
                    type: .personalRecord,
                    title: "PR",
                    message: "Bench Press: 225 lbs (+10 lbs)",
                    exerciseName: "Bench Press",
                    date: Date(),
                    priority: 10,
                    actionLabel: "Trend",
                    metric: 225
                ))

                InsightCardView(insight: Insight(
                    id: UUID(),
                    type: .strengthGain,
                    title: "1RM",
                    message: "Shoulder Press: 55 lbs (+5 lbs)",
                    exerciseName: "Shoulder Press",
                    date: Date(),
                    priority: 6,
                    actionLabel: "History",
                    metric: 55
                ))
            }
            .padding()
        }
    }
}

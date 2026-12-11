import SwiftUI

/// Before you lift: how recovery compares with the last month, then the muscle groups
/// that have gone longest without work, each one tap from a session.
struct PreWorkoutBriefingCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let recoverySignals: [RecoverySignal]
    let muscleSuggestions: [MuscleGroupSuggestion]
    let onStartSession: (String?) -> Void
    let onExerciseTap: (String) -> Void
    let onViewAllMuscleRecency: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(title: "Training ideas") {
                Button(action: onViewAllMuscleRecency) {
                    TextLinkLabel(title: "All muscles")
                }
                .buttonStyle(.plain)
            }

            if !muscleSuggestions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(muscleSuggestions.enumerated()), id: \.element.id) { index, suggestion in
                        suggestionRow(suggestion, showsRule: index > 0)
                    }
                }
                .padding(.horizontal, Theme.Spacing.md)
                .softCard()
            }

            if !recoverySignals.isEmpty {
                recoverySignalsRow
            }

            if isEmpty {
                Text("Log workouts to see which muscles have gone longest between sessions.")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var isEmpty: Bool {
        recoverySignals.isEmpty && muscleSuggestions.isEmpty
    }

    // MARK: - Recovery Signals

    private var recoverySignalsRow: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recovery · 7 days vs. prior 30")
                    .sectionHeaderStyle()
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Theme.Spacing.sm)
                AppHelpButton(title: "Recovery signals", message: "Compares the last 7 days with the average of the 30 days before.")
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(recoverySignals.enumerated()), id: \.element.id) { index, signal in
                        recoveryStat(signal)
                            .padding(.leading, index == 0 ? 0 : Theme.Spacing.md)
                            .overlay(alignment: .leading) {
                                if index > 0 {
                                    Rectangle()
                                        .fill(Theme.Colors.rule)
                                        .frame(width: 1)
                                        .accessibilityHidden(true)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    ForEach(recoverySignals) { signal in
                        recoveryStat(signal)
                    }
                }
            }
            .padding(Theme.Spacing.md)
            .softCard()
        }
    }

    private func recoveryStat(_ signal: RecoverySignal) -> some View {
        let delta = TrendDelta(
            current: signal.currentValue,
            previous: signal.baselineValue,
            higherIsBetter: signal.metric != .restingHeartRate
        )

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: signal.icon)
                    .font(Theme.Iconography.small)
                    .foregroundStyle(signal.metric.chartColor)
                    .accessibilityHidden(true)
                Text(signal.metric.title)
                    .font(Theme.Typography.captionStrong)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(String(format: "%.1f", signal.currentValue))
                    .font(Theme.Typography.number)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(signal.unit)
                    .font(Theme.Typography.caption2)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            if let delta {
                DeltaTag(delta: delta)
            } else {
                Text(String(format: "%+.1f%%", signal.percentChange))
                    .font(Theme.Typography.caption2Bold)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(signal.metric.title): \(String(format: "%.1f", signal.currentValue)) \(signal.unit), " +
            "\(String(format: "%+.1f", signal.percentChange)) percent vs baseline"
        )
    }

    // MARK: - Muscle Suggestions

    private func suggestionRow(_ suggestion: MuscleGroupSuggestion, showsRule: Bool) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm))
        return HStack(spacing: Theme.Spacing.sm) {
            PlateMark(category: PlateCategory.region(for: suggestion.group), height: 36)
            VStack(alignment: .leading, spacing: 0) {
                layout {
                    Text(suggestion.group.displayName)
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(lastTrained(suggestion.daysSince))
                        .font(Theme.Typography.captionStrong)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityLabel("Last trained \(lastTrained(suggestion.daysSince))")
                }

                if let first = suggestion.options.first {
                    Button {
                        onExerciseTap(first.name)
                    } label: {
                        HStack(spacing: Theme.Spacing.xs) {
                            Text(first.name)
                                .font(Theme.Typography.subheadlineStrong)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "chevron.right")
                                .font(Theme.Iconography.micro)
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(Theme.Colors.accent)
                        .frame(minHeight: Theme.Layout.minimumTapTarget, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(AppInteractionButtonStyle())
                    .accessibilityHint("Opens exercise details")
                }
            }
            Spacer(minLength: 0)

            if let first = suggestion.options.first {
                Button {
                    onStartSession(first.name)
                } label: {
                    Image(systemName: "plus")
                        .font(Theme.Iconography.title3Strong)
                        .foregroundStyle(Theme.Colors.accent)
                        .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                        .background(Theme.Colors.accentTint, in: Circle())
                        .contentShape(.rect)
                }
                .buttonStyle(AppInteractionButtonStyle())
                .accessibilityLabel("Start session with \(first.name)")
                .accessibilityHint(suggestion.options.count > 1 ? "Touch and hold for other exercises" : "")
                .contextMenu {
                    ForEach(suggestion.options) { option in
                        Button(option.name, systemImage: "plus") { onStartSession(option.name) }
                    }
                }
            }
        }
        .ledgerRow(showsRule: showsRule, verticalPadding: Theme.Spacing.sm)
    }

    private func lastTrained(_ days: Int) -> String {
        switch days {
        case 0: return "today"
        case 1: return "yesterday"
        default: return "\(days) days ago"
        }
    }
}

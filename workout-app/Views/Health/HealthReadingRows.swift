import SwiftUI

struct HealthSummaryCardModel: Identifiable {
    let id: String
    let metric: HealthMetric
    let title: String
    let value: String
    let unit: String
    let icon: String
    let tint: Color
    let isPartial: Bool
    let delta: TrendDelta?
    let sparklineValues: [Double]
}

struct FeaturedHealthReading: View {
    let model: HealthSummaryCardModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var subtitle: String {
        if model.isPartial { return "Today so far" }
        let count = model.sparklineValues.count
        let unit = model.metric == .sleep ? "night" : "day"
        return "Average over " + SharedFormatters.count(count, unit)
    }

    var body: some View {
        let layout = dynamicTypeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Theme.Spacing.md))
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .lastTextBaseline, spacing: 5) {
                        Text(model.value)
                            .font(Theme.Typography.heroNumber)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .contentTransition(.numericText())
                        Text(model.unit)
                            .font(Theme.Typography.title4)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    Text(subtitle)
                        .font(Theme.Typography.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)
                if model.sparklineValues.count > 1 {
                    Sparkline(values: model.sparklineValues, tint: model.tint)
                        .frame(height: 56)
                        .padding(.horizontal, 4)
                }
            }
            if let delta = model.delta {
                Divider()
                HStack(spacing: Theme.Spacing.sm) {
                    DeltaTag(delta: delta)
                    Text("vs \(model.metric.format(delta.previous)) \(model.unit) last period")
                        .font(Theme.Typography.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(Theme.Iconography.small)
                        .foregroundStyle(Theme.Colors.textTertiary)
                        .accessibilityHidden(true)
                }
            } else {
                TextLinkLabel(title: "View trend")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(model.title), \(model.value) \(model.unit), \(subtitle)")
        .accessibilityValue(model.delta.map { "\($0.label) versus last period" } ?? "")
    }
}

/// A period average, change from the previous period and the corresponding trend.
struct HealthReadingRow: View {
    let model: HealthSummaryCardModel
    var showsRule = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Theme.Spacing.md))
        layout {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: model.icon)
                        .foregroundStyle(model.tint)
                        .font(Theme.Iconography.mediumStrong)
                        .frame(width: 18)
                        .accessibilityHidden(true)
                    Text(model.title)
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let delta = model.delta {
                    DeltaTag(delta: delta, suffix: "vs prior")
                } else {
                    Text(model.isPartial ? "Today so far" : "Daily average")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if dynamicTypeSize <= .large, model.sparklineValues.count > 1 {
                Sparkline(values: model.sparklineValues, tint: model.tint, areaFill: true)
                    .frame(width: 48, height: 26)
            }

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(model.value)
                    .font(Theme.Typography.number)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(model.unit)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .frame(minWidth: dynamicTypeSize.isAccessibilitySize ? 0 : 82, alignment: .trailing)
            .layoutPriority(1)
        }
        .ledgerRow(showsRule: showsRule)
        .accessibilityElement(children: .combine)
    }
}

/// A Health category in the index: its name in the display face and what it holds.
struct HealthCategoryRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let category: HealthHubCategory
    /// The Body row shows the current trend weight.
    var value: String?
    var showsRule = true

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Image(systemName: category.icon)
                .font(Theme.Iconography.title3Strong)
                .foregroundStyle(category.tint)
                .frame(width: 42, height: 42)
                .background(category.tint.opacity(0.11), in: RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(category.title)
                    .font(Theme.Typography.cardHeader)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(category.subtitle)
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if dynamicTypeSize.isAccessibilitySize, let value {
                    Text(value)
                        .font(Theme.Typography.numberSmall)
                        .foregroundStyle(Theme.Colors.textPrimary)
                }
            }

            Spacer(minLength: Theme.Spacing.sm)

            if !dynamicTypeSize.isAccessibilitySize, let value {
                Text(value)
                    .font(Theme.Typography.numberSmall)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .layoutPriority(1)
            }

            Image(systemName: "chevron.right")
                .font(Theme.Typography.captionBold)
                .foregroundStyle(Theme.Colors.textTertiary)
                .accessibilityHidden(true)
        }
        .ledgerRow(showsRule: showsRule)
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI

struct WorkoutVariantSummaryCard: View {
    let review: WorkoutVariantWorkoutReview
    var maxDifferences: Int = 2

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text(review.workout.date.formatted(date: .abbreviated, time: .shortened))
                .font(Theme.Typography.captionStrong)
                .foregroundStyle(Theme.Colors.accent)

            Text(review.variantLabel)
                .font(Theme.Typography.title3)
                .foregroundStyle(Theme.Colors.textPrimary)

            if maxDifferences > 0 {
                VStack(spacing: Theme.Spacing.md) {
                    ForEach(Array(review.differences.prefix(maxDifferences))) { difference in
                        WorkoutVariantDifferenceRow(difference: difference)
                    }
                }
            }

            Text("\(review.exactVariantSampleSize) of \(review.peerSampleSize) similar sessions")
                .font(Theme.Typography.footnote)
                .foregroundStyle(Theme.Colors.textSecondary)
                .padding(.trailing, Theme.Spacing.lg)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 2)
    }
}

struct WorkoutVariantPatternCard: View {
    let pattern: WorkoutVariantPattern
    var maxEvidence: Int = 2

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text(pattern.groupLabel)
                .font(Theme.Typography.title3)
                .foregroundStyle(Theme.Colors.textPrimary)
            Text(patternLead(for: pattern))
                .font(Theme.Typography.calloutStrong)
                .foregroundStyle(Theme.Colors.textSecondary)

            Text(primarySummary(for: pattern.evidence))
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textPrimary)

            ForEach(Array(pattern.evidence.prefix(maxEvidence))) { comparison in
                HStack(spacing: Theme.Spacing.sm) {
                    Text(friendlyMetricName(for: comparison))
                        .font(Theme.Typography.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                    Spacer(minLength: 0)
                    Text(comparison.percentDeltaLabel)
                        .font(Theme.Typography.footnoteBold)
                        .monospacedDigit()
                        .foregroundStyle(Theme.Colors.accent)
                        .layoutPriority(1)
                }
                .accessibilityElement(children: .combine)
            }

            let date = pattern.representativeWorkout.date.formatted(date: .abbreviated, time: .omitted)
            Text("\(pattern.sampleSize) sessions vs \(pattern.baselineSampleSize) · \(date)")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
                .padding(.trailing, Theme.Spacing.lg)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 1)
    }
}

struct WorkoutVariantDetailCard: View {
    let difference: WorkoutVariantDifferenceInsight
    @State private var showNumbers = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Label(difference.kind.title, systemImage: difference.kind.iconName)
                .font(Theme.Typography.footnoteStrong)
                .foregroundStyle(Theme.Colors.accent)
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(leadText(for: difference))
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(comparisonCaption(for: difference))
                    .font(Theme.Typography.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            Text(primarySummary(for: difference.evidence))
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)

            DisclosureGroup(isExpanded: $showNumbers) {
                VStack(spacing: Theme.Spacing.sm) {
                    ForEach(difference.evidence) { comparison in
                        WorkoutVariantMetricRow(comparison: comparison)
                    }
                }
                .padding(.top, Theme.Spacing.sm)
            } label: {
                Text(showNumbers ? "Hide numbers" : "See numbers")
                    .font(Theme.Typography.subheadlineStrong)
                    .foregroundStyle(Theme.Colors.accent)
                    .frame(minHeight: Theme.Layout.minimumTapTarget)
            }
        }
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 1)
    }
}

struct WorkoutVariantDifferenceRow: View {
    let difference: WorkoutVariantDifferenceInsight

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.sm) {
            Image(systemName: difference.kind.iconName)
                .font(Theme.Typography.captionBold)
                .foregroundStyle(Theme.Colors.accent)
                .frame(width: 26, height: 26)
                .background(Theme.Colors.accentTint)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(leadText(for: difference))
                    .font(Theme.Typography.calloutStrong)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(comparisonCaption(for: difference))
                    .font(Theme.Typography.microcopy)
                    .foregroundStyle(Theme.Colors.textSecondary)
                Text(primarySummary(for: difference.evidence))
                    .font(Theme.Typography.microcopy)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
    }
}

struct WorkoutVariantMetricRow: View {
    let comparison: WorkoutVariantMetricComparison

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Label(friendlyMetricName(for: comparison), systemImage: comparison.kind.iconName)
                .font(Theme.Typography.calloutStrong)
                .foregroundStyle(Theme.Colors.textPrimary)
            Text("About \(differenceLabel(for: comparison)) (\(comparison.percentDeltaLabel))")
                .font(Theme.Typography.footnoteStrong)
                .foregroundStyle(Theme.Colors.accent)
            averageRow(label: "Variant", count: comparison.variantSampleSize,
                       average: comparison.variantAverage, tint: Theme.Colors.accent)
            averageRow(label: "Baseline", count: comparison.baselineSampleSize,
                       average: comparison.baselineAverage, tint: Theme.Colors.textSecondary)
        }
        .ledgerRow()
    }

    private func averageRow(label: String, count: Int, average: Double, tint: Color) -> some View {
        let largest = max(comparison.variantAverage, comparison.baselineAverage)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.xs))
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            layout {
                Text("\(label) · \(SharedFormatters.count(count, "session"))")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text(formattedValue(average, kind: comparison.kind))
                    .font(Theme.Typography.footnoteBold)
                    .monospacedDigit()
                    .foregroundStyle(Theme.Colors.textPrimary)
            }
            if largest > 0, min(comparison.variantAverage, comparison.baselineAverage) >= 0 {
                ProgressView(value: average, total: largest)
                    .tint(tint)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func formattedValue(_ value: Double, kind: WorkoutVariantMetricKind) -> String {
        switch kind {
        case .exerciseEstimatedMax:
            return "\(Int(value.rounded())) lbs"
        case .totalVolume:
            return SharedFormatters.volumeWithUnit(value)
        case .totalSets:
            return "\(Int(value.rounded())) sets"
        case .durationMinutes:
            return SharedFormatters.durationMinutes(value)
        }
    }
}

private func primarySummary(for evidence: [WorkoutVariantMetricComparison]) -> String {
    guard let first = evidence.first else { return "Not enough history yet." }
    if let second = evidence.dropFirst().first(where: { $0.trend != first.trend }) {
        return "\(effectClause(for: first)), but \(effectClause(for: second, capitalize: false))."
    }
    return "\(effectClause(for: first))."
}

private func effectClause(for comparison: WorkoutVariantMetricComparison, capitalize: Bool = true) -> String {
    let subject: String
    switch comparison.kind {
    case .exerciseEstimatedMax:
        subject = friendlyMetricName(for: comparison)
    case .totalVolume:
        subject = "total volume"
    case .totalSets:
        subject = "set count"
    case .durationMinutes:
        subject = "the session"
    }

    let prefix = capitalize ? subject.prefix(1).uppercased() + subject.dropFirst() : subject

    switch comparison.kind {
    case .durationMinutes:
        return "\(prefix) is usually \(durationWord(for: comparison))"
    default:
        return "\(prefix) is usually \(magnitudeWords(for: comparison))"
    }
}

private func leadText(for difference: WorkoutVariantDifferenceInsight) -> String {
    switch difference.kind {
    case .firstExercise:
        return "When \(exerciseName(fromFirstLabel: difference.variantLabel)) is first"
    case .durationBand:
        return sessionLengthLead(from: difference.variantLabel)
    case .exerciseCountBand:
        return sessionSizeLead(from: difference.variantLabel)
    case .timeOfDay:
        return timeLead(from: difference.variantLabel)
    case .gym:
        return "At \(difference.variantLabel)"
    }
}

private func comparisonCaption(for difference: WorkoutVariantDifferenceInsight) -> String {
    switch difference.kind {
    case .firstExercise:
        return "Compared with \(exerciseName(fromFirstLabel: difference.baselineLabel)) first."
    case .durationBand:
        return "Compared with \(difference.baselineLabel.lowercased())."
    case .exerciseCountBand:
        return "Compared with \(difference.baselineLabel.lowercased())."
    case .timeOfDay:
        return "Compared with \(difference.baselineLabel.lowercased())."
    case .gym:
        return "Compared with \(difference.baselineLabel)."
    }
}

private func patternLead(for pattern: WorkoutVariantPattern) -> String {
    "\(pattern.variantLabel) compared with \(pattern.baselineLabel.lowercased())"
}

private func exerciseName(fromFirstLabel label: String) -> String {
    label.replacingOccurrences(of: " first", with: "")
}

private func sessionLengthLead(from label: String) -> String {
    switch label {
    case "Short session":
        return "On shorter sessions"
    case "Long session":
        return "On longer sessions"
    default:
        return "On your usual-length sessions"
    }
}

private func sessionSizeLead(from label: String) -> String {
    switch label {
    case "Compact session":
        return "On smaller sessions"
    case "Extended session":
        return "On bigger sessions"
    default:
        return "On your usual-size sessions"
    }
}

private func timeLead(from label: String) -> String {
    switch label {
    case "Early session":
        return "When you train early"
    case "Morning session":
        return "When you train in the morning"
    case "Afternoon session":
        return "When you train in the afternoon"
    case "Evening session":
        return "When you train in the evening"
    case "Late session":
        return "When you train late"
    default:
        return "When you train"
    }
}

private func friendlyMetricName(for comparison: WorkoutVariantMetricComparison) -> String {
    switch comparison.kind {
    case .exerciseEstimatedMax:
        return comparison.exerciseName.map { "\($0) strength" } ?? comparison.label
    case .totalVolume:
        return "Total volume"
    case .totalSets:
        return "Set count"
    case .durationMinutes:
        return "Session length"
    }
}

private func magnitudeWords(for comparison: WorkoutVariantMetricComparison) -> String {
    let percent = abs(comparison.deltaPercent)
    let direction = comparison.trend == .higher ? "higher" : "lower"

    switch percent {
    case ..<6:
        return "a little \(direction)"
    case ..<15:
        return direction
    default:
        return "much \(direction)"
    }
}

private func durationWord(for comparison: WorkoutVariantMetricComparison) -> String {
    let percent = abs(comparison.deltaPercent)
    let direction = comparison.trend == .higher ? "longer" : "shorter"

    switch percent {
    case ..<6:
        return "a little \(direction)"
    case ..<15:
        return direction
    default:
        return "much \(direction)"
    }
}

private func differenceLabel(for comparison: WorkoutVariantMetricComparison) -> String {
    let absolute = abs(comparison.deltaAbsolute)

    switch comparison.kind {
    case .exerciseEstimatedMax:
        return "\(Int(absolute.rounded())) lb \(comparison.trend == .higher ? "more" : "less")"
    case .totalVolume:
        return "\(SharedFormatters.volumePrecise(absolute)) lbs \(comparison.trend == .higher ? "more" : "less")"
    case .totalSets:
        return "\(Int(absolute.rounded())) \(absolute.rounded() == 1 ? "set" : "sets") \(comparison.trend == .higher ? "more" : "less")"
    case .durationMinutes:
        return "\(SharedFormatters.durationMinutes(absolute)) \(comparison.trend == .higher ? "longer" : "shorter")"
    }
}

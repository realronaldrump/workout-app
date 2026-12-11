import Combine
import SwiftUI

struct HealthMetricDetailView: View {
    let metric: HealthMetric

    @EnvironmentObject var healthManager: HealthViewStore
    @EnvironmentObject private var dateRangeContext: HealthDateRangeContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var model: MetricScreenModel?
    @State private var hasComputedOnce = false
    @State private var chartSelectionDate: Date?
    @State private var selectedDay: SelectedHealthDay?

    private var earliestDate: Date? {
        healthManager.dailySnapshot.earliestDate
    }

    /// Recomputation is keyed rather than fired from every publisher emission, so a
    /// sync that changes nothing this screen shows does not rebuild the statistics.
    private var refreshKey: MetricRefreshKey {
        MetricRefreshKey(
            metric: metric,
            selectedRange: dateRangeContext.selectedRange,
            customRange: dateRangeContext.customRange,
            dataRevision: healthManager.dailyDataRevision
        )
    }

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    // The range scopes everything on this screen, so it sits above it
                    // in plain view instead of behind a toolbar menu.
                    HealthDateRangeSection(earliestDate: earliestDate, showsResolvedLabel: false)

                    if let model {
                        content(model)
                    } else if hasComputedOnce {
                        emptyState
                    } else {
                        loadingSkeleton
                    }
                }
                .padding(.top, Theme.Spacing.md)
                .padding(.bottom, Theme.Spacing.xxl)
                .padding(.horizontal, Theme.Layout.screenGutter)
                .contentColumn()
            }
        }
        .navigationTitle(metric.title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("health-metric-detail-\(metric.rawValue)")
        .task(id: refreshKey) {
            await recompute()
        }
        .navigationDestination(item: $selectedDay) { selection in
            Group {
                if let day = healthDay(for: selection.id) {
                    DailyHealthDetailView(day: day)
                } else {
                    EmptyStateCard(
                        title: "Health day unavailable",
                        message: "This day is no longer saved on this device."
                    )
                }
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private func content(_ model: MetricScreenModel) -> some View {
        MetricHeroCard(
            metric: metric,
            analysis: model.analysis,
            rangeLabel: model.rangeLabel,
            previousAverage: model.previousAverage
        )
        .staggeredAppear(index: 0)

        trendCard(model)
            .staggeredAppear(index: 1)

        MetricInsightList(insights: model.insights, tint: metric.accentColor)

        if model.analysis.hasEnoughDataForRhythm {
            MetricRhythmStrip(
                metric: metric,
                stats: model.analysis.weekdayStats,
                strongest: model.analysis.strongestWeekday,
                weakest: model.analysis.weakestWeekday,
                chartForm: model.analysis.suggestedChartForm
            )
            .padding(Theme.Spacing.lg)
            .softCard(elevation: 1)
        }

        if model.analysis.samples.count >= 14 {
            MetricCalendarGrid(metric: metric, analysis: model.analysis, domain: model.domain)
                .padding(Theme.Spacing.lg)
                .softCard(elevation: 1)
        }

        if metric == .sleep && model.sleepSummaryCount > 0 {
            sleepBreakdownSection(model)
        }
    }

    private func trendCard(_ model: MetricScreenModel) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(
                title: model.analysis.suggestedChartForm == .bars ? "Every \(metric.dailyNoun.capitalized)" : "Trend",
                help: "Tap a reading to see its date and value. Shading covers the middle half of completed days. "
                    + "The dashed line marks the median. Today’s incomplete readings are marked separately."
            )

            MetricTrendChart(
                metric: metric,
                analysis: model.analysis,
                domain: model.domain,
                selectedDate: $chartSelectionDate,
                render: model.chartRender
            )

            if let selectedMetricDate = selectedMetricDate(in: model),
               let day = healthDay(for: selectedMetricDate) {
                let source = MetricSource.healthDay(day.dayStart)
                AnalysisTile(
                    role: .revealSource,
                    destination: "the selected Health day",
                    accessibilityLabel: "\(metric.title), \(selectedMetricDate.formatted(date: .abbreviated, time: .omitted))",
                    tint: metric.accentColor,
                    action: { openMetricSource(source) },
                    content: {
                        HStack {
                            Image(systemName: "calendar")
                                .font(Theme.Iconography.title3Strong)
                                .foregroundStyle(metric.accentColor)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(selectedMetricDate.formatted(date: .abbreviated, time: .omitted))
                                    .font(Theme.Typography.bodyBold)
                                    .foregroundStyle(Theme.Colors.textPrimary)
                                Text("View day")
                                    .font(Theme.Typography.subheadlineStrong)
                                    .foregroundStyle(Theme.Colors.accent)
                            }
                            Spacer()
                        }
                    }
                )
                .accessibilityIdentifier("health-selected-day-source")
            }

            Divider().overlay(Theme.Colors.border.opacity(0.5))

            statFooter(model)
        }
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 1)
    }

    /// Reference numbers the hero deliberately leaves out. Kept as one quiet row so
    /// they support the chart rather than competing with it, which is what the four
    /// large tinted tiles used to do.
    private func statFooter(_ model: MetricScreenModel) -> some View {
        let analysis = model.analysis
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.sm), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2),
            alignment: .leading,
            spacing: Theme.Spacing.md
        ) {
            footerStat(
                "Median",
                analysis.median.map(metric.formatDisplay),
                focusDate: model.medianSampleDate
            )
            footerStat(
                metric.polarity == .lowerIsBetter ? "Lowest" : "Best",
                analysis.bestDay.map { metric.formatDisplay($0.value) },
                focusDate: analysis.bestDay?.date
            )
            footerStat(
                metric.polarity == .lowerIsBetter ? "Highest" : "Quietest",
                analysis.worstDay.map { metric.formatDisplay($0.value) },
                focusDate: analysis.worstDay?.date
            )
            footerStat(
                "Recorded",
                "\(analysis.samples.count) \(metric.dailyNoun)\(analysis.samples.count == 1 ? "" : "s")",
                focusDate: analysis.samples.last?.date
            )
        }
    }

    private func footerStat(
        _ label: String,
        _ value: String?,
        focusDate: Date?
    ) -> some View {
        AnalysisTile(
            role: .focus,
            destination: label,
            accessibilityLabel: "\(label), \(value ?? "--")",
            isSelected: focusDate != nil && chartSelectionDate == focusDate,
            tint: metric.accentColor,
            radius: Theme.CornerRadius.medium,
            padding: Theme.Spacing.sm,
            action: {
                chartSelectionDate = chartSelectionDate == focusDate ? nil : focusDate
                Haptics.selection()
            },
            content: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .sectionHeaderStyle()
                    Text(value ?? "--")
                        .font(Theme.Typography.subheadlineBold)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        )
        .disabled(focusDate == nil)
        .accessibilityIdentifier(
            "health-footer-\(label.lowercased().replacingOccurrences(of: " ", with: "-"))"
        )
    }

    private func selectedMetricDate(in model: MetricScreenModel) -> Date? {
        guard let chartSelectionDate else { return nil }
        return model.chartRender.closestPoint(to: chartSelectionDate)?.date
    }

    private func openMetricSource(_ source: MetricSource) {
        guard case .healthDay(let date) = source else { return }
        selectedDay = SelectedHealthDay(id: date)
    }

    private func healthDay(for date: Date) -> DailyHealthData? {
        healthManager.dailySnapshot.day(on: date)
    }

    // MARK: - States

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            EmptyStateCard(
                icon: metric.icon,
                tint: metric.accentColor,
                title: "No \(metric.title.lowercased()) data in this range",
                message: "This metric may not be recorded, shared with this app, or available for these dates."
            )
            HealthEmptyStateActions()
        }
    }

    /// A shaped placeholder reads as "loading this screen" where a bare spinner
    /// reads as "stalled".
    private var loadingSkeleton: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.xlarge, style: .continuous)
                .fill(metric.accentColor.opacity(0.08))
                .frame(height: 190)
            RoundedRectangle(cornerRadius: Theme.CornerRadius.large, style: .continuous)
                .fill(Theme.Colors.textPrimary.opacity(0.045))
                .frame(height: 300)
            RoundedRectangle(cornerRadius: Theme.CornerRadius.large, style: .continuous)
                .fill(Theme.Colors.textPrimary.opacity(0.045))
                .frame(height: 120)
        }
        .redacted(reason: .placeholder)
        .accessibilityLabel("Loading \(metric.title)")
    }

    // MARK: - Sleep breakdown

    private func sleepBreakdownSection(_ model: MetricScreenModel) -> some View {
        let count = model.sleepSummaryCount
        let stageAverages = model.sleepStageAverages
        let fallbackCount = model.fallbackSleepCount
        let maxHours = stageAverages.values.max() ?? 1

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(
                title: "Sleep stages",
                help: "Average hours in each sleep stage across recorded nights. If the preferred source has no usable data, "
                    + "another Apple Health source is used for that night."
            )

            if count == 0 {
                Text("No sleep stage data available.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
            } else {
                VStack(spacing: Theme.Spacing.sm) {
                    ForEach(SleepStage.allCases.filter { $0 != .unknown }, id: \.self) { stage in
                        if let hours = stageAverages[stage] {
                            sleepStageRow(stage: stage, hours: hours, maxHours: maxHours)
                        }
                    }
                }
            }

            if fallbackCount > 0 {
                Text(
                    "\(fallbackCount) night\(fallbackCount == 1 ? "" : "s") from another source"
                )
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 1)
    }

    private func sleepStageRow(stage: SleepStage, hours: Double, maxHours: Double) -> some View {
        let fraction = maxHours > 0 ? min(1, max(0, hours / maxHours)) : 0

        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack {
                Text(stage.label)
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                Spacer()
                Text(String(format: "%.1fh", hours))
                    .font(Theme.Typography.subheadlineBold)
                    .foregroundStyle(Theme.Colors.textPrimary)
            }

            GeometryReader { geo in
                Capsule()
                    .fill(sleepStageColor(stage).gradient)
                    .frame(width: geo.size.width * fraction)
            }
            .frame(height: dynamicTypeSize.isAccessibilitySize ? 16 : 10)
            .background(Theme.Colors.panelInset, in: Capsule())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stage.label)
        .accessibilityValue(String(format: "%.1f hours average", hours))
    }

    private func sleepStageColor(_ stage: SleepStage) -> Color {
        switch stage {
        case .deep: return MetricVisualStyle.indigo
        case .rem: return MetricVisualStyle.violet
        case .core: return MetricVisualStyle.sky
        case .awake: return MetricVisualStyle.amber
        case .inBed: return Theme.Colors.textSecondary
        case .unknown: return Theme.Colors.textTertiary
        }
    }

    // MARK: - Computation

    private func recompute() async {
        let request = refreshKey
        let snapshot = healthManager.dailySnapshot
        let reference = Date()
        let resolvedRange = dateRangeContext.resolvedRange(reference: reference, earliest: snapshot.earliestDate)
        let rangeLabel = dateRangeContext.rangeLabel(reference: reference, earliest: snapshot.earliestDate)
        let ranges = HealthDayComparisonRanges(
            resolvedRange: resolvedRange,
            comparesPreviousPeriod: dateRangeContext.selectedRange != .allTime
        )
        let capturedMetric = metric
        let worker = Task.detached(priority: .userInitiated) {
            try HealthMetricRangeAnalysis(
                snapshot: snapshot, metrics: [capturedMetric], ranges: ranges,
                resolvedRange: resolvedRange, now: reference
            )
        }
        let result = try? await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
        guard !Task.isCancelled, request == refreshKey, let result else { return }
        guard let analysis = result.analyses[metric] else {
            model = nil
            hasComputedOnce = true
            return
        }
        let domain = ranges.display.lowerBound...ranges.display.upperBound
        let medianDate = analysis.median.flatMap { median in
            analysis.samples.min { abs($0.value - median) < abs($1.value - median) }?.date
        }
        model = MetricScreenModel(
            analysis: analysis,
            insights: MetricNarrative.insights(for: analysis),
            previousAverage: result.previousAverages[metric],
            rangeLabel: rangeLabel,
            domain: domain,
            chartRender: MetricChartRenderModel(analysis: analysis, domain: domain),
            medianSampleDate: medianDate,
            sleepStageAverages: result.sleepStageAverages,
            sleepSummaryCount: result.sleepSummaryCount,
            fallbackSleepCount: result.fallbackSleepCount
        )
        if let chartSelectionDate, !ranges.display.contains(chartSelectionDate) {
            self.chartSelectionDate = nil
        }
        hasComputedOnce = true
    }
}

// MARK: - Supporting types

private struct MetricScreenModel {
    let analysis: MetricSeriesAnalysis
    let insights: [MetricInsight]
    let previousAverage: Double?
    let rangeLabel: String
    let domain: ClosedRange<Date>
    let chartRender: MetricChartRenderModel
    let medianSampleDate: Date?
    let sleepStageAverages: [SleepStage: Double]
    let sleepSummaryCount: Int
    let fallbackSleepCount: Int
}

private struct SelectedHealthDay: Identifiable, Hashable {
    let id: Date
}

private struct MetricRefreshKey: Hashable {
    let metric: HealthMetric
    let selectedRange: AppTimeRange
    let customRange: DateInterval
    let dataRevision: UInt64
}

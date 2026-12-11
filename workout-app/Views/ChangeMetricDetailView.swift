import SwiftUI
import Charts
// swiftlint:disable type_body_length file_length

struct ChangeMetricDetailView: View {
    let metric: ChangeMetric
    let window: ChangeMetricWindow
    let workouts: [Workout]

    @EnvironmentObject var dataManager: WorkoutDataManager
    @EnvironmentObject var annotationsManager: WorkoutAnnotationsManager
    @EnvironmentObject var gymProfilesManager: GymProfilesManager
    @State private var presentation: Presentation
    @State private var hasLoadedPresentation = false
    @State private var inspectionDate: Date?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private enum WindowBucket: String {
        case previous
        case current
    }

    private struct ChartPoint: Identifiable {
        let id: String
        let date: Date
        let value: Double
        let window: WindowBucket
    }

    private struct SessionWorkoutPresentation: Identifiable {
        let workout: Workout
        let exercisePreview: String
        let exerciseCount: Int
        let setCount: Int
        let volume: Double

        var id: UUID { workout.id }
    }

    private struct ExerciseVolumePresentation: Identifiable {
        let name: String
        let volume: Double

        var id: String { name }
    }

    fileprivate struct SessionWindowSummary {
        let title: String
        let rangeLabel: String
        let sessionCount: Int
        let activeDays: Int
        let totalDurationMinutes: Int
        let averageDurationMinutes: Double
        let totalExercises: Int
        let averageExercisesPerSession: Double
        let totalSets: Int
        let averageSetsPerSession: Double
        let totalVolume: Double
        let averageVolumePerSession: Double
        let topWorkoutName: String?
        let busiestDayLabel: String?
    }

    fileprivate struct SessionDayComparison: Identifiable {
        let id: Int
        let label: String
        let dateLabel: String
        let currentCount: Int
        let previousCount: Int
    }

    fileprivate struct SessionTypeComparison: Identifiable {
        let name: String
        let currentCount: Int
        let previousCount: Int
        let currentVolume: Double

        var id: String { name }
        var delta: Int { currentCount - previousCount }
    }

    private struct Presentation {
        let currentWorkouts: [SessionWorkoutPresentation]
        let previousWorkouts: [SessionWorkoutPresentation]
        let currentSummary: SessionWindowSummary
        let previousSummary: SessionWindowSummary
        let dayComparisons: [SessionDayComparison]
        let typeComparisons: [SessionTypeComparison]
        let maxDailySessionCount: Int
        let chartPoints: [ChartPoint]
        let chartAccessibilityValue: String
        let topVolumeWorkouts: [SessionWorkoutPresentation]
        let topExercises: [ExerciseVolumePresentation]
        let sessionsHeroNarrative: String
    }

    private struct WindowCacheKey: Equatable {
        let label: String
        let currentStart: Date
        let currentEnd: Date
        let previousStart: Date
        let previousEnd: Date
    }

    private var windowLabel: String {
        window.label
    }

    private var currentWindowTitle: String {
        if window.label.localizedCaseInsensitiveContains("week") {
            return "This week"
        }
        return "This period"
    }

    private var previousWindowTitle: String {
        if window.label.localizedCaseInsensitiveContains("week") {
            return "Last week"
        }
        return "Previous period"
    }

    private var currentWorkouts: [SessionWorkoutPresentation] { presentation.currentWorkouts }
    private var previousWorkouts: [SessionWorkoutPresentation] { presentation.previousWorkouts }
    private var currentSessionSummary: SessionWindowSummary { presentation.currentSummary }
    private var previousSessionSummary: SessionWindowSummary { presentation.previousSummary }
    private var sessionDayComparisons: [SessionDayComparison] { presentation.dayComparisons }
    private var sessionTypeComparisons: [SessionTypeComparison] { presentation.typeComparisons }
    private var maxDailySessionCount: Int { presentation.maxDailySessionCount }
    private var topVolumeWorkouts: [SessionWorkoutPresentation] { presentation.topVolumeWorkouts }
    private var topExerciseTotals: [ExerciseVolumePresentation] { presentation.topExercises }
    private var chartPoints: [ChartPoint] { presentation.chartPoints }
    private var sessionsHeroNarrative: String { presentation.sessionsHeroNarrative }

    private var windowCacheKey: WindowCacheKey {
        WindowCacheKey(
            label: window.label,
            currentStart: window.current.start,
            currentEnd: window.current.end,
            previousStart: window.previous.start,
            previousEnd: window.previous.end
        )
    }

    init(metric: ChangeMetric, window: ChangeMetricWindow, workouts: [Workout]) {
        self.metric = metric
        self.window = window
        self.workouts = workouts
        _presentation = State(initialValue: Self.makePlaceholder(metric: metric, window: window))
    }

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    if metric.title == "Sessions" {
                        sessionsDetailContent
                    } else {
                        defaultDetailContent
                    }
                }
                .padding(.vertical, Theme.Spacing.lg)
                .padding(.horizontal, Theme.Spacing.lg)
                .contentColumn()
            }
        }
        .navigationTitle(metric.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !hasLoadedPresentation {
                refreshCachedPresentation()
            }
        }
        .onChange(of: workouts) { _, _ in
            refreshCachedPresentation()
        }
        .onChange(of: metric) { _, _ in
            refreshCachedPresentation()
        }
        .onChange(of: windowCacheKey) { _, _ in
            refreshCachedPresentation()
        }
    }

    private func refreshCachedPresentation() {
        inspectionDate = nil
        presentation = Self.makePresentation(metric: metric, window: window, workouts: workouts)
        hasLoadedPresentation = true
    }

    private var sessionsDetailContent: some View {
        Group {
            sessionsHeroSection
            sessionsMetricGridSection
            sessionsRhythmSection
            sessionsMixSection
            sessionsFeedSection
        }
    }

    private var defaultDetailContent: some View {
        Group {
            headerSection
            chartSection
            supportingSection
        }
    }

    private var sessionsHeroSection: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.md))
        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Label(currentWindowTitle, systemImage: "calendar")
                .font(Theme.Typography.footnoteStrong)
                .foregroundStyle(Theme.Colors.accent)

            layout {
                Text(SharedFormatters.count(Int(metric.current), "session"))
                    .font(Theme.Typography.metricLarge)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(Theme.Colors.textPrimary)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                SessionDeltaBadge(delta: Int(metric.delta), isPositive: metric.isPositive)
            }

            Text(sessionsHeroNarrative)
                .font(Theme.Typography.callout)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()
            SessionWindowSummaryCard(summary: currentSessionSummary, tint: Theme.Colors.accent)
            Divider()
            SessionWindowSummaryCard(summary: previousSessionSummary, tint: Theme.Colors.textSecondary)
        }
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 2)
    }

    private var sessionsMetricGridSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            sectionHeader(title: "Workout comparison")

            VStack(spacing: 0) {
                SessionMetricTile(
                    title: "Active days",
                    value: "\(currentSessionSummary.activeDays)",
                    footnote: countDeltaFootnote(
                        current: currentSessionSummary.activeDays,
                        previous: previousSessionSummary.activeDays,
                        noun: "day"
                    ),
                    icon: "calendar",
                    tint: Theme.Colors.accent,
                    showsRule: false
                )
                SessionMetricTile(
                    title: "Avg duration",
                    value: durationLabel(minutes: currentSessionSummary.averageDurationMinutes),
                    footnote: formattedDeltaFootnote(
                        current: currentSessionSummary.averageDurationMinutes,
                        previous: previousSessionSummary.averageDurationMinutes,
                        formatter: { durationLabel(minutes: $0) }
                    ),
                    icon: "clock.fill",
                    tint: Theme.Colors.success
                )
                SessionMetricTile(
                    title: "Exercises / session",
                    value: decimalText(currentSessionSummary.averageExercisesPerSession),
                    footnote: formattedDeltaFootnote(
                        current: currentSessionSummary.averageExercisesPerSession,
                        previous: previousSessionSummary.averageExercisesPerSession,
                        formatter: { decimalText($0) }
                    ),
                    icon: "figure.strengthtraining.traditional",
                    tint: Theme.Colors.accentSecondary
                )
                SessionMetricTile(
                    title: "Sets / session",
                    value: decimalText(currentSessionSummary.averageSetsPerSession),
                    footnote: formattedDeltaFootnote(
                        current: currentSessionSummary.averageSetsPerSession,
                        previous: previousSessionSummary.averageSetsPerSession,
                        formatter: { decimalText($0) }
                    ),
                    icon: "number.square.fill",
                    tint: Theme.Colors.accentTertiary
                )
                SessionMetricTile(
                    title: "Volume / session",
                    value: SharedFormatters.volumeCompact(currentSessionSummary.averageVolumePerSession),
                    footnote: formattedDeltaFootnote(
                        current: currentSessionSummary.averageVolumePerSession,
                        previous: previousSessionSummary.averageVolumePerSession,
                        formatter: { SharedFormatters.volumeCompact($0) }
                    ),
                    icon: "scalemass.fill",
                    tint: Theme.Colors.warning
                )
            }
            .padding(.horizontal, Theme.Spacing.md)
            .softCard()
        }
    }

    private var sessionsRhythmSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            sectionHeader(
                title: "By day"
            )

            LazyVStack(alignment: .leading, spacing: Theme.Spacing.md) {
                HStack(spacing: Theme.Spacing.md) {
                    legendPill(title: previousWindowTitle, tint: Theme.Colors.textTertiary)
                    legendPill(title: currentWindowTitle, tint: Theme.Colors.accent)
                }

                if sessionDayComparisons.isEmpty {
                    EmptyStateTile(message: "Not enough session data to compare timing yet.")
                } else {
                    ForEach(sessionDayComparisons) { comparison in
                        SessionRhythmComparisonRow(
                            comparison: comparison,
                            maxCount: maxDailySessionCount
                        )
                    }
                }
            }
            .padding(Theme.Spacing.md)
            .softCard(cornerRadius: Theme.CornerRadius.medium, elevation: 1)
        }
    }

    private var sessionsMixSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            sectionHeader(
                title: "Workout mix"
            )

            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                if sessionTypeComparisons.isEmpty {
                    EmptyStateTile(message: "Log a few named workouts to compare the mix across weeks.")
                } else {
                    ForEach(Array(sessionTypeComparisons.prefix(6))) { item in
                        SessionMixRow(item: item)
                    }
                }
            }
            .padding(Theme.Spacing.md)
            .softCard(cornerRadius: Theme.CornerRadius.medium, elevation: 1)
        }
    }

    private var sessionsFeedSection: some View {
        LazyVStack(alignment: .leading, spacing: Theme.Spacing.md) {
            sectionHeader(
                title: "Session feed"
            )

            LazyVStack(alignment: .leading, spacing: Theme.Spacing.md) {
                sessionFeedCard(
                    title: currentWindowTitle,
                    summary: currentSessionSummary,
                    tint: Theme.Colors.accent,
                    workouts: currentWorkouts
                )

                sessionFeedCard(
                    title: previousWindowTitle,
                    summary: previousSessionSummary,
                    tint: Theme.Colors.textTertiary,
                    workouts: previousWorkouts
                )
            }
        }
    }

    private func sessionFeedCard(
        title: String,
        summary: SessionWindowSummary,
        tint: Color,
        workouts: [SessionWorkoutPresentation]
    ) -> some View {
        LazyVStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(Theme.Typography.title3)
                        .foregroundStyle(Theme.Colors.textPrimary)

                    Text(summary.rangeLabel)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }

                Spacer()

                Text("\(summary.sessionCount)")
                    .font(Theme.Typography.monoSmall)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(tint.opacity(0.12))
                    )
            }

            if workouts.isEmpty {
                EmptyStateTile(message: "No sessions in this period.")
            } else {
                ForEach(workouts) { item in
                    NavigationLink(destination: WorkoutDetailView(workout: item.workout)) {
                        SessionWorkoutCard(
                            workout: item.workout,
                            exercisePreview: item.exercisePreview,
                            exerciseCount: item.exerciseCount,
                            setCount: item.setCount,
                            volume: item.volume,
                            gymLabel: gymLabel(for: item.workout),
                            gymStyle: gymBadgeStyle(for: item.workout),
                            tint: tint
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(Theme.Spacing.md)
        .softCard(cornerRadius: Theme.CornerRadius.medium, elevation: 1)
    }

    private var headerSection: some View {
        let tint = metric.delta == 0 ? Theme.Colors.textSecondary : (metric.isPositive ? Theme.Colors.success : Theme.Colors.warning)

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(alignment: .center, spacing: Theme.Spacing.sm) {
                Label(currentWindowTitle, systemImage: "calendar")
                    .font(Theme.Typography.footnoteStrong)
                    .foregroundStyle(Theme.Colors.accent)

                Spacer(minLength: Theme.Spacing.sm)

                HStack(spacing: 4) {
                    Image(systemName: metric.delta == 0 ? "arrow.right" : (metric.isPositive ? "arrow.up.right" : "arrow.down.right"))
                        .accessibilityHidden(true)
                    Text(percentLabel)
                }
                .font(Theme.Typography.captionBold)
                .foregroundStyle(tint)
                .padding(.horizontal, Theme.Spacing.sm)
                .padding(.vertical, Theme.Spacing.xs)
                .background(Capsule().fill(tint.opacity(Theme.Opacity.mediumFill)))
                .accessibilityElement(children: .combine)
                .accessibilityLabel(metric.delta == 0 ? "No change" : "\(percentLabel) \(metric.isPositive ? "increase" : "decrease")")
            }

            Text(formatValue(metric.current))
                .font(Theme.Typography.metricLarge)
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())

            Text(windowLabel)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
                : AnyLayout(HStackLayout(spacing: Theme.Spacing.sm))
            layout {
                changeChip(title: "Previous", value: formatValue(metric.previous), tint: Theme.Colors.textTertiary)
                changeChip(title: "Change", value: deltaLabel, tint: tint)
            }
        }
        .padding(Theme.Spacing.lg)
        .softCard(cornerRadius: Theme.CornerRadius.xlarge, elevation: 2)
    }

    private func changeChip(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .sectionHeaderStyle()
            Text(value)
                .font(Theme.Typography.title3)
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.sm)
        .statChipChrome(tint: tint)
        .accessibilityElement(children: .combine)
    }

    private var inspectedPoint: ChartPoint? {
        guard let inspectionDate else { return nil }
        return chartPoints.min {
            abs($0.date.timeIntervalSince(inspectionDate)) < abs($1.date.timeIntervalSince(inspectionDate))
        }
    }

    private var chartSection: some View {
        let selected = inspectedPoint
        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(title: "Trend", subtitle: windowLabel)
            if chartPoints.isEmpty {
                Text("No recorded workouts in either period.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    HStack(spacing: Theme.Spacing.sm) {
                        legendPill(title: previousWindowTitle, tint: Theme.Colors.textSecondary)
                        legendPill(title: currentWindowTitle, tint: Theme.Colors.accent)
                    }
                    comparisonChart(selected)
                    HStack {
                        if let selected {
                            Text(readout(for: selected))
                                .contentTransition(.numericText())
                            Spacer(minLength: 0)
                            Button {
                                inspectionDate = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(Theme.Iconography.title3)
                                    .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                                    .contentShape(.rect)
                            }
                            .accessibilityLabel("Clear selection")
                        } else {
                            Text("Tap a session to inspect its value.")
                        }
                    }
                    .font(Theme.Typography.footnoteStrong)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(minHeight: Theme.Layout.minimumTapTarget)
                }
                .padding(Theme.Spacing.md)
                .softCard()
            }
        }
    }

    private func readout(for point: ChartPoint) -> String {
        "\(point.date.formatted(date: .abbreviated, time: .shortened)) · \(formatValue(point.value))"
    }

    private func comparisonChart(_ selected: ChartPoint?) -> some View {
        Chart {
            ForEach(chartPoints) { point in
                let current = point.window == .current
                let color = current ? Theme.Colors.accent : Theme.Colors.textSecondary
                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Value", point.value),
                    series: .value("Period", point.window.rawValue)
                )
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: current ? 2.5 : 1.75, lineCap: .round, dash: current ? [] : [4, 4]))
                .interpolationMethod(.monotone)
                PointMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    .foregroundStyle(color)
                    .symbolSize(current ? 32 : 22)
            }

            RuleMark(x: .value("Current start", window.current.start))
                .foregroundStyle(Theme.Colors.rule)
                .lineStyle(StrokeStyle(lineWidth: 1))

            if let selected {
                RuleMark(x: .value("Selected", selected.date))
                    .foregroundStyle(Theme.Colors.accent.opacity(0.65))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                PointMark(x: .value("Selected", selected.date), y: .value("Value", selected.value))
                    .symbol { ChartFocusMarker(tint: Theme.Colors.accent) }
            }
        }
        .chartXScale(range: .plotDimension(padding: 8))
        .chartYScale(range: .plotDimension(padding: 8))
        .chartXSelection(value: $inspectionDate)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: dynamicTypeSize.isAccessibilitySize ? 2 : 4)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    .font(Theme.Typography.caption2)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                    .foregroundStyle(Theme.Colors.rule)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(axisLabel(number))
                            .font(Theme.Typography.caption2)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                }
            }
        }
        .frame(height: Theme.ChartHeight.standard)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(metric.title) trend")
        .accessibilityValue(selected.map(readout) ?? presentation.chartAccessibilityValue)
        .accessibilityAdjustableAction { direction in
            guard !chartPoints.isEmpty else { return }
            let index = chartPoints.firstIndex { $0.id == selected?.id }
            switch direction {
            case .increment:
                inspectionDate = chartPoints[min((index ?? -1) + 1, chartPoints.count - 1)].date
            case .decrement:
                inspectionDate = chartPoints[max((index ?? chartPoints.count) - 1, 0)].date
            @unknown default: break
            }
        }
    }

    private var supportingSection: some View {
        LazyVStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            Text("Workouts")
                .font(Theme.Typography.title3)
                .foregroundStyle(Theme.Colors.textPrimary)

            switch metric.title {
            case "Sessions":
                sessionsSupporting
            case "Total Volume":
                volumeSupporting
            default:
                Text("No workouts to show.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .padding(Theme.Spacing.lg)
                    .softCard(elevation: 1)
            }
        }
    }

    private var sessionsSupporting: some View {
        LazyVStack(alignment: .leading, spacing: Theme.Spacing.md) {
            if currentWorkouts.isEmpty {
                Text("No sessions in this period.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .padding(Theme.Spacing.lg)
                    .softCard(elevation: 1)
            } else {
                ForEach(currentWorkouts) { item in
                    NavigationLink(destination: WorkoutDetailView(workout: item.workout)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.workout.name)
                                    .font(Theme.Typography.headline)
                                    .foregroundStyle(Theme.Colors.textPrimary)
                                Text(item.workout.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(Theme.Typography.caption)
                                    .foregroundStyle(Theme.Colors.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(Theme.Typography.caption)
                                .foregroundStyle(Theme.Colors.textTertiary)
                        }
                        .padding(Theme.Spacing.lg)
                        .softCard(elevation: 1)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var volumeSupporting: some View {
        LazyVStack(alignment: .leading, spacing: Theme.Spacing.md) {
            let topWorkouts = topVolumeWorkouts

            if topWorkouts.isEmpty {
                Text("No volume data in this period.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .padding(Theme.Spacing.lg)
                    .softCard(elevation: 1)
            } else {
                Text("Top workouts")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)

                ForEach(topWorkouts) { item in
                    NavigationLink(destination: WorkoutDetailView(workout: item.workout)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.workout.name)
                                    .font(Theme.Typography.headline)
                                    .foregroundStyle(Theme.Colors.textPrimary)
                                Text("\(SharedFormatters.volumePrecise(item.volume)) volume")
                                    .font(Theme.Typography.caption)
                                    .foregroundStyle(Theme.Colors.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(Theme.Typography.caption)
                                .foregroundStyle(Theme.Colors.textTertiary)
                        }
                        .padding(Theme.Spacing.lg)
                        .softCard(elevation: 1)
                    }
                    .buttonStyle(.plain)
                }

                if !topExerciseTotals.isEmpty {
                    Text("Top exercises")
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .padding(.top, Theme.Spacing.sm)

                    ForEach(topExerciseTotals.prefix(8)) { exercise in
                        NavigationLink(
                            destination: ExerciseDetailView(
                                exerciseName: exercise.name,
                                dataManager: dataManager,
                                annotationsManager: annotationsManager,
                                gymProfilesManager: gymProfilesManager
                            )
                        ) {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(exercise.name)
                                        .font(Theme.Typography.headline)
                                        .foregroundStyle(Theme.Colors.textPrimary)
                                    Text(SharedFormatters.volumePrecise(exercise.volume))
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(Theme.Typography.caption)
                                    .foregroundStyle(Theme.Colors.textTertiary)
                            }
                            .padding(Theme.Spacing.lg)
                            .softCard(elevation: 1)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var deltaLabel: String {
        let sign = metric.delta >= 0 ? "+" : ""
        switch metric.title {
        case "Sessions":
            return "\(sign)\(Int(metric.delta))"
        case "Total Volume":
            let prefix = metric.delta > 0 ? "+" : (metric.delta < 0 ? "−" : "")
            return "\(prefix)\(SharedFormatters.volumeWithUnit(abs(metric.delta)))"
        default:
            return "\(sign)\(String(format: "%.1f", metric.delta))"
        }
    }

    private var percentLabel: String {
        guard metric.previous != 0 else { return metric.current == 0 ? "0%" : "New" }
        return "\(String(format: "%.0f", abs(metric.percentChange)))%"
    }

    private func formatValue(_ value: Double) -> String {
        switch metric.title {
        case "Sessions":
            return "\(Int(value))"
        case "Total Volume":
            return SharedFormatters.volumeWithUnit(value)
        default:
            return String(format: "%.1f", value)
        }
    }

    private func axisLabel(_ value: Double) -> String {
        Self.axisLabel(value, metricTitle: metric.title)
    }

    private static func axisLabel(_ value: Double, metricTitle: String) -> String {
        switch metricTitle {
        case "Sessions":
            return "\(Int(value))"
        case "Total Volume":
            return SharedFormatters.volumePrecise(value)
        default:
            return String(format: "%.1f", value)
        }
    }

    private static func makePlaceholder(
        metric: ChangeMetric,
        window: ChangeMetricWindow
    ) -> Presentation {
        let calendar = Calendar.current
        let currentSummary = makeSessionSummary(
            title: windowTitle(for: window, isCurrent: true),
            workouts: [],
            interval: window.current,
            calendar: calendar
        )
        let previousSummary = makeSessionSummary(
            title: windowTitle(for: window, isCurrent: false),
            workouts: [],
            interval: window.previous,
            calendar: calendar
        )
        return Presentation(
            currentWorkouts: [],
            previousWorkouts: [],
            currentSummary: currentSummary,
            previousSummary: previousSummary,
            dayComparisons: [],
            typeComparisons: [],
            maxDailySessionCount: 1,
            chartPoints: [],
            chartAccessibilityValue: chartAccessibilityValue(
                metricTitle: metric.title,
                previousPoints: [],
                currentPoints: []
            ),
            topVolumeWorkouts: [],
            topExercises: [],
            sessionsHeroNarrative: heroNarrative(
                for: metric,
                current: currentSummary,
                previous: previousSummary
            )
        )
    }

    private static func makePresentation(
        metric: ChangeMetric,
        window: ChangeMetricWindow,
        workouts: [Workout]
    ) -> Presentation {
        let calendar = Calendar.current
        let resolver = ExerciseIdentityResolver.current
        let currentTitle = windowTitle(for: window, isCurrent: true)
        let previousTitle = windowTitle(for: window, isCurrent: false)
        let currentRawWorkouts = workouts
            .filter { window.current.contains($0.date) }
            .sorted { $0.date > $1.date }
        let previousRawWorkouts = workouts
            .filter { window.previous.contains($0.date) }
            .sorted { $0.date > $1.date }
        let currentResult = makeWorkoutPresentations(from: currentRawWorkouts, resolver: resolver)
        let previousResult = makeWorkoutPresentations(from: previousRawWorkouts, resolver: resolver)
        let currentWorkouts = currentResult.workouts
        let previousWorkouts = previousResult.workouts
        let currentSummary = makeSessionSummary(
            title: currentTitle,
            workouts: currentWorkouts,
            interval: window.current,
            calendar: calendar
        )
        let previousSummary = makeSessionSummary(
            title: previousTitle,
            workouts: previousWorkouts,
            interval: window.previous,
            calendar: calendar
        )
        let dayComparisons = makeDayComparisons(
            currentWorkouts: currentWorkouts,
            previousWorkouts: previousWorkouts,
            window: window,
            calendar: calendar
        )
        let typeComparisons = makeTypeComparisons(
            currentWorkouts: currentWorkouts,
            previousWorkouts: previousWorkouts
        )
        let chartPoints = makeChartPoints(
            metricTitle: metric.title,
            currentWorkouts: currentWorkouts,
            previousWorkouts: previousWorkouts,
            calendar: calendar
        )
        let previousChartPoints = chartPoints.filter { $0.window == .previous }
        let currentChartPoints = chartPoints.filter { $0.window == .current }
        let maxDailySessionCount = max(
            1,
            dayComparisons.map { max($0.currentCount, $0.previousCount) }.max() ?? 1
        )
        let topVolumeWorkouts = currentWorkouts
            .filter { $0.volume > 0 }
            .sorted { lhs, rhs in
                if lhs.volume != rhs.volume { return lhs.volume > rhs.volume }
                return lhs.workout.date > rhs.workout.date
            }
            .prefix(8)
            .map { $0 }
        let topExercises = currentResult.exerciseVolumes
            .map { ExerciseVolumePresentation(name: $0.key, volume: $0.value) }
            .filter { $0.volume > 0 }
            .sorted { lhs, rhs in
                if lhs.volume != rhs.volume { return lhs.volume > rhs.volume }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        let accessibilityValue = chartAccessibilityValue(
            metricTitle: metric.title,
            previousPoints: previousChartPoints,
            currentPoints: currentChartPoints
        )

        return Presentation(
            currentWorkouts: currentWorkouts,
            previousWorkouts: previousWorkouts,
            currentSummary: currentSummary,
            previousSummary: previousSummary,
            dayComparisons: dayComparisons,
            typeComparisons: typeComparisons,
            maxDailySessionCount: maxDailySessionCount,
            chartPoints: chartPoints,
            chartAccessibilityValue: accessibilityValue,
            topVolumeWorkouts: topVolumeWorkouts,
            topExercises: topExercises,
            sessionsHeroNarrative: heroNarrative(
                for: metric,
                current: currentSummary,
                previous: previousSummary
            )
        )
    }

    private static func makeWorkoutPresentations(
        from workouts: [Workout],
        resolver: ExerciseIdentityResolver
    ) -> (workouts: [SessionWorkoutPresentation], exerciseVolumes: [String: Double]) {
        var exerciseVolumes: [String: Double] = [:]
        let presentations = workouts.map { workout in
            let exercises = ExerciseAggregation.aggregateExercises(in: workout, resolver: resolver)
            for exercise in exercises where exercise.totalVolume > 0 {
                exerciseVolumes[exercise.name, default: 0] += exercise.totalVolume
            }

            return SessionWorkoutPresentation(
                workout: workout,
                exercisePreview: exercisePreview(for: workout),
                exerciseCount: exercises.count,
                setCount: exercises.reduce(0) { $0 + $1.sets.count },
                volume: exercises.reduce(0) { $0 + $1.totalVolume }
            )
        }
        return (presentations, exerciseVolumes)
    }

    private static func makeSessionSummary(
        title: String,
        workouts: [SessionWorkoutPresentation],
        interval: DateInterval,
        calendar: Calendar
    ) -> SessionWindowSummary {
        let activeDays = Set(workouts.map { calendar.startOfDay(for: $0.workout.date) }).count
        let totalDurationMinutes = workouts.reduce(0) {
            $0 + $1.workout.estimatedDurationMinutes(defaultMinutes: 0)
        }
        let totalExercises = workouts.reduce(0) { $0 + $1.exerciseCount }
        let totalSets = workouts.reduce(0) { $0 + $1.setCount }
        let totalVolume = workouts.reduce(0) { $0 + $1.volume }
        let workoutCount = max(workouts.count, 1)
        let busiestDay = Dictionary(grouping: workouts, by: { calendar.startOfDay(for: $0.workout.date) })
            .max { lhs, rhs in
                if lhs.value.count != rhs.value.count { return lhs.value.count < rhs.value.count }
                return lhs.key < rhs.key
            }

        let topWorkout = Dictionary(grouping: workouts, by: { $0.workout.name })
            .map { (name: $0.key, count: $0.value.count) }
            .max(by: { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count < rhs.count }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedDescending
            })?.name

        return SessionWindowSummary(
            title: title,
            rangeLabel: intervalLabel(interval),
            sessionCount: workouts.count,
            activeDays: activeDays,
            totalDurationMinutes: totalDurationMinutes,
            averageDurationMinutes: Double(totalDurationMinutes) / Double(workoutCount),
            totalExercises: totalExercises,
            averageExercisesPerSession: Double(totalExercises) / Double(workoutCount),
            totalSets: totalSets,
            averageSetsPerSession: Double(totalSets) / Double(workoutCount),
            totalVolume: totalVolume,
            averageVolumePerSession: totalVolume / Double(workoutCount),
            topWorkoutName: topWorkout,
            busiestDayLabel: busiestDay.map { "\($0.key.formatted(.dateTime.weekday(.abbreviated))), \($0.value.count)" }
        )
    }

    private static func makeDayComparisons(
        currentWorkouts: [SessionWorkoutPresentation],
        previousWorkouts: [SessionWorkoutPresentation],
        window: ChangeMetricWindow,
        calendar: Calendar
    ) -> [SessionDayComparison] {
        let currentStart = calendar.startOfDay(for: window.current.start)
        let previousStart = calendar.startOfDay(for: window.previous.start)
        let dayCount = max(
            dayCount(for: window.current, calendar: calendar),
            dayCount(for: window.previous, calendar: calendar)
        )
        let currentCounts = dayCounts(for: currentWorkouts, calendar: calendar)
        let previousCounts = dayCounts(for: previousWorkouts, calendar: calendar)

        return (0..<dayCount).compactMap { offset in
            guard let currentDay = calendar.date(byAdding: .day, value: offset, to: currentStart),
                  let previousDay = calendar.date(byAdding: .day, value: offset, to: previousStart) else {
                return nil
            }
            let label = dayCount <= 7
                ? currentDay.formatted(.dateTime.weekday(.abbreviated))
                : currentDay.formatted(.dateTime.month(.abbreviated).day())
            return SessionDayComparison(
                id: offset,
                label: label,
                dateLabel: "\(previousDay.formatted(.dateTime.month(.abbreviated).day())) vs \(currentDay.formatted(.dateTime.month(.abbreviated).day()))",
                currentCount: currentCounts[currentDay, default: 0],
                previousCount: previousCounts[previousDay, default: 0]
            )
        }
    }

    private static func makeTypeComparisons(
        currentWorkouts: [SessionWorkoutPresentation],
        previousWorkouts: [SessionWorkoutPresentation]
    ) -> [SessionTypeComparison] {
        let currentCounts = Dictionary(grouping: currentWorkouts, by: { $0.workout.name }).mapValues(\.count)
        let previousCounts = Dictionary(grouping: previousWorkouts, by: { $0.workout.name }).mapValues(\.count)
        let currentVolume = currentWorkouts.reduce(into: [String: Double]()) { result, item in
            result[item.workout.name, default: 0] += item.volume
        }
        let names = Set(currentCounts.keys).union(previousCounts.keys)

        return names.map { name in
            SessionTypeComparison(
                name: name,
                currentCount: currentCounts[name, default: 0],
                previousCount: previousCounts[name, default: 0],
                currentVolume: currentVolume[name, default: 0]
            )
        }
        .sorted { lhs, rhs in
            if lhs.currentCount != rhs.currentCount { return lhs.currentCount > rhs.currentCount }
            if lhs.previousCount != rhs.previousCount { return lhs.previousCount > rhs.previousCount }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private static func makeChartPoints(
        metricTitle: String,
        currentWorkouts: [SessionWorkoutPresentation],
        previousWorkouts: [SessionWorkoutPresentation],
        calendar: Calendar
    ) -> [ChartPoint] {
        switch metricTitle {
        case "Sessions":
            let buckets = (currentWorkouts.map { ($0, WindowBucket.current) }
                + previousWorkouts.map { ($0, WindowBucket.previous) })
                .reduce(into: [Date: (count: Int, window: WindowBucket)]()) { result, item in
                    let day = calendar.startOfDay(for: item.0.workout.date)
                    let existing = result[day] ?? (0, item.1)
                    result[day] = (existing.count + 1, item.1)
                }
            return buckets.map { date, bucket in
                ChartPoint(
                    id: "\(bucket.window.rawValue)-day-\(date.timeIntervalSinceReferenceDate)",
                    date: date,
                    value: Double(bucket.count),
                    window: bucket.window
                )
            }
            .sorted { $0.date < $1.date }
        case "Total Volume":
            return (currentWorkouts.map { ($0, WindowBucket.current) }
                + previousWorkouts.map { ($0, WindowBucket.previous) })
                .filter { $0.0.volume > 0 }
                .map { item, bucket in
                    ChartPoint(
                        id: "\(bucket.rawValue)-workout-\(item.workout.id.uuidString)",
                        date: item.workout.date,
                        value: item.volume,
                        window: bucket
                    )
                }
                .sorted { $0.date < $1.date }
        default:
            return []
        }
    }

    private static func chartAccessibilityValue(
        metricTitle: String,
        previousPoints: [ChartPoint],
        currentPoints: [ChartPoint]
    ) -> String {
        if metricTitle == "Sessions" {
            let currentTotal = Int(currentPoints.reduce(0) { $0 + $1.value })
            let previousTotal = Int(previousPoints.reduce(0) { $0 + $1.value })
            return "Current window, \(currentTotal) sessions. Previous window, \(previousTotal) sessions."
        }

        let currentPeak = currentPoints.map(\.value).max() ?? 0
        let previousPeak = previousPoints.map(\.value).max() ?? 0
        return "Current peak \(axisLabel(currentPeak, metricTitle: metricTitle)). Previous peak \(axisLabel(previousPeak, metricTitle: metricTitle))."
    }

    private static func heroNarrative(
        for metric: ChangeMetric,
        current: SessionWindowSummary,
        previous: SessionWindowSummary
    ) -> String {
        let activeDayLabel = "day\(current.activeDays == 1 ? "" : "s")"
        if current.sessionCount == 0 && previous.sessionCount == 0 {
            return "No workouts in either period."
        }
        if metric.delta > 0 {
            let delta = Int(metric.delta)
            let sessionLabel = "session\(delta == 1 ? "" : "s")"
            return "\(current.activeDays) active \(activeDayLabel), \(delta) more \(sessionLabel) than the previous period."
        }
        if metric.delta < 0 {
            let decrease = abs(Int(metric.delta))
            let sessionLabel = "session\(decrease == 1 ? "" : "s")"
            return "\(current.activeDays) active \(activeDayLabel), \(decrease) fewer \(sessionLabel) than the previous period."
        }
        if current.activeDays != previous.activeDays {
            return "Same workout count, \(previous.activeDays) → \(current.activeDays) active days"
        }
        return "Same workout count and active days."
    }

    private static func windowTitle(for window: ChangeMetricWindow, isCurrent: Bool) -> String {
        if window.label.localizedCaseInsensitiveContains("week") {
            return isCurrent ? "This week" : "Last week"
        }
        return isCurrent ? "This period" : "Previous period"
    }

    private static func dayCount(for interval: DateInterval, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: interval.start)
        let end = calendar.startOfDay(for: interval.end)
        let span = (calendar.dateComponents([.day], from: start, to: end).day ?? 0) + 1
        return max(span, 1)
    }

    private static func dayCounts(
        for workouts: [SessionWorkoutPresentation],
        calendar: Calendar
    ) -> [Date: Int] {
        workouts.reduce(into: [Date: Int]()) { result, workout in
            let key = calendar.startOfDay(for: workout.workout.date)
            result[key, default: 0] += 1
        }
    }

    private static func intervalLabel(_ interval: DateInterval) -> String {
        let start = interval.start.formatted(.dateTime.month(.abbreviated).day())
        let end = interval.end.formatted(.dateTime.month(.abbreviated).day())
        return "\(start) - \(end)"
    }

    private func durationLabel(minutes: Double) -> String {
        guard minutes > 0 else { return "--" }
        return SharedFormatters.durationMinutes(minutes)
    }

    private func decimalText(_ value: Double) -> String {
        if value.rounded() == value {
            return "\(Int(value))"
        }
        return String(format: "%.1f", value)
    }

    private func countDeltaFootnote(current: Int, previous: Int, noun: String) -> String {
        let delta = current - previous
        if delta == 0 {
            return "Unchanged"
        }
        let signed = delta > 0 ? "+\(delta)" : "\(delta)"
        let suffix = abs(delta) == 1 ? noun : "\(noun)s"
        return "\(signed) \(suffix) from \(previous)"
    }

    private func formattedDeltaFootnote(
        current: Double,
        previous: Double,
        formatter: (Double) -> String
    ) -> String {
        let delta = current - previous
        if abs(delta) < 0.05 {
            return "Unchanged"
        }
        let comparison = formatter(previous)
        let prefix = delta > 0 ? "+" : "-"
        return "\(prefix)\(formatter(abs(delta))) from \(comparison)"
    }

    private static func exercisePreview(for workout: Workout) -> String {
        let names = workout.exercises.map(\.name)
        guard !names.isEmpty else { return "No exercises logged" }
        let visible = Array(names.prefix(3))
        let suffix = names.count > visible.count ? " +\(names.count - visible.count)" : ""
        return visible.joined(separator: ", ") + suffix
    }

    private func gymLabel(for workout: Workout) -> String? {
        let gymId = annotationsManager.annotation(for: workout.id)?.gymProfileId
        if let name = gymProfilesManager.gymName(for: gymId) {
            return name
        }
        if gymId != nil {
            return "Deleted gym"
        }
        return nil
    }

    private func gymBadgeStyle(for workout: Workout) -> GymBadgeStyle {
        let gymId = annotationsManager.annotation(for: workout.id)?.gymProfileId
        if gymId == nil {
            return .unassigned
        }
        return gymProfilesManager.gymName(for: gymId) == nil ? .deleted : .assigned
    }

    private func legendPill(title: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tint)
                .frame(width: 8, height: 8)
            Text(title)
                .font(Theme.Typography.captionBold)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(Theme.Colors.surfaceRaised)
        )
    }

    private func sectionHeader(title: String, subtitle: String? = nil) -> some View {
        SectionHeading(title: title, subtitle: subtitle)
    }
}

private struct SessionDeltaBadge: View {
    let delta: Int
    let isPositive: Bool

    private var tint: Color {
        if delta == 0 { return Theme.Colors.textSecondary }
        return isPositive ? Theme.Colors.success : Theme.Colors.warning
    }

    private var title: String {
        if delta == 0 { return "No change" }
        return delta > 0 ? "+\(delta)" : "\(delta)"
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text(title)
                .font(Theme.Typography.monoMedium)
                .foregroundStyle(tint)
            if delta != 0 {
                Text(abs(delta) == 1 ? "session" : "sessions")
                    .font(Theme.Typography.metricLabel)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous)
                .strokeBorder(tint.opacity(0.22), lineWidth: 1)
        )
    }
}

private struct SessionWindowSummaryCard: View {
    let summary: ChangeMetricDetailView.SessionWindowSummary
    let tint: Color

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm))
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            layout {
                Text(summary.title)
                    .font(Theme.Typography.headline)
                    .foregroundStyle(tint)
                Text(summary.rangeLabel)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text(SharedFormatters.count(summary.sessionCount, "session"))
                    .font(Theme.Typography.calloutStrong)
                    .foregroundStyle(Theme.Colors.textPrimary)
            }
            if summary.sessionCount > 0 {
                Text(summaryLine)
                    .font(Theme.Typography.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var summaryLine: String {
        var parts = [SharedFormatters.count(summary.activeDays, "active day")]
        if summary.averageDurationMinutes > 0 {
            parts.append("\(SharedFormatters.durationMinutes(summary.averageDurationMinutes)) avg")
        }
        if let name = summary.topWorkoutName { parts.append("Most frequent · \(name)") }
        if let busiestDayLabel = summary.busiestDayLabel { parts.append("Busiest on \(busiestDayLabel)") }
        return parts.joined(separator: "  ·  ")
    }
}

private struct SessionMetricTile: View {
    let title: String
    let value: String
    let footnote: String
    let icon: String
    let tint: Color

    var showsRule = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.md))
        return layout {
            Image(systemName: icon)
                .font(Theme.Iconography.mediumStrong)
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(Theme.Opacity.subtleFill), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Theme.Typography.calloutStrong)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(footnote)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text(value)
                .font(Theme.Typography.numberSmall)
                .foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .ledgerRow(showsRule: showsRule)
        .accessibilityElement(children: .combine)
    }
}

private struct SessionRhythmComparisonRow: View {
    let comparison: ChangeMetricDetailView.SessionDayComparison
    let maxCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(comparison.label)
                        .font(Theme.Typography.bodyBold)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text(comparison.dateLabel)
                        .font(Theme.Typography.caption2)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }

                Spacer()

                HStack(spacing: Theme.Spacing.md) {
                    countChip(title: "Prev", value: comparison.previousCount, tint: Theme.Colors.textTertiary)
                    countChip(title: "Now", value: comparison.currentCount, tint: Theme.Colors.accent)
                }
            }

            VStack(spacing: 8) {
                comparisonBar(value: comparison.previousCount, maxCount: maxCount, tint: Theme.Colors.textTertiary.opacity(0.65))
                comparisonBar(value: comparison.currentCount, maxCount: maxCount, tint: Theme.Colors.accent)
            }
        }
        .padding(.vertical, 4)
    }

    private func countChip(title: String, value: Int, tint: Color) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(Theme.Typography.metricLabel)
            Text("\(value)")
                .font(Theme.Typography.monoSmall)
        }
        .foregroundStyle(value == 0 ? Theme.Colors.textSecondary : tint)
    }

    private func comparisonBar(value: Int, maxCount: Int, tint: Color) -> some View {
        GeometryReader { geometry in
            let fraction = maxCount > 0 ? CGFloat(value) / CGFloat(maxCount) : 0

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.Colors.surfaceRaised)

                Capsule()
                    .fill(tint)
                    .frame(width: geometry.size.width * fraction)
            }
        }
        .frame(height: 10)
    }
}

private struct SessionMixRow: View {
    let item: ChangeMetricDetailView.SessionTypeComparison

    private var deltaTint: Color {
        if item.delta == 0 { return Theme.Colors.textSecondary }
        return item.delta > 0 ? Theme.Colors.success : Theme.Colors.warning
    }

    private var deltaLabel: String {
        if item.delta == 0 { return "Flat" }
        return item.delta > 0 ? "+\(item.delta)" : "\(item.delta)"
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(Theme.Typography.bodyBold)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(1)

                Text(item.currentVolume > 0 ? "\(SharedFormatters.volumeCompact(item.currentVolume)) volume this week" : "No volume recorded this week")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            Spacer(minLength: Theme.Spacing.md)

            HStack(spacing: Theme.Spacing.sm) {
                compactCount(value: item.previousCount, label: "Prev", tint: Theme.Colors.textTertiary)
                compactCount(value: item.currentCount, label: "Now", tint: Theme.Colors.accent)
                Text(deltaLabel)
                    .font(Theme.Typography.captionBold)
                    .foregroundStyle(deltaTint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(deltaTint.opacity(0.10))
                    )
            }
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous)
                .fill(Theme.Colors.surfaceRaised)
        )
    }

    private func compactCount(value: Int, label: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(Theme.Typography.metricLabel)
                .foregroundStyle(Theme.Colors.textTertiary)
            Text("\(value)")
                .font(Theme.Typography.monoSmall)
                .foregroundStyle(value == 0 ? Theme.Colors.textSecondary : tint)
        }
        .frame(minWidth: 38)
    }
}

private struct SessionWorkoutCard: View {
    let workout: Workout
    let exercisePreview: String
    let exerciseCount: Int
    let setCount: Int
    let volume: Double
    let gymLabel: String?
    let gymStyle: GymBadgeStyle
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(alignment: .top, spacing: Theme.Spacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(workout.name)
                        .font(Theme.Typography.bodyBold)
                        .foregroundStyle(Theme.Colors.textPrimary)

                    Text(workout.date.formatted(date: .abbreviated, time: .shortened))
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }

                Spacer(minLength: Theme.Spacing.md)

                Image(systemName: "chevron.right")
                    .font(Theme.Typography.captionBold)
                    .foregroundStyle(Theme.Colors.textTertiary)
            }

            HStack(spacing: Theme.Spacing.sm) {
                WorkoutMetricPill(label: workout.duration, icon: "clock")
                WorkoutMetricPill(
                    label: "\(exerciseCount) ex",
                    icon: "figure.strengthtraining.traditional"
                )
                WorkoutMetricPill(
                    label: SharedFormatters.count(setCount, "set"),
                    icon: "number.square"
                )
                WorkoutMetricPill(
                    label: SharedFormatters.volumeCompact(volume),
                    icon: "scalemass"
                )
            }

            Text(exercisePreview)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
                .lineLimit(2)

            if let gymLabel {
                GymBadge(text: gymLabel, style: gymStyle)
            }
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous)
                .fill(Theme.Colors.surfaceRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous)
                .strokeBorder(tint.opacity(0.18), lineWidth: 1)
        )
    }
}

private struct WorkoutMetricPill: View {
    let label: String
    let icon: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(Theme.Typography.microLabel)
            Text(label)
                .font(Theme.Typography.captionBold)
                .lineLimit(1)
        }
        .foregroundStyle(Theme.Colors.textSecondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(Theme.Colors.surface)
        )
    }
}

private struct EmptyStateTile: View {
    let message: String

    var body: some View {
        Text(message)
            .font(Theme.Typography.body)
            .foregroundColor(Theme.Colors.textSecondary)
            .padding(Theme.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous)
                    .fill(Theme.Colors.surfaceRaised)
            )
    }
}

// swiftlint:enable type_body_length file_length

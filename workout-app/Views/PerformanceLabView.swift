import Charts
import Combine
import SwiftUI

struct PerformanceLabView: View {
    private enum TimeFilter: String, CaseIterable {
        case twoWeeks = "2 weeks"
        case fourWeeks = "4 weeks"
        case eightWeeks = "8 weeks"
        case twelveWeeks = "12 weeks"
        case custom = "Custom"

        var days: Int? {
            switch self {
            case .twoWeeks: return 14
            case .fourWeeks: return 28
            case .eightWeeks: return 56
            case .twelveWeeks: return 84
            case .custom: return nil
            }
        }
    }

    @ObservedObject var dataManager: WorkoutDataManager
    let annotationsManager: WorkoutAnnotationsManager
    let gymProfilesManager: GymProfilesManager
    @EnvironmentObject var intentionalBreaksManager: IntentionalBreaksManager
    @EnvironmentObject var variantEngine: WorkoutVariantEngine
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var metadataManager = ExerciseMetadataManager.shared
    @ObservedObject private var relationshipManager = ExerciseRelationshipManager.shared
    @AppStorage("intentionalRestDays") private var intentionalRestDays: Int = 1

    @State private var selectedTimeFilter: TimeFilter = .twoWeeks
    @State private var customStartDate = Date()
    @State private var customEndDate = Date()
    @State private var didInitializeCustomRange = false
    @State private var showingQuickStart = false
    @State private var selectedWorkout: Workout?
    @State private var selectedExercise: ExerciseSelection?
    @State private var selectedChangeMetric: ChangeMetric?
    @State private var selectedWorkoutMetric: WorkoutMetricDetailSelection?
    @State private var selectedActivityWeek: Date?
    @State private var derivedAnalytics = DerivedAnalytics()
    @State private var derivedRefreshTask: Task<Void, Never>?

    private let maxContentWidth: CGFloat = 820

    private struct MuscleWorkChange: Identifiable {
        let tag: MuscleTag
        let currentEffort: Double
        let previousEffort: Double
        let currentShare: Double
        let previousShare: Double

        var id: String { tag.id }
        var deltaEffort: Double { currentEffort - previousEffort }
        var deltaShare: Double { currentShare - previousShare }
    }

    private struct DerivedAnalytics {
        var selectedRangeWorkouts: [Workout] = []
        var averageWorkoutsPerWeek = 0.0
        var currentStreak = 0
        var bestStreak = 0
        var changeMetrics: [ChangeMetric] = []
        var strengthContributions: [ProgressContribution] = []
        var muscleBuckets: [PerformanceMuscleVolumeBucket] = []
        var muscleWorkChanges: [MuscleWorkChange] = []
        var weeklyCounts: [PerformanceWeeklyCount] = []
    }

    init(
        dataManager: WorkoutDataManager,
        annotationsManager: WorkoutAnnotationsManager,
        gymProfilesManager: GymProfilesManager
    ) {
        self.dataManager = dataManager
        self.annotationsManager = annotationsManager
        self.gymProfilesManager = gymProfilesManager
    }

    private var workouts: [Workout] {
        dataManager.workouts
    }

    private var timeFilterOptions: [(label: String, value: TimeFilter)] {
        TimeFilter.allCases.map { (label: $0.rawValue, value: $0) }
    }

    private var earliestWorkoutDate: Date? {
        workouts.map(\.date).min()
    }

    private var latestWorkoutDate: Date? {
        workouts.map(\.date).max()
    }

    private var latestSelectableDate: Date {
        Date()
    }

    private var selectedWindowLabel: String {
        selectedTimeFilter.rawValue
    }

    private var selectedWindowContextLabel: String {
        selectedTimeFilter == .custom ? "this range" : selectedWindowLabel
    }

    private var selectedRangeDetailLabel: String {
        guard let selectedRangeInterval else { return "--" }
        let start = PerformanceLabFormatters.rangeDate.string(from: selectedRangeInterval.start)
        let end = PerformanceLabFormatters.rangeDate.string(from: selectedRangeInterval.end)
        return start == end ? start : "\(start) - \(end)"
    }

    private var selectedRangeDayCount: Int {
        guard let selectedRangeInterval else { return 1 }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: selectedRangeInterval.start)
        let end = calendar.startOfDay(for: selectedRangeInterval.end)
        let days = (calendar.dateComponents([.day], from: start, to: end).day ?? 0) + 1
        return max(1, days)
    }

    private var selectedWindowWeeks: Int {
        if let days = selectedTimeFilter.days {
            return max(days / 7, 1)
        }
        return max(1, Int(ceil(Double(selectedRangeDayCount) / 7.0)))
    }

    private var selectedWindowTrendSubtitle: String {
        if selectedTimeFilter == .custom {
            return "selected range vs previous \(selectedRangeDayCount)-day span"
        }
        return "last \(selectedWindowWeeks) weeks vs the \(selectedWindowWeeks) before"
    }

    private var selectedRangeInterval: DateInterval? {
        guard earliestWorkoutDate != nil else { return nil }
        let calendar = Calendar.current
        let today = Date()

        if let days = selectedTimeFilter.days {
            let todayStart = calendar.startOfDay(for: today)
            let start = calendar.date(byAdding: .day, value: -(max(days, 1) - 1), to: todayStart) ?? todayStart
            let end = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: todayStart) ?? today
            return DateInterval(start: start, end: end)
        }

        let earliest = earliestWorkoutDate ?? today
        let clampedStart = max(calendar.startOfDay(for: customStartDate), calendar.startOfDay(for: earliest))
        let clampedEndDay = calendar.startOfDay(for: customEndDate)
        let clampedEnd = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: clampedEndDay) ?? clampedEndDay
        return DateInterval(start: min(clampedStart, clampedEnd), end: max(clampedStart, clampedEnd))
    }

    private var selectedRangeWorkouts: [Workout] {
        derivedAnalytics.selectedRangeWorkouts
    }

    private var selectedWeeklyContributorWorkouts: [Workout] {
        guard let selectedActivityWeek else { return [] }
        return selectedRangeWorkouts
            .filter {
                Calendar.current.isDate(
                    $0.date,
                    equalTo: selectedActivityWeek,
                    toGranularity: .weekOfYear
                )
            }
            .sorted { $0.date > $1.date }
    }

    private var selectedChangeWindow: ChangeMetricWindow? {
        guard let current = selectedRangeInterval else { return nil }
        let previous = previousInterval(matching: current)
        let label: String = selectedTimeFilter == .custom
            ? "Custom range vs previous \(selectedRangeDayCount)-day span"
            : "\(selectedWindowLabel) vs previous \(selectedWindowLabel.lowercased())"
        return ChangeMetricWindow(label: label, current: current, previous: previous)
    }

    private var muscleWorkChanges: [MuscleWorkChange] {
        derivedAnalytics.muscleWorkChanges
    }

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    header

                    if workouts.isEmpty {
                        emptyState
                    } else {
                        timeRangeSection
                        if selectedRangeWorkouts.isEmpty {
                            rangeEmptyState
                        } else {
                            atAGlanceSection
                            weeklyActivitySection
                            comparisonSection
                            strengthGainsSection
                            muscleBalanceSection

                            PerformanceLabVariantSection(
                                patterns: Array(variantEngine.library.standoutPatterns.prefix(2)),
                                onSelectWorkout: { selectedWorkout = $0 }
                            )
                        }
                    }
                }
                .padding(.vertical, Theme.Spacing.lg)
                .padding(.horizontal, Theme.Spacing.lg)
                .frame(maxWidth: maxContentWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .collapsingTitle("Performance")
        .accessibilityIdentifier("performance-lab")
        .sheet(isPresented: $showingQuickStart) {
            QuickStartView(exerciseName: nil)
        }
        .navigationDestination(item: $selectedWorkout) { workout in
            WorkoutDetailView(workout: workout)
        }
        .navigationDestination(item: $selectedExercise) { selection in
            ExerciseDetailView(
                exerciseName: selection.id,
                dataManager: dataManager,
                annotationsManager: annotationsManager,
                gymProfilesManager: gymProfilesManager
            )
        }
        .navigationDestination(item: $selectedChangeMetric) { metric in
            let fallbackNow = Date()
            let fallbackWindow = ChangeMetricWindow(
                label: "Selected range",
                current: DateInterval(start: fallbackNow, end: fallbackNow),
                previous: DateInterval(start: fallbackNow, end: fallbackNow)
            )
            ChangeMetricDetailView(
                metric: metric,
                window: selectedChangeWindow ?? fallbackWindow,
                workouts: workouts
            )
        }
        .navigationDestination(item: $selectedWorkoutMetric) { selection in
            MetricDetailView(
                kind: selection.kind,
                workouts: selectedRangeWorkouts,
                weeklyCounts: derivedAnalytics.weeklyCounts,
                averageSessionsPerWeek: derivedAnalytics.averageWorkoutsPerWeek
            )
        }
        .onAppear {
            synchronizeCustomRange()
            refreshDerivedAnalytics()
        }
        .onReceive(dataManager.$workouts.dropFirst()) { _ in
            scheduleDerivedAnalyticsRefresh(synchronizesCustomRange: true)
        }
        .onChange(of: selectedTimeFilter) { _, _ in
            scheduleDerivedAnalyticsRefresh()
        }
        .onChange(of: customStartDate) { _, _ in
            guard selectedTimeFilter == .custom else { return }
            scheduleDerivedAnalyticsRefresh()
        }
        .onChange(of: customEndDate) { _, _ in
            guard selectedTimeFilter == .custom else { return }
            scheduleDerivedAnalyticsRefresh()
        }
        .onChange(of: intentionalRestDays) { _, _ in
            scheduleDerivedAnalyticsRefresh()
        }
        .onReceive(intentionalBreaksManager.$savedBreaks.dropFirst()) { _ in
            scheduleDerivedAnalyticsRefresh()
        }
        .onReceive(metadataManager.$muscleAssignmentOverrides.dropFirst()) { _ in
            scheduleDerivedAnalyticsRefresh()
        }
        .onReceive(relationshipManager.$relationships.dropFirst()) { _ in
            scheduleDerivedAnalyticsRefresh()
        }
        .onDisappear {
            derivedRefreshTask?.cancel()
        }
    }

    // MARK: - Header

    private var header: some View {
        StatsPageHeader(
            eyebrow: "Training",
            title: "Performance",
            subtitle: headerSubtitle,
            systemImage: "chart.line.uptrend.xyaxis"
        )
    }

    private var headerSubtitle: String {
        guard let latest = latestWorkoutDate else {
            return "No workouts logged"
        }
        let through = latest.formatted(date: .abbreviated, time: .omitted)
        return "\(SharedFormatters.count(workouts.count, "workout")) · Last logged \(through)"
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("No workouts yet")
                .font(Theme.Typography.title3)
                .foregroundColor(Theme.Colors.textPrimary)
            AppPrimaryButton(title: "Start workout", systemImage: "plus") {
                showingQuickStart = true
            }
            .padding(.top, Theme.Spacing.sm)
        }
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 2)
    }

    private var rangeEmptyState: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Label("No workouts in this range", systemImage: "calendar")
                .font(Theme.Typography.title3)
                .foregroundStyle(Theme.Colors.textPrimary)
            Button("Show latest workout", systemImage: "arrow.clockwise") {
                guard let latest = latestWorkoutDate else { return }
                let start = Calendar.current.date(byAdding: .day, value: -27, to: latest) ?? latest
                customStartDate = max(start, earliestWorkoutDate ?? start)
                customEndDate = latest
                selectedTimeFilter = .custom
                Haptics.selection()
            }
            .font(Theme.Typography.bodyBold)
            .frame(minHeight: Theme.Layout.minimumTapTarget)
        }
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 1)
    }

    // MARK: - Time Range

    private var timeRangeSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // One filter row that scopes every section below it.
            FilterRowLabel(title: "Showing", detail: selectedRangeDetailLabel)

            timeRangePicker

            if selectedTimeFilter == .custom {
                BrutalistDateRangePickerRow(
                    title: "Custom range",
                    startDate: $customStartDate,
                    endDate: $customEndDate,
                    earliestSelectableDate: earliestWorkoutDate,
                    latestSelectableDate: latestSelectableDate
                    )
            }
        }
    }

    @ViewBuilder
    private var timeRangePicker: some View {
        if dynamicTypeSize.isAccessibilitySize {
            Picker("Time range", selection: $selectedTimeFilter) {
                ForEach(timeFilterOptions.indices, id: \.self) { index in
                    let option = timeFilterOptions[index]
                    Text(option.label)
                        .tag(option.value)
                }
            }
            .pickerStyle(.menu)
            .tint(Theme.Colors.accent)
            .padding(.horizontal, Theme.Spacing.md)
            .frame(maxWidth: .infinity, minHeight: Theme.Layout.minimumTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous)
                    .fill(Theme.Colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous)
                    .strokeBorder(Theme.Colors.border.opacity(0.6), lineWidth: 1)
            )
            .onChange(of: selectedTimeFilter) { _, _ in
                Haptics.toggle()
            }
        } else {
            AppSegmentedPicker(
                title: "Time range",
                selection: $selectedTimeFilter,
                options: timeFilterOptions
            )
        }
    }

    // MARK: - At a Glance

    private var atAGlanceSection: some View {
        let currentStreak = derivedAnalytics.currentStreak
        let bestStreak = derivedAnalytics.bestStreak
        let avgPerWeekText = String(format: "%.1f", derivedAnalytics.averageWorkoutsPerWeek)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.md))
            : AnyLayout(StatColumns())

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            layout {
                glanceStat(
                    value: "\(selectedRangeWorkouts.count)",
                    label: "workouts in \(selectedWindowContextLabel)",
                    metric: .sessions
                )
                glanceStat(value: avgPerWeekText, label: "per week", metric: .averageFrequency)
                glanceStat(
                    value: "\(currentStreak)",
                    label: currentStreak == bestStreak && currentStreak > 0 ? "day streak, your best" : "day streak",
                    metric: .streak
                )
            }
            .padding(.vertical, Theme.Spacing.lg)
            .padding(.horizontal, Theme.Spacing.md)
            .softCard()
        }
    }

    private func glanceStat(value: String, label: String, metric: WorkoutMetricDetailKind) -> some View {
        Button {
            Haptics.selection()
            selectedWorkoutMetric = WorkoutMetricDetailSelection(kind: metric)
        } label: {
            DisplayStat(value: value, label: label, valueFont: Theme.Typography.metric, tint: Theme.Colors.accent)
                .frame(maxWidth: .infinity, minHeight: Theme.Layout.minimumTapTarget, alignment: .leading)
                .padding(.horizontal, Theme.Spacing.xs)
                .contentShape(.rect)
        }
        .buttonStyle(PressableCardButtonStyle())
        .accessibilityLabel("\(value) \(label)")
        .accessibilityHint("Opens details")
        .accessibilityIdentifier("performance-glance-\(metric.rawValue)")
    }

    // MARK: - Comparison (Recent vs Before)

    private var comparisonSection: some View {
        let window = selectedChangeWindow
        let changes = derivedAnalytics.changeMetrics

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(title: "Trending", subtitle: window?.label)

            if changes.isEmpty {
                Text("Need more workouts to compare periods.")
                    .font(Theme.Typography.body)
                    .foregroundColor(Theme.Colors.textSecondary)
                    .ledgerRow()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(changes.enumerated()), id: \.element.id) { index, metric in
                        MetricTileButton(
                            chevronPlacement: .none,
                            action: { selectedChangeMetric = metric },
                            content: {
                                PerformanceComparisonRow(metric: metric)
                                    .ledgerRow(showsRule: index > 0)
                            }
                        )
                    }
                }
            }
        }
    }

    // MARK: - Strength Gains

    private var strengthGainsSection: some View {
        let exerciseGains = derivedAnalytics.strengthContributions
            .filter { $0.category == .exercise }
            .sorted { $0.delta > $1.delta }
        let gainers = Array(exerciseGains.filter { $0.delta > 0 }.prefix(5))
        let decliners = Array(exerciseGains.filter { $0.delta < 0 }.sorted { $0.delta < $1.delta }.prefix(3))

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(
                title: "Strength trends",
                help: "Compares the best logged weight for each exercise, \(selectedWindowTrendSubtitle)."
            )

            if gainers.isEmpty && decliners.isEmpty {
                Text("Not enough workouts to compare.")
                    .font(Theme.Typography.body)
                    .foregroundColor(Theme.Colors.textSecondary)
                    .ledgerRow()
            } else {
                if !gainers.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(gainers.enumerated()), id: \.element.id) { index, item in
                            Button {
                                selectedExercise = ExerciseSelection(id: item.name)
                            } label: {
                                strengthRow(item: item, showsRule: index > 0)
                            }
                            .buttonStyle(PressableCardButtonStyle())
                        }
                    }
                }

                if !decliners.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Lower best weight")
                            .font(Theme.Typography.subheadlineStrong)
                            .foregroundColor(Theme.Colors.textSecondary)
                            .padding(.top, Theme.Spacing.sm)
                            .padding(.bottom, Theme.Spacing.xs)

                        ForEach(decliners) { item in
                            Button {
                                selectedExercise = ExerciseSelection(id: item.name)
                            } label: {
                                strengthRow(item: item, showsRule: true)
                            }
                            .buttonStyle(PressableCardButtonStyle())
                        }
                    }
                }
            }
        }
    }

    private func strengthRow(item: ProgressContribution, showsRule: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.md) {
            Text(item.name)
                .font(Theme.Typography.headline)
                .foregroundColor(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)

            Spacer(minLength: Theme.Spacing.sm)

            Text(strengthChangeText(item.delta))
                .font(Theme.Typography.numberSmall)
                .monospacedDigit()
                .foregroundColor(item.delta > 0 ? Theme.Colors.success : (item.delta < 0 ? Theme.Colors.warning : Theme.Colors.textSecondary))

            Image(systemName: "chevron.right")
                .font(Theme.Typography.caption)
                .foregroundColor(Theme.Colors.textTertiary)
                .accessibilityHidden(true)
        }
        .ledgerRow(showsRule: showsRule)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func strengthChangeText(_ delta: Double) -> String {
        if abs(delta) < 0.5 { return "Even" }
        return "\(delta > 0 ? "+" : "−")\(formatWeight(abs(delta)))"
    }

    // MARK: - Muscle Balance

    private var muscleBalanceSection: some View {
        let buckets = derivedAnalytics.muscleBuckets
        let changes = muscleWorkChanges

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(
                title: "Muscle groups",
                subtitle: "Share of training effort",
                help: "Weighted exercises use volume. For sets without weight, effort is estimated from reps, "
                    + "distance or set count. Secondary muscles get half credit."
            )

            if buckets.isEmpty {
                Text("No muscle groups assigned to these exercises.")
                    .font(Theme.Typography.body)
                    .foregroundColor(Theme.Colors.textSecondary)
                    .padding(Theme.Spacing.lg)
                    .softCard(elevation: 2)
            } else {
                PerformanceMuscleFocusChart(buckets: buckets)
                    .padding(Theme.Spacing.lg)
                    .softCard(elevation: 2)
            }

            if !changes.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    Text("Change by muscle group")
                        .font(Theme.Typography.captionBold)
                        .foregroundColor(Theme.Colors.textSecondary)

                    if let selectedChangeWindow {
                        Text(selectedChangeWindow.label)
                            .font(Theme.Typography.caption)
                            .foregroundColor(Theme.Colors.textTertiary)
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(changes.enumerated()), id: \.element.id) { index, change in
                            muscleChangeRow(change, showsRule: index > 0)
                        }
                    }
                }
            }
        }
    }

    private func muscleVolumeBuckets(
        from groupVolumes: [MuscleTag: Double]
    ) -> [PerformanceMuscleVolumeBucket] {
        let total = groupVolumes.values.reduce(0, +)
        guard total > 0 else { return [] }

        let sorted = groupVolumes
            .sorted { $0.value > $1.value }

        return sorted.enumerated().map { index, entry in
            PerformanceMuscleVolumeBucket(
                tag: entry.key,
                volume: entry.value,
                share: entry.value / total,
                rank: index
            )
        }
    }

    private func muscleEffortTotals(
        for sourceWorkouts: [Workout],
        mappings: [String: [ExerciseMuscleAssignment]],
        resolver: ExerciseIdentityResolver
    ) -> [MuscleTag: Double] {
        var totals: [MuscleTag: Double] = [:]
        for workout in sourceWorkouts {
            for exercise in ExerciseAggregation.aggregateExercises(in: workout, resolver: resolver) {
                let assignments = mappings[exercise.name]
                    ?? metadataManager.resolvedAssignments(for: exercise.name)
                guard !assignments.isEmpty else { continue }
                let effort = exerciseEffortScore(exercise)
                guard effort > 0 else { continue }
                for assignment in assignments {
                    totals[assignment.tag, default: 0] += effort * assignment.contributionWeight
                }
            }
        }
        return totals
    }

    private func makeMuscleWorkChanges(
        currentTotals: [MuscleTag: Double],
        previousTotals: [MuscleTag: Double]
    ) -> [MuscleWorkChange] {
        let currentTotalEffort = max(1, currentTotals.values.reduce(0, +))
        let previousTotalEffort = max(1, previousTotals.values.reduce(0, +))
        let allTags = Set(currentTotals.keys).union(previousTotals.keys)

        return allTags.compactMap { tag in
            let currentEffort = currentTotals[tag] ?? 0
            let previousEffort = previousTotals[tag] ?? 0
            guard currentEffort > 0 || previousEffort > 0 else { return nil }
            return MuscleWorkChange(
                tag: tag,
                currentEffort: currentEffort,
                previousEffort: previousEffort,
                currentShare: currentEffort / currentTotalEffort,
                previousShare: previousEffort / previousTotalEffort
            )
        }
        .sorted { abs($0.deltaEffort) > abs($1.deltaEffort) }
    }

    private func muscleChangeRow(_ change: MuscleWorkChange, showsRule: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
            TintMark(tint: change.tag.tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(change.tag.shortName)
                    .font(Theme.Typography.headline)
                    .foregroundColor(Theme.Colors.textPrimary)
                Text("Now \(percentLabel(for: change.currentShare)), before \(percentLabel(for: change.previousShare))")
                    .font(Theme.Typography.subheadline)
                    .foregroundColor(Theme.Colors.textSecondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(shareDeltaLabel(for: change.deltaShare))
                    .font(Theme.Typography.numberSmall)
                    .monospacedDigit()
                    .foregroundColor(deltaTint(for: change.deltaEffort))
                Text(relativeEffortChangeLabel(current: change.currentEffort, previous: change.previousEffort))
                    .font(Theme.Typography.caption)
                    .foregroundColor(Theme.Colors.textSecondary)
            }
        }
        .ledgerRow(showsRule: showsRule, verticalPadding: Theme.Spacing.sm)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Weekly Activity

    private var weeklyActivitySection: some View {
        let weeks = derivedAnalytics.weeklyCounts

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text("Weekly activity")
                .font(Theme.Typography.sectionHeader2)
                .foregroundColor(Theme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)

            if weeks.isEmpty {
                Text("No workouts in this date range.")
                    .font(Theme.Typography.body)
                    .foregroundColor(Theme.Colors.textSecondary)
                    .padding(Theme.Spacing.lg)
                    .softCard(elevation: 2)
            } else {
                PerformanceWeeklyChart(
                    weeks: weeks,
                    selectedWeekStart: $selectedActivityWeek
                )
                    .padding(Theme.Spacing.lg)
                    .softCard(elevation: 2)

                if let selectedActivityWeek {
                    weeklyContributors(
                        weekStart: selectedActivityWeek,
                        workouts: selectedWeeklyContributorWorkouts
                    )
                }
            }
        }
    }

    private func weeklyContributors(
        weekStart: Date,
        workouts: [Workout]
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Week of \(weekStart.formatted(date: .abbreviated, time: .omitted))")
                        .font(Theme.Typography.sectionHeader2)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("\(workouts.count) contributing workout\(workouts.count == 1 ? "" : "s")")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer()

                Button("Show all") {
                    selectedActivityWeek = nil
                    Haptics.selection()
                }
                .font(Theme.Typography.metricLabel)
                .frame(minHeight: Theme.Layout.minimumTapTarget)
            }

            if workouts.isEmpty {
                Text("No workouts were recorded in this week.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
            } else {
                ForEach(workouts) { workout in
                    AnalysisTile(
                        role: .revealSource,
                        destination: "the source workout",
                        accessibilityLabel: "\(workout.name), \(workout.date.formatted(date: .abbreviated, time: .shortened))",
                        action: { selectedWorkout = workout },
                        content: {
                            HStack(spacing: Theme.Spacing.sm) {
                                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                                    Text(workout.name)
                                        .font(Theme.Typography.bodyBold)
                                        .foregroundStyle(Theme.Colors.textPrimary)
                                    Text(workout.date.formatted(date: .abbreviated, time: .shortened))
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                }
                            }
                        }
                    )
                }
            }
        }
    }

    private func weeklyWorkoutCounts(
        workouts: [Workout],
        range: DateInterval
    ) -> [PerformanceWeeklyCount] {
        let calendar = Calendar.current

        var counts: [Date: Int] = [:]

        for workout in workouts {
            let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: workout.date)
            guard let weekStart = calendar.date(from: comps) else { continue }
            counts[weekStart, default: 0] += 1
        }

        let rangeStartComps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: range.start)
        let rangeEndComps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: range.end)
        guard var cursor = calendar.date(from: rangeStartComps),
              let latestWeekStart = calendar.date(from: rangeEndComps) else { return [] }

        var result: [PerformanceWeeklyCount] = []
        while cursor <= latestWeekStart {
            result.append(PerformanceWeeklyCount(weekStart: cursor, count: counts[cursor] ?? 0))
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: cursor) else { break }
            cursor = next
        }

        return result
    }

    private func scheduleDerivedAnalyticsRefresh(
        synchronizesCustomRange: Bool = false
    ) {
        derivedRefreshTask?.cancel()
        derivedRefreshTask = Task { @MainActor in
            // @Published sends before its stored value changes. Yield once so a burst of
            // related manager publications collapses into one snapshot of committed state.
            await Task.yield()
            guard !Task.isCancelled else { return }
            if synchronizesCustomRange {
                synchronizeCustomRange()
            }
            refreshDerivedAnalytics()
        }
    }

    private func refreshDerivedAnalytics() {
        guard let range = selectedRangeInterval,
              let window = selectedChangeWindow else {
            derivedAnalytics = DerivedAnalytics()
            selectedActivityWeek = nil
            return
        }

        var currentWorkouts: [Workout] = []
        var previousWorkouts: [Workout] = []
        currentWorkouts.reserveCapacity(workouts.count)
        previousWorkouts.reserveCapacity(workouts.count)

        for workout in workouts {
            if range.contains(workout.date) {
                currentWorkouts.append(workout)
            } else if window.previous.contains(workout.date) {
                previousWorkouts.append(workout)
            }
        }

        let resolver = relationshipManager.resolverSnapshot()
        let exerciseNames = Set(
            (currentWorkouts + previousWorkouts).flatMap { workout in
                workout.exercises.map(\.name)
            }
        )
        let mappings = metadataManager.resolvedAssignmentMappings(
            for: exerciseNames,
            resolver: resolver
        )
        let streakRuns = WorkoutAnalytics.streakRuns(
            for: currentWorkouts,
            intentionalRestDays: intentionalRestDays,
            intentionalBreakRanges: intentionalBreaksManager.savedBreaks
        )
        let currentMuscleTotals = muscleEffortTotals(
            for: currentWorkouts,
            mappings: mappings,
            resolver: resolver
        )
        let previousMuscleTotals = muscleEffortTotals(
            for: previousWorkouts,
            mappings: mappings,
            resolver: resolver
        )

        derivedAnalytics = DerivedAnalytics(
            selectedRangeWorkouts: currentWorkouts,
            averageWorkoutsPerWeek: WorkoutAnalytics.workoutsPerWeek(
                for: currentWorkouts,
                in: range,
                intentionalBreakRanges: intentionalBreaksManager.savedBreaks
            ),
            currentStreak: WorkoutAnalytics.currentDayStreak(
                for: currentWorkouts,
                intentionalRestDays: intentionalRestDays,
                intentionalBreakRanges: intentionalBreaksManager.savedBreaks,
                referenceDate: min(range.end, Date())
            ),
            bestStreak: streakRuns.map(\.workoutDayCount).max() ?? 0,
            changeMetrics: WorkoutAnalytics.changeMetrics(
                current: currentWorkouts,
                previous: previousWorkouts,
                resolver: resolver
            ),
            strengthContributions: WorkoutAnalytics.progressContributions(
                current: currentWorkouts,
                previous: previousWorkouts,
                mappings: mappings,
                resolver: resolver
            ),
            muscleBuckets: muscleVolumeBuckets(from: currentMuscleTotals),
            muscleWorkChanges: makeMuscleWorkChanges(
                currentTotals: currentMuscleTotals,
                previousTotals: previousMuscleTotals
            ),
            weeklyCounts: weeklyWorkoutCounts(workouts: currentWorkouts, range: range)
        )
        if let selectedActivityWeek,
           !derivedAnalytics.weeklyCounts.contains(where: {
               Calendar.current.isDate(
                   $0.weekStart,
                   equalTo: selectedActivityWeek,
                   toGranularity: .weekOfYear
               )
           }) {
            self.selectedActivityWeek = nil
        }
    }

    // MARK: - Helpers

    private func exerciseEffortScore(_ exercise: Exercise) -> Double {
        let weightedVolume = exercise.totalVolume
        if weightedVolume > 0 {
            return weightedVolume
        }

        let count = exercise.sets.reduce(0) { $0 + max($1.reps, 0) }
        let distance = exercise.sets.reduce(0.0) { $0 + max($1.distance, 0) }

        // Cardio and bodyweight sets can be recorded as count/distance with zero weight.
        // Convert those metrics into effort points so tagged groups (e.g. Cardio/Floors) contribute.
        let countPoints = Double(count) * 10.0
        let distancePoints = distance * 100.0
        let fallbackSetPoints = Double(exercise.sets.count) * 25.0

        return max(fallbackSetPoints, countPoints + distancePoints)
    }

    private func percentLabel(for share: Double) -> String {
        let percent = share * 100
        if percent <= 0 { return "0%" }
        if percent < 0.1 { return "<0.1%" }
        if percent < 1 { return String(format: "%.1f%%", percent) }
        return "\(Int(round(percent)))%"
    }

    private func shareDeltaLabel(for deltaShare: Double) -> String {
        let points = deltaShare * 100
        if abs(points) < 0.05 { return "0.0 pts" }
        return String(format: "%+.1f pts", points)
    }

    private func relativeEffortChangeLabel(current: Double, previous: Double) -> String {
        if previous <= 0 {
            return current > 0 ? "new activity" : "no change"
        }
        let percent = ((current - previous) / previous) * 100
        return String(format: "%+.0f%% effort", percent)
    }

    private func deltaTint(for delta: Double) -> Color {
        if abs(delta) < 0.001 { return Theme.Colors.textSecondary }
        return delta > 0 ? Theme.Colors.success : Theme.Colors.warning
    }

    private func previousInterval(matching current: DateInterval) -> DateInterval {
        let calendar = Calendar.current
        let currentStartDay = calendar.startOfDay(for: current.start)
        let currentEndDay = calendar.startOfDay(for: current.end)
        let dayCount = max(
            (calendar.dateComponents([.day], from: currentStartDay, to: currentEndDay).day ?? 0) + 1,
            1
        )
        let previousEndDay = calendar.date(byAdding: .day, value: -1, to: currentStartDay) ?? currentStartDay
        let previousStart = calendar.date(
            byAdding: .day,
            value: -(dayCount - 1),
            to: previousEndDay
        ) ?? previousEndDay
        let previousEnd = calendar.date(
            bySettingHour: 23,
            minute: 59,
            second: 59,
            of: previousEndDay
        ) ?? previousEndDay
        return DateInterval(start: previousStart, end: previousEnd)
    }

    private func synchronizeCustomRange() {
        let today = Date()
        let earliest = earliestWorkoutDate ?? today
        let calendar = Calendar.current

        if !didInitializeCustomRange {
            customEndDate = calendar.startOfDay(for: today)
            let suggestedStart = calendar.date(byAdding: .day, value: -27, to: customEndDate) ?? earliest
            customStartDate = max(calendar.startOfDay(for: earliest), calendar.startOfDay(for: suggestedStart))
            didInitializeCustomRange = true
            return
        }

        customStartDate = max(calendar.startOfDay(for: customStartDate), calendar.startOfDay(for: earliest))
        if customStartDate > customEndDate {
            customStartDate = customEndDate
        }
    }

    private func formatWeight(_ value: Double) -> String {
        if value >= 1000 {
            return String(format: "%.1fk lbs", value / 1000)
        }
        return "\(Int(round(value))) lbs"
    }
}

private enum PerformanceLabFormatters {
    static let rangeDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy"
        return formatter
    }()
}

// MARK: - Comparison Row

private struct PerformanceComparisonRow: View {
    let metric: ChangeMetric

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
                Text(displayTitle)
                    .font(Theme.Typography.headline)
                    .foregroundColor(Theme.Colors.textPrimary)
                Spacer(minLength: Theme.Spacing.sm)
                Text(changeLabel)
                    .font(Theme.Typography.numberSmall)
                    .foregroundColor(changeTint)
                Image(systemName: "chevron.right")
                    .font(Theme.Typography.caption)
                    .foregroundColor(Theme.Colors.textTertiary)
                    .accessibilityHidden(true)
            }

            Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.sm, verticalSpacing: 6) {
                comparisonLine(title: "Now", value: metric.current, tint: Theme.Colors.accent)
                comparisonLine(title: "Before", value: metric.previous, tint: Theme.Colors.textMuted)
            }
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func comparisonLine(title: String, value: Double, tint: Color) -> some View {
        let ratio = max(0, value) / max(metric.current, metric.previous, 1)
        return GridRow {
            Text(title)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
            if !dynamicTypeSize.isAccessibilitySize {
                GeometryReader { geo in
                    Capsule()
                        .fill(Theme.Colors.panelStrong)
                        .overlay(alignment: .leading) {
                            Capsule().fill(tint.gradient).frame(width: geo.size.width * ratio)
                        }
                }
                .frame(height: 9)
                .accessibilityHidden(true)
            }
            Text(formatValue(value))
                .font(Theme.Typography.captionBold)
                .monospacedDigit()
                .foregroundStyle(Theme.Colors.textPrimary)
                .gridColumnAlignment(.trailing)
        }
    }

    private var displayTitle: String {
        switch metric.title {
        case "Sessions": return "Workouts"
        case "Total Volume": return "Weight lifted"
        default: return metric.title
        }
    }

    private var changeTint: Color {
        if abs(metric.delta) < 0.01 { return Theme.Colors.textSecondary }
        return metric.delta > 0 ? Theme.Colors.success : Theme.Colors.warning
    }

    private var changeLabel: String {
        if abs(metric.delta) < 0.01 { return "Same" }
        let direction = metric.delta > 0 ? "\u{2191}" : "\u{2193}"
        let percent = abs(metric.percentChange)
        if percent >= 1 {
            return "\(direction) \(Int(round(percent)))%"
        }
        return "\(direction) \(formatDelta(abs(metric.delta)))"
    }

    private func formatValue(_ value: Double) -> String {
        switch metric.title {
        case "Sessions":
            return "\(Int(round(value)))"
        case "Total Volume":
            return SharedFormatters.volumeWithUnit(value)
        default:
            return String(format: "%.0f", value)
        }
    }

    private func formatDelta(_ value: Double) -> String {
        switch metric.title {
        case "Sessions": return "\(Int(round(value)))"
        case "Total Volume": return SharedFormatters.volumeWithUnit(value)
        default: return String(format: "%.1f", value)
        }
    }

}

// MARK: - Muscle Donut Chart

struct PerformanceMuscleVolumeBucket: Identifiable {
    let tag: MuscleTag
    let volume: Double
    let share: Double
    let rank: Int
    var id: String { tag.id }
    var name: String { tag.displayName }
    var tint: Color { tag.tint }
}

private struct PerformanceMuscleFocusChart: View {
    let buckets: [PerformanceMuscleVolumeBucket]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedAngle: Double?

    private var focused: PerformanceMuscleVolumeBucket? {
        guard let selectedAngle else { return nil }
        var cumulative = 0.0
        for bucket in buckets {
            cumulative += bucket.volume
            if selectedAngle <= cumulative { return bucket }
        }
        return nil
    }

    private var legendColumns: [GridItem] {
        [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 240 : 126), spacing: Theme.Spacing.sm)]
    }

    var body: some View {
        let selection = focused
        VStack(spacing: Theme.Spacing.md) {
            Chart(buckets) { bucket in
                let active = bucket.id == selection?.id
                SectorMark(
                    angle: .value("Training effort", bucket.volume),
                    innerRadius: .ratio(0.72),
                    outerRadius: .ratio(active ? 1 : 0.93),
                    angularInset: bucket.share > 0.02 ? 1.2 : 0
                )
                .foregroundStyle(bucket.tint.gradient)
                .opacity(selection == nil || active ? 1 : 0.3)
                .cornerRadius(3)
            }
            .chartAngleSelection(value: $selectedAngle)
            .frame(height: 216)
            .chartLegend(.hidden)
            .overlay {
                if !dynamicTypeSize.isAccessibilitySize, let current = selection ?? buckets.first {
                    VStack(spacing: 3) {
                        Text(percentLabel(for: current.share))
                            .font(Theme.Typography.metric)
                            .contentTransition(.numericText())
                        Text(current.name)
                            .font(Theme.Typography.captionStrong)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    .frame(width: 120)
                    .minimumScaleFactor(0.68)
                    .allowsHitTesting(false)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Muscle focus distribution")
            .accessibilityValue(accessibilitySummary)
            .accessibilityHint("Select a muscle below to highlight its share.")

            LazyVGrid(columns: legendColumns, spacing: 2) {
                ForEach(buckets) { bucket in
                    legendButton(bucket, selected: bucket.id == selection?.id)
                }
            }
        }
        .onChange(of: buckets.map(\.volume)) { _, _ in selectedAngle = nil }
    }

    private func legendButton(_ bucket: PerformanceMuscleVolumeBucket, selected: Bool) -> some View {
        Button {
            Haptics.selection()
            let start = buckets.prefix(bucket.rank).reduce(0.0) { $0 + $1.volume }
            selectedAngle = selected ? nil : start + bucket.volume / 2
        } label: {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle.fill")
                    .font(Theme.Iconography.small)
                    .foregroundStyle(bucket.tint)
                    .accessibilityHidden(true)
                Text(bucket.name)
                    .font(Theme.Typography.captionStrong)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(percentLabel(for: bucket.share))
                    .font(Theme.Typography.captionBold)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 6)
            .frame(minHeight: Theme.Layout.minimumTapTarget)
            .background(bucket.tint.opacity(selected ? 0.12 : 0), in: RoundedRectangle(cornerRadius: Theme.CornerRadius.small))
            .contentShape(.rect)
        }
        .buttonStyle(AppInteractionButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func percentLabel(for share: Double) -> String {
        let percent = share * 100
        if percent <= 0 { return "0%" }
        if percent < 1 { return String(format: percent < 0.1 ? "<0.1%%" : "%.1f%%", percent) }
        return "\(Int(round(percent)))%"
    }

    private var accessibilitySummary: String {
        buckets.prefix(5)
            .map { "\($0.name), \(percentLabel(for: $0.share))" }
            .joined(separator: "; ")
    }
}

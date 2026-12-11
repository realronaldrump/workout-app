import SwiftUI

nonisolated struct HistoryMonthSection: Identifiable, Hashable, Sendable {
    let id: Date
    let title: String
    let count: Int
    let volume: Double
    let delta: TrendDelta?
    let durationMinutes: Int
    let rows: [HistoryRowModel]

    var averageDurationMinutes: Double { Double(durationMinutes) / Double(max(1, count)) }
}

nonisolated struct HistoryDerivedState: Sendable {
    let monthSections: [HistoryMonthSection]
    let locationOptions: [HistoryLocationOption]
    let exerciseOptions: [HistoryExerciseOption]
    let locationBreakdown: [HistoryLocationBreakdownItem]
    let filteredCount: Int
    let totalCount: Int
    let totalVolume: Double
    let averageDurationMinutes: Double
    let firstWorkoutDate: Date?
    let isReady: Bool

    static let empty = HistoryDerivedState(
        monthSections: [],
        locationOptions: [],
        exerciseOptions: [],
        locationBreakdown: [],
        filteredCount: 0,
        totalCount: 0,
        totalVolume: 0,
        averageDurationMinutes: 0,
        firstWorkoutDate: nil,
        isReady: false
    )
}

private nonisolated struct HistoryGymSnapshot: Hashable, Sendable {
    let name: String
    let address: String?
}

private nonisolated struct HistoryDerivedSnapshot: Sendable {
    let workouts: [Workout]
    let searchText: String
    let dateWindow: HistoryDateWindow
    let selectedLocations: Set<HistoryLocationOption>?
    let selectedExercises: Set<HistoryExerciseOption>?
    let selectedDurationBands: Set<HistoryDurationBand>?
    let gymIDByWorkout: [UUID: UUID]
    let gymsByID: [UUID: HistoryGymSnapshot]
    let resolver: ExerciseIdentityResolver
    let referenceDate: Date
}

private nonisolated struct HistorySectionDraft: Sendable {
    let date: Date
    let title: String
    let volume: Double
    let rows: [HistoryRowModel]
}

private nonisolated enum HistoryDerivedStateBuilder {
    static func build(from snapshot: HistoryDerivedSnapshot) throws -> HistoryDerivedState {
        let calendar = Calendar.current
        let locationOptions = try buildLocationOptions(from: snapshot)
        let exerciseOptions = try buildExerciseOptions(from: snapshot)
        let query = snapshot.searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        var filtered: [Workout] = []
        filtered.reserveCapacity(snapshot.workouts.count)
        for (index, workout) in snapshot.workouts.enumerated() {
            try checkCancellation(at: index)
            let names = exerciseFilterNames(for: workout, resolver: snapshot.resolver)
            let isMatch = matchesSearch(workout, names: names, query: query)
                && snapshot.dateWindow.contains(
                    workout.date,
                    referenceDate: snapshot.referenceDate,
                    calendar: calendar
                )
                && matchesLocation(workout, snapshot: snapshot)
                && matchesExercises(names, selected: snapshot.selectedExercises)
                && matchesDuration(workout, selected: snapshot.selectedDurationBands)
            if isMatch {
                filtered.append(workout)
            }
        }

        let grouped = Dictionary(grouping: filtered) { workout in
            calendar.dateInterval(of: .month, for: workout.date)?.start
                ?? calendar.startOfDay(for: workout.date)
        }
        let sortedGroups = grouped.sorted { $0.key > $1.key }

        var sectionDrafts: [HistorySectionDraft] = []
        sectionDrafts.reserveCapacity(sortedGroups.count)

        for (groupIndex, group) in sortedGroups.enumerated() {
            try checkCancellation(at: groupIndex)
            let monthStart = group.key
            let workouts = group.value.sorted { $0.date > $1.date }
            var rows: [HistoryRowModel] = []
            rows.reserveCapacity(workouts.count)
            for (index, workout) in workouts.enumerated() {
                try checkCancellation(at: index)
                let summary = ExerciseAggregation.summary(for: workout, resolver: snapshot.resolver)
                let gymID = snapshot.gymIDByWorkout[workout.id]
                let gym = gymID.flatMap { snapshot.gymsByID[$0] }
                rows.append(
                    HistoryRowModel(
                        workout: workout,
                        metrics: HistoryRowMetrics(
                            volume: summary.volume,
                            exerciseCount: summary.exerciseCount,
                            gymName: gym?.name ?? (gymID == nil ? nil : "Deleted gym"),
                            gymIsDeleted: gymID != nil && gym == nil
                        )
                    )
                )
            }
            sectionDrafts.append(
                HistorySectionDraft(
                    date: monthStart,
                    title: monthStart.formatted(.dateTime.year().month(.wide)),
                    volume: rows.reduce(0) { $0 + $1.metrics.volume },
                    rows: rows
                )
            )
        }

        let sections = sectionDrafts.enumerated().map { index, draft in
            let olderDraft = sectionDrafts.indices.contains(index + 1)
                ? sectionDrafts[index + 1]
                : nil
            let olderVolume: Double? = olderDraft.map { older in
                guard calendar.isDate(draft.date, equalTo: snapshot.referenceDate, toGranularity: .month) else {
                    return older.volume
                }

                let elapsedDay = calendar.component(.day, from: snapshot.referenceDate)
                let olderMonthRange = calendar.range(of: .day, in: .month, for: older.date)
                let comparisonDay = min(elapsedDay, olderMonthRange?.count ?? elapsedDay)
                var components = calendar.dateComponents([.year, .month], from: older.date)
                components.day = comparisonDay
                guard let cutoffDay = calendar.date(from: components),
                      let cutoff = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: cutoffDay) else {
                    return older.volume
                }
                return older.rows
                    .filter { $0.workout.date <= cutoff }
                    .reduce(0) { $0 + $1.metrics.volume }
            }
            return HistoryMonthSection(
                id: draft.date,
                title: draft.title,
                count: draft.rows.count,
                volume: draft.volume,
                delta: olderVolume.flatMap {
                    TrendDelta(current: draft.volume, previous: $0, higherIsBetter: true)
                },
                durationMinutes: draft.rows.reduce(0) { $0 + $1.workout.estimatedDurationMinutes() },
                rows: draft.rows
            )
        }

        let totalVolume = sections.reduce(0) { $0 + $1.volume }
        let totalMinutes = sections.reduce(0) { $0 + $1.durationMinutes }
        let averageDuration = Double(totalMinutes) / Double(max(filtered.count, 1))
        let locationBreakdown = try buildLocationBreakdown(from: filtered, snapshot: snapshot)

        return HistoryDerivedState(
            monthSections: sections,
            locationOptions: locationOptions,
            exerciseOptions: exerciseOptions,
            locationBreakdown: locationBreakdown,
            filteredCount: filtered.count,
            totalCount: snapshot.workouts.count,
            totalVolume: totalVolume,
            averageDurationMinutes: averageDuration,
            firstWorkoutDate: snapshot.workouts.map(\.date).min(),
            isReady: true
        )
    }

    private static func matchesSearch(
        _ workout: Workout,
        names: Set<String>,
        query: String
    ) -> Bool {
        guard !query.isEmpty else { return true }
        return workout.name.localizedCaseInsensitiveContains(query)
            || names.contains { $0.localizedCaseInsensitiveContains(query) }
    }

    private static func matchesLocation(
        _ workout: Workout,
        snapshot: HistoryDerivedSnapshot
    ) -> Bool {
        guard let selected = snapshot.selectedLocations else { return true }
        guard !selected.isEmpty else { return false }
        return selected.contains(locationOption(for: workout, snapshot: snapshot))
    }

    private static func matchesExercises(
        _ names: Set<String>,
        selected: Set<HistoryExerciseOption>?
    ) -> Bool {
        guard let selected else { return true }
        guard !selected.isEmpty else { return false }
        let normalizedNames = Set(names.map(ExerciseIdentityResolver.normalizedName))
        return selected.contains {
            normalizedNames.contains(ExerciseIdentityResolver.normalizedName($0.name))
        }
    }

    private static func matchesDuration(
        _ workout: Workout,
        selected: Set<HistoryDurationBand>?
    ) -> Bool {
        guard let selected else { return true }
        guard !selected.isEmpty else { return false }
        let minutes = workout.estimatedDurationMinutes()
        return selected.contains { $0.contains(minutes: minutes) }
    }

    private static func exerciseFilterNames(
        for workout: Workout,
        resolver: ExerciseIdentityResolver
    ) -> Set<String> {
        workout.exercises.reduce(into: Set<String>()) { names, exercise in
            let rawName = ExerciseIdentityResolver.trimmedName(exercise.name)
            guard !rawName.isEmpty else { return }
            names.insert(rawName)
            names.insert(resolver.aggregateName(for: rawName))
        }
    }

    private static func buildLocationOptions(
        from snapshot: HistoryDerivedSnapshot
    ) throws -> [HistoryLocationOption] {
        var countsByID: [String: Int] = [:]
        var optionByID: [String: HistoryLocationOption] = [:]

        for (index, workout) in snapshot.workouts.enumerated() {
            try checkCancellation(at: index)
            let option = locationOption(for: workout, snapshot: snapshot)
            countsByID[option.id, default: 0] += 1
            optionByID[option.id] = option
        }

        return optionByID.values
            .map { option in
                HistoryLocationOption(
                    kind: option.kind,
                    title: option.title,
                    subtitle: optionSubtitle(
                        baseSubtitle: option.subtitle,
                        workoutCount: countsByID[option.id, default: 0]
                    ),
                    sortOrder: option.sortOrder
                )
            }
            .sorted { lhs, rhs in
                if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    private static func buildExerciseOptions(
        from snapshot: HistoryDerivedSnapshot
    ) throws -> [HistoryExerciseOption] {
        var counts: [String: Int] = [:]

        for (index, workout) in snapshot.workouts.enumerated() {
            try checkCancellation(at: index)
            for name in exerciseFilterNames(for: workout, resolver: snapshot.resolver) {
                counts[name, default: 0] += 1
            }
        }

        return counts.map { name, count in
            HistoryExerciseOption(
                name: name,
                workoutCount: count,
                subtitle: optionSubtitle(baseSubtitle: nil, workoutCount: count)
            )
        }
        .sorted { lhs, rhs in
            if lhs.workoutCount != rhs.workoutCount { return lhs.workoutCount > rhs.workoutCount }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private static func buildLocationBreakdown(
        from workouts: [Workout],
        snapshot: HistoryDerivedSnapshot
    ) throws -> [HistoryLocationBreakdownItem] {
        var grouped: [HistoryLocationOption: [Workout]] = [:]
        for (index, workout) in workouts.enumerated() {
            try checkCancellation(at: index)
            grouped[locationOption(for: workout, snapshot: snapshot), default: []].append(workout)
        }

        var items: [HistoryLocationBreakdownItem] = []
        items.reserveCapacity(grouped.count)
        for (index, entry) in grouped.enumerated() {
            try checkCancellation(at: index)
            guard let lastDate = entry.value.map(\.date).max() else { continue }
            items.append(
                HistoryLocationBreakdownItem(
                    option: entry.key,
                    workoutCount: entry.value.count,
                    lastWorkoutDate: lastDate
                )
            )
        }

        return items.sorted { lhs, rhs in
            if lhs.workoutCount != rhs.workoutCount { return lhs.workoutCount > rhs.workoutCount }
            if lhs.lastWorkoutDate != rhs.lastWorkoutDate { return lhs.lastWorkoutDate > rhs.lastWorkoutDate }
            if lhs.option.sortOrder != rhs.option.sortOrder {
                return lhs.option.sortOrder < rhs.option.sortOrder
            }
            return lhs.option.title.localizedCaseInsensitiveCompare(rhs.option.title) == .orderedAscending
        }
    }

    private static func locationOption(
        for workout: Workout,
        snapshot: HistoryDerivedSnapshot
    ) -> HistoryLocationOption {
        guard let gymID = snapshot.gymIDByWorkout[workout.id] else {
            return HistoryLocationOption(
                kind: .unassigned,
                title: "Unassigned",
                subtitle: "No gym attached",
                sortOrder: 90
            )
        }

        if let gym = snapshot.gymsByID[gymID] {
            return HistoryLocationOption(
                kind: .gym(gymID),
                title: gym.name,
                subtitle: gym.address ?? "Saved gym",
                sortOrder: 0
            )
        }

        return HistoryLocationOption(
            kind: .deleted,
            title: "Deleted gym",
            subtitle: "Original gym no longer saved",
            sortOrder: 95
        )
    }

    private static func optionSubtitle(baseSubtitle: String?, workoutCount: Int) -> String {
        let count = "\(workoutCount) workout" + (workoutCount == 1 ? "" : "s")
        guard let baseSubtitle, !baseSubtitle.isEmpty else { return count }
        return "\(baseSubtitle), \(count)"
    }

    private static func checkCancellation(at index: Int) throws {
        if index.isMultiple(of: 64) {
            try Task.checkCancellation()
        }
    }
}

struct WorkoutHistoryView: View {
    let workouts: [Workout]
    var showsBackButton = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var searchText = ""
    @State private var selectedTimeWindow: HistoryDateWindow = .allTime
    @State private var selectedLocations: Set<HistoryLocationOption>?
    @State private var selectedExercises: Set<HistoryExerciseOption>?
    @State private var selectedDurationBands: Set<HistoryDurationBand>?
    @State private var presentedFilterSheet: HistoryFilterSheet?
    @State private var presentedSummarySheet: HistorySummarySheet?
    @State private var selectedMetric: WorkoutMetricDetailSelection?
    @State private var selectedOverviewMonth: Date?
    @State private var derivedState = HistoryDerivedState.empty
    @State private var locallyDeletedWorkoutIDs: Set<UUID> = []
    @State private var recentlyDeletedWorkout: LoggedWorkout?
    @State private var derivedRefreshTask: Task<Void, Never>?
    @State private var derivedWorkerTask: Task<HistoryDerivedState?, Never>?

    @EnvironmentObject private var annotationsManager: WorkoutAnnotationsManager
    @EnvironmentObject private var gymProfilesManager: GymProfilesManager
    @EnvironmentObject private var dataManager: WorkoutDataManager
    @EnvironmentObject private var logStore: WorkoutLogStore
    @ObservedObject private var relationshipManager = ExerciseRelationshipManager.shared

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                // Month headers pin while scrolling so a long history always shows where you are.
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.md, pinnedViews: [.sectionHeaders]) {
                    if derivedState.isReady && derivedState.totalCount > 0 {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            filterChips
                            if hasActiveFilters { resultHeader }
                        }
                    }

                    content
                }
                .padding(.horizontal, Theme.Layout.screenGutter)
                .padding(.top, Theme.Spacing.sm)
                .padding(.bottom, Theme.Spacing.xxl)
                .frame(maxWidth: Theme.Layout.maxContentWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if !derivedState.locationBreakdown.isEmpty {
                AppToolbarItem(placement: .topBarTrailing) {
                    Button {
                        presentedSummarySheet = .locations
                    } label: {
                        Label("Workouts by location", systemImage: "map")
                    }
                    .accessibilityIdentifier("history-location-breakdown")
                }
            }
        }
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Workouts or exercises"
        )
        .safeAreaInset(edge: .bottom, spacing: Theme.Spacing.sm) {
            if let recentlyDeletedWorkout {
                deletionUndoBar(recentlyDeletedWorkout)
            }
        }
        .sheet(item: $presentedFilterSheet) { sheet in
            switch sheet {
            case .location:
                MultiSelectSheet(
                    title: "Filter locations",
                    items: derivedState.locationOptions,
                    selectedItems: $selectedLocations,
                    itemTitle: { $0.title },
                    itemSubtitle: { $0.subtitle }
                )
            case .exercise:
                MultiSelectSheet(
                    title: "Filter exercises",
                    items: derivedState.exerciseOptions,
                    selectedItems: $selectedExercises,
                    itemTitle: { $0.name },
                    itemSubtitle: { $0.subtitle }
                )
            case .duration:
                MultiSelectSheet(
                    title: "Filter durations",
                    items: HistoryDurationBand.allCases,
                    selectedItems: $selectedDurationBands,
                    itemTitle: { $0.title },
                    itemSubtitle: durationSubtitle(for:)
                )
            }
        }
        .sheet(item: $presentedSummarySheet) { sheet in
            switch sheet {
            case .locations:
                HistoryLocationBreakdownSheet(items: locationBreakdown) { location in
                    selectedLocations = [location]
                    Haptics.selection()
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .navigationDestination(item: $selectedMetric) { selection in
            MetricDetailView(
                kind: selection.kind,
                workouts: filteredWorkouts
            )
        }
        .onAppear { scheduleDerivedStateRefresh(debounceNs: 0) }
        .onChange(of: searchText) { _, _ in scheduleDerivedStateRefresh() }
        .onChange(of: selectedTimeWindow) { _, _ in scheduleDerivedStateRefresh() }
        .onChange(of: selectedLocations) { _, _ in scheduleDerivedStateRefresh() }
        .onChange(of: selectedExercises) { _, _ in scheduleDerivedStateRefresh() }
        .onChange(of: selectedDurationBands) { _, _ in scheduleDerivedStateRefresh() }
        .onChange(of: workouts) { _, newWorkouts in
            locallyDeletedWorkoutIDs.formIntersection(Set(newWorkouts.map(\.id)))
            scheduleDerivedStateRefresh(debounceNs: 0)
        }
        .onReceive(annotationsManager.$annotations) { _ in
            scheduleDerivedStateRefresh(debounceNs: 0)
        }
        .onReceive(gymProfilesManager.$gyms) { _ in
            scheduleDerivedStateRefresh(debounceNs: 0)
        }
        .onChange(of: relationshipManager.relationships) { _, _ in
            scheduleDerivedStateRefresh(debounceNs: 0)
        }
        .onDisappear {
            derivedRefreshTask?.cancel()
            derivedWorkerTask?.cancel()
        }
    }

    private var resultHeader: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.sm))
        return layout {
            let count = selectedOverviewSection?.count ?? derivedState.filteredCount
            Text("Showing \(count) of \(derivedState.totalCount) workouts")
                .font(Theme.Typography.subheadlineStrong)
                .foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityIdentifier("history-result-count")
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Button {
                clearFilters()
                Haptics.selection()
            } label: {
                Label("Clear all", systemImage: "xmark.circle.fill")
                    .font(Theme.Typography.subheadlineStrong)
                    .foregroundStyle(Theme.Colors.accent)
                    .frame(minHeight: Theme.Layout.minimumTapTarget)
            }
            .buttonStyle(AppInteractionButtonStyle())
            .accessibilityLabel("Clear search and all filters")
        }
    }

    private var locationBreakdown: [HistoryLocationBreakdownItem] {
        guard let month = selectedOverviewSection else { return derivedState.locationBreakdown }
        let rows = Dictionary(grouping: month.rows) { row in
            annotationsManager.annotation(for: row.id)?.gymProfileId
        }
        return derivedState.locationBreakdown.compactMap { item in
            let matches: [HistoryRowModel]
            switch item.option.kind {
            case .gym(let id): matches = rows[id] ?? []
            case .unassigned: matches = rows[nil] ?? []
            case .deleted: matches = month.rows.filter(\.metrics.gymIsDeleted)
            }
            guard let latest = matches.first else { return nil }
            return HistoryLocationBreakdownItem(
                option: item.option,
                workoutCount: matches.count,
                lastWorkoutDate: latest.workout.date
            )
        }
        .sorted { $0.workoutCount > $1.workoutCount }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: Theme.Spacing.sm) {
                Menu {
                    ForEach(HistoryDateWindow.allCases, id: \.self) { window in
                        Button {
                            selectedTimeWindow = window
                            Haptics.selection()
                        } label: {
                            if selectedTimeWindow == window {
                                Label(window.title, systemImage: "checkmark")
                            } else {
                                Text(window.title)
                            }
                        }
                    }
                } label: {
                    HistoryFilterChipLabel(
                        title: selectedTimeWindow.title,
                        systemImage: "calendar",
                        isActive: selectedTimeWindow != .allTime,
                        showsChevron: true
                    )
                }

                filterChip(
                    title: selectionTitle("Location", count: selectedLocations?.count),
                    systemImage: "mappin.and.ellipse",
                    isActive: selectedLocations != nil
                ) {
                    presentedFilterSheet = .location
                }

                filterChip(
                    title: selectionTitle("Exercises", count: selectedExercises?.count),
                    systemImage: "figure.strengthtraining.traditional",
                    isActive: selectedExercises != nil
                ) {
                    presentedFilterSheet = .exercise
                }

                filterChip(
                    title: selectionTitle("Duration", count: selectedDurationBands?.count),
                    systemImage: "clock",
                    isActive: selectedDurationBands != nil
                ) {
                    presentedFilterSheet = .duration
                }

            }
        }
        .scrollClipDisabled()
    }

    private func filterChip(
        title: String,
        systemImage: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HistoryFilterChipLabel(
                title: title,
                systemImage: systemImage,
                isActive: isActive
            )
        }
        .buttonStyle(AppInteractionButtonStyle())
    }

    @ViewBuilder
    private var content: some View {
        if !derivedState.isReady {
            ProgressView("Loading history…")
                .tint(Theme.Colors.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.Spacing.xxl)
        } else if derivedState.totalCount == 0 {
            EmptyStateCard(
                title: "Nothing logged yet",
                message: "Finish a session or import your Strong history, and every workout lands here by month."
            )
            .padding(.top, Theme.Spacing.lg)
        } else if derivedState.monthSections.isEmpty {
            VStack(spacing: Theme.Spacing.md) {
                EmptyStateCard(
                    title: "No matches",
                    message: "Try another workout or exercise name, or clear your search and filters."
                )

                AppPillButton(
                    title: "Clear search and filters",
                    systemImage: "arrow.counterclockwise",
                    variant: .accent
                ) {
                    clearFilters()
                    Haptics.selection()
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            overviewStrip

            ForEach(displayedMonthSections) { section in
                monthSection(section)
            }
        }
    }

    private var overviewStrip: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            overviewSummary

            if derivedState.monthSections.count > 1 || selectedOverviewMonth != nil {
                Divider().overlay(Theme.Colors.rule)
                HistoryMonthPicker(months: derivedState.monthSections, selection: $selectedOverviewMonth)
            }
            if !hasActiveFilters, let start = derivedState.firstWorkoutDate {
                Text("Since \(start.formatted(.dateTime.month(.wide).year()))")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.lg)
        .softCard()
    }

    private var overviewSummary: some View {
        let month = selectedOverviewSection
        let count = month?.count ?? derivedState.filteredCount
        let average = month?.averageDurationMinutes ?? derivedState.averageDurationMinutes
        let volume = month?.volume ?? derivedState.totalVolume
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.md))
            : AnyLayout(StatColumns())
        return layout {
            historySummaryLink(
                label: count == 1 ? "workout" : "workouts",
                value: count.formatted(),
                kind: .sessions
            )
            historySummaryLink(
                label: "avg length",
                value: SharedFormatters.durationMinutes(average),
                kind: .averageDuration
            )
            if volume > 0 {
                historySummaryLink(
                    label: "lbs lifted",
                    value: SharedFormatters.volumeCompact(volume),
                    kind: .totalVolume
                )
            }
        }
        .animation(reduceMotion ? nil : Theme.Animation.quick, value: selectedOverviewMonth)
    }

    private func historySummaryLink(
        label: String,
        value: String,
        kind: WorkoutMetricDetailKind
    ) -> some View {
        Button {
            Haptics.selection()
            selectedMetric = WorkoutMetricDetailSelection(kind: kind)
        } label: {
            DisplayStat(value: value, label: label, tint: Theme.Colors.accent)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity, minHeight: Theme.Layout.minimumTapTarget, alignment: .leading)
                .padding(.horizontal, Theme.Spacing.xs)
                .contentShape(.rect)
        }
        .buttonStyle(PressableCardButtonStyle())
        .accessibilityLabel("\(label), \(value)")
        .accessibilityHint("Opens \(label) analysis")
        .accessibilityIdentifier("history-summary-\(kind.rawValue)")
    }

    private var selectedOverviewSection: HistoryMonthSection? {
        guard let selectedOverviewMonth else { return nil }
        return derivedState.monthSections.first { $0.id == selectedOverviewMonth }
    }

    private var displayedMonthSections: [HistoryMonthSection] {
        selectedOverviewSection.map { [$0] } ?? derivedState.monthSections
    }

    private func monthSection(_ section: HistoryMonthSection) -> some View {
        Section {
            LazyVStack(spacing: 0) {
                ForEach(Array(section.rows.enumerated()), id: \.element.id) { index, row in
                    WorkoutHistoryRow(
                        workout: row.workout,
                        onDeleted: { loggedWorkoutDeleted($0) },
                        precomputedMetrics: row.metrics,
                        showsRule: index > 0,
                        continuesTimeline: index + 1 < section.rows.count
                    )
                }
            }
        } header: {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .lastTextBaseline, spacing: Theme.Spacing.sm) {
                    monthTitle(section)
                    Spacer(minLength: Theme.Spacing.xs)
                    monthMetadata(section)
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    monthTitle(section)
                    monthMetadata(section)
                }
            }
            .padding(.top, Theme.Spacing.md)
            .padding(.bottom, Theme.Spacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                // Extends to the screen edges so rows slide cleanly beneath the pinned header.
                Rectangle()
                    .fill(Theme.Colors.ground)
                    .padding(.horizontal, -Theme.Layout.screenGutter)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(Theme.Colors.rule)
                            .frame(height: 1)
                    }
            }
            .accessibilityAddTraits(.isHeader)
        }
    }

    private func monthTitle(_ section: HistoryMonthSection) -> some View {
        Text(section.title)
            .font(Theme.Typography.sectionHeader)
            .foregroundStyle(Theme.Colors.textPrimary)
    }

    private func monthMetadata(_ section: HistoryMonthSection) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            Text(monthSummary(section))
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)

            if let delta = section.delta {
                DeltaTag(delta: delta)
            }
        }
    }

    private func monthSummary(_ section: HistoryMonthSection) -> String {
        let count = SharedFormatters.count(section.count, "workout")
        guard section.volume > 0 else { return count }
        return "\(count), \(SharedFormatters.volumeWithUnit(section.volume))"
    }

    private var visibleWorkouts: [Workout] {
        guard !locallyDeletedWorkoutIDs.isEmpty else { return workouts }
        return workouts.filter { !locallyDeletedWorkoutIDs.contains($0.id) }
    }

    private var filteredWorkouts: [Workout] {
        displayedMonthSections.flatMap { section in
            section.rows.map(\.workout)
        }
    }

    private var hasActiveFilters: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || selectedTimeWindow != .allTime
            || selectedLocations != nil
            || selectedExercises != nil
            || selectedDurationBands != nil
            || selectedOverviewMonth != nil
    }

    private func selectionTitle(_ title: String, count: Int?) -> String {
        guard let count else { return title }
        return "\(title) (\(count))"
    }

    private func durationSubtitle(for band: HistoryDurationBand) -> String {
        let count = visibleWorkouts.filter {
            band.contains(minutes: $0.estimatedDurationMinutes())
        }.count
        return "\(band.subtitle), \(count) workout" + (count == 1 ? "" : "s")
    }

    private func clearFilters() {
        searchText = ""
        selectedTimeWindow = .allTime
        selectedLocations = nil
        selectedExercises = nil
        selectedDurationBands = nil
        selectedOverviewMonth = nil
        scheduleDerivedStateRefresh(debounceNs: 0)
    }

    private func loggedWorkoutDeleted(_ workout: LoggedWorkout) {
        locallyDeletedWorkoutIDs.insert(workout.id)
        recentlyDeletedWorkout = workout
        scheduleDerivedStateRefresh(debounceNs: 0)
    }

    private func deletionUndoBar(_ workout: LoggedWorkout) -> some View {
        HStack(spacing: Theme.Spacing.md) {
            Text("Deleted \(workout.name)")
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(2)

            Spacer(minLength: Theme.Spacing.sm)

            Button("Undo") {
                undoDeletion(workout)
            }
            .font(Theme.Typography.subheadlineStrong)
            .frame(minHeight: Theme.Layout.minimumTapTarget)

            Button {
                withAnimation(reduceMotion ? nil : .snappy) { recentlyDeletedWorkout = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(Theme.Typography.captionBold)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.leading, Theme.Spacing.lg)
        .padding(.trailing, Theme.Spacing.xs)
        .padding(.vertical, Theme.Spacing.xs)
        .background(Theme.Colors.elevated, in: Capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).strokeBorder(Theme.Colors.rule, lineWidth: 1))
        .padding(.horizontal, Theme.Layout.screenGutter)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .task(id: workout.id) {
            // Auto-dismiss the undo affordance so it doesn't linger over the list forever.
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, recentlyDeletedWorkout?.id == workout.id else { return }
            withAnimation(reduceMotion ? nil : .snappy) { recentlyDeletedWorkout = nil }
        }
    }

    private func undoDeletion(_ workout: LoggedWorkout) {
        Task { @MainActor in
            await logStore.upsert(workout)
            await dataManager.setLoggedWorkoutsOffMain(logStore.workouts)
            locallyDeletedWorkoutIDs.remove(workout.id)
            recentlyDeletedWorkout = nil
            scheduleDerivedStateRefresh(debounceNs: 0)
            Haptics.notify(.success)
        }
    }

    private func scheduleDerivedStateRefresh(debounceNs: UInt64 = 120_000_000) {
        derivedRefreshTask?.cancel()
        derivedWorkerTask?.cancel()
        derivedRefreshTask = Task { @MainActor in
            if debounceNs > 0 {
                try? await Task.sleep(nanoseconds: debounceNs)
            }
            guard !Task.isCancelled else { return }

            let snapshot = HistoryDerivedSnapshot(
                workouts: visibleWorkouts,
                searchText: searchText,
                dateWindow: selectedTimeWindow,
                selectedLocations: selectedLocations,
                selectedExercises: selectedExercises,
                selectedDurationBands: selectedDurationBands,
                gymIDByWorkout: annotationsManager.annotations.compactMapValues(\.gymProfileId),
                gymsByID: Dictionary(uniqueKeysWithValues: gymProfilesManager.gyms.map {
                    ($0.id, HistoryGymSnapshot(name: $0.name, address: $0.address))
                }),
                resolver: relationshipManager.resolverSnapshot(),
                referenceDate: Date()
            )

            let worker = Task.detached(priority: .userInitiated) {
                try? HistoryDerivedStateBuilder.build(from: snapshot)
            }
            derivedWorkerTask = worker
            guard let state = await worker.value else { return }

            guard !Task.isCancelled else { return }
            derivedWorkerTask = nil
            derivedState = state
            sanitizeSelections()
        }
    }

    private func sanitizeSelections() {
        selectedLocations = sanitizedSelection(
            selectedLocations,
            validItems: derivedState.locationOptions
        )
        selectedExercises = sanitizedSelection(
            selectedExercises,
            validItems: derivedState.exerciseOptions
        )
        if selectedOverviewMonth != nil, selectedOverviewSection == nil {
            selectedOverviewMonth = nil
        }
    }

    private func sanitizedSelection<Item: Hashable>(
        _ selection: Set<Item>?,
        validItems: [Item]
    ) -> Set<Item>? {
        guard let selection else { return nil }
        let valid = Set(validItems)
        guard !valid.isEmpty else { return nil }
        if selection.isEmpty { return [] }
        let sanitized = selection.intersection(valid)
        if sanitized.isEmpty || sanitized.count == valid.count { return nil }
        return sanitized
    }
}

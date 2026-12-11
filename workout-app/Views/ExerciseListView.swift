import SwiftUI

struct ExerciseListView: View {
    @ObservedObject var dataManager: WorkoutDataManager
    @ObservedObject private var relationshipManager = ExerciseRelationshipManager.shared
    @ObservedObject private var metadataManager = ExerciseMetadataManager.shared
    @EnvironmentObject var annotationsManager: WorkoutAnnotationsManager
    @EnvironmentObject var gymProfilesManager: GymProfilesManager
    @State private var searchText = ""
    @State private var selectedMuscle: MuscleTag?
    @State private var availableMuscles: [MuscleTag] = []
    @State private var sortOrder = SortOrder.alphabetical
    @State private var selectedExercise: ExerciseSelection?
    @State private var selectedExerciseMetric: ExerciseDirectoryMetricSelection?
    @State private var showingQuickStart = false
    @State private var quickStartExercise: String?
    @State private var cachedExercises: [(name: String, stats: ExerciseStats)] = []
    @State private var cachedFavoriteExercises: Set<String> = []
    @State private var cachedFavoriteExerciseRows: [(name: String, stats: ExerciseStats)] = []
    @State private var cachedNonFavoriteExerciseRows: [(name: String, stats: ExerciseStats)] = []
    @State private var cachedFavoriteRollupNames: Set<String> = []
    @AppStorage("favoriteExercises") private var favoriteExercisesData: String = "[]"

    init(dataManager: WorkoutDataManager, muscle: MuscleTag? = nil) {
        self.dataManager = dataManager
        _selectedMuscle = State(initialValue: muscle)
    }

    private struct ExerciseDirectoryMetricSelection: Identifiable, Hashable {
        let exerciseName: String
        let metric: ExerciseAnalysisMetric
        let focus: ExerciseMetricFocus

        var id: String {
            "\(exerciseName)|\(metric.rawValue)|\(focus.rawValue)"
        }
    }

    private static func decodeFavoriteExercises(_ encoded: String) -> Set<String> {
        guard let data = encoded.data(using: .utf8),
              let array = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Set(array)
    }

    private func toggleFavorite(_ name: String) {
        var favorites = cachedFavoriteExercises
        let rollupNames = favoriteRollupNames(for: name)
        if !favorites.isDisjoint(with: rollupNames) {
            favorites.subtract(rollupNames)
        } else {
            favorites.insert(name)
        }
        cachedFavoriteExercises = favorites
        rebuildCachedExerciseRows(exercises: cachedExercises, favorites: favorites)

        if let data = try? JSONEncoder().encode(favorites.sorted()),
           let string = String(data: data, encoding: .utf8) {
            favoriteExercisesData = string
        }
        Haptics.selection()
    }

    enum SortOrder: String, CaseIterable {
        case alphabetical = "Name"
        case volume = "Volume"
        case frequency = "Frequency"
        case recent = "Recent"
    }

    private func buildExercises() -> [(name: String, stats: ExerciseStats)] {
        let resolver = relationshipManager.resolverSnapshot()
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = dataManager.exerciseSummaries().filter { exercise in
            if let selectedMuscle, !metadataManager.resolvedTags(for: exercise.name).contains(selectedMuscle) {
                return false
            }
            return query.isEmpty ||
                exercise.name.localizedCaseInsensitiveContains(query) ||
                resolver.children(of: exercise.name).contains {
                    $0.exerciseName.localizedCaseInsensitiveContains(query)
                }
        }

        switch sortOrder {
        case .alphabetical:
            return filtered.map { ($0.name, $0.stats) }
        case .volume:
            return filtered
                .sorted { $0.stats.totalVolume > $1.stats.totalVolume }
                .map { ($0.name, $0.stats) }
        case .frequency:
            return filtered
                .sorted { $0.stats.frequency > $1.stats.frequency }
                .map { ($0.name, $0.stats) }
        case .recent:
            return filtered
                .sorted { ($0.stats.lastPerformed ?? .distantPast) > ($1.stats.lastPerformed ?? .distantPast) }
                .map { ($0.name, $0.stats) }
        }
    }

    private func isFavoriteRollup(_ name: String) -> Bool {
        cachedFavoriteRollupNames.contains(name)
    }

    private func favoriteRollupNames(for name: String) -> Set<String> {
        var names = Set([name])
        for child in relationshipManager.children(of: name) {
            names.insert(child.exerciseName)
        }
        return names
    }

    private func refreshMuscles() {
        let tags = dataManager.exerciseSummaries().flatMap { metadataManager.resolvedTags(for: $0.name) }
        availableMuscles = Set(tags).sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    private func refreshExercises(favorites: Set<String>? = nil) {
        let exercises = buildExercises()
        let favorites = favorites ?? cachedFavoriteExercises
        cachedExercises = exercises
        rebuildCachedExerciseRows(exercises: exercises, favorites: favorites)
    }

    private func refreshFavorites(from encoded: String) {
        let favorites = Self.decodeFavoriteExercises(encoded)
        cachedFavoriteExercises = favorites
        rebuildCachedExerciseRows(exercises: cachedExercises, favorites: favorites)
    }

    private func rebuildCachedExerciseRows(
        exercises: [(name: String, stats: ExerciseStats)],
        favorites: Set<String>
    ) {
        var favoriteRows: [(name: String, stats: ExerciseStats)] = []
        var otherRows: [(name: String, stats: ExerciseStats)] = []
        var favoriteRollupNames: Set<String> = []

        favoriteRows.reserveCapacity(exercises.count)
        otherRows.reserveCapacity(exercises.count)
        favoriteRollupNames.reserveCapacity(favorites.count)

        for exercise in exercises {
            let isFavorite = !favorites.isDisjoint(with: self.favoriteRollupNames(for: exercise.name))
            if isFavorite {
                favoriteRollupNames.insert(exercise.name)
            }

            if searchText.isEmpty && isFavorite {
                favoriteRows.append(exercise)
            } else {
                otherRows.append(exercise)
            }
        }

        cachedFavoriteExerciseRows = searchText.isEmpty ? favoriteRows : []
        cachedNonFavoriteExerciseRows = otherRows
        cachedFavoriteRollupNames = favoriteRollupNames
    }

    var body: some View {
        destinationContent
            .navigationDestination(item: $selectedExercise) { selection in
                ExerciseDetailView(
                    exerciseName: selection.id,
                    dataManager: dataManager,
                    annotationsManager: annotationsManager,
                    gymProfilesManager: gymProfilesManager
                )
            }
            .navigationDestination(item: $selectedExerciseMetric) { route in
                exerciseMetricDestination(route)
            }
            .sheet(isPresented: $showingQuickStart) {
                QuickStartView(exerciseName: quickStartExercise)
            }
            .onAppear {
                let favorites = Self.decodeFavoriteExercises(favoriteExercisesData)
                cachedFavoriteExercises = favorites
                refreshMuscles()
                refreshExercises(favorites: favorites)
            }
            .onChange(of: searchText) { _, _ in
                refreshExercises()
            }
            .onChange(of: sortOrder) { _, _ in
                refreshExercises()
            }
            .onChange(of: selectedMuscle) { _, _ in
                Haptics.selection()
                refreshExercises()
            }
            .onChange(of: metadataManager.muscleAssignmentOverrides) { _, _ in
                refreshMuscles()
                refreshExercises()
            }
            .onChange(of: dataManager.workouts) { _, _ in
                refreshMuscles()
                refreshExercises()
            }
            .onChange(of: relationshipManager.relationships) { _, _ in
                dataManager.refreshExerciseIdentityDerivedState()
                refreshMuscles()
                refreshExercises()
            }
            .onChange(of: favoriteExercisesData) { _, newValue in
                refreshFavorites(from: newValue)
            }
    }

    private var destinationContent: some View {
        directoryContent
            .navigationTitle("Exercises")
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("exercise-list")
    }

    private var directoryContent: some View {
        ZStack {
            AdaptiveBackground()

            VStack(spacing: Theme.Spacing.sm) {
                HStack(spacing: Theme.Spacing.sm) {
                    searchField
                    muscleMenu
                }
                .padding(.horizontal, Theme.Layout.screenGutter)
                .padding(.top, Theme.Spacing.sm)

                sortChips
                    .padding(.horizontal, Theme.Layout.screenGutter)

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        if let selectedMuscle {
                            Button {
                                self.selectedMuscle = nil
                            } label: {
                                HStack(spacing: Theme.Spacing.sm) {
                                    Circle().fill(selectedMuscle.tint).frame(width: 9, height: 9)
                                    Text(selectedMuscle.displayName)
                                        .font(Theme.Typography.headline)
                                    Text(SharedFormatters.count(cachedExercises.count, "exercise"))
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                    Spacer()
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                }
                                .frame(minHeight: Theme.Layout.minimumTapTarget)
                                .contentShape(.rect)
                            }
                            .buttonStyle(AppInteractionButtonStyle())
                            .accessibilityLabel("Clear \(selectedMuscle.displayName) filter")
                            .accessibilityValue(directorySummary)
                        } else if !cachedExercises.isEmpty {
                            Text(directorySummary)
                                .font(Theme.Typography.subheadline)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, Theme.Spacing.xs)
                                .padding(.bottom, Theme.Spacing.sm)
                        }

                        exerciseRowsContent
                    }
                    .padding(.horizontal, Theme.Layout.screenGutter)
                    .padding(.bottom, Theme.Spacing.xl)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .contentColumn()
        }
    }

    @ViewBuilder
    private var exerciseRowsContent: some View {
        if !cachedFavoriteExerciseRows.isEmpty {
            exerciseSectionLabel("Favorites", topPadding: Theme.Spacing.xs)

            ForEach(cachedFavoriteExerciseRows, id: \.name) { exercise in
                exerciseRow(exercise)
            }

            if !cachedNonFavoriteExerciseRows.isEmpty {
                exerciseSectionLabel("Other exercises", topPadding: Theme.Spacing.xl)
            }
        }

        if cachedExercises.isEmpty {
            VStack(spacing: Theme.Spacing.md) {
                let hasFilters = selectedMuscle != nil || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                EmptyStateCard(
                    title: !hasFilters
                        ? "No exercises yet" : "No matching exercises",
                    message: !hasFilters
                        ? "Log a workout and every exercise in it shows up here with its records."
                        : "Try another name or a different muscle group."
                )

                if !hasFilters {
                    AppPrimaryButton(title: "Start workout") {
                        quickStartExercise = nil
                        showingQuickStart = true
                    }
                } else {
                    AppPillButton(title: "Clear filters", systemImage: "xmark", variant: .neutral) {
                        selectedMuscle = nil
                        searchText = ""
                    }
                }
            }
            .padding(.top, Theme.Spacing.xl)
        } else {
            ForEach(cachedNonFavoriteExerciseRows, id: \.name) { exercise in
                exerciseRow(exercise)
            }
        }
    }

    private func exerciseSectionLabel(
        _ title: String,
        topPadding: CGFloat
    ) -> some View {
        Text(title)
            .font(Theme.Typography.title3)
            .foregroundStyle(Theme.Colors.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, topPadding)
            .padding(.bottom, Theme.Spacing.xs)
            .accessibilityAddTraits(.isHeader)
    }

    private func exerciseMetricDestination(
        _ route: ExerciseDirectoryMetricSelection
    ) -> some View {
        let selection = ExerciseMetricSelection(
            scope: ExerciseAnalysisScope(exerciseName: route.exerciseName),
            metric: route.metric,
            focus: route.focus
        )
        let sessions = dataManager.exerciseHistorySessions(
            for: route.exerciseName,
            includingVariants: true
        )
        return ExerciseMetricDetailView(
            selection: selection,
            sessions: sessions
        )
    }

    private var sortChips: some View {
        HStack(spacing: Theme.Spacing.sm) {
            TimeRangePillPicker(
                options: SortOrder.allCases,
                selected: $sortOrder,
                label: { $0.rawValue },
                selectionHint: "Sorts exercises this way",
                controlTitle: "Sort exercises",
                controlIcon: "arrow.up.arrow.down"
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sort exercises")
    }

    private var directorySummary: String {
        let total = SharedFormatters.count(cachedExercises.count, "exercise")
        let favorites = cachedFavoriteRollupNames.count
        guard favorites > 0 else { return total }
        return "\(total), \(favorites) favorite\(favorites == 1 ? "" : "s")"
    }

    private var muscleMenu: some View {
        Menu {
            Picker("Muscle group", selection: $selectedMuscle) {
                Text("All muscles").tag(MuscleTag?.none)
                if let selectedMuscle, !availableMuscles.contains(selectedMuscle) {
                    Text(selectedMuscle.displayName).tag(Optional(selectedMuscle))
                }
                ForEach(availableMuscles) { tag in
                    Text(tag.displayName).tag(Optional(tag))
                }
            }
        } label: {
            Image(systemName: selectedMuscle == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                .font(Theme.Iconography.title3Strong)
                .foregroundStyle(Theme.Colors.accent)
                .frame(width: 48, height: 48)
                .softCard(cornerRadius: 24)
        }
        .disabled(availableMuscles.isEmpty && selectedMuscle == nil)
        .accessibilityLabel("Filter by muscle")
        .accessibilityValue(selectedMuscle?.displayName ?? "All muscles")
        .accessibilityIdentifier("exercise-muscle-filter")
    }

    private var searchField: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(Theme.Typography.subheadlineStrong)
                .foregroundStyle(Theme.Colors.textTertiary)

            TextField("Search exercises", text: $searchText)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .font(Theme.Typography.callout)
                .foregroundStyle(Theme.Colors.textPrimary)
                .tint(Theme.Colors.accent)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    Haptics.selection()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.Colors.textTertiary)
                        .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .frame(minHeight: 48)
        .softCard(cornerRadius: 24)
    }

    private func exerciseRow(
        _ exercise: (name: String, stats: ExerciseStats)
    ) -> some View {
        HStack(spacing: 0) {
            ExerciseRowView(
                name: exercise.name,
                stats: exercise.stats,
                showsVolume: sortOrder == .volume,
                isFavorite: isFavoriteRollup(exercise.name),
                supportsSessionVolume: supportsSessionVolume(
                    exerciseName: exercise.name,
                    stats: exercise.stats
                ),
                primaryMuscle: primaryMuscle(for: exercise.name),
                onOpen: {
                    selectedExercise = ExerciseSelection(id: exercise.name)
                },
                onMetricTap: { metric, focus in
                    selectedExerciseMetric = ExerciseDirectoryMetricSelection(
                        exerciseName: exercise.name,
                        metric: metric,
                        focus: focus
                    )
                }
            )

            Menu {
                Button {
                    toggleFavorite(exercise.name)
                } label: {
                    Label(
                        isFavoriteRollup(exercise.name) ? "Remove from favorites" : "Add to favorites",
                        systemImage: isFavoriteRollup(exercise.name) ? "star.slash" : "star"
                    )
                }
                Button("Start a workout with this", systemImage: "play.fill") {
                    quickStartExercise = exercise.name
                    showingQuickStart = true
                }
                Button("Sessions", systemImage: "calendar") {
                    selectedExerciseMetric = ExerciseDirectoryMetricSelection(
                        exerciseName: exercise.name,
                        metric: .sessions,
                        focus: .overview
                    )
                }
                if supportsSessionVolume(exerciseName: exercise.name, stats: exercise.stats) {
                    Button("Volume per session", systemImage: "chart.bar") {
                        selectedExerciseMetric = ExerciseDirectoryMetricSelection(
                            exerciseName: exercise.name,
                            metric: .sessionVolume,
                            focus: .total
                        )
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(Theme.Typography.callout)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Actions for \(exercise.name)")
            .accessibilityValue(isFavoriteRollup(exercise.name) ? "Favorite" : "")
            .accessibilityHint("Start a workout, open its sessions, or change favorite status.")
        }
        .ledgerRow(verticalPadding: 0)
        .contextMenu {
            Button {
                toggleFavorite(exercise.name)
            } label: {
                Label(
                    isFavoriteRollup(exercise.name) ? "Remove from favorites" : "Add to favorites",
                    systemImage: isFavoriteRollup(exercise.name) ? "star.slash" : "star"
                )
            }
            Button("Exercise history") {
                selectedExercise = ExerciseSelection(id: exercise.name)
            }
            Button("Start a workout with this") {
                quickStartExercise = exercise.name
                showingQuickStart = true
            }
        }
    }

    private func primaryMuscle(for exerciseName: String) -> MuscleTag? {
        let assignments = metadataManager.resolvedAssignments(for: exerciseName)
        return assignments.first(where: { $0.role == .primary })?.tag ?? assignments.first?.tag
    }

    private func supportsSessionVolume(
        exerciseName: String,
        stats: ExerciseStats
    ) -> Bool {
        let isCardio = metadataManager
            .resolvedTags(for: exerciseName)
            .contains(where: { $0.builtInGroup == .cardio })
        return ExerciseDirectoryMetricPolicy.supportsSessionVolume(
            exerciseName: exerciseName,
            isCardio: isCardio,
            totalVolume: stats.totalVolume
        )
    }
}

struct ExerciseStats {
    let totalVolume: Double
    let maxWeight: Double
    let frequency: Int
    let lastPerformed: Date?
    let oneRepMax: Double
}

struct ExerciseRowView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let name: String
    let stats: ExerciseStats
    let showsVolume: Bool
    let isFavorite: Bool
    let supportsSessionVolume: Bool
    var primaryMuscle: MuscleTag?
    let onOpen: () -> Void
    let onMetricTap: (ExerciseAnalysisMetric, ExerciseMetricFocus) -> Void

    private var tint: Color {
        primaryMuscle?.tint ?? Theme.Colors.decorativeSubtle
    }

    /// One line of identity under the name: the main muscle, the best weight on
    /// record for loaded lifts, and how long since it was last trained.
    private var detailLine: String? {
        var parts: [String] = []
        if let primaryMuscle {
            parts.append(primaryMuscle.displayName)
        }
        if stats.maxWeight > 0, !ExerciseLoad.isAssistedExercise(name) {
            parts.append("best \(ExerciseLoad.formatWeight(stats.maxWeight, exerciseName: name))")
        }
        if let lastDate = stats.lastPerformed {
            parts.append(relativeDateString(for: lastDate))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.sm))
        layout {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if isFavorite {
                            Image(systemName: "star.fill")
                                .font(Theme.Iconography.small)
                                .foregroundStyle(Theme.Colors.gold)
                                .accessibilityLabel("Favorite")
                        }
                        Text(name)
                            .font(Theme.Typography.headline)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let detailLine {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            if primaryMuscle != nil {
                                Circle().fill(tint).frame(width: 8, height: 8)
                                    .accessibilityHidden(true)
                            }
                            Text(detailLine)
                                .font(Theme.Typography.caption)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: Theme.Layout.minimumTapTarget, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(PressableCardButtonStyle())
            .accessibilityHint("Opens exercise details.")
            .accessibilityIdentifier("exercise-row-\(name)")

            let volume = showsVolume && supportsSessionVolume
            Button {
                Haptics.selection()
                onMetricTap(volume ? .sessionVolume : .sessions, volume ? .total : .overview)
            } label: {
                let metricLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                    : AnyLayout(VStackLayout(alignment: .trailing, spacing: 0))
                metricLayout {
                    Text(volume ? SharedFormatters.volumeWithUnit(stats.totalVolume) : "\(stats.frequency)")
                        .font(Theme.Typography.numberSmall)
                        .foregroundStyle(Theme.Colors.accent)
                        .contentTransition(.numericText())
                    Text(volume ? "volume" : (stats.frequency == 1 ? "session" : "sessions"))
                        .font(Theme.Typography.caption2)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .frame(minWidth: Theme.Layout.minimumTapTarget, minHeight: Theme.Layout.minimumTapTarget, alignment: .trailing)
                .contentShape(.rect)
            }
            .buttonStyle(AppInteractionButtonStyle())
            .accessibilityHint("Opens \(name) \(volume ? "volume" : "session") history.")
            .accessibilityIdentifier("exercise-metric-\(name)")
        }
        .padding(.vertical, Theme.Spacing.md)
    }

    private func relativeDateString(for date: Date) -> String {
        ExerciseListFormatters.relativeDate.localizedString(for: date, relativeTo: Date())
    }
}

private enum ExerciseListFormatters {
    static let relativeDate: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()
}

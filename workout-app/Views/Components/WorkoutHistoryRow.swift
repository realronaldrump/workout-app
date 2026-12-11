import SwiftUI

nonisolated struct HistoryRowMetrics: Hashable, Sendable {
    let volume: Double
    let exerciseCount: Int
    let gymName: String?
    let gymIsDeleted: Bool
}

nonisolated struct HistoryRowModel: Identifiable, Hashable, Sendable {
    let workout: Workout
    let metrics: HistoryRowMetrics

    var id: UUID { workout.id }
}

private nonisolated struct HistoryRowMetricsInput: Hashable, Sendable {
    let workout: Workout
    let resolver: ExerciseIdentityResolver
    let gymID: UUID?
    let gymName: String?
}

/// The calendar marker shared by Today and the History timeline.
struct WorkoutDateBadge: View {
    let date: Date
    let category: PlateCategory?
    @ScaledMetric(relativeTo: .caption) private var dateWidth: CGFloat = 44

    var body: some View {
        let today = Calendar.current.isDateInToday(date)
        return VStack(spacing: 3) {
            Text(date.formatted(.dateTime.weekday(.abbreviated)))
                .font(Theme.Typography.caption2Bold)
                .foregroundStyle(today ? Theme.Colors.onAccent : Theme.Colors.textSecondary)
            Text(date.formatted(.dateTime.day()))
                .font(Theme.Typography.title3)
                .foregroundStyle(today ? Theme.Colors.onAccent : Theme.Colors.textPrimary)
            Capsule()
                .fill(category?.color ?? Theme.Colors.panelStrong)
                .frame(width: 18, height: 4)
                .overlay {
                    if category == .conditioning {
                        Capsule().strokeBorder(Theme.Colors.decorativeSubtle, lineWidth: 1)
                    }
                }
        }
        .frame(width: dateWidth)
        .padding(.vertical, 6)
        .background(today ? Theme.Colors.accent : Theme.Colors.panel,
                    in: RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct WorkoutHistoryRow: View {
    let workout: Workout
    var onDeleted: ((LoggedWorkout) -> Void)?
    let precomputedMetrics: HistoryRowMetrics?
    var showsRule = true
    var continuesTimeline = false
    @ScaledMetric(relativeTo: .caption) private var dateWidth: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @EnvironmentObject private var healthManager: HealthKitManager
    @EnvironmentObject private var annotationsManager: WorkoutAnnotationsManager
    @EnvironmentObject private var gymProfilesManager: GymProfilesManager
    @EnvironmentObject private var sessionManager: WorkoutSessionManager
    @EnvironmentObject private var dataManager: WorkoutDataManager
    @EnvironmentObject private var logStore: WorkoutLogStore
    @ObservedObject private var relationshipManager = ExerciseRelationshipManager.shared
    @AppStorage("weightIncrement") private var weightIncrement = 2.5
    @State private var showingDeleteAlert = false
    @State private var plateCategory: PlateCategory?
    @State private var fallbackMetrics: HistoryRowMetrics?
    @State private var pendingRepeatWorkout: Workout?

    init(
        workout: Workout,
        onDeleted: ((LoggedWorkout) -> Void)? = nil,
        precomputedMetrics: HistoryRowMetrics? = nil,
        showsRule: Bool = true,
        continuesTimeline: Bool = false
    ) {
        self.workout = workout
        self.onDeleted = onDeleted
        self.precomputedMetrics = precomputedMetrics
        self.showsRule = showsRule
        self.continuesTimeline = continuesTimeline
        _fallbackMetrics = State(initialValue: precomputedMetrics)
    }

    private var metrics: HistoryRowMetrics? {
        precomputedMetrics ?? fallbackMetrics
    }

    private var fallbackMetricsInput: HistoryRowMetricsInput {
        let gymID = annotationsManager.annotation(for: workout.id)?.gymProfileId
        return HistoryRowMetricsInput(
            workout: workout,
            resolver: relationshipManager.resolverSnapshot(),
            gymID: gymID,
            gymName: gymProfilesManager.gymName(for: gymID)
        )
    }

    private var isLoggedWorkout: Bool {
        dataManager.loggedWorkoutIds.contains(workout.id)
    }

    var body: some View {
        let parts = SharedFormatters.workoutTitleParts(workout.name)
        NavigationLink(destination: WorkoutDetailView(workout: workout)) {
            HStack(alignment: .top, spacing: Theme.Spacing.md) {
                if !dynamicTypeSize.isAccessibilitySize {
                    WorkoutDateBadge(date: workout.date, category: plateCategory)
                        .padding(.vertical, Theme.Spacing.md)
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    if dynamicTypeSize.isAccessibilitySize {
                        Text(workout.date.formatted(date: .complete, time: .omitted))
                            .font(Theme.Typography.subheadlineStrong)
                            .foregroundStyle(Theme.Colors.accent)
                    }
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm))
                    layout {
                        Text(parts.title)
                            .font(Theme.Typography.headline)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }

                        Text(SharedFormatters.durationMinutes(Double(workout.estimatedDurationMinutes())))
                            .font(Theme.Typography.numberSmall)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .layoutPriority(1)
                    }
                    if let place = metrics?.gymName ?? parts.place {
                        Text(place)
                            .font(Theme.Typography.subheadline)
                            .foregroundStyle(metrics?.gymIsDeleted == true ? Theme.Colors.warning : Theme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(rowSummary)
                        .font(Theme.Typography.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let healthData = healthManager.getHealthData(for: workout.id) {
                        HealthDataSummaryView(healthData: healthData)
                            .padding(.top, 2)
                    }
                }
                .ledgerRow(showsRule: showsRule)
            }
            .background(alignment: .topLeading) {
                if !dynamicTypeSize.isAccessibilitySize && precomputedMetrics != nil {
                    Rectangle()
                        .fill(Theme.Colors.rule)
                        .frame(width: 2, height: continuesTimeline ? nil : Theme.Spacing.md)
                        .frame(width: dateWidth)
                        .padding(.top, showsRule ? 0 : Theme.Spacing.md)
                }
            }
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint(accessibilityHint)
        }
        .buttonStyle(PressableCardButtonStyle())
        .accessibilityAction(named: "Repeat workout") {
            repeatThisWorkout()
        }
        .accessibilityActions {
            if isLoggedWorkout {
                Button("Delete workout") {
                    showingDeleteAlert = true
                }
            }
        }
        .contextMenu {
            Button {
                Haptics.selection()
                repeatThisWorkout()
            } label: {
                Label("Repeat", systemImage: "arrow.counterclockwise")
            }

            if isLoggedWorkout {
                Button(role: .destructive) {
                    Haptics.selection()
                    showingDeleteAlert = true
                } label: {
                    Label("Delete workout", systemImage: "trash")
                }
            }
        }
        .alert("Delete workout?", isPresented: $showingDeleteAlert) {
            Button("Delete", role: .destructive) { deleteLoggedWorkout() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(onDeleted == nil
                ? "This permanently deletes \(workout.name) from your history."
                : "This deletes \(workout.name) from your history. You can undo right after.")
        }
        .alert(
            "Replace active session?",
            isPresented: repeatReplacementAlertBinding,
            presenting: pendingRepeatWorkout
        ) { workout in
            Button("Cancel", role: .cancel) {
                pendingRepeatWorkout = nil
            }
            Button("Replace", role: .destructive) {
                pendingRepeatWorkout = nil
                replaceActiveSessionAndRepeat(workout)
            }
        } message: { _ in
            Text("This will discard your current in-progress session and repeat this workout.")
        }
        .task(id: workout.id) {
            let names = Set(workout.exercises.map(\.name))
            let assignments = ExerciseMetadataManager.shared.resolvedAssignmentMappings(for: names)
            plateCategory = PlateCategory.classify(workout, assignments: assignments)
        }
        .task(id: precomputedMetrics == nil ? fallbackMetricsInput : nil) {
            guard precomputedMetrics == nil else { return }
            let input = fallbackMetricsInput
            let summary = ExerciseAggregation.summary(
                for: input.workout,
                resolver: input.resolver
            )
            fallbackMetrics = HistoryRowMetrics(
                volume: summary.volume,
                exerciseCount: summary.exerciseCount,
                gymName: input.gymName ?? (input.gymID == nil ? nil : "Deleted gym"),
                gymIsDeleted: input.gymID != nil && input.gymName == nil
            )
        }
    }

    private var rowSummary: String {
        var values = [workout.date.formatted(date: .omitted, time: .shortened)]
        if let metrics {
            values.append(SharedFormatters.count(metrics.exerciseCount, "exercise"))
            if metrics.volume > 0 { values.append(SharedFormatters.volumeWithUnit(metrics.volume)) }
        }
        return values.joined(separator: " · ")
    }

    private var accessibilityLabel: String {
        let parts = SharedFormatters.workoutTitleParts(workout.name)
        return [
            parts.title,
            workout.date.formatted(date: .abbreviated, time: .omitted),
            metrics?.gymName ?? parts.place,
            plateCategory?.title,
            SharedFormatters.durationMinutes(Double(workout.estimatedDurationMinutes())),
            rowSummary
        ].compactMap { $0 }.joined(separator: ", ")
    }

    private var accessibilityHint: String {
        "Opens workout details. Touch and hold for repeat and more actions."
    }

    private func repeatThisWorkout() {
        let outcome = WorkoutRepeatHelper.repeatWorkout(
            workout,
            gymProfileId: annotationsManager.annotation(for: workout.id)?.gymProfileId,
            weightIncrement: weightIncrement,
            sessionManager: sessionManager,
            dataManager: dataManager
        )
        if outcome == .requiresActiveSessionReplacement {
            pendingRepeatWorkout = workout
        }
    }

    private var repeatReplacementAlertBinding: Binding<Bool> {
        Binding(
            get: { pendingRepeatWorkout != nil },
            set: { isPresented in
                if !isPresented {
                    pendingRepeatWorkout = nil
                }
            }
        )
    }

    private func replaceActiveSessionAndRepeat(_ workout: Workout) {
        Task { @MainActor in
            await WorkoutRepeatHelper.replaceActiveSessionAndRepeat(
                workout,
                gymProfileId: annotationsManager.annotation(for: workout.id)?.gymProfileId,
                weightIncrement: weightIncrement,
                sessionManager: sessionManager,
                dataManager: dataManager
            )
        }
    }

    private func deleteLoggedWorkout() {
        Task { @MainActor in
            guard let deletedWorkout = logStore.workout(id: workout.id) else { return }
            await logStore.delete(id: workout.id)
            await dataManager.setLoggedWorkoutsOffMain(logStore.workouts)
            onDeleted?(deletedWorkout)
            Haptics.notify(.success)
        }
    }
}

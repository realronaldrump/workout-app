import SwiftUI

struct FinishSessionSummary: Hashable {
    let startedAt: Date
    let exerciseCount: Int
    let completedSetCount: Int
    let strengthVolume: Double
    let cardioDistance: Double
    let cardioSeconds: Double
    let cardioCount: Double
    /// Set once the workout is saved so the summary shows a fixed duration instead of a live timer.
    var endedAt: Date?
}

struct FinishSessionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let isFinishing: Bool
    let didSave: Bool
    let summary: FinishSessionSummary
    let errorMessage: String?
    let onFinish: () -> Void
    let onDismissError: () -> Void
    let onDone: () -> Void
    var savedWorkout: LoggedWorkout?
    var gymName: String?
    /// This week's sessions, including the one just saved, for the plate moment.
    var weekPlates: [LoadedPlate] = []
    var weeklyGoal: Int = 4
    var exercises: [ActiveExercise] = []

    @State private var exportURL: URL?
    @State private var showingShareSheet = false
    @State private var exportError: String?

    @AccessibilityFocusState private var successTitleFocused: Bool

    var body: some View {
        ZStack {
            AdaptiveBackground()

            if didSave {
                successContent
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            } else {
                confirmationContent
            }
        }
        .animation(reduceMotion ? nil : Theme.Animation.spring, value: didSave)
        .onChange(of: didSave) { _, saved in
            if saved {
                successTitleFocused = true
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AppPrimaryButton(
                title: didSave ? "Done" : (isFinishing ? "Saving…" : "Finish and save"),
                systemImage: didSave ? nil : "checkmark",
                isEnabled: !isFinishing
            ) {
                if didSave { onDone() } else { onFinish() }
            }
            .contentColumn(maxWidth: 640, alignment: .center)
            .padding(.horizontal, Theme.Layout.screenGutter)
            .padding(.vertical, Theme.Spacing.sm)
            .background(.bar)
        }
        .sheet(isPresented: $showingShareSheet) {
            if let exportURL { ShareSheet(items: [exportURL]) }
        }
        .alert("Export couldn't be created", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("OK", role: .cancel) { exportError = nil }
        } message: {
            Text(exportError ?? "Your workout is saved. Try exporting again.")
        }
        .accessibilityAddTraits(.isModal)
    }

    private var successContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                VStack(spacing: Theme.Spacing.sm) {
                    PlateSculpture(progress: plateProgress)
                        .frame(width: 168, height: 168)
                        .accessibilityHidden(true)
                    Text("Workout saved")
                        .font(Theme.Typography.displayHeroCompact)
                        .foregroundStyle(.white)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($successTitleFocused)
                    if let savedWorkout {
                        Text(savedWorkout.name)
                            .font(Theme.Typography.headline)
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(weekLine)
                        .font(Theme.Typography.callout)
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityValue(weekPlates.map {
                            "\($0.date.formatted(.dateTime.weekday(.wide))), \($0.category.title)"
                        }.joined(separator: ". "))
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(Theme.Spacing.lg)
                .background(WeeklyGoalBackdrop())

                statGrid

                if savedWorkout != nil {
                    HStack(spacing: Theme.Spacing.sm) {
                        Menu {
                            Button("Spreadsheet (.csv)", systemImage: "tablecells") { exportWorkout(format: .csv) }
                            Button("Structured data (.json)", systemImage: "curlybraces") { exportWorkout(format: .json) }
                            Button("AI training log (.txt)", systemImage: "text.alignleft") { exportWorkout(format: .llm) }
                        } label: {
                            Label("Export this workout", systemImage: "square.and.arrow.up")
                                .font(Theme.Typography.headline)
                                .foregroundStyle(Theme.Colors.accent)
                                .frame(minHeight: Theme.Layout.minimumTapTarget)
                        }
                        AppHelpButton(
                            title: "Workout export",
                            message: "Exports this workout only. To back up all app data, use Settings, then Export, then Backup."
                        )
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, Theme.Layout.screenGutter)
            .padding(.vertical, Theme.Spacing.xl)
            .contentColumn(maxWidth: 640)
        }
    }

    private var plateProgress: Double {
        min(1, Double(weekPlates.count) / Double(max(weeklyGoal, 1)))
    }

    private var weekLine: String {
        let count = weekPlates.count
        let goal = max(weeklyGoal, 1)
        guard count > 0 else { return "Saved to your history." }
        if count < goal {
            return "\(count) of \(goal) workouts this week. \(goal - count) to go."
        }
        if count == goal {
            return "Weekly goal reached · \(SharedFormatters.count(count, "workout"))"
        }
        return "\(count) sessions this week, \(count - goal) past your goal."
    }

    private func exportWorkout(format: WorkoutExportFormat) {
        guard let savedWorkout else { return }
        do {
            let assignments = ExerciseMetadataManager.shared.resolvedAssignmentMappings(
                for: Set(savedWorkout.exercises.map(\.name))
            )
            exportURL = try WorkoutCSVExporter.exportLoggedWorkout(
                savedWorkout,
                to: FileManager.default.temporaryDirectory.appendingPathComponent("WorkoutShares", isDirectory: true),
                format: format,
                gymName: gymName,
                exerciseTagsByName: assignments.mapValues(MuscleContributionPolicy.exportDescription),
                exerciseMusclesByName: assignments.mapValues { $0.map {
                    WorkoutExportMuscle(name: $0.tag.displayName, role: $0.role.rawValue)
                } },
                resolver: ExerciseRelationshipManager.shared.resolverSnapshot(),
                exerciseCountLabelsByName: ExerciseMetricManager.shared.exportCountLabels(for: Set(savedWorkout.exercises.map(\.name)))
            )
            showingShareSheet = true
            Haptics.selection()
        } catch {
            exportError = "Your workout is saved. \(error.localizedDescription)"
        }
    }

    private var confirmationContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text("Finish workout?")
                            .font(Theme.Typography.displayHeroCompact)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text("Only checked-off sets are saved.")
                            .font(Theme.Typography.callout)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }

                    Spacer(minLength: Theme.Spacing.sm)

                    AppToolbarIconButton(
                        systemImage: "xmark",
                        accessibilityLabel: "Keep editing",
                        variant: .subtle
                    ) {
                        dismiss()
                    }
                    .disabled(isFinishing)
                }

                if let errorMessage {
                    HStack(alignment: .top, spacing: Theme.Spacing.sm) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .accessibilityHidden(true)

                        Text(errorMessage)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: Theme.Spacing.xs)

                        Button("Dismiss") { onDismissError() }
                            .font(Theme.Typography.captionBold)
                            .frame(minWidth: Theme.Layout.minimumTapTarget, minHeight: Theme.Layout.minimumTapTarget)
                    }
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.error)
                    .padding(Theme.Spacing.lg)
                    .tintedSection(Theme.Colors.error, cornerRadius: Theme.CornerRadius.large)
                    .accessibilityElement(children: .contain)
                }

                if isFinishing {
                    HStack(spacing: Theme.Spacing.sm) {
                        ProgressView()
                        Text("Saving your workout…")
                            .font(Theme.Typography.subheadline)
                    }
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }

                statGrid

                if !exercises.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("In this workout")
                            .font(Theme.Typography.headline)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.bottom, Theme.Spacing.sm)
                        ForEach(exercises) { exercise in
                            let logged = exercise.sets.filter(\.isCompleted).count
                            if logged > 0 {
                                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
                                    Text(exercise.name)
                                        .font(Theme.Typography.calloutStrong)
                                        .foregroundStyle(Theme.Colors.textPrimary)
                                    Spacer(minLength: 0)
                                    Text(SharedFormatters.count(logged, "set"))
                                        .font(Theme.Typography.subheadline)
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                }
                                .ledgerRow(verticalPadding: Theme.Spacing.sm)
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.Layout.screenGutter)
            .padding(.vertical, Theme.Spacing.xl)
            .contentColumn(maxWidth: 640)
        }
    }

    private var statGrid: some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: Theme.Spacing.md, alignment: .leading),
                count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
            ),
            alignment: .leading,
            spacing: Theme.Spacing.lg
        ) {
            durationTile

            statTile(title: summary.completedSetCount == 1 ? "set" : "sets", value: "\(summary.completedSetCount)")
            statTile(title: summary.exerciseCount == 1 ? "exercise" : "exercises", value: "\(summary.exerciseCount)")

            if summary.strengthVolume > 0 {
                statTile(title: "lbs lifted", value: SharedFormatters.volumeCompact(summary.strengthVolume))
            }
            if summary.cardioDistance > 0 {
                statTile(title: "distance", value: WorkoutValueFormatter.distanceText(summary.cardioDistance))
            }
            if summary.cardioSeconds > 0 {
                statTile(title: "cardio time", value: WorkoutValueFormatter.durationText(seconds: summary.cardioSeconds))
            }
            if summary.cardioCount > 0 {
                statTile(title: "count", value: WorkoutValueFormatter.numberText(summary.cardioCount, decimals: 0))
            }
        }
        .padding(Theme.Spacing.lg)
        .softCard()
    }

    @ViewBuilder
    private var durationTile: some View {
        if let endedAt = summary.endedAt {
            statTile(title: "time", value: SharedFormatters.elapsed(endedAt.timeIntervalSince(summary.startedAt)))
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.startedAt, style: .timer)
                    .font(Theme.Typography.timerSmall)
                    .monospacedDigit()
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .frame(minHeight: 34, alignment: .bottomLeading)
                Text("elapsed")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func statTile(title: String, value: String) -> some View {
        DisplayStat(value: value, label: title)
    }
}

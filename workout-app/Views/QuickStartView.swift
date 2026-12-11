import SwiftUI

struct QuickStartView: View {
    let exerciseName: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var sessionManager: WorkoutSessionManager
    @EnvironmentObject private var dataManager: WorkoutDataManager
    @EnvironmentObject private var gymProfilesManager: GymProfilesManager
    @AppStorage("weightIncrement") private var weightIncrement = 2.5

    @State private var workoutName: String
    @State private var selectedGymId: UUID?
    @State private var showingGymPicker = false
    @State private var showingReplaceAlert = false
    @State private var selectedWorkout: Workout?
    @State private var isStartingSession = false
    @FocusState private var isNameFocused: Bool

    init(exerciseName: String?) {
        self.exerciseName = exerciseName
        _workoutName = State(initialValue: Self.defaultWorkoutName(for: exerciseName))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    if let active = sessionManager.activeSession {
                        activeSessionSection(active)
                    } else {
                        customizationSection
                        if exerciseName == nil {
                            let options = recentWorkouts
                            if !options.isEmpty { repeatSection(options) }
                        }
                    }
                }
                .padding(.horizontal, Theme.Layout.screenGutter)
                .padding(.top, Theme.Spacing.sm)
                .padding(.bottom, Theme.Spacing.xl)
                .contentColumn(maxWidth: 640)
            }
            .background(AdaptiveBackground())
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(sessionManager.activeSession == nil ? "New workout" : "Workout in progress")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .cancellationAction) {
                    AppToolbarButton(title: "Close", systemImage: "xmark", variant: .subtle) {
                        dismiss()
                    }
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isNameFocused = false }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: Theme.Spacing.sm) {
                    AppPrimaryButton(
                        title: sessionManager.activeSession == nil ? "Start workout" : "Resume workout",
                        systemImage: "play.fill",
                        isEnabled: !isStartingSession && !sessionManager.isFinishing
                    ) {
                        if sessionManager.activeSession == nil {
                            startNewSession()
                        } else {
                            resumeCurrentSession()
                        }
                    }
                    .accessibilityIdentifier("quick-start-confirm")

                    if sessionManager.activeSession != nil {
                        Button {
                            showingReplaceAlert = true
                        } label: {
                            Text("Start a new workout instead")
                                .font(Theme.Typography.headline)
                                .foregroundStyle(Theme.Colors.error)
                                .frame(maxWidth: .infinity, minHeight: Theme.Layout.minimumTapTarget)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .contentColumn(maxWidth: 640, alignment: .center)
                .padding(.horizontal, Theme.Layout.screenGutter)
                .padding(.top, Theme.Spacing.sm)
                .padding(.bottom, Theme.Spacing.xs)
                .background(.bar)
            }
        }
        .disabled(isStartingSession || sessionManager.isFinishing)
        .interactiveDismissDisabled(isStartingSession)
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.Colors.ground)
        .onAppear {
            if selectedGymId == nil {
                selectedGymId = gymProfilesManager.lastUsedGymProfileId
            }
        }
        .sheet(isPresented: $showingGymPicker) {
            gymPicker
        }
        .alert("Replace active session?", isPresented: $showingReplaceAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Replace", role: .destructive) {
                startNewSession()
            }
        } message: {
            Text("This permanently discards your current in-progress session and starts \(resolvedWorkoutName).")
        }
    }

    private func activeSessionSection(_ active: ActiveWorkoutSession) -> some View {
        let exerciseCount = active.exercises.count
        let setCount = active.exercises.reduce(0) { $0 + $1.sets.filter(\.isCompleted).count }

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.sm) {
                LivePulseDot(color: Theme.Colors.success, size: 6)
                    .frame(width: 12, height: 12)
                Text("In progress")
                    .font(Theme.Typography.subheadlineStrong)
                    .foregroundStyle(Theme.Colors.success)
            }

            Text(active.name)
                .font(Theme.Typography.displayHero)
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(active.startedAt, style: .timer)
                    .font(Theme.Typography.timer)
                    .monospacedDigit()
                    .foregroundStyle(Theme.Colors.accent)
                    .accessibilityLabel("Elapsed time")
                Text("\(SharedFormatters.count(exerciseCount, "exercise")) · \(SharedFormatters.count(setCount, "set")) logged")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.lg)
        .softCard()
    }

    private var recentWorkouts: [Workout] {
        var seen = Set<String>()
        var recent: [Workout] = []
        // WorkoutDataManager merges both sources newest first.
        for workout in dataManager.workouts where !workout.exercises.isEmpty {
            let key = workout.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard seen.insert(key).inserted else { continue }
            recent.append(workout)
            if recent.count == 4 { break }
        }
        return recent
    }

    private func repeatSection(_ workouts: [Workout]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            SectionHeading(
                title: "Starting point",
                help: "Repeating copies the exercises and sets. Mark each set complete as you finish it."
            )

            VStack(spacing: 0) {
                startOption(
                    title: "Blank workout",
                    detail: "Add exercises as you go",
                    isSelected: selectedWorkout == nil,
                    workout: nil
                ) {
                    selectedWorkout = nil
                    workoutName = Self.defaultWorkoutName(for: exerciseName)
                }

                ForEach(workouts) { workout in
                    startOption(
                        title: workout.name,
                        detail: "\(SharedFormatters.count(workout.exercises.count, "exercise")), "
                            + "\(SharedFormatters.count(workout.totalSets, "set")), "
                            + workout.date.formatted(date: .abbreviated, time: .omitted),
                        isSelected: selectedWorkout?.id == workout.id,
                        workout: workout
                    ) {
                        selectedWorkout = workout
                        workoutName = workout.name
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.md)
            .softCard()
        }
    }

    private func startOption(
        title: String,
        detail: String,
        isSelected: Bool,
        workout: Workout?,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            isNameFocused = false
            guard !isSelected else { return }
            withAnimation(reduceMotion ? nil : Theme.Animation.quick) { action() }
            Haptics.selection()
        } label: {
            HStack(spacing: Theme.Spacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if isSelected, let workout {
                        Text(workout.exercises.map(\.name).joined(separator: " · "))
                            .font(Theme.Typography.footnote)
                            .foregroundStyle(Theme.Colors.accent)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, Theme.Spacing.xs)
                            .transition(.opacity)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: Theme.Spacing.sm)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(Theme.Iconography.title2Strong)
                    .foregroundStyle(isSelected ? Theme.Colors.accent : Theme.Colors.decorativeSubtle)
                    .accessibilityHidden(true)
            }
            .ledgerRow(showsRule: workout != nil)
        }
        .buttonStyle(PressableCardButtonStyle())
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var customizationSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Workout name")
                .font(Theme.Typography.captionStrong)
                .foregroundStyle(Theme.Colors.textSecondary)

            HStack(spacing: Theme.Spacing.sm) {
                TextField(Self.defaultWorkoutName(for: exerciseName), text: $workoutName)
                    .font(Theme.Typography.sectionHeader)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .minimumScaleFactor(0.65)
                    .textInputAutocapitalization(.words)
                    .focused($isNameFocused)
                    .submitLabel(.done)
                    .onSubmit { isNameFocused = false }
                    .accessibilityLabel("Workout name")
                Button {
                    if isNameFocused { workoutName = "" }
                    isNameFocused = true
                } label: {
                    Image(systemName: isNameFocused ? "xmark.circle.fill" : "pencil")
                        .font(Theme.Iconography.title3)
                        .foregroundStyle(Theme.Colors.accent)
                        .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(AppInteractionButtonStyle())
                .accessibilityLabel(isNameFocused ? "Clear workout name" : "Edit workout name")
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(isNameFocused ? Theme.Colors.accent : Theme.Colors.rule)
                    .frame(height: isNameFocused ? 2 : 1)
            }

            Button {
                isNameFocused = false
                showingGymPicker = true
                Haptics.selection()
            } label: {
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(Theme.Colors.accent)
                        .accessibilityHidden(true)
                    Text(selectedGymId == nil ? "Choose a gym" : selectedGymLabel)
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(Theme.Iconography.mediumStrong)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityHidden(true)
                        .frame(width: Theme.Layout.minimumTapTarget)
                }
                .frame(minHeight: Theme.Layout.minimumTapTarget)
                .contentShape(.rect)
            }
            .buttonStyle(PressableCardButtonStyle())
            .accessibilityHint("Opens gym selection")

            if let exerciseName, !exerciseName.isEmpty {
                Label("First exercise · \(exerciseName)", systemImage: "dumbbell")
                    .font(Theme.Typography.callout)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Theme.Spacing.lg)
        .softCard()
    }

    private var gymPicker: some View {
        GymSelectionSheet(
            title: "Choose gym",
            gyms: gymProfilesManager.sortedGyms,
            selected: selectedGymId.map { GymSelection.gym($0) } ?? .unassigned,
            showAllGyms: false,
            showUnassigned: true,
            lastUsedGymId: gymProfilesManager.lastUsedGymProfileId,
            showLastUsed: gymProfilesManager.lastUsedGymProfileId != nil,
            showAddNew: false,
            onSelect: { selection in
                switch selection {
                case .unassigned, .allGyms:
                    selectedGymId = nil
                case .gym(let id):
                    selectedGymId = id
                }
            },
            onAddNew: nil
        )
    }

    private var resolvedWorkoutName: String {
        let trimmed = workoutName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Self.defaultWorkoutName(for: exerciseName) : trimmed
    }

    private var selectedGymLabel: String {
        guard let selectedGymId,
              let name = gymProfilesManager.gymName(for: selectedGymId) else {
            return "None"
        }
        return name
    }

    private func resumeCurrentSession() {
        sessionManager.isPresentingSessionUI = true
        Haptics.selection()
        dismiss()
    }

    private func startNewSession() {
        guard !isStartingSession, !sessionManager.isFinishing else { return }
        isStartingSession = true
        isNameFocused = false
        Task { @MainActor in
            defer { isStartingSession = false }
            if sessionManager.activeSession != nil {
                guard await sessionManager.discardDraft() else { return }
            }
            if let selectedWorkout {
                WorkoutRepeatHelper.repeatWorkout(
                    selectedWorkout,
                    gymProfileId: selectedGymId,
                    weightIncrement: weightIncrement,
                    sessionManager: sessionManager,
                    dataManager: dataManager
                )
                sessionManager.updateSessionName(resolvedWorkoutName)
            } else {
                let lastSet = exerciseName.flatMap { name in
                    dataManager.getExerciseHistory(for: name).max(by: { $0.date < $1.date })?
                        .sets.min { $0.setOrder < $1.setOrder }
                }
                sessionManager.startSession(
                    name: resolvedWorkoutName,
                    gymProfileId: selectedGymId,
                    preselectedExercise: exerciseName,
                    initialSetPrefill: lastSet.map {
                        SetPrefill(weight: $0.weight, reps: $0.reps > 0 ? $0.reps : nil,
                                   distance: $0.distance > 0 ? $0.distance : nil,
                                   seconds: $0.seconds > 0 ? $0.seconds : nil)
                    }
                )
            }
            sessionManager.saveImmediately()
            sessionManager.isPresentingSessionUI = true
            Haptics.notify(.success)
            dismiss()
        }
    }

    private static func defaultWorkoutName(for exerciseName: String?) -> String {
        if let exerciseName {
            let trimmed = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }

        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return "Morning Workout"
        case 12..<17: return "Afternoon Workout"
        case 17..<22: return "Evening Workout"
        default: return "Workout"
        }
    }
}

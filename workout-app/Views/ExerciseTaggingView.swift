import Combine
import SwiftUI

struct ExerciseTaggingView: View {
    private struct ExerciseTaggingItem: Identifiable {
        let exerciseName: String
        let assignments: [ExerciseMuscleAssignment]
        let isCustomized: Bool

        var id: String { exerciseName }
        var isUntagged: Bool { assignments.isEmpty }
    }

    @ObservedObject var dataManager: WorkoutDataManager
    @ObservedObject private var metadataManager = ExerciseMetadataManager.shared
    @State private var searchText = ""
    @State private var cachedExerciseItems: [ExerciseTaggingItem] = []
    @State private var untaggedFilteredExercises: [ExerciseTaggingItem] = []
    @State private var taggedFilteredExercises: [ExerciseTaggingItem] = []

    var body: some View {
        ZStack {
            AdaptiveBackground()
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                        StatsPageHeader(
                            eyebrow: "Training",
                            title: "Muscle roles",
                            subtitle: "Primary muscles count for one set and secondary muscles for half.",
                            help: "Assign primary and secondary muscles to each exercise. These roles are used in muscle charts and exports."
                        )

                        if cachedExerciseItems.isEmpty {
                            EmptyStateCard(
                                title: "No exercises yet",
                                message: "Log or import a workout to add exercises.",
                                icon: "tray",
                                tint: Theme.Colors.textTertiary
                            )
                        } else if untaggedFilteredExercises.isEmpty && taggedFilteredExercises.isEmpty {
                            EmptyStateCard(
                                title: "No matches",
                                message: "Try a different search.",
                                icon: "magnifyingglass",
                                tint: Theme.Colors.accent
                            )
                        } else {
                            if searchText.isEmpty {
                                let taggedCount = taggedFilteredExercises.count
                                let total = cachedExerciseItems.count
                                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                                    Text("\(taggedCount) of \(total) exercises tagged")
                                        .font(Theme.Typography.headline)
                                        .foregroundStyle(Theme.Colors.textPrimary)
                                    ProgressView(value: Double(taggedCount), total: Double(total))
                                        .tint(Theme.Colors.accent)
                                }
                                .padding(Theme.Spacing.md)
                                .softCard()
                                .accessibilityElement(children: .combine)
                            }
                            LazyVStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                                if !untaggedFilteredExercises.isEmpty {
                                    exerciseSection(title: "Untagged", exercises: untaggedFilteredExercises)
                                }

                                if !taggedFilteredExercises.isEmpty {
                                    exerciseSection(title: "Tagged", exercises: taggedFilteredExercises)
                                }
                            }
                        }
                    }
                }
                .padding(Theme.Layout.screenGutter)
                .contentColumn()
            }
        }
        .collapsingTitle("Muscle roles")
        .searchable(text: $searchText, prompt: "Search exercises")
        .onAppear(perform: rebuildExerciseCache)
        .task(id: searchText) {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            applySearchFilter()
        }
        .onReceive(
            dataManager.$workouts
                .dropFirst()
                .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
        ) { _ in
            rebuildExerciseCache()
        }
        .onReceive(
            metadataManager.objectWillChange
                .debounce(for: .milliseconds(100), scheduler: RunLoop.main)
        ) { _ in
            Task { @MainActor in
                await Task.yield()
                rebuildExerciseCache()
            }
        }
    }

    private func exerciseSection(title: String, exercises: [ExerciseTaggingItem]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(title: title) {
                Text(exercises.count.formatted())
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            LazyVStack(spacing: 0) {
                ForEach(exercises) { item in
                    NavigationLink(destination: ExerciseTagEditorView(exerciseName: item.exerciseName)) {
                        ExerciseTaggingRow(
                            exerciseName: item.exerciseName,
                            assignments: item.assignments,
                            isCustomized: item.isCustomized
                        )
                    }
                    .buttonStyle(PressableCardButtonStyle())
                }
            }
        }
    }

    private func rebuildExerciseCache() {
        let names = Set(dataManager.workouts.flatMap { workout in
            workout.exercises.map(\.name)
        }).sorted()

        cachedExerciseItems = names.map { exercise in
            ExerciseTaggingItem(
                exerciseName: exercise,
                assignments: metadataManager.resolvedAssignments(for: exercise),
                isCustomized: metadataManager.isOverridden(for: exercise)
            )
        }
        applySearchFilter()
    }

    private func applySearchFilter() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = query.isEmpty
            ? cachedExerciseItems
            : cachedExerciseItems.filter { $0.exerciseName.localizedCaseInsensitiveContains(query) }
        untaggedFilteredExercises = filtered.filter(\.isUntagged)
        taggedFilteredExercises = filtered.filter { !$0.isUntagged }
    }
}

private struct ExerciseTaggingRow: View {
    let exerciseName: String
    let assignments: [ExerciseMuscleAssignment]
    let isCustomized: Bool

    private var iconTint: Color {
        if let primary = assignments.first(where: { $0.role == .primary }) { return primary.tag.tint }
        return Theme.Colors.textTertiary
    }

    private var roleSummary: String {
        let primary = assignments.filter { $0.role == .primary }.map(\.tag.displayName)
        let secondary = assignments.filter { $0.role == .secondary }.map(\.tag.displayName)
        guard !secondary.isEmpty else { return primary.joined(separator: ", ") }
        return primary.joined(separator: ", ") + " · Secondary " + secondary.joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Image(systemName: assignments.isEmpty ? "tag.slash.fill" : "tag.fill")
                .foregroundStyle(iconTint)
                .frame(width: 36, height: 36)
                .background(iconTint.opacity(0.1), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
                    Text(exerciseName)
                        .font(Theme.Typography.headline)
                        .foregroundColor(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    if isCustomized {
                        TagLabel(text: "Custom", tint: Theme.Colors.textPrimary)
                    }
                }

                Text(assignments.isEmpty ? "Untagged" : roleSummary)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(assignments.isEmpty ? Theme.Colors.textTertiary : Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textTertiary)
        }
        .ledgerRow()
    }
}

import SwiftUI

/// A common scale lets short and long bars be compared directly. Each bar opens
/// its contributing lifts in place, even near the top of a long list.
struct MuscleHeatmapView: View {
    @ObservedObject var dataManager: WorkoutDataManager
    let dateRange: DateInterval
    @ObservedObject private var metadata = ExerciseMetadataManager.shared
    @ObservedObject private var relationships = ExerciseRelationshipManager.shared
    @EnvironmentObject private var annotations: WorkoutAnnotationsManager
    @EnvironmentObject private var gyms: GymProfilesManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedMuscle: MuscleTag?
    @State private var selectedExercise: ExerciseSelection?
    @State private var rows: [MuscleWork] = []
    @State private var order = Order.sets

    private enum Order: String, CaseIterable {
        case sets = "Most sets"
        case name = "Name"
    }

    private struct MuscleWork: Identifiable {
        let tag: MuscleTag
        var byExercise: [String: Double] = [:]
        var latest: Date?
        var id: String { tag.id }
        var sets: Double { byExercise.values.reduce(0, +) }
    }

    private var sortedRows: [MuscleWork] {
        rows.sorted {
            if order == .sets, $0.sets != $1.sets { return $0.sets > $1.sets }
            return $0.tag.displayName.localizedCaseInsensitiveCompare($1.tag.displayName) == .orderedAscending
        }
    }

    var body: some View {
        let peak = rows.map(\.sets).max() ?? 0
        let activeCount = rows.filter { $0.sets > 0 }.count
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(
                title: "Muscle sets",
                subtitle: "\(activeCount) of \(rows.count) groups trained",
                help: "A primary set counts as one and a secondary set counts as half. Each bar is scaled to the most trained group."
            )
            TimeRangePillPicker(
                options: Order.allCases, selected: $order, label: { $0.rawValue },
                selectionHint: "Sorts muscle groups", controlTitle: "Sort muscles", controlIcon: "arrow.up.arrow.down"
            )

            if peak == 0 {
                Text("No tagged sets in this period.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            VStack(spacing: 0) {
                ForEach(Array(sortedRows.enumerated()), id: \.element.id) { index, row in
                    muscleRow(row, peak: peak, showsRule: index > 0)
                }
            }
            .padding(.horizontal, Theme.Spacing.md)
            .softCard()
        }
        .onAppear(perform: loadRows)
        .onChange(of: dataManager.datasetRevision) { _, _ in loadRows() }
        .onChange(of: dateRange) { _, _ in loadRows() }
        .onChange(of: metadata.muscleAssignmentOverrides) { _, _ in loadRows() }
        .onChange(of: relationships.relationships) { _, _ in loadRows() }
        .navigationDestination(item: $selectedExercise) { exercise in
            ExerciseDetailView(
                exerciseName: exercise.id, dataManager: dataManager,
                annotationsManager: annotations, gymProfilesManager: gyms
            )
        }
    }

    private func muscleRow(_ row: MuscleWork, peak: Double, showsRule: Bool) -> some View {
        let selected = selectedMuscle == row.tag
        let count = MuscleContributionPolicy.formattedEffectiveSets(row.sets)
        return VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Button {
                Haptics.selection()
                withAnimation(reduceMotion ? nil : Theme.Animation.quick) {
                    selectedMuscle = selected ? nil : row.tag
                }
            } label: {
                VStack(spacing: Theme.Spacing.sm) {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
                        Text(row.tag.displayName)
                            .font(Theme.Typography.headline)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Text(count)
                            .font(Theme.Typography.numberSmall)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Image(systemName: "chevron.down")
                            .font(Theme.Iconography.small)
                            .rotationEffect(.degrees(selected ? 180 : 0))
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(row.sets > 0 ? Theme.Colors.textPrimary : Theme.Colors.textMuted)
                    GeometryReader { proxy in
                        Capsule().fill(Theme.Colors.panelStrong)
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(row.tag.tint.gradient)
                                    .frame(width: peak > 0 ? proxy.size.width * row.sets / peak : 0)
                            }
                    }
                    .frame(height: 7)
                }
                .frame(minHeight: Theme.Layout.minimumTapTarget)
                .contentShape(.rect)
            }
            .buttonStyle(AppInteractionButtonStyle())
            .accessibilityLabel(row.tag.displayName)
            .accessibilityValue("\(count) effective sets, \(selected ? "expanded" : "collapsed")")
            .accessibilityHint("Shows which exercises contributed.")

            if selected {
                exerciseBreakdown(row)
            }
        }
        .ledgerRow(showsRule: showsRule)
    }

    @ViewBuilder
    private func exerciseBreakdown(_ row: MuscleWork) -> some View {
        let names = row.byExercise.keys.sorted { first, second in
            let firstSets = row.byExercise[first, default: 0]
            let secondSets = row.byExercise[second, default: 0]
            return firstSets == secondSets ? first < second : firstSets > secondSets
        }
        if let latest = row.latest {
            Text("\(SharedFormatters.count(names.count, "exercise")) · Last trained \(latest.formatted(date: .abbreviated, time: .omitted))")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        if names.isEmpty {
            NavigationLink {
                ExerciseListView(dataManager: dataManager, muscle: row.tag)
            } label: {
                TextLinkLabel(title: "Browse exercise history")
            }
        } else {
            VStack(spacing: 0) {
                ForEach(names, id: \.self) { name in
                    Button {
                        selectedExercise = ExerciseSelection(id: name)
                    } label: {
                        HStack(spacing: Theme.Spacing.sm) {
                            Text(name)
                                .font(Theme.Typography.subheadlineStrong)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: Theme.Spacing.xs)
                            Text(MuscleContributionPolicy.formattedEffectiveSets(row.byExercise[name, default: 0]))
                                .font(Theme.Typography.subheadlineBold)
                                .monospacedDigit()
                            Image(systemName: "chevron.right")
                                .font(Theme.Iconography.small)
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(Theme.Colors.accent)
                        .frame(minHeight: Theme.Layout.minimumTapTarget)
                        .contentShape(.rect)
                    }
                    .buttonStyle(AppInteractionButtonStyle())
                    .accessibilityHint("Opens exercise history.")
                }
            }
            .padding(.horizontal, Theme.Spacing.sm)
            .softCard(cornerRadius: Theme.CornerRadius.medium, elevation: 0)
        }
    }

    private func loadRows() {
        let resolver = relationships.resolverSnapshot()
        var work = Dictionary(uniqueKeysWithValues: MuscleGroup.allCases.map {
            let tag = MuscleTag.builtIn($0)
            return (tag, MuscleWork(tag: tag))
        })
        for workout in dataManager.workouts where dateRange.contains(workout.date) {
            for exercise in ExerciseAggregation.aggregateExercises(in: workout, resolver: resolver) {
                for assignment in metadata.resolvedAssignments(for: exercise.name) {
                    let tag = assignment.tag
                    var row = work[tag] ?? MuscleWork(tag: tag)
                    row.byExercise[exercise.name, default: 0] += MuscleContributionPolicy.effectiveSets(
                        setCount: exercise.sets.count, assignment: assignment
                    )
                    row.latest = max(row.latest ?? workout.date, workout.date)
                    work[tag] = row
                }
            }
        }
        rows = Array(work.values)
    }
}

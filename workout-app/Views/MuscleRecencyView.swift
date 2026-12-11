import Combine
import SwiftUI

struct MuscleRecencyView: View {
    @ObservedObject var dataManager: WorkoutDataManager
    @ObservedObject private var relationshipManager = ExerciseRelationshipManager.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var metadata = ExerciseMetadataManager.shared
    @State private var recencyRows: [MuscleGroupRecency] = []

    private func refreshRecencyRows() {
        let workouts = dataManager.workouts
        let exerciseNames = Set(workouts.flatMap { $0.exercises.map(\.name) })
        let resolver = relationshipManager.resolverSnapshot()
        let assignmentMappings = ExerciseMetadataManager.shared.resolvedAssignmentMappings(
            for: exerciseNames,
            resolver: resolver
        )

        recencyRows = MuscleRecencySuggestionEngine.allGroupRecency(
            workouts: workouts,
            muscleAssignmentsByExerciseName: assignmentMappings,
            resolver: resolver
        )
    }

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    StatsPageHeader(
                        eyebrow: "Recency",
                        title: "Muscles",
                        subtitle: "Select a muscle to see its exercises.",
                        systemImage: "clock.arrow.circlepath",
                        help: "A muscle counts as trained after one effective set: a primary set counts as one, a secondary set as half."
                    )

                    ForEach(RecencyBucket.allCases, id: \.self) { bucket in
                        let rows = recencyRows.filter { RecencyBucket(daysSince: $0.daysSince) == bucket }
                        if !rows.isEmpty {
                            VStack(alignment: .leading, spacing: 0) {
                                LoadedListHeader(title: bucket.title, detail: SharedFormatters.count(rows.count, "group"))

                                VStack(spacing: 0) {
                                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                                        NavigationLink {
                                            ExerciseListView(dataManager: dataManager, muscle: .builtIn(row.group))
                                        } label: {
                                            recencyRow(row, showsRule: index > 0)
                                        }
                                        .buttonStyle(PressableCardButtonStyle())
                                        .accessibilityHint("Shows exercises for \(row.group.displayName).")
                                    }
                                }
                                .padding(.horizontal, Theme.Spacing.md)
                                .softCard()
                            }
                        }
                    }
                }
                .padding(.vertical, Theme.Spacing.xl)
                .padding(.horizontal, Theme.Spacing.lg)
                .contentColumn()
            }
        }
        .collapsingTitle("Muscles")
        .onAppear(perform: refreshRecencyRows)
        .onChange(of: metadata.muscleAssignmentOverrides) { _, _ in refreshRecencyRows() }
        .onReceive(
            dataManager.$workouts
                .dropFirst()
                .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
        ) { _ in
            refreshRecencyRows()
        }
        .onReceive(
            relationshipManager.$relationships
                .dropFirst()
                .debounce(for: .milliseconds(100), scheduler: RunLoop.main)
        ) { _ in
            refreshRecencyRows()
        }
    }

    private func recencyRow(_ row: MuscleGroupRecency, showsRule: Bool) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))

        return HStack(alignment: .center, spacing: Theme.Spacing.md) {
            Circle()
                .fill(row.group.color.gradient)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                layout {
                    Text(row.group.displayName)
                        .font(Theme.Typography.headline)
                        .foregroundColor(Theme.Colors.textPrimary)

                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Theme.Spacing.sm) }

                    Text(row.daysSince.map { $0 == 0 ? "Today" : "\($0)d" } ?? "Never")
                        .font(Theme.Typography.numberSmall)
                        .foregroundStyle(row.lastTrained == nil ? Theme.Colors.textTertiary : Theme.Colors.textPrimary)
                }

                layout {
                    Text(row.lastExercise?.name ?? "No tagged workouts yet")
                        .font(Theme.Typography.caption)
                        .foregroundColor(row.lastExercise == nil ? Theme.Colors.textTertiary : Theme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)

                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Theme.Spacing.sm) }

                    if row.lastTrained != nil {
                        Text(lastWorkedDateLabel(for: row))
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.textTertiary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(Theme.Iconography.small)
                .foregroundStyle(Theme.Colors.textSecondary)
                .accessibilityHidden(true)
        }
        .ledgerRow(showsRule: showsRule)
        .accessibilityElement(children: .combine)
        .accessibilityLabel([row.group.displayName, lastWorkedLabel(for: row), row.lastExercise?.name].compactMap { $0 }.joined(separator: ", "))
    }

    private func lastWorkedLabel(for row: MuscleGroupRecency) -> String {
        guard let daysSince = row.daysSince else { return "Never worked" }
        return "Last worked \(daysSince)d ago"
    }

    private func lastWorkedDateLabel(for row: MuscleGroupRecency) -> String {
        guard let lastTrained = row.lastTrained else { return "No date available" }
        return lastTrained.formatted(date: .abbreviated, time: .omitted)
    }
}

/// Groups muscles by how long they have been resting.
private enum RecencyBucket: CaseIterable {
    case fresh
    case dueSoon
    case overdue
    case never

    init(daysSince: Int?) {
        guard let daysSince else {
            self = .never
            return
        }
        switch daysSince {
        case ...3: self = .fresh
        case 4...7: self = .dueSoon
        default: self = .overdue
        }
    }

    var title: String {
        switch self {
        case .fresh: return "0 to 3 days ago"
        case .dueSoon: return "4 to 7 days ago"
        case .overdue: return "8+ days ago"
        case .never: return "Not trained yet"
        }
    }
}

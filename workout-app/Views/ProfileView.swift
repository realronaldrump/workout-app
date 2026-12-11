import SwiftUI

struct ProfileView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject var dataManager: WorkoutDataManager
    @ObservedObject var iCloudManager: iCloudDocumentManager
    @Binding var selectedTab: AppTab

    @State private var showingWorkoutHistory = false
    @State private var showingExerciseList = false
    @State private var lifetimeVolume: Double = 0
    @FocusState private var editingName: Bool

    @AppStorage("profileName") private var profileName = ""

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    headerSection
                    preferencesSection
                }
                .padding(.horizontal, Theme.Layout.screenGutter)
                .padding(.top, Theme.Spacing.sm)
                .padding(.bottom, Theme.Spacing.xxl)
                .contentColumn()
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("More")
        .navigationBarTitleDisplayMode(.large)
        .analyticsScreen("Profile")
        .task(id: dataManager.datasetRevision) {
            await refreshLifetimeVolume()
        }
        .navigationDestination(isPresented: $showingWorkoutHistory) {
            WorkoutHistoryView(workouts: dataManager.workouts, showsBackButton: true)
        }
        .navigationDestination(isPresented: $showingExerciseList) {
            ExerciseListView(dataManager: dataManager)
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.md) {
                if !dynamicTypeSize.isAccessibilitySize {
                    monogram
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    TextField("Add your name", text: $profileName)
                        .font(Theme.Typography.cardHeader)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .focused($editingName)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .onSubmit { editingName = false }
                        .accessibilityLabel("Name")
                        .accessibilityHint("Saved automatically as you type")

                    Text(memberBadge)
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    editingName.toggle()
                } label: {
                    Image(systemName: editingName ? "checkmark" : "pencil")
                        .font(Theme.Iconography.title3Strong)
                        .foregroundStyle(Theme.Colors.accent)
                        .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(AppInteractionButtonStyle())
                .accessibilityLabel(editingName ? "Done editing name" : "Edit name")
            }
            Divider()

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.md))
                : AnyLayout(StatColumns())
            layout {
                profileStats
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard(elevation: 2)
    }

    private var monogram: some View {
        let words = profileName.split(whereSeparator: \.isWhitespace)
        let initials = words.prefix(2).compactMap(\.first).map { String($0).uppercased() }.joined()
        return Circle()
            .fill(Theme.accentGradient)
            .frame(width: 60, height: 60)
            .overlay {
                Circle().strokeBorder(Theme.Colors.onAccent.opacity(0.35), lineWidth: 1.5)
                    .padding(4)
                if initials.isEmpty {
                    Image(systemName: "person.fill")
                        .font(Theme.Iconography.title2)
                } else {
                    Text(initials)
                        .font(Theme.Typography.avatarMonogram)
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .padding(8)
                }
            }
            .foregroundStyle(Theme.Colors.onAccent)
            .accessibilityHidden(true)
    }

    private var memberBadge: String {
        guard let firstDate = dataManager.workouts.last?.date else { return "No workouts logged yet." }
        return "Training since \(firstDate.formatted(.dateTime.month(.wide).year()))."
    }

    @ViewBuilder
    private var profileStats: some View {
        heroStat(title: dataManager.workouts.count == 1 ? "workout" : "workouts", value: "\(dataManager.workouts.count)") {
            showingWorkoutHistory = true
        }
        .accessibilityLabel(SharedFormatters.count(dataManager.workouts.count, "workout"))
        .accessibilityHint("Opens workout history")

        heroStat(title: uniqueExercisesCount == 1 ? "exercise" : "exercises", value: "\(uniqueExercisesCount)") {
            showingExerciseList = true
        }
        .accessibilityLabel(SharedFormatters.count(uniqueExercisesCount, "exercise"))
        .accessibilityHint("Opens exercise list")

        heroStat(title: "lbs lifted", value: SharedFormatters.volumeCompact(lifetimeVolume)) {
            showingWorkoutHistory = true
        }
        .accessibilityLabel("\(SharedFormatters.volumeWithUnit(lifetimeVolume)) lifted")
        .accessibilityHint("Opens workout history")
    }

    private func heroStat(title: String, value: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            DisplayStat(value: value, label: title, tint: Theme.Colors.accent)
                .frame(maxWidth: .infinity, minHeight: Theme.Layout.minimumTapTarget, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(PressableCardButtonStyle())
    }

    private var preferencesSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            SectionHeading(title: "Tools & settings")

            VStack(spacing: 0) {
                NavigationLink(destination: ExportWorkoutsView(dataManager: dataManager, iCloudManager: iCloudManager)) {
                    toolRow("Export training log", detail: "AI log, spreadsheet, report or backup", icon: "square.and.arrow.up", first: true)
                }
                .accessibilityIdentifier("profile-export")

                NavigationLink(destination: SettingsView(
                    dataManager: dataManager,
                    iCloudManager: iCloudManager,
                    selectedTab: $selectedTab
                )) {
                    toolRow("Settings", detail: "Training, Apple Health, data and appearance", icon: "slider.horizontal.3")
                }

                NavigationLink(destination: FeatureGuidesView(iCloudManager: iCloudManager)) {
                    toolRow("Feature guides", detail: "Try the controls and explore each screen", icon: "book")
                }

                NavigationLink(destination: ChangelogHistoryView()) {
                    toolRow("What's new", detail: "Release notes by version", icon: "clock.arrow.circlepath")
                }
            }
            .buttonStyle(PressableCardButtonStyle())
            .padding(.horizontal, Theme.Spacing.md)
            .softCard()
        }
    }

    private func toolRow(_ title: String, detail: String, icon: String, first: Bool = false) -> some View {
        HStack(spacing: Theme.Spacing.md) {
            if !dynamicTypeSize.isAccessibilitySize {
                IconTile(systemImage: icon, tint: Theme.Colors.accent, size: 40)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Theme.Typography.title4)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(detail)
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(Theme.Iconography.mediumStrong)
                .foregroundStyle(Theme.Colors.textMuted)
                .accessibilityHidden(true)
        }
        .ledgerRow(showsRule: !first)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(detail)")
        .accessibilityAddTraits(.isButton)
    }

    /// Matches History's total: relationship-aggregated volume per workout.
    private func refreshLifetimeVolume() async {
        let workouts = dataManager.workouts
        let resolver = ExerciseRelationshipManager.shared.resolverSnapshot()
        let total = await Task.detached(priority: .utility) {
            workouts.reduce(0) { $0 + ExerciseAggregation.summary(for: $1, resolver: resolver).volume }
        }.value
        guard !Task.isCancelled else { return }
        lifetimeVolume = total
    }

    private var uniqueExercisesCount: Int {
        dataManager.allExerciseNames().count
    }
}

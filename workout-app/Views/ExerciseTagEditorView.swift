import SwiftUI

struct ExerciseTagEditorView: View {
    let exerciseName: String

    @ObservedObject private var metadataManager = ExerciseMetadataManager.shared
    @ObservedObject private var metricManager = ExerciseMetricManager.shared
    @State private var customTagText = ""
    @State private var cardioCountLabelDraft: String = ""

    private var selectedAssignments: [ExerciseMuscleAssignment] {
        metadataManager.resolvedAssignments(for: exerciseName)
    }

    private var selectedTags: [MuscleTag] {
        selectedAssignments.map(\.tag)
    }

    private var primaryAssignments: [ExerciseMuscleAssignment] {
        selectedAssignments.filter { $0.role == .primary }
    }

    private var secondaryAssignments: [ExerciseMuscleAssignment] {
        selectedAssignments.filter { $0.role == .secondary }
    }

    private var defaultAssignments: [ExerciseMuscleAssignment] {
        metadataManager.defaultAssignments(for: exerciseName)
    }

    private var hasDefaultTags: Bool {
        metadataManager.hasDefaultTags(for: exerciseName)
    }

    private var isOverridden: Bool {
        metadataManager.isOverridden(for: exerciseName)
    }

    private var isCardioExercise: Bool {
        selectedTags.contains(where: { $0.builtInGroup == .cardio })
    }

    private var cardioPrefs: ExerciseCardioMetricPreferences {
        metricManager.preferences(for: exerciseName)
    }

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    selectedSection

                    builtInTagsSection

                    customTagsSection

                    if isCardioExercise {
                        cardioTrackingSection
                    }

                    actionsSection
                }
                .padding(Theme.Layout.screenGutter)
                .contentColumn(maxWidth: 640)
            }
        }
        .navigationTitle(exerciseName)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            cardioCountLabelDraft = cardioPrefs.countLabel
        }
    }

    private var selectedSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text("Selected")
                    .font(Theme.Typography.title3)
                    .foregroundStyle(Theme.Colors.textPrimary)
                AppHelpButton(title: "Muscle roles", message: selectionFootnote)

                Spacer()

                if isOverridden {
                    TagLabel(text: "Custom", tint: Theme.Colors.textPrimary)
                } else if hasDefaultTags {
                    TagLabel(text: "Default")
                }
            }

            if selectedAssignments.isEmpty {
                Text("Untagged")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textTertiary)
                    .padding(Theme.Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.Colors.surface.opacity(0.6))
                    .cornerRadius(Theme.CornerRadius.medium)
            } else {
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    assignmentBadges(title: "Primary", assignments: primaryAssignments)
                    if !secondaryAssignments.isEmpty {
                        assignmentBadges(title: "Secondary", assignments: secondaryAssignments)
                    }
                }
            }

            if isOverridden, hasDefaultTags, !defaultAssignments.isEmpty {
                Text("Defaults: \(MuscleContributionPolicy.exportDescription(defaultAssignments))")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .lineLimit(3)
            }

        }
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 2)
    }

    private var selectionFootnote: String {
        if isOverridden {
            return "Customized roles override defaults. Primary work counts 1.0; secondary work counts 0.5."
        }
        if hasDefaultTags {
            return "Using default roles. Primary work counts 1.0; secondary work counts 0.5."
        }
        return "No default roles found. A tagged exercise always keeps at least one primary muscle."
    }

    private func assignmentBadges(
        title: String,
        assignments: [ExerciseMuscleAssignment]
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(title)
                .font(Theme.Typography.subheadlineStrong)
                .foregroundStyle(Theme.Colors.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.sm) {
                    ForEach(assignments) { assignment in
                        MuscleTagBadge(tag: assignment.tag)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var builtInTagsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text("Muscle groups")
                .font(Theme.Typography.title3)
                .foregroundStyle(Theme.Colors.textPrimary)

            Text("Choose at least one primary muscle.")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)

            VStack(spacing: Theme.Spacing.sm) {
                ForEach(MuscleGroup.allCases, id: \.self) { group in
                    let tag = MuscleTag.builtIn(group)
                    MuscleRoleSelectionRow(
                        title: group.displayName,
                        icon: group.iconName,
                        tint: tag.tint,
                        selectedRole: metadataManager.role(for: exerciseName, tag: tag),
                        canSelectSecondary: canSelectSecondary(for: tag)
                    ) { role in
                        Haptics.selection()
                        metadataManager.setRole(for: exerciseName, tag: tag, role: role)
                    }
                }
            }
        }
    }

    private var customTagsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text("Custom groups")
                .font(Theme.Typography.title3)
                .foregroundStyle(Theme.Colors.textPrimary)

            HStack(alignment: .top, spacing: Theme.Spacing.md) {
                Image(systemName: "plus")
                    .foregroundStyle(Theme.Colors.accentSecondary)
                    .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text("Add a custom label")
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    TextField("e.g., Forearms", text: $customTagText)
                        .textInputAutocapitalization(.words)
                        .disableAutocorrection(true)
                        .font(Theme.Typography.callout)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .onSubmit(addCustomTag)
                }
                .layoutPriority(1)

                Spacer(minLength: 0)

                Button(action: addCustomTag) {
                    Text("Add")
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.accentSecondary)
                        .padding(.horizontal, Theme.Spacing.md)
                        .padding(.vertical, Theme.Spacing.sm)
                        .frame(minHeight: Theme.Layout.minimumTapTarget)
                        .softCard(elevation: 1)
                }
                .buttonStyle(.plain)
                .disabled(MuscleTag.custom(customTagText) == nil)
                .opacity(MuscleTag.custom(customTagText) == nil ? 0.5 : 1)
            }
            .padding(Theme.Spacing.lg)
            .softCard(elevation: 1)

            if metadataManager.knownCustomTags.isEmpty {
                EmptyStateCard(
                    title: "No custom groups yet",
                    message: "Add one above and it will appear here.",
                    icon: "tag.slash.fill",
                    tint: Theme.Colors.textTertiary
                )
            } else {
                VStack(spacing: Theme.Spacing.sm) {
                    ForEach(metadataManager.knownCustomTags, id: \.id) { tag in
                        MuscleRoleSelectionRow(
                            title: tag.displayName,
                            icon: tag.iconName,
                            tint: tag.tint,
                            selectedRole: metadataManager.role(for: exerciseName, tag: tag),
                            canSelectSecondary: canSelectSecondary(for: tag)
                        ) { role in
                            Haptics.selection()
                            metadataManager.setRole(for: exerciseName, tag: tag, role: role)
                        }
                    }
                }
            }
        }
    }

    private var cardioTrackingSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack {
                Text("Cardio tracking")
                    .font(Theme.Typography.title3)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
                AppHelpButton(
                    title: "Cardio tracking",
                    message: "Auto selects a metric from your existing sets. You can choose another metric or rename count-based cardio, such as floors."
                )
            }

            VStack(spacing: Theme.Spacing.sm) {
                HStack(spacing: Theme.Spacing.md) {
                    Image(systemName: "figure.run")
                        .foregroundStyle(Theme.Colors.cardio)
                        .frame(width: 30, height: 30)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Primary metric")
                            .font(Theme.Typography.body)
                            .foregroundStyle(Theme.Colors.textPrimary)
                    }

                    Spacer(minLength: 0)
                }

                Picker("Primary metric", selection: Binding(
                    get: { cardioPrefs.primaryMetric },
                    set: { selection in
                        Haptics.selection()
                        metricManager.setPrimaryMetric(for: exerciseName, to: selection)
                    }
                )) {
                    ForEach(ExerciseCardioMetricPreferences.PrimaryMetricSelection.allCases, id: \.self) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .pickerStyle(.menu)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .softCard(elevation: 1)

                HStack(alignment: .top, spacing: Theme.Spacing.md) {
                    Image(systemName: "textformat")
                        .foregroundStyle(Theme.Colors.accentSecondary)
                        .frame(width: 30, height: 30)

                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text("Count label")
                            .font(Theme.Typography.body)
                            .foregroundStyle(Theme.Colors.textPrimary)

                        TextField("e.g., floors", text: $cardioCountLabelDraft)
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                            .font(Theme.Typography.callout)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .onChange(of: cardioCountLabelDraft) { _, newValue in
                                metricManager.setCountLabel(for: exerciseName, to: newValue)
                            }
                    }
                    .layoutPriority(1)

                    Spacer(minLength: 0)
                }
                .padding(Theme.Spacing.lg)
                .softCard(elevation: 1)
            }
        }
    }

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text("Actions")
                .font(Theme.Typography.title3)
                .foregroundStyle(Theme.Colors.textPrimary)

            VStack(spacing: Theme.Spacing.sm) {
                if isOverridden {
                    Button {
                        Haptics.selection()
                        metadataManager.resetToDefault(for: exerciseName)
                    } label: {
                        ActionRow(
                            icon: "arrow.counterclockwise",
                            tint: Theme.Colors.accent,
                            title: "Reset to defaults",
                            subtitle: "Discard your changes and use the default roles."
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button(role: .destructive) {
                    Haptics.notify(.warning)
                    metadataManager.clearTags(for: exerciseName)
                } label: {
                    ActionRow(
                        icon: "trash",
                        tint: Theme.Colors.error,
                        title: "Clear muscle roles",
                        subtitle: "Mark this exercise as untagged."
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func addCustomTag() {
        guard let tag = MuscleTag.custom(customTagText) else { return }
        Haptics.selection()
        metadataManager.addCustomTag(for: exerciseName, name: tag.value)
        customTagText = ""
    }

    private func canSelectSecondary(for tag: MuscleTag) -> Bool {
        guard tag.builtInGroup != .cardio else { return false }
        let currentRole = metadataManager.role(for: exerciseName, tag: tag)
        let otherPrimaryCount = primaryAssignments.filter { $0.tag.id != tag.id }.count
        return currentRole != nil ? otherPrimaryCount > 0 : !primaryAssignments.isEmpty
    }
}

private struct MuscleRoleSelectionRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    let icon: String
    let tint: Color
    let selectedRole: ExerciseMuscleRole?
    let canSelectSecondary: Bool
    let onSelect: (ExerciseMuscleRole?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.md) {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.1), in: Circle())
                    .accessibilityHidden(true)

                Text(title)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Spacer(minLength: 0)

                if selectedRole != nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.Colors.accent)
                        .accessibilityHidden(true)
                }
            }

            if dynamicTypeSize.isAccessibilitySize {
                rolePicker.pickerStyle(.menu)
                    .frame(minHeight: Theme.Layout.minimumTapTarget)
            } else {
                rolePicker.pickerStyle(.segmented)
            }
        }
        .padding(Theme.Spacing.md)
        .softCard(cornerRadius: Theme.CornerRadius.large)
    }

    private var rolePicker: some View {
        Picker(
            "Muscle role for \(title)",
            selection: Binding(get: { selectedRole }, set: onSelect)
        ) {
            Text("None").tag(ExerciseMuscleRole?.none)
            Text("Primary").tag(ExerciseMuscleRole?.some(.primary))
            Text("Secondary")
                .tag(ExerciseMuscleRole?.some(.secondary))
                .disabled(!canSelectSecondary)
        }
    }
}

private struct ActionRow: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(subtitle)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(Theme.Spacing.lg)
        .frame(minHeight: Theme.Layout.minimumTapTarget)
        .softCard(elevation: 1)
    }
}

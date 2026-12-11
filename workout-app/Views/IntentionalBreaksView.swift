import SwiftUI

struct IntentionalBreaksView: View {
    @ObservedObject var dataManager: WorkoutDataManager

    @EnvironmentObject private var intentionalBreaksManager: IntentionalBreaksManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("intentionalRestDays") private var intentionalRestDays: Int = 1

    @State private var editorDraft: BreakEditorDraft?
    @State private var confirmingClear = false

    private var calendar: Calendar {
        Calendar.current
    }

    private var workoutDays: Set<Date> {
        IntentionalBreaksAnalytics.normalizedWorkoutDays(for: dataManager.workouts, calendar: calendar)
    }

    private var savedBreaks: [IntentionalBreakRange] {
        intentionalBreaksManager.savedBreaks.sorted { lhs, rhs in
            if lhs.startDate != rhs.startDate {
                return lhs.startDate > rhs.startDate
            }
            return lhs.endDate > rhs.endDate
        }
    }

    private var suggestions: [IntentionalBreakSuggestion] {
        intentionalBreaksManager.suggestions(
            for: dataManager.workouts,
            intentionalRestDays: intentionalRestDays,
            calendar: calendar
        )
    }

    private var savedExcusedDayCount: Int {
        intentionalBreaksManager
            .breakDaySet(excluding: workoutDays, calendar: calendar)
            .count
    }

    private var dismissedSuggestionCount: Int {
        intentionalBreaksManager.dismissedSuggestionRanges.count
    }

    private var earliestSelectableDate: Date {
        calendar.startOfDay(for: dataManager.workouts.map(\.date).min() ?? Date())
    }

    private var latestSelectableDate: Date {
        calendar.startOfDay(for: Date())
    }

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    heroCard
                        .animateOnAppear(delay: 0)

                    actionsSection
                        .animateOnAppear(delay: 0.04)

                    savedSection
                    suggestedSection
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.xl)
                .frame(maxWidth: Theme.Layout.maxContentWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .collapsingTitle("Planned breaks")
        .confirmationDialog("Clear all saved breaks?", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Clear saved breaks", role: .destructive) {
                intentionalBreaksManager.clearSavedBreaks()
                Haptics.selection()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("These days will count toward streaks and weekly goals again.")
        }
        .sheet(item: $editorDraft) { draft in
            BreakEditorSheet(
                draft: draft,
                earliestSelectableDate: earliestSelectableDate,
                latestSelectableDate: latestSelectableDate
            ) { name, startDate, endDate in
                if let existingBreakId = draft.existingBreakId {
                    intentionalBreaksManager.updateBreak(
                        id: existingBreakId,
                        startDate: startDate,
                        endDate: endDate,
                        name: name
                    )
                } else {
                    intentionalBreaksManager.addBreak(
                        startDate: startDate,
                        endDate: endDate,
                        name: name
                    )
                }
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            StatsPageHeader(
                eyebrow: "Training",
                title: "Planned breaks",
                subtitle: "Keep time off in your training history.",
                help: "Saved breaks protect streaks and lower weekly goals. Logged workouts still count. "
                    + "Suggestions are gaps longer than your Rest days setting, with at least \(IntentionalBreaksAnalytics.minimumSuggestedBreakDays) days off."
            )
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.md))
                : AnyLayout(StatColumns())
            layout {
                DisplayStat(value: savedBreaks.count.formatted(), label: "saved breaks")
                DisplayStat(value: savedExcusedDayCount.formatted(), label: "days off")
                DisplayStat(value: suggestions.count.formatted(), label: "suggestions")
            }
            .padding(Theme.Spacing.lg)
            .softCard()
        }
    }

    private var actionsSection: some View {
        AppPrimaryButton(title: "Add break", systemImage: "calendar.badge.plus") {
            editorDraft = .new(defaultDate: latestSelectableDate)
            Haptics.selection()
        }
    }

    private var suggestedSection: some View {
        LazyVStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(title: "Suggested breaks") {
                if !suggestions.isEmpty {
                    Button {
                        intentionalBreaksManager.addBreaks(suggestions.map { $0.asRange() })
                        Haptics.selection()
                    } label: {
                        Label("Add all", systemImage: "plus")
                            .font(Theme.Typography.subheadlineStrong)
                            .foregroundStyle(Theme.Colors.accent)
                            .frame(minHeight: Theme.Layout.minimumTapTarget)
                    }
                }
            }

            if dismissedSuggestionCount > 0 {
                AppPillButton(title: "Reset dismissed", systemImage: "arrow.counterclockwise", variant: .subtle) {
                    intentionalBreaksManager.resetDismissedSuggestions()
                    Haptics.selection()
                }
            }

            if suggestions.isEmpty {
                emptyCard(message: "No suggested breaks.")
            } else {
                LazyVStack(spacing: Theme.Spacing.sm) {
                    ForEach(suggestions) { suggestion in
                        IntentionalBreakSuggestionCard(
                            suggestion: suggestion,
                            subtitle: dateRangeLabel(startDate: suggestion.startDate, endDate: suggestion.endDate),
                            countLabel: dayCountLabel(suggestion.dayCount(calendar: calendar)),
                            onAdd: {
                                editorDraft = .suggestion(suggestion)
                                Haptics.selection()
                            },
                            onDismiss: {
                                intentionalBreaksManager.dismissSuggestion(suggestion)
                                Haptics.selection()
                            }
                        )
                    }
                }
            }
        }
    }

    private var savedSection: some View {
        LazyVStack(alignment: .leading, spacing: Theme.Spacing.md) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
                    savedBreaksHeader
                    Spacer()
                    clearSavedBreaksButton
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    savedBreaksHeader
                    if !savedBreaks.isEmpty {
                        clearSavedBreaksButton
                    }
                }
            }

            if savedBreaks.isEmpty {
                emptyCard(message: "No saved breaks. Tap Add break to create one.")
            } else {
                LazyVStack(spacing: Theme.Spacing.sm) {
                    ForEach(savedBreaks) { savedRange in
                        let dates = dateRangeLabel(startDate: savedRange.startDate, endDate: savedRange.endDate)
                        IntentionalBreakSavedCard(
                            title: savedRange.displayName ?? "Unnamed break",
                            subtitle: "\(dayCountLabel(savedRange.dayCount(calendar: calendar))), \(dates)",
                            hasCustomName: savedRange.displayName != nil,
                            onEdit: {
                                editorDraft = .edit(savedRange)
                                Haptics.selection()
                            },
                            onRemove: {
                                intentionalBreaksManager.removeBreak(id: savedRange.id)
                                Haptics.selection()
                            }
                        )
                    }
                }
            }
        }
    }

    private var savedBreaksHeader: some View {
        sectionHeader(title: "Saved breaks")
    }

    @ViewBuilder
    private var clearSavedBreaksButton: some View {
        if !savedBreaks.isEmpty {
            AppPillButton(title: "Clear saved", systemImage: "trash", variant: .danger) {
                confirmingClear = true
            }
        }
    }

    private func dateRangeLabel(startDate: Date, endDate: Date) -> String {
        if calendar.isDate(startDate, inSameDayAs: endDate) {
            return startDate.formatted(.dateTime.month(.abbreviated).day().year())
        }

        let sameYear = calendar.component(.year, from: startDate) == calendar.component(.year, from: endDate)
        let startFormat = sameYear
            ? startDate.formatted(Date.FormatStyle().month(.abbreviated).day())
            : startDate.formatted(Date.FormatStyle().month(.abbreviated).day().year())
        let endFormat = endDate.formatted(Date.FormatStyle().month(.abbreviated).day().year())
        return "\(startFormat) - \(endFormat)"
    }

    private func dayCountLabel(_ count: Int) -> String {
        "\(count) day\(count == 1 ? "" : "s")"
    }

    private func sectionHeader(title: String) -> some View {
        SectionHeading(title: title)
    }

    private func emptyCard(message: String) -> some View {
        Text(message)
            .font(Theme.Typography.body)
            .foregroundColor(Theme.Colors.textSecondary)
            .padding(Theme.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .softCard(elevation: 1)
    }
}

private struct IntentionalBreakSuggestionCard: View {
    let suggestion: IntentionalBreakSuggestion
    let subtitle: String
    let countLabel: String
    let onAdd: () -> Void
    let onDismiss: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Theme.Spacing.md))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(countLabel)
                    .font(Theme.Typography.bodyBold)
                    .foregroundColor(Theme.Colors.accent)
                Text(subtitle)
                    .font(Theme.Typography.caption)
                    .foregroundColor(Theme.Colors.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ViewThatFits(in: .horizontal) {
                fullWidthActions
                compactActions
            }
            .layoutPriority(1)
        }
        .ledgerRow()
    }

    private var fullWidthActions: some View {
        HStack(spacing: Theme.Spacing.xs) {
            AppPillButton(title: "Dismiss", systemImage: "xmark", variant: .subtle, action: onDismiss)
            AppPillButton(title: "Add", systemImage: "plus", variant: .accent, action: onAdd)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var compactActions: some View {
        HStack(spacing: Theme.Spacing.xs) {
            AppPillIconButton(
                systemImage: "xmark",
                accessibilityLabel: "Dismiss break suggestion",
                tint: Theme.Colors.textSecondary,
                action: onDismiss
            )
            AppPillButton(title: "Add", systemImage: "plus", variant: .accent, action: onAdd)
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct IntentionalBreakSavedCard: View {
    let title: String
    let subtitle: String
    let hasCustomName: Bool
    let onEdit: () -> Void
    let onRemove: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Theme.Spacing.md))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Theme.Typography.bodyBold)
                    .foregroundColor(hasCustomName ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
                Text(subtitle)
                    .font(Theme.Typography.caption)
                    .foregroundColor(Theme.Colors.textSecondary)
            }

            if !dynamicTypeSize.isAccessibilitySize { Spacer() }

            HStack(spacing: Theme.Spacing.xs) {
                AppPillIconButton(systemImage: "pencil", accessibilityLabel: "Edit break", tint: Theme.Colors.accent, action: onEdit)
                AppPillIconButton(systemImage: "trash", accessibilityLabel: "Remove break", tint: Theme.Colors.error, action: onRemove)
            }
        }
        .ledgerRow()
    }
}

private struct BreakEditorDraft: Identifiable {
    enum Mode {
        case new
        case edit
    }

    let id = UUID()
    let mode: Mode
    let existingBreakId: UUID?
    let name: String
    let startDate: Date
    let endDate: Date

    var navigationTitle: String {
        mode == .edit ? "Edit break" : "Add break"
    }

    var actionTitle: String {
        mode == .edit ? "Save changes" : "Save break"
    }

    static func new(defaultDate: Date) -> BreakEditorDraft {
        BreakEditorDraft(
            mode: .new,
            existingBreakId: nil,
            name: "",
            startDate: defaultDate,
            endDate: defaultDate
        )
    }

    static func suggestion(_ suggestion: IntentionalBreakSuggestion) -> BreakEditorDraft {
        BreakEditorDraft(
            mode: .new,
            existingBreakId: nil,
            name: "",
            startDate: suggestion.startDate,
            endDate: suggestion.endDate
        )
    }

    static func edit(_ range: IntentionalBreakRange) -> BreakEditorDraft {
        BreakEditorDraft(
            mode: .edit,
            existingBreakId: range.id,
            name: range.displayName ?? "",
            startDate: range.startDate,
            endDate: range.endDate
        )
    }
}

private struct BreakEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let draft: BreakEditorDraft
    let earliestSelectableDate: Date
    let latestSelectableDate: Date
    let onSave: (String, Date, Date) -> Void

    @State private var draftName: String
    @State private var draftStartDate: Date
    @State private var draftEndDate: Date

    init(
        draft: BreakEditorDraft,
        earliestSelectableDate: Date,
        latestSelectableDate: Date,
        onSave: @escaping (String, Date, Date) -> Void
    ) {
        self.draft = draft
        self.earliestSelectableDate = earliestSelectableDate
        self.latestSelectableDate = latestSelectableDate
        self.onSave = onSave

        _draftName = State(initialValue: draft.name)
        _draftStartDate = State(initialValue: draft.startDate)
        _draftEndDate = State(initialValue: draft.endDate)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AdaptiveBackground()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                            Text("Name")
                                .font(Theme.Typography.metricLabel)
                                .foregroundColor(Theme.Colors.textTertiary)

                            TextField("Optional name", text: $draftName)
                                .font(Theme.Typography.body)
                                .foregroundColor(Theme.Colors.textPrimary)
                                .textInputAutocapitalization(.words)
                        }
                        .padding(Theme.Spacing.lg)
                        .softCard(elevation: 2)

                        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                            let days = IntentionalBreakRange(startDate: draftStartDate, endDate: draftEndDate).dayCount()
                            Label(SharedFormatters.count(days, "day"), systemImage: "calendar")
                                .font(Theme.Typography.cardHeader)
                                .foregroundStyle(Theme.Colors.accent)
                            DatePicker("Start", selection: $draftStartDate,
                                       in: min(earliestSelectableDate, latestSelectableDate)...latestSelectableDate,
                                       displayedComponents: .date)
                                .onChange(of: draftStartDate) { _, start in
                                    if draftEndDate < start { draftEndDate = start }
                                }
                            Divider()
                            DatePicker("End", selection: $draftEndDate,
                                       in: min(draftStartDate, latestSelectableDate)...latestSelectableDate,
                                       displayedComponents: .date)
                        }
                        .datePickerStyle(.compact)
                        .font(Theme.Typography.headline)
                        .tint(Theme.Colors.accent)
                        .padding(Theme.Spacing.lg)
                        .softCard()

                        AppPrimaryButton(title: draft.actionTitle, isEnabled: draftStartDate <= draftEndDate) {
                            let calendar = Calendar.current
                            onSave(
                                draftName,
                                calendar.startOfDay(for: draftStartDate),
                                calendar.startOfDay(for: draftEndDate)
                            )
                            Haptics.selection()
                            dismiss()
                        }
                    }
                    .padding(Theme.Layout.screenGutter)
                    .contentColumn(maxWidth: 640)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(draft.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .cancellationAction) {
                    AppToolbarButton(title: "Cancel", systemImage: "xmark", variant: .subtle) {
                        dismiss()
                    }
                }
            }
        }
    }
}

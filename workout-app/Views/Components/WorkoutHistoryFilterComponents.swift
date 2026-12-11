import SwiftUI

enum HistoryFilterSheet: String, Identifiable {
    case location
    case exercise
    case duration

    var id: String { rawValue }
}

enum HistorySummarySheet: String, Identifiable {
    case locations

    var id: String { rawValue }
}

nonisolated enum HistoryDateWindow: CaseIterable, Hashable, Sendable {
    case allTime
    case last30Days
    case last90Days
    case lastYear

    var title: String {
        switch self {
        case .allTime: return "All time"
        case .last30Days: return "30 Days"
        case .last90Days: return "90 Days"
        case .lastYear: return "1 Year"
        }
    }

    var summaryLabel: String {
        switch self {
        case .allTime: return "All time"
        case .last30Days: return "Last 30 days"
        case .last90Days: return "Last 90 days"
        case .lastYear: return "Last 12 months"
        }
    }

    func contains(_ date: Date, referenceDate: Date, calendar: Calendar) -> Bool {
        guard self != .allTime else { return true }

        let component: Calendar.Component
        let value: Int

        switch self {
        case .allTime:
            return true
        case .last30Days:
            component = .day
            value = -30
        case .last90Days:
            component = .day
            value = -90
        case .lastYear:
            component = .year
            value = -1
        }

        guard let cutoff = calendar.date(byAdding: component, value: value, to: referenceDate) else {
            return true
        }
        return date >= cutoff
    }
}

nonisolated struct HistoryLocationOption: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case gym(UUID)
        case unassigned
        case deleted
    }

    let kind: Kind
    let title: String
    let subtitle: String
    let sortOrder: Int

    var id: String {
        switch kind {
        case .gym(let id):
            return "gym-\(id.uuidString)"
        case .unassigned:
            return "unassigned"
        case .deleted:
            return "deleted"
        }
    }

    static func == (lhs: HistoryLocationOption, rhs: HistoryLocationOption) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

nonisolated struct HistoryExerciseOption: Identifiable, Hashable, Sendable {
    let name: String
    let workoutCount: Int
    let subtitle: String

    var id: String { name.lowercased() }

    static func == (lhs: HistoryExerciseOption, rhs: HistoryExerciseOption) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

nonisolated enum HistoryDurationBand: CaseIterable, Identifiable, Hashable, Sendable {
    case quick
    case standard
    case extended
    case longHaul

    var id: String { title }

    var title: String {
        switch self {
        case .quick: return "Quick"
        case .standard: return "Standard"
        case .extended: return "Extended"
        case .longHaul: return "Long haul"
        }
    }

    var subtitle: String {
        switch self {
        case .quick: return "Up to 30 minutes"
        case .standard: return "31 to 60 minutes"
        case .extended: return "61 to 90 minutes"
        case .longHaul: return "Over 90 minutes"
        }
    }

    func contains(minutes: Int) -> Bool {
        switch self {
        case .quick:
            return minutes <= 30
        case .standard:
            return (31...60).contains(minutes)
        case .extended:
            return (61...90).contains(minutes)
        case .longHaul:
            return minutes > 90
        }
    }
}

nonisolated struct HistoryLocationBreakdownItem: Identifiable, Hashable, Sendable {
    let option: HistoryLocationOption
    let workoutCount: Int
    let lastWorkoutDate: Date

    var id: String { option.id }
}

struct HistoryLocationBreakdownSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let items: [HistoryLocationBreakdownItem]
    let onSelect: (HistoryLocationOption) -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                AdaptiveBackground()

                if items.isEmpty {
                    EmptyStateCard(
                        icon: "mappin.slash",
                        tint: Theme.Colors.textTertiary,
                        title: "No locations in view",
                        message: "Try a different date range or clear filters."
                    )
                } else {
                    let total = max(items.reduce(0) { $0 + $1.workoutCount }, 1)
                    List {
                        ForEach(items) { item in
                            Button {
                                onSelect(item.option)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                                    let layout = dynamicTypeSize.isAccessibilitySize
                                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
                                        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.md))
                                    layout {
                                        Text(item.option.title)
                                            .font(Theme.Typography.headline)
                                            .foregroundStyle(Theme.Colors.textPrimary)
                                        if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                                        Text(workoutCountLabel(item.workoutCount))
                                            .font(Theme.Typography.calloutStrong)
                                            .foregroundStyle(Theme.Colors.accent)
                                    }
                                    ProgressView(value: Double(item.workoutCount), total: Double(total))
                                        .tint(Theme.Colors.accent)
                                        .accessibilityHidden(true)
                                    Text(item.option.subtitle)
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                    Text("Last workout · \(item.lastWorkoutDate.formatted(date: .abbreviated, time: .omitted))")
                                        .font(Theme.Typography.captionStrong)
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                }
                                .padding(.vertical, Theme.Spacing.md)
                                .contentShape(.rect)
                            }
                            .buttonStyle(AppInteractionButtonStyle())
                            .accessibilityHint("Filters the history to this location")
                            .loadedListRow()
                        }
                    }
                    .loadedListStyle()
                }
            }
            .navigationTitle("Locations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .confirmationAction) {
                    AppToolbarButton(title: "Done", systemImage: "xmark", variant: .subtle) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func workoutCountLabel(_ count: Int) -> String {
        "\(count) workout" + (count == 1 ? "" : "s")
    }
}

struct HistoryFilterChipLabel: View {
    let title: String
    let systemImage: String
    let isActive: Bool
    var showsChevron = false

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Image(systemName: isActive ? "checkmark" : systemImage)
                .font(Theme.Iconography.small)
                .accessibilityHidden(true)
            Text(title)
                .lineLimit(1)
            if showsChevron {
                Image(systemName: "chevron.down")
                    .font(Theme.Typography.microLabel)
                    .accessibilityHidden(true)
            }
        }
        .font(Theme.Typography.subheadlineStrong)
        .foregroundStyle(isActive ? Theme.Colors.onAccent : Theme.Colors.textPrimary)
        .padding(.horizontal, Theme.Spacing.sm)
        .padding(.vertical, Theme.Spacing.sm)
        .background(
            isActive ? Theme.Colors.accent : Theme.Colors.panel,
            in: RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous)
        )
        .frame(minHeight: Theme.Layout.minimumTapTarget)
        .contentShape(.rect)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityValue(isActive ? "Filter applied" : "All included")
    }
}

struct HistoryMonthPicker: View {
    let months: [HistoryMonthSection]
    @Binding var selection: Date?
    @ScaledMetric(relativeTo: .caption) private var monthWidth: CGFloat = 58
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Each active month is a full-size button. The latest entries start in view,
    /// and the menu also reaches older months without stepping through the chart.
    var body: some View {
        let peak = max(months.map(\.count).max() ?? 1, 1)
        let minimumWidth = max(monthWidth, Theme.Layout.minimumTapTarget)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.sm))
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            layout {
                Text("Workouts by month")
                    .font(Theme.Typography.subheadlineStrong)
                    .foregroundStyle(Theme.Colors.textPrimary)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Menu {
                    Picker("Month", selection: $selection) {
                        Text("All months").tag(nil as Date?)
                        ForEach(months) { month in
                            Text(month.title).tag(Optional(month.id))
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(months.first(where: { $0.id == selection })?.title ?? "All months")
                        Image(systemName: "chevron.up.chevron.down")
                            .font(Theme.Iconography.small)
                    }
                    .font(Theme.Typography.footnoteStrong)
                    .foregroundStyle(Theme.Colors.accent)
                    .frame(minHeight: Theme.Layout.minimumTapTarget)
                }
                .accessibilityIdentifier("history-month-picker")
            }

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .bottom, spacing: 0) {
                        ForEach(months.reversed()) { month in
                            monthButton(month, peak: peak)
                                .containerRelativeFrame(.horizontal) { width, _ in
                                    max(minimumWidth, width / CGFloat(max(months.count, 1)))
                                }
                                .id(month.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .defaultScrollAnchor(.trailing, for: .initialOffset)
                .defaultScrollAnchor(.leading, for: .alignment)
                .scrollTargetBehavior(.viewAligned)
                .onChange(of: selection) { _, date in
                    guard let date else { return }
                    withAnimation(reduceMotion ? nil : Theme.Animation.smooth) {
                        proxy.scrollTo(date, anchor: .center)
                    }
                }
            }
        }
    }

    private func monthButton(_ month: HistoryMonthSection, peak: Int) -> some View {
        let selected = month.id == selection
        let highlighted = selected || selection == nil
        return Button {
            selection = selected ? nil : month.id
            Haptics.selection()
        } label: {
            VStack(spacing: Theme.Spacing.xs) {
                Text(month.count.formatted())
                    .font(Theme.Typography.captionStrong)
                    .foregroundStyle(selected ? Theme.Colors.accent : Theme.Colors.textSecondary)
                    .monospacedDigit()
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill((highlighted ? Theme.Colors.accent : Theme.Colors.panelStrong).gradient)
                    .frame(height: 48 * CGFloat(month.count) / CGFloat(peak))
                    .frame(maxWidth: 42)
                    .padding(.horizontal, Theme.Spacing.sm)
                    .frame(height: 48, alignment: .bottom)
                Text(month.id.formatted(.dateTime.month(.abbreviated).year(.twoDigits)))
                    .font(Theme.Typography.captionBold)
                    .foregroundStyle(selected ? Theme.Colors.accent : Theme.Colors.textSecondary)
                    .underline(selected)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            .animation(reduceMotion ? nil : Theme.Animation.smooth, value: selection)
        }
        .buttonStyle(AppInteractionButtonStyle())
        .accessibilityLabel(month.title)
        .accessibilityValue(SharedFormatters.count(month.count, "workout"))
        .accessibilityHint(selected ? "Shows all months" : "Shows sessions for this month")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

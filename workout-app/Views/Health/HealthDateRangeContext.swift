import Combine
import SwiftUI

final class HealthDateRangeContext: ObservableObject {
    static let pickerOptions: [AppTimeRange] = AppTimeRange.healthPresets + [.custom]

    @Published var selectedRange: AppTimeRange = .fourWeeks
    @Published var customRange: DateInterval

    nonisolated deinit {}

    init(
        selectedRange: AppTimeRange = .fourWeeks,
        customRange: DateInterval? = nil
    ) {
        let end = Date()
        let defaultRange = DateInterval(
            start: Calendar.current.date(byAdding: .day, value: -28, to: end) ?? end,
            end: end
        )

        self.selectedRange = selectedRange
        self.customRange = customRange ?? defaultRange
    }

    func resolvedRange(reference: Date = Date(), earliest: Date?) -> DateInterval {
        let rawRange = selectedRange.interval(
            reference: reference,
            earliest: earliest,
            custom: customRange
        )
        if selectedRange == .allTime, earliest != nil {
            return DateInterval(start: rawRange.start, end: min(rawRange.end, reference))
        }

        let calendar = Calendar.current
        let start = calendar.startOfDay(for: rawRange.start)
        let end = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: rawRange.end) ?? rawRange.end
        return DateInterval(start: start, end: min(end, reference))
    }

    func rangeLabel(reference: Date = Date(), earliest: Date?) -> String {
        let range = resolvedRange(reference: reference, earliest: earliest)
        let start = HealthDateRangeFormatters.mediumDate.string(from: range.start)
        let end = HealthDateRangeFormatters.mediumDate.string(from: range.end)
        return "\(start) – \(end)"
    }
}

nonisolated struct HealthDayComparisonRanges: Equatable, Sendable {
    let display: ClosedRange<Date>
    let currentComparison: ClosedRange<Date>?
    let previousComparison: ClosedRange<Date>?
    let comparisonDayCount: Int

    init(
        resolvedRange: DateInterval,
        comparesPreviousPeriod: Bool,
        calendar: Calendar = .current
    ) {
        let displayStart = calendar.startOfDay(for: resolvedRange.start)
        let displayEnd = calendar.startOfDay(for: resolvedRange.end)
        display = displayStart...max(displayStart, displayEnd)

        let endTime = calendar.dateComponents([.hour, .minute, .second], from: resolvedRange.end)
        let includesCompleteEndDay = endTime.hour == 23
            && endTime.minute == 59
            && endTime.second == 59
        let excludesPartialEndDay = !includesCompleteEndDay
        let comparisonEnd = excludesPartialEndDay
            ? (calendar.date(byAdding: .day, value: -1, to: displayEnd) ?? displayEnd)
            : displayEnd

        guard comparisonEnd >= displayStart else {
            currentComparison = nil
            previousComparison = nil
            comparisonDayCount = 0
            return
        }

        currentComparison = displayStart...comparisonEnd
        comparisonDayCount = max(
            (calendar.dateComponents([.day], from: displayStart, to: comparisonEnd).day ?? 0) + 1,
            1
        )

        guard comparesPreviousPeriod,
              let previousEnd = calendar.date(byAdding: .day, value: -1, to: displayStart),
              let previousStart = calendar.date(
                byAdding: .day,
                value: -(comparisonDayCount - 1),
                to: previousEnd
              ) else {
            previousComparison = nil
            return
        }

        previousComparison = previousStart...previousEnd
    }
}

struct HealthDateRangeSection: View {
    @EnvironmentObject private var dateRangeContext: HealthDateRangeContext

    let earliestDate: Date?
    var title: String = "Showing"
    var showsResolvedLabel: Bool = true

    @State private var showingCustomRange = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            if showsResolvedLabel {
                FilterRowLabel(
                    title: title,
                    detail: dateRangeContext.rangeLabel(earliest: earliestDate)
                )
            }

            TimeRangePillPicker(
                options: HealthDateRangeContext.pickerOptions,
                selected: $dateRangeContext.selectedRange,
                onCustomTap: {
                    showingCustomRange = true
                }
            )
        }
        .sheet(isPresented: $showingCustomRange) {
            HealthCustomRangeSheet(
                range: $dateRangeContext.customRange,
                earliestSelectableDate: earliestDate
            ) {
                dateRangeContext.selectedRange = .custom
            }
        }
    }
}

struct HealthDateRangeToolbarMenu: View {
    @EnvironmentObject private var dateRangeContext: HealthDateRangeContext

    let earliestDate: Date?

    @State private var showingCustomRange = false

    var body: some View {
        Menu {
            ForEach(HealthDateRangeContext.pickerOptions) { option in
                Button {
                    if option == .custom {
                        showingCustomRange = true
                    } else {
                        dateRangeContext.selectedRange = option
                    }
                    Haptics.selection()
                } label: {
                    if dateRangeContext.selectedRange == option {
                        Label(option.shortLabel, systemImage: "checkmark")
                    } else {
                        Text(option.shortLabel)
                    }
                }
            }

            if dateRangeContext.selectedRange == .custom {
                Divider()

                Button("Edit custom range") {
                    showingCustomRange = true
                    Haptics.selection()
                }
            }
        } label: {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: "calendar")
                Text(dateRangeContext.selectedRange.shortLabel)
            }
            .font(Theme.Typography.captionBold)
            .foregroundStyle(Theme.Colors.textPrimary)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingCustomRange) {
            HealthCustomRangeSheet(
                range: $dateRangeContext.customRange,
                earliestSelectableDate: earliestDate
            ) {
                dateRangeContext.selectedRange = .custom
            }
        }
        .accessibilityLabel("Adjust date range")
        .accessibilityValue(dateRangeContext.rangeLabel(earliest: earliestDate))
    }
}

private enum HealthDateRangeFormatters {
    static let mediumDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}

/// Recovery actions shared by Health screens when a selected range has no samples.
struct HealthEmptyStateActions: View {
    @EnvironmentObject private var dateRangeContext: HealthDateRangeContext

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            if dateRangeContext.selectedRange != .allTime {
                AppPillButton(title: "View all time", systemImage: "calendar", variant: .accent) {
                    dateRangeContext.selectedRange = .allTime
                    Haptics.selection()
                }
            }

            NavigationLink {
                HealthPermissionAuditView()
            } label: {
                Label("Review Health access", systemImage: "heart.text.square")
                    .font(Theme.Typography.subheadlineStrong)
                    .foregroundStyle(Theme.Colors.accent)
                    .frame(minHeight: Theme.Layout.minimumTapTarget)
            }
            .buttonStyle(AppInteractionButtonStyle())
        }
    }
}

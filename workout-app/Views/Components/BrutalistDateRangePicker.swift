import SwiftUI

/// A range field that opens a pair of graphical calendars.
struct BrutalistDateRangePickerRow: View {
    let title: String
    @Binding var startDate: Date
    @Binding var endDate: Date
    let earliestSelectableDate: Date?
    let latestSelectableDate: Date

    @State private var showingSheet = false

    var body: some View {
        Button {
            showingSheet = true
            Haptics.selection()
        } label: {
            HStack(spacing: Theme.Spacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(Theme.Typography.metricLabel)
                        .foregroundStyle(Theme.Colors.textTertiary)

                    Text(rangeLabel)
                        .font(Theme.Typography.callout)
                        .foregroundStyle(Theme.Colors.textPrimary)
                }

                Spacer(minLength: 0)

                Image(systemName: "calendar")
                    .font(Theme.Typography.subheadlineBold)
                    .foregroundStyle(Theme.Colors.accent)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(Theme.Colors.surfaceRaised)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(Theme.Colors.border.opacity(0.5), lineWidth: 1)
                    )
            }
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.vertical, Theme.Spacing.md)
            .glassBackground(cornerRadius: Theme.CornerRadius.medium, elevation: 1)
        }
        .buttonStyle(AppInteractionButtonStyle())
        .sheet(isPresented: $showingSheet) {
            BrutalistDateRangeSheet(
                title: title,
                startDate: $startDate,
                endDate: $endDate,
                earliestSelectableDate: earliestSelectableDate,
                latestSelectableDate: latestSelectableDate
            )
        }
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(rangeLabel))
    }

    private var rangeLabel: String {
        let start = startDate.formatted(.dateTime.month(.abbreviated).day().year())
        let end = endDate.formatted(.dateTime.month(.abbreviated).day().year())
        return "\(start) to \(end)"
    }
}

struct BrutalistDateRangeSheet: View {
    let title: String
    @Binding var startDate: Date
    @Binding var endDate: Date
    let earliestSelectableDate: Date?
    let latestSelectableDate: Date

    var body: some View {
        CalendarRangeEditor(
            title: title, start: startDate, end: endDate,
            earliest: earliestSelectableDate, latest: latestSelectableDate
        ) { start, end in
            startDate = start
            endDate = end
        }
    }
}

/// Edit calendar days locally. Health includes the last day through 23:59:59,
/// while training screens take both endpoints at the start of their day.
struct CalendarRangeEditor: View {
    let title: String
    let earliestSelectableDate: Date?
    let latestSelectableDate: Date
    let onApply: (Date, Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var pickingEnd = false
    @State private var startDate: Date
    @State private var endDate: Date

    init(title: String, start: Date, end: Date, earliest: Date?, latest: Date, onApply: @escaping (Date, Date) -> Void) {
        let calendar = Calendar.current
        let upper = calendar.startOfDay(for: latest)
        let lower = earliest.map { min(upper, calendar.startOfDay(for: $0)) }
        let first = min(upper, max(lower ?? .distantPast, calendar.startOfDay(for: start)))
        self.title = title
        self.earliestSelectableDate = lower
        self.latestSelectableDate = latest
        self.onApply = onApply
        _startDate = State(initialValue: first)
        _endDate = State(initialValue: max(first, min(upper, calendar.startOfDay(for: end))))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AdaptiveBackground()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                        let days = Calendar.current.dateComponents([.day], from: startDate, to: endDate).day ?? 0
                        SectionHeading(title: SharedFormatters.count(days + 1, "day"))

                        let layout = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(spacing: Theme.Spacing.sm))
                            : AnyLayout(HStackLayout(spacing: Theme.Spacing.sm))
                        layout {
                            dateButton("Start", date: startDate, isEnd: false)
                            dateButton("End", date: endDate, isEnd: true)
                        }

                        DatePicker(
                            pickingEnd ? "End" : "Start",
                            selection: pickingEnd ? $endDate : $startDate,
                            in: (pickingEnd ? startDate : earliestSelectableDate ?? .distantPast)...latestSelectableDate,
                            displayedComponents: .date
                        )
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .tint(Theme.Colors.accent)
                        .id(pickingEnd)
                        .padding(.horizontal, Theme.Spacing.xs)
                        .softCard()
                    }
                    .padding(.horizontal, Theme.Layout.screenGutter)
                    .padding(.vertical, Theme.Spacing.md)
                    .contentColumn(maxWidth: 640)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .cancellationAction) {
                    AppToolbarButton(title: "Cancel", systemImage: "xmark", variant: .subtle) {
                        dismiss()
                    }
                }

                AppToolbarItem(placement: .confirmationAction) {
                    AppToolbarButton(title: "Apply", systemImage: "checkmark", variant: .accent) {
                        let calendar = Calendar.current
                        let start = calendar.startOfDay(for: startDate)
                        onApply(start, max(start, calendar.startOfDay(for: endDate)))
                        Haptics.selection()
                        dismiss()
                    }
                }
            }
            .onChange(of: startDate) { _, newValue in
                if endDate < newValue {
                    endDate = newValue
                }
            }
        }
        .presentationDetents([.large])
    }

    private func dateButton(_ title: String, date: Date, isEnd: Bool) -> some View {
        let active = pickingEnd == isEnd
        return Button {
            pickingEnd = isEnd
            Haptics.selection()
        } label: {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                HStack {
                    Text(title)
                        .font(Theme.Typography.captionBold)
                    Spacer()
                    if active {
                        Image(systemName: "calendar")
                            .font(Theme.Iconography.small)
                            .accessibilityHidden(true)
                    }
                }
                Text(date.formatted(date: .abbreviated, time: .omitted))
                    .font(Theme.Typography.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(active ? Theme.Colors.accent : Theme.Colors.textSecondary)
            .padding(Theme.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .statChipChrome(tint: Theme.Colors.accent, isSelected: active)
            .contentShape(.rect)
        }
        .buttonStyle(AppInteractionButtonStyle())
        .accessibilityLabel(title)
        .accessibilityValue(date.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

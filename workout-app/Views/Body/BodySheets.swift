import SwiftUI

struct BodyComparisonStartSheet: View {
    let calendar: Calendar
    let allowedDates: ClosedRange<Date>
    let hasStart: Bool
    let onSave: (Date?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection: Date

    init(series: BodySeries, start: Date?, onSave: @escaping (Date?) -> Void) {
        let calendar = series.calendar
        let today = calendar.startOfDay(for: Date())
        let earliest = min(series.grid.first?.day ?? today, start ?? today, today)
        let latest = min(series.latest?.day ?? today, today)
        let suggested = calendar.date(byAdding: .month, value: -3, to: latest) ?? latest
        self.calendar = calendar
        self.allowedDates = earliest...today
        self.hasStart = start != nil
        self.onSave = onSave
        _selection = State(initialValue: min(max(start ?? suggested, earliest), today))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Start date", selection: $selection, in: allowedDates, displayedComponents: .date)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .accessibilityIdentifier("body-comparison-date-picker")
                } footer: {
                    Text("Uses the first weigh-in on or after your start date.")
                }
                if hasStart {
                    Button("Clear start date", role: .destructive) {
                        onSave(nil)
                        dismiss()
                    }
                    .accessibilityIdentifier("body-clear-comparison-start")
                }
            }
            .environment(\.calendar, calendar)
            .environment(\.timeZone, calendar.timeZone)
            .navigationTitle("Comparison start date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .cancellationAction) {
                    AppToolbarButton(title: "Cancel", systemImage: "xmark", variant: .subtle) { dismiss() }
                }
                AppToolbarItem(placement: .confirmationAction) {
                    AppToolbarButton(title: "Save", systemImage: "checkmark", variant: .accent) {
                        onSave(selection)
                        dismiss()
                    }
                    .accessibilityIdentifier("body-save-comparison-start")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Goal

struct BodyGoalSheet: View {
    let trend: Double?
    let currentGoal: Double?
    let onSave: (Double) -> Void
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    private var goal: Double? {
        Double(text.replacingOccurrences(of: ",", with: "."))
    }

    private var validationMessage: String? {
        guard let goal else { return nil }
        guard let trend else { return nil }
        if goal < trend * 0.5 || goal > trend * 1.5 {
            return "Enter \(BodyFormat.number(trend * 0.5))–\(BodyFormat.number(trend * 1.5)) lb."
        }
        if abs(goal - trend) / trend > 0.2 { return "Goal is over 20% from your moving average." }
        return nil
    }

    private var canSave: Bool {
        guard let goal, goal > 0 else { return false }
        guard let trend else { return true }
        return goal >= trend * 0.5 && goal <= trend * 1.5
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text("Goal weight")
                            .font(Theme.Typography.screenTitle)
                            .foregroundStyle(Theme.Colors.textPrimary)
                        if let trend {
                            Text("Moving average \(BodyFormat.weight(trend))")
                                .font(Theme.Typography.subheadline)
                                .foregroundStyle(Theme.Colors.textSecondary)
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
                        TextField("Goal", text: $text)
                            .font(Theme.Typography.metricLarge)
                            .keyboardType(.decimalPad)
                            .accessibilityLabel("Goal weight in pounds")
                            .accessibilityIdentifier("body-goal-input")
                        Text("lb")
                            .font(Theme.Typography.title3)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .padding(.horizontal, Theme.Spacing.lg)
                    .frame(minHeight: 64)
                    .softCard(cornerRadius: Theme.CornerRadius.large)
                    if let goal, let trend, canSave {
                        Label(
                            "\(BodyFormat.signedWeight(goal - trend)) from your moving average",
                            systemImage: "target"
                        )
                        .font(Theme.Typography.subheadlineStrong)
                        .foregroundStyle(BodyFormat.weightTint)
                        .contentTransition(.numericText())
                    }

                    if let validationMessage {
                        Text(validationMessage)
                            .font(Theme.Typography.subheadline)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    AppPrimaryButton(title: "Save goal", isEnabled: canSave) {
                        guard let goal else { return }
                        onSave(goal)
                        dismiss()
                    }

                    Button(role: currentGoal == nil ? nil : .destructive) {
                        if currentGoal != nil { onRemove() }
                        dismiss()
                    } label: {
                        Text("Track without a goal")
                            .font(Theme.Typography.subheadlineStrong)
                            .foregroundStyle(currentGoal == nil ? Theme.Colors.textSecondary : Theme.Colors.error)
                            .frame(maxWidth: .infinity, minHeight: Theme.Layout.minimumTapTarget)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("body-track-without-goal")
                }
                .padding(.horizontal, Theme.Layout.screenGutter)
                .padding(.top, Theme.Spacing.md)
            }
            .background(AdaptiveBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .cancellationAction) {
                    AppToolbarButton(title: "Cancel", systemImage: "xmark", variant: .subtle) { dismiss() }
                }
            }
            .onAppear {
                if let currentGoal { text = BodyFormat.number(currentGoal) }
            }
        }
        .presentationDetents([.medium, .large])
    }

}

// MARK: - Day

/// The average and recorded weigh-ins for a day.
struct BodyDayDetail: View {
    @EnvironmentObject private var store: BodyStore
    @State private var date: Date
    @State private var editRequest: BodyWeighInRequest?

    init(date: Date) {
        _date = State(initialValue: date)
    }

    private var series: BodySeries { store.weight }

    var body: some View {
        ScrollView {
            if let day = series.gridDay(at: series.dayIndex(for: date)), day.hasReading {
                dayContent(day)
                    .padding(.horizontal, Theme.Layout.screenGutter)
                    .padding(.vertical, Theme.Spacing.md)
            } else {
                ContentUnavailableView("No weigh-ins on this day", systemImage: "scalemass")
            }
        }
        .background(AdaptiveBackground())
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editRequest) { request in
            BodyWeighInEditor(request: request) { date = $0 }
        }
    }

    private func dayContent(_ day: BodyTrendDay) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            VStack(alignment: .leading, spacing: 2) {
                Text(BodyFormat.weekdayDate(day.day))
                    .font(Theme.Typography.screenTitle)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text("Moving average \(BodyFormat.weight(day.trend))")
                    .font(Theme.Typography.callout)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            BodyReadingList(readings: series.readings(on: day), representative: day.readingID) {
                editRequest = .edit($0)
            }
        }
    }
}

private struct BodyReadingList: View {
    let readings: [BodyRawSample]
    let representative: UUID?
    let onEdit: (BodyRawSample) -> Void

    @EnvironmentObject private var store: BodyStore

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(readings.enumerated()), id: \.element.id) { index, reading in
                Button {
                    onEdit(reading)
                } label: {
                    readingRow(reading, isRepresentative: readings.count > 1 && reading.id == representative)
                        .ledgerRow(showsRule: index > 0, verticalPadding: Theme.Spacing.sm)
                        .frame(minHeight: Theme.Layout.minimumTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Edit this weigh-in")
                .accessibilityIdentifier("body-edit-recorded-weigh-in")
            }
        }
    }

    private func readingRow(_ reading: BodyRawSample, isRepresentative: Bool) -> some View {
        let entry = store.savedWeighIn(id: reading.id)
        let source = if let entry, entry.overridesHealthReading {
            "Edited here"
        } else if entry?.isHealthCorrection == false {
            "Logged here"
        } else {
            "Apple Health"
        }
        return HStack(spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(reading.timestamp.formatted(date: .omitted, time: .shortened))
                    .font(Theme.Typography.callout)
                Text(isRepresentative ? "\(source) · Used in average" : source)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            Spacer(minLength: Theme.Spacing.sm)
            Text(BodyFormat.weight(reading.value))
                .font(Theme.Typography.numberSmall)
            Image(systemName: "pencil")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
                .accessibilityHidden(true)
        }
        .foregroundStyle(Theme.Colors.textPrimary)
    }
}

// MARK: - Month

private struct BodyMonthDetail: View {
    let start: Date

    @EnvironmentObject private var store: BodyStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selection: BodyTrendDay?
    @State private var editRequest: BodyWeighInRequest?

    var body: some View {
        ScrollView {
            let series = store.weight
            if let month = series.calendar.dateInterval(of: .month, for: start) {
                let readings = series.readings.filter { $0.timestamp >= month.start && $0.timestamp < month.end }
                if readings.isEmpty {
                    ContentUnavailableView("No weigh-ins this month", systemImage: "scalemass")
                } else {
                    monthContent(month, series: series, readings: readings)
                        .padding(.horizontal, Theme.Layout.screenGutter)
                        .padding(.vertical, Theme.Spacing.md)
                        .contentColumn()
                }
            }
        }
        .background(AdaptiveBackground())
        .navigationTitle(start.formatted(.dateTime.month(.wide).year()))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("body-month-detail")
        .sheet(item: $editRequest) { request in
            BodyWeighInEditor(request: request)
        }
        .onChange(of: store.snapshot.revision) { _, _ in selection = nil }
    }

    private func monthContent(_ month: DateInterval, series: BodySeries, readings: [BodyRawSample]) -> some View {
        let groups = Dictionary(grouping: readings) { series.calendar.startOfDay(for: $0.timestamp) }
        let dates = groups.keys.sorted(by: >)

        return LazyVStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            if let lastDay = series.calendar.date(byAdding: .day, value: -1, to: month.end) {
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    BodyChartReadout(
                        series: series, selection: selection,
                        summary: SharedFormatters.count(readings.count, "weigh-in")
                    )
                    BodyTrendChart(
                        series: series,
                        domain: month.start...lastDay,
                        showsReadings: true,
                        goal: nil,
                        workoutDays: [],
                        tint: BodyFormat.weightTint,
                        height: 180,
                        xAxisDateFormat: .dateTime.day(),
                        selection: $selection
                    )
                }
                .padding(Theme.Spacing.md)
                .softCard()
            }

            if let low = readings.map(\.value).min(), let high = readings.map(\.value).max(),
               let stats = series.stats(in: month) {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.md))
                    : AnyLayout(HStackLayout(spacing: Theme.Spacing.md))
                layout {
                    monthMetric("Lowest", value: low)
                    monthMetric("Highest", value: high)
                    monthMetric("Daily average", value: stats.average)
                }
            }

            ForEach(dates, id: \.self) { date in
                if let dayReadings = groups[date] {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text(BodyFormat.weekdayDate(date, calendar: series.calendar))
                            .font(Theme.Typography.headline)
                            .accessibilityAddTraits(.isHeader)
                        BodyReadingList(
                            readings: dayReadings,
                            representative: series.gridDay(at: series.dayIndex(for: date))?.readingID
                        ) {
                            editRequest = .edit($0)
                        }
                    }
                    .padding(Theme.Spacing.md)
                    .softCard(cornerRadius: Theme.CornerRadius.large)
                }
            }
        }
        .foregroundStyle(Theme.Colors.textPrimary)
    }

    private func monthMetric(_ title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(title)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
            Text(BodyFormat.weight(value)).font(Theme.Typography.title3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Method

struct BodyMethodSheet: View {
    let ignoredReadingCount: Int
    @Environment(\.dismiss) private var dismiss

    private let entries: [(String, String)] = [
        ("Moving average", "Recent readings count more."),
        ("Weekly change", "The log uses readings through each entry’s date."),
        ("Usual range", "The shaded band shows typical variation in readings."),
        ("Gaps", "Thin lines connect readings more than two weeks apart.")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    Text("Chart details")
                        .font(Theme.Typography.screenTitle)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.0)
                                    .font(Theme.Typography.headline)
                                    .foregroundStyle(Theme.Colors.textPrimary)
                                Text(entry.1)
                                    .font(Theme.Typography.callout)
                                    .foregroundStyle(Theme.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .ledgerRow(showsRule: index > 0)
                            .accessibilityElement(children: .combine)
                        }
                    }

                    if ignoredReadingCount > 0 {
                        Text("\(SharedFormatters.count(ignoredReadingCount, "reading")) outside the supported range.")
                            .font(Theme.Typography.subheadline)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, Theme.Layout.screenGutter)
                .padding(.vertical, Theme.Spacing.md)
            }
            .background(AdaptiveBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .confirmationAction) {
                    AppToolbarButton(title: "Done", systemImage: "checkmark", variant: .accent) { dismiss() }
                }
            }
        }
    }
}

// MARK: - Logbook

struct BodyReadingsLog: View {
    @EnvironmentObject private var store: BodyStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var page: Page = .overview
    @State private var months: [Month] = []

    private enum Page: String, CaseIterable {
        case overview = "Overview"
        case stats = "More stats"
    }

    private struct Month: Identifiable {
        let start: Date
        let entries: [BodyLogbookEntry]
        var id: Date { start }
    }

    private static let durationFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.year, .month, .weekOfMonth, .day]
        formatter.maximumUnitCount = 1
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Log columns", selection: $page) {
                    ForEach(Page.allCases, id: \.self) { page in
                        Text(page.rawValue).tag(page)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Theme.Layout.screenGutter)
                .padding(.vertical, Theme.Spacing.sm)

                ScrollView {
                    LazyVStack(spacing: Theme.Spacing.md) {
                        ForEach(months) { month in
                            monthCard(month)
                        }
                    }
                    .padding(.horizontal, Theme.Layout.screenGutter)
                    .padding(.vertical, Theme.Spacing.sm)
                    .frame(maxWidth: Theme.Layout.maxContentWidth)
                    .frame(maxWidth: .infinity)
                }
            }
            .background(AdaptiveBackground())
            .navigationTitle("Weigh-in log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .confirmationAction) {
                    AppToolbarButton(title: "Done", systemImage: "checkmark", variant: .accent) { dismiss() }
                }
            }
        }
        .accessibilityIdentifier("body-measurement-history")
        .task(id: store.snapshot.revision) {
            let series = store.weight
            let groups = Dictionary(grouping: series.logbookEntries) { entry in
                series.calendar.dateInterval(of: .month, for: entry.day.day)?.start ?? entry.day.day
            }
            months = groups
                .map { Month(start: $0.key, entries: Array($0.value.reversed())) }
                .sorted { $0.start > $1.start }
        }
    }

    private func monthCard(_ month: Month) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink {
                BodyMonthDetail(start: month.start)
            } label: {
                HStack {
                    Text(month.start.formatted(.dateTime.month(.wide).year()))
                        .font(Theme.Typography.title4)
                    Spacer()
                    if !dynamicTypeSize.isAccessibilitySize, month.entries.count > 1 {
                        Sparkline(values: month.entries.reversed().map { $0.day.trend }, tint: BodyFormat.weightTint)
                            .frame(width: 66, height: 20)
                            .padding(.trailing, Theme.Spacing.sm)
                    }
                    Image(systemName: "chevron.right")
                        .font(Theme.Typography.captionBold)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, Theme.Spacing.md)
                .frame(minHeight: Theme.Layout.minimumTapTarget)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("body-weigh-in-month")

            Rectangle().fill(Theme.Colors.rule).frame(height: 1)

            if !dynamicTypeSize.isAccessibilitySize {
                tableHeader
                    .padding(.vertical, Theme.Spacing.sm)
            }

            ForEach(Array(month.entries.enumerated()), id: \.element.id) { index, entry in
                NavigationLink {
                    BodyDayDetail(date: entry.day.day)
                } label: {
                    entryRow(entry)
                        .ledgerRow(showsRule: index > 0, verticalPadding: Theme.Spacing.sm)
                        .frame(minHeight: Theme.Layout.minimumTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(PressableCardButtonStyle())
                .accessibilityLabel(entryLabel(entry))
            }
        }
        .foregroundStyle(Theme.Colors.textPrimary)
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.bottom, Theme.Spacing.sm)
        .softCard(cornerRadius: Theme.CornerRadius.large)
    }

    private var tableHeader: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Text("Date").frame(width: 38, alignment: .leading)
            switch page {
            case .overview:
                column(Text("Weight\n(lb)"))
                column(Text("Moving\navg.").accessibilityLabel("Moving avg."))
                column(Text("Rate\n(lb/week)").accessibilityLabel("Weekly rate, lb/week"))
            case .stats:
                column(Text("Lowest\nsince").accessibilityLabel("Lowest since"))
                column(Text("Highest\nsince").accessibilityLabel("Highest since"))
                column(Text("7-day\naverage").accessibilityLabel("7-day average"))
            }
        }
        .font(Theme.Typography.caption2)
        .foregroundStyle(Theme.Colors.textSecondary)
        .multilineTextAlignment(.trailing)
        .lineLimit(2)
    }

    @ViewBuilder
    private func entryRow(_ entry: BodyLogbookEntry) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            entryValues(entry)
            if page == .overview,
               let direction = entry.milestone ?? entry.comparisonMilestone,
               let title = comparisonLabel(entry, direction: direction) {
                Label(title, systemImage: "flag.fill")
                    .font(Theme.Typography.caption2Bold)
                    .foregroundStyle(tint(direction))
                    .padding(.horizontal, Theme.Spacing.sm)
                    .padding(.vertical, Theme.Spacing.xs)
                    .background(tint(direction).opacity(0.12), in: Capsule())
            }
        }
    }

    @ViewBuilder
    private func entryValues(_ entry: BodyLogbookEntry) -> some View {
        let day = entry.day
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(BodyFormat.weekdayDate(day.day)).font(Theme.Typography.headline)
                switch page {
                case .overview:
                    Text("Weight \(numberText(day.reading)) lb · Moving average \(BodyFormat.weight(day.trend))")
                    weeklyChange(entry.weeklyChange, showUnit: true)
                case .stats:
                    if let low = comparisonLabel(entry, direction: .low) { Text(low) }
                    if let high = comparisonLabel(entry, direction: .high) { Text(high) }
                    if let average = entry.sevenDayAverage { Text("7-day average · \(BodyFormat.weight(average))") }
                }
            }
            .font(Theme.Typography.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: Theme.Spacing.sm) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(day.day.formatted(.dateTime.day()))
                        .font(Theme.Typography.subheadlineStrong)
                    Text(day.day.formatted(.dateTime.weekday(.abbreviated)))
                        .font(Theme.Typography.caption2)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .frame(width: 38, alignment: .leading)

                switch page {
                case .overview:
                    column(Text(numberText(day.reading)).font(Theme.Typography.callout))
                    column(Text(BodyFormat.number(day.trend))
                        .font(Theme.Typography.callout)
                        .foregroundStyle(Theme.Colors.textSecondary))
                    column(weeklyChange(entry.weeklyChange, showUnit: false))

                case .stats:
                    column(comparisonCell(entry, direction: .low))
                    column(comparisonCell(entry, direction: .high))
                    column(Text(numberText(entry.sevenDayAverage)).font(Theme.Typography.callout))
                }
            }
            .monospacedDigit()
        }
    }

    private func column<Content: View>(_ content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder
    private func weeklyChange(_ value: Double?, showUnit: Bool) -> some View {
        if let value {
            let rounded = (value * 10).rounded() / 10
            let color = rounded == 0 ? Theme.Colors.textSecondary : tint(rounded < 0 ? .low : .high)
            HStack(spacing: 3) {
                if rounded != 0 {
                    Image(systemName: rounded < 0 ? "arrow.down" : "arrow.up")
                }
                Text(BodyFormat.number(abs(rounded)) + (showUnit ? " lb/week" : ""))
            }
            .font(Theme.Typography.captionBold)
            .foregroundStyle(color)
            .padding(.horizontal, Theme.Spacing.xs)
            .padding(.vertical, 4)
            .background(color.opacity(rounded == 0 ? 0 : 0.12), in: RoundedRectangle(cornerRadius: Theme.CornerRadius.small))
        } else {
            Text("—")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
    }

    @ViewBuilder
    private func comparisonCell(_ entry: BodyLogbookEntry, direction: BodyLogbookEntry.Milestone) -> some View {
        if entry.milestone == direction {
            Label("All time", systemImage: "flag.fill")
                .font(Theme.Typography.captionBold)
                .foregroundStyle(tint(direction))
        } else if let previous = comparison(for: entry, direction: direction) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(previous.day.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year(.twoDigits)))
                    .font(Theme.Typography.captionBold)
                    .foregroundStyle(entry.comparisonMilestone == direction ? tint(direction) : Theme.Colors.textPrimary)
                Text(Self.durationFormatter.string(from: previous.day, to: entry.day.day) ?? "")
                    .font(Theme.Typography.caption2)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        } else {
            Text("—")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
    }

    private func comparison(for entry: BodyLogbookEntry, direction: BodyLogbookEntry.Milestone) -> BodyTrendDay? {
        direction == .low ? entry.previousLower : entry.previousHigher
    }

    private func comparisonLabel(_ entry: BodyLogbookEntry, direction: BodyLogbookEntry.Milestone) -> String? {
        if entry.milestone == direction { return milestoneLabel(direction) }
        guard let previous = comparison(for: entry, direction: direction) else { return nil }
        let date = BodyFormat.shortDate(previous.day, calendar: store.weight.calendar)
        return "\(direction == .low ? "Lowest" : "Highest") since \(date)"
    }

    private func numberText(_ value: Double?) -> String {
        value.map { BodyFormat.number($0) } ?? "—"
    }

    private func tint(_ milestone: BodyLogbookEntry.Milestone) -> Color {
        milestone == .low ? Theme.Colors.gold : Theme.Colors.plateBlue
    }

    private func milestoneLabel(_ milestone: BodyLogbookEntry.Milestone) -> String {
        milestone == .low ? "All-time low" : "All-time high"
    }

    private func entryLabel(_ entry: BodyLogbookEntry) -> String {
        let day = entry.day
        let date = BodyFormat.weekdayDate(day.day)
        let fields: [String?]
        switch page {
        case .overview:
            fields = [
                day.reading.map { "Weight \(BodyFormat.weight($0))" },
                "Moving average \(BodyFormat.weight(day.trend))",
                entry.weeklyChange.map { "\(BodyFormat.signedWeight($0)) per week" },
                (entry.milestone ?? entry.comparisonMilestone).flatMap { comparisonLabel(entry, direction: $0) }
            ]
        case .stats:
            fields = [
                comparisonLabel(entry, direction: .low),
                comparisonLabel(entry, direction: .high),
                entry.sevenDayAverage.map { "7-day average \(BodyFormat.weight($0))" }
            ]
        }
        return ([date] + fields).compactMap { $0 }.joined(separator: ", ")
    }
}

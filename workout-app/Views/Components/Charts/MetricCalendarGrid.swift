import SwiftUI

/// A fixed-height calendar keeps weekday labels readable even when viewing six months.
/// The entire grid is one adjustable control, so a tiny square is never the only target.
struct MetricCalendarGrid: View {
    let metric: HealthMetric
    let analysis: MetricSeriesAnalysis
    var domain: ClosedRange<Date>?
    var maxWeeks: Int = 26

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selection: Date?
    private var calendar: Calendar { .current }
    private let gap: CGFloat = 3
    private let rowHeight: CGFloat = 18

    private struct Cell: Identifiable {
        let date: Date
        let value: Double?
        let isToday: Bool
        let inRange: Bool
        var id: Date { date }
    }

    var body: some View {
        let cells = buildDays()
        let days = cells.filter(\.inRange)
        let selected = days.first { $0.date == selection }
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            SectionHeading(title: "Daily history", subtitle: coverageSentence)

            if let first = days.first, let last = days.last {
                HStack {
                    Text(first.date.formatted(date: .abbreviated, time: .omitted))
                    Spacer(minLength: Theme.Spacing.sm)
                    Text(last.date.formatted(date: .abbreviated, time: .omitted))
                        .multilineTextAlignment(.trailing)
                }
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)

                grid(cells, selected: selected)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(metric.title) daily history")
                    .accessibilityValue(selected.map(reading) ?? coverageSentence)
                    .accessibilityHint("Swipe up or down to inspect individual days.")
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: step(1, through: days)
                        case .decrement: step(-1, through: days)
                        @unknown default: break
                        }
                    }

                legend
                HStack(spacing: Theme.Spacing.xs) {
                    Button { step(-1, through: days) } label: {
                        arrow("chevron.backward")
                    }
                    .accessibilityLabel("Previous day")
                    .disabled(selected?.date == first.date)

                    Text(selected.map(reading) ?? "Tap a day to see its value")
                        .font(Theme.Typography.footnoteStrong)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)

                    Button { step(1, through: days) } label: {
                        arrow("chevron.forward")
                    }
                    .accessibilityLabel("Next day")
                    .disabled(selected?.date == last.date)
                }
                .buttonStyle(AppInteractionButtonStyle())
                .background(Theme.Colors.panelInset, in: RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            } else {
                Text("No recorded days in this range.")
                    .font(Theme.Typography.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .onChange(of: domain) { selection = nil }
    }

    private func arrow(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(Theme.Iconography.mediumStrong)
            .foregroundStyle(Theme.Colors.accent)
            .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
            .contentShape(.rect)
    }

    private func step(_ offset: Int, through days: [Cell]) {
        let index = days.firstIndex { $0.date == selection } ?? (offset > 0 ? -1 : days.count)
        guard days.indices.contains(index + offset) else { return }
        select(days[index + offset])
    }

    private func select(_ cell: Cell) {
        guard cell.inRange, cell.date != selection else { return }
        selection = cell.date
        Haptics.selection()
    }

    private func reading(_ cell: Cell) -> String {
        let date = cell.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        let value = cell.value.map(metric.formatWithUnit) ?? "No data"
        return "\(date) · \(value)"
    }

    private var coverageSentence: String {
        let recorded = analysis.samples.count
        let total = max(analysis.calendarDayCount, recorded)
        return recorded == total ? "\(total) days recorded" : "\(recorded) of \(total) days recorded"
    }

    private func grid(_ cells: [Cell], selected: Cell?) -> some View {
        let weekCount = cells.count / 7
        let symbols = calendar.veryShortWeekdaySymbols
        let firstWeekday = calendar.firstWeekday
        return HStack(spacing: gap) {
            VStack(spacing: gap) {
                ForEach(0..<7, id: \.self) { offset in
                    Text(symbols[(firstWeekday - 1 + offset) % 7])
                        .font(Theme.Typography.caption2Bold)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .frame(width: 20, height: rowHeight)
                }
            }
            GeometryReader { proxy in
                let pitch = (proxy.size.width + gap) / CGFloat(max(weekCount, 1))
                let width = max(1, pitch - gap)
                HStack(spacing: gap) {
                    ForEach(0..<weekCount, id: \.self) { week in
                        VStack(spacing: gap) {
                            ForEach(0..<7, id: \.self) { weekday in
                                let cell = cells[week * 7 + weekday]
                                cellView(cell, width: width, isSelected: cell.date == selected?.date)
                            }
                        }
                    }
                }
                .contentShape(.rect)
                .onTapGesture(coordinateSpace: .local) { point in
                    let column = Int(point.x / pitch)
                    let row = Int(point.y / (rowHeight + gap))
                    let index = column * 7 + row
                    if cells.indices.contains(index) { select(cells[index]) }
                }
            }
        }
        .frame(height: rowHeight * 7 + gap * 6)
    }

    private var legend: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.md))
        return layout {
            HStack(spacing: 4) {
                Text("Lower")
                ForEach([0.18, 0.38, 0.62, 1.0], id: \.self) { level in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(metric.accentColor.opacity(level))
                        .frame(width: 12, height: 12)
                }
                Text("Higher")
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(Theme.Colors.decorativeSubtle, lineWidth: 1)
                    .frame(width: 12, height: 12)
                Text("No data")
            }
        }
        .font(Theme.Typography.caption2)
        .foregroundStyle(Theme.Colors.textSecondary)
    }

    private func cellView(_ cell: Cell, width: CGFloat, isSelected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(5, width * 0.24), style: .continuous)
        return shape
            .fill(fill(for: cell))
            .frame(width: width, height: rowHeight)
            .overlay {
                if cell.value == nil {
                    shape.strokeBorder(Theme.Colors.decorativeSubtle, lineWidth: 0.75)
                }
                if isSelected {
                    shape.strokeBorder(Theme.Colors.panel, lineWidth: 3)
                    shape.strokeBorder(Theme.Colors.ink, lineWidth: 1.5)
                } else if cell.isToday {
                    Circle().fill(Theme.Colors.ink).frame(width: 4, height: 4)
                        .overlay(Circle().stroke(Theme.Colors.panel, lineWidth: 1))
                }
            }
            .opacity(cell.inRange ? 1 : 0)
    }

    private func fill(for cell: Cell) -> Color {
        guard let value = cell.value else { return Theme.Colors.panelInset }
        let level: Double
        if let p25 = analysis.percentile25, let median = analysis.median, let p75 = analysis.percentile75 {
            switch value {
            case ..<p25: level = 0.18
            case ..<median: level = 0.38
            case ..<p75: level = 0.62
            default: level = 1.0
            }
        } else {
            level = 0.62
        }
        return metric.accentColor.opacity(level)
    }

    private func buildDays() -> [Cell] {
        guard let first = analysis.samples.first, let last = analysis.samples.last, maxWeeks > 0 else { return [] }
        let start = calendar.startOfDay(for: domain?.lowerBound ?? first.date)
        let end = calendar.startOfDay(for: domain?.upperBound ?? last.date)
        guard let firstWeek = calendar.dateInterval(of: .weekOfYear, for: start),
              let lastWeek = calendar.dateInterval(of: .weekOfYear, for: end) else { return [] }
        let weekSpan = calendar.dateComponents([.day], from: firstWeek.start, to: lastWeek.start).day ?? 0
        let count = min(maxWeeks, 1 + max(0, weekSpan / 7))
        guard let anchor = calendar.date(byAdding: .day, value: -7 * (count - 1), to: lastWeek.start) else { return [] }

        var lookup: [Date: Double] = [:]
        for sample in analysis.samples.reversed() {
            guard sample.date >= anchor else { break }
            lookup[calendar.startOfDay(for: sample.date)] = sample.value
        }
        return (0..<(count * 7)).map { offset in
            let date = calendar.date(byAdding: .day, value: offset, to: anchor) ?? anchor
            return Cell(date: date, value: lookup[date], isToday: calendar.isDateInToday(date), inRange: date >= start && date <= end)
        }
    }
}

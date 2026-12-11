import SwiftUI
import Charts

// MARK: - Weekly Activity Chart

struct PerformanceWeeklyCount: Identifiable {
    let weekStart: Date
    let count: Int
    var id: Date { weekStart }
}

struct PerformanceWeeklyChart: View {
    let weeks: [PerformanceWeeklyCount]
    @Binding var selectedWeekStart: Date?
    var averageOverride: Double?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var average: Double {
        if let averageOverride {
            return averageOverride
        }
        guard !weeks.isEmpty else { return 0 }
        return Double(weeks.map(\.count).reduce(0, +)) / Double(weeks.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                Text(inspectorText)
                    .font(Theme.Typography.captionStrong)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .contentTransition(.numericText())
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                Text("Avg \(String(format: "%.1f", average))/wk")
                    .font(Theme.Typography.captionBold)
                    .foregroundColor(Theme.Colors.accent)
            }

            Chart {
                ForEach(weeks) { week in
                    BarMark(
                        x: .value("Week", week.weekStart, unit: .weekOfYear),
                        y: .value("Workouts", week.count)
                    )
                    .foregroundStyle(Theme.accentGradient)
                    .cornerRadius(5)
                    .opacity(selectedWeekStart == nil || isSelected(week.weekStart) ? 1 : 0.28)

                    if isSelected(week.weekStart) {
                        RuleMark(x: .value("Selected week", week.weekStart, unit: .weekOfYear))
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                }

                RuleMark(y: .value("Average", average))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .foregroundStyle(Theme.Colors.textTertiary)
            }
            .chartXSelection(value: weekSelection)
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear, count: axisStride)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let countValue = value.as(Int.self) {
                            Text("\(countValue)")
                        }
                    }
                }
            }
            .chartPlotStyle { plotArea in
                plotArea.clipped()
            }
            .frame(height: Theme.ChartHeight.standard)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Weekly activity")
            .accessibilityValue(accessibilitySummary)
            .accessibilityHint("Swipe up or down to focus a week and its workouts.")
            .accessibilityAdjustableAction(adjustSelection)
        }
    }

    private var axisStride: Int {
        let labels = dynamicTypeSize.isAccessibilitySize ? 2.0 : 4.0
        return max(1, Int(ceil(Double(weeks.count) / labels)))
    }

    private var weekSelection: Binding<Date?> {
        Binding(
            get: { selectedWeekStart },
            set: { value in
                guard let value else {
                    selectedWeekStart = nil
                    return
                }
                let start = weeks.first {
                    Calendar.current.isDate($0.weekStart, equalTo: value, toGranularity: .weekOfYear)
                }?.weekStart
                if let start, start != selectedWeekStart {
                    selectedWeekStart = start
                    Haptics.selection()
                }
            }
        )
    }

    private var inspectorText: String {
        guard let selected = weeks.first(where: { isSelected($0.weekStart) }) else {
            return SharedFormatters.count(weeks.count, "calendar week")
        }
        return "\(selected.weekStart.formatted(.dateTime.month(.abbreviated).day())) · \(SharedFormatters.count(selected.count, "workout"))"
    }

    private func isSelected(_ date: Date) -> Bool {
        guard let selectedWeekStart else { return false }
        return Calendar.current.isDate(date, equalTo: selectedWeekStart, toGranularity: .weekOfYear)
    }

    private var accessibilitySummary: String {
        if let selectedWeekStart,
           let selected = weeks.first(where: { isSelected($0.weekStart) }) {
            return "Week of \(selectedWeekStart.formatted(date: .abbreviated, time: .omitted)), "
                + "\(selected.count) workouts."
        }
        return "\(weeks.reduce(0) { $0 + $1.count }) workouts across \(weeks.count) weeks."
    }

    private func adjustSelection(_ direction: AccessibilityAdjustmentDirection) {
        guard !weeks.isEmpty else { return }
        let currentIndex = selectedWeekStart.flatMap { selected in
            weeks.firstIndex {
                Calendar.current.isDate($0.weekStart, equalTo: selected, toGranularity: .weekOfYear)
            }
        }
        switch direction {
        case .increment:
            selectedWeekStart = weeks[min((currentIndex ?? -1) + 1, weeks.count - 1)].weekStart
        case .decrement:
            selectedWeekStart = weeks[max((currentIndex ?? weeks.count) - 1, 0)].weekStart
        @unknown default:
            return
        }
    }
}

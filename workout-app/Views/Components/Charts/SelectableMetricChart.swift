import Charts
import SwiftUI

struct SelectableMetricChart: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var scrollStart: Date?

    enum Style {
        case bars
        case line
        case points
        case step
    }

    let points: [MetricObservation]
    let style: Style
    let tint: Color
    let title: String
    let valueText: (Double) -> String
    @Binding var selectedDate: Date?

    var selectedObservation: MetricObservation? {
        guard let selectedDate else { return nil }
        return points.min {
            abs($0.date.timeIntervalSince(selectedDate)) <
                abs($1.date.timeIntervalSince(selectedDate))
        }
    }

    var body: some View {
        if points.isEmpty {
            Label("No recorded sessions in this range", systemImage: "chart.xyaxis.line")
                .font(Theme.Typography.callout)
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(maxWidth: .infinity, minHeight: Theme.ChartHeight.compact)
        } else {
            VStack(spacing: Theme.Spacing.sm) {
                chart
                inspectionBar
            }
            .onChange(of: points.first?.date) { scrollStart = nil }
            .onChange(of: points.last?.date) { scrollStart = nil }
        }
    }

    private var chart: some View {
        let selected = selectedObservation
        let bounds = yDomain
        return Chart {
            ForEach(points) { point in
                marks(for: point, selected: selected, floor: bounds.lowerBound)
            }
            if let selected {
                RuleMark(x: .value("Selected date", selected.date))
                    .foregroundStyle(tint.opacity(0.65))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                PointMark(
                    x: .value("Date", selected.date),
                    y: .value(title, selected.value)
                )
                .symbol { ChartFocusMarker(tint: tint) }
            }
        }
        .chartXSelection(value: $selectedDate)
        .chartScrollableAxes(isScrollable ? .horizontal : [])
        .chartXVisibleDomain(length: visibleDomainLength)
        .chartScrollPosition(x: Binding(
            get: { scrollStart ?? latestStart },
            set: { date in
                if isScrollable, scrollStart != date { scrollStart = date }
            }
        ))
        .chartYScale(domain: bounds)
        .chartXScale(range: .plotDimension(padding: 16))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: dynamicTypeSize.isAccessibilitySize ? 2 : 4)) { value in
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(date.formatted(.dateTime.month(.abbreviated).day()))
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.textTertiary)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: dynamicTypeSize.isAccessibilitySize ? 3 : 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                    .foregroundStyle(Theme.Colors.border)
                AxisValueLabel {
                    if let numeric = value.as(Double.self) {
                        Text(valueText(numeric))
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.textTertiary)
                    }
                }
            }
        }
        .chartPlotStyle { plotArea in
            plotArea.clipped()
        }
        .frame(height: Theme.ChartHeight.standard)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(accessibilitySummary)
        .accessibilityHint("Swipe up or down to inspect recorded sessions.")
        .accessibilityAdjustableAction(adjustSelection)
    }

    @ChartContentBuilder
    private func marks(for point: MetricObservation, selected: MetricObservation?, floor: Double) -> some ChartContent {
        switch style {
        case .bars:
            BarMark(
                x: .value("Date", point.date),
                y: .value(title, point.value)
            )
            .foregroundStyle(LinearGradient(
                colors: [tint, tint.opacity(0.68)], startPoint: .top, endPoint: .bottom
            ))
            .opacity(selected == nil || point.id == selected?.id ? 1 : 0.45)
            .cornerRadius(4)
        case .line:
            AreaMark(
                x: .value("Date", point.date),
                yStart: .value("Floor", floor),
                yEnd: .value(title, point.value)
            )
            .foregroundStyle(chartAreaGradient(tint))
            .interpolationMethod(.monotone)
            LineMark(
                x: .value("Date", point.date),
                y: .value(title, point.value)
            )
            .foregroundStyle(tint)
            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .interpolationMethod(.monotone)
            if points.count <= 40 || point.id == points.last?.id {
                PointMark(
                    x: .value("Date", point.date),
                    y: .value(title, point.value)
                )
                .foregroundStyle(tint)
                .symbolSize(point.id == points.last?.id ? 54 : 22)
            }
        case .points:
            PointMark(
                x: .value("Date", point.date),
                y: .value(title, point.value)
            )
            .foregroundStyle(tint)
            .symbolSize(48)
        case .step:
            LineMark(
                x: .value("Date", point.date),
                y: .value(title, point.value)
            )
            .foregroundStyle(tint)
            .interpolationMethod(.stepEnd)
            .lineStyle(StrokeStyle(lineWidth: 2.5, lineJoin: .round))
            PointMark(
                x: .value("Date", point.date),
                y: .value(title, point.value)
            )
            .foregroundStyle(tint)
            .symbol(.diamond)
            .symbolSize(54)
        }
    }

    private var latestStart: Date {
        guard let first = points.first, let last = points.last else { return .distantPast }
        return max(first.date, last.date.addingTimeInterval(-visibleDomainLength))
    }

    /// Give dense timelines precise one-session steps without requiring a drag.
    private var inspectionBar: some View {
        let selected = selectedObservation
        return HStack(spacing: Theme.Spacing.xs) {
            stepButton(previous: true, disabled: selected?.id == points.first?.id)
            if let selected {
                Button {
                    selectedDate = nil
                } label: {
                    HStack(spacing: 6) {
                        Text(selected.date.formatted(date: .abbreviated, time: .omitted))
                        Image(systemName: "xmark.circle.fill")
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: Theme.Layout.minimumTapTarget)
                    .contentShape(.rect)
                }
                .accessibilityLabel("Clear selection")
                .accessibilityValue(selected.date.formatted(date: .abbreviated, time: .omitted))
            } else {
                Text("Inspect a session")
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(maxWidth: .infinity)
            }
            stepButton(previous: false, disabled: selected?.id == points.last?.id)
        }
        .font(Theme.Typography.footnoteStrong)
        .foregroundStyle(Theme.Colors.accent)
        .multilineTextAlignment(.center)
        .buttonStyle(AppInteractionButtonStyle())
        .background(Theme.Colors.panelInset, in: RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
    }

    private func stepButton(previous: Bool, disabled: Bool) -> some View {
        Button {
            adjustSelection(previous ? .decrement : .increment)
            Haptics.selection()
        } label: {
            Image(systemName: previous ? "chevron.backward" : "chevron.forward")
                .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                .contentShape(.rect)
        }
        .disabled(disabled)
        .accessibilityLabel(previous ? "Previous session" : "Next session")
    }

    private var isScrollable: Bool {
        points.count > 20 && fullDomainLength > 180 * 86_400
    }

    private var fullDomainLength: TimeInterval {
        guard let first = points.first?.date, let last = points.last?.date else {
            return 86_400
        }
        return max(last.timeIntervalSince(first), 86_400)
    }

    private var visibleDomainLength: TimeInterval {
        isScrollable ? 180 * 86_400 : fullDomainLength
    }

    private var yDomain: ClosedRange<Double> {
        guard let minimum = points.map(\.value).min(),
              let maximum = points.map(\.value).max() else {
            return 0...1
        }
        if style == .bars {
            return 0...max(maximum * 1.12, 1)
        }
        if minimum == maximum {
            let padding = max(abs(minimum) * 0.08, 1)
            return max(0, minimum - padding)...(maximum + padding)
        }
        let padding = (maximum - minimum) * 0.14
        return max(0, minimum - padding)...(maximum + padding)
    }

    private var accessibilitySummary: String {
        guard let first = points.first, let latest = points.last else {
            return "No observations"
        }
        if let selectedObservation {
            return "Selected \(selectedObservation.date.formatted(date: .abbreviated, time: .omitted)), "
                + "\(valueText(selectedObservation.value)), \(selectedObservation.workoutName). "
                + "\(points.count) observations."
        }
        let best = points.max(by: { $0.value < $1.value }) ?? latest
        return "\(points.count) observations. First \(valueText(first.value)); " +
            "latest \(valueText(latest.value)); highest \(valueText(best.value))."
    }

    private func adjustSelection(_ direction: AccessibilityAdjustmentDirection) {
        guard !points.isEmpty else { return }
        let currentIndex = selectedObservation.flatMap { selected in
            points.firstIndex(where: { $0.id == selected.id })
        }
        let nextIndex: Int
        switch direction {
        case .increment:
            nextIndex = min((currentIndex ?? -1) + 1, points.count - 1)
        case .decrement:
            nextIndex = max((currentIndex ?? points.count) - 1, 0)
        @unknown default:
            return
        }
        let date = points[nextIndex].date
        selectedDate = date
        if isScrollable, let first = points.first?.date {
            let start = scrollStart ?? latestStart
            if date < start || date > start.addingTimeInterval(visibleDomainLength) {
                scrollStart = min(latestStart, max(first, date.addingTimeInterval(-visibleDomainLength / 2)))
            }
        }
    }
}

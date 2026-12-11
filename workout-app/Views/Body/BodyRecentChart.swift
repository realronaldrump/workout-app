import Charts
import SwiftUI

/// A compact view of the readings behind the overview's plain-language direction.
struct BodyRecentChart: View {
    let days: [BodyTrendDay]
    let domain: ClosedRange<Date>
    let rate: BodyRate?
    let calendar: Calendar

    @State private var selectedID: Int?

    private var selected: BodyTrendDay? {
        days.first { $0.id == selectedID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            plot
            if let selected, let reading = selected.reading {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                    Text(BodyFormat.weekdayDate(selected.day, calendar: calendar))
                    Spacer(minLength: 0)
                    Text(BodyFormat.weight(reading))
                        .monospacedDigit()
                        .foregroundStyle(BodyFormat.weightTint)
                }
                .font(Theme.Typography.footnoteStrong)
                .foregroundStyle(Theme.Colors.textPrimary)
            } else {
                Label("Tap or drag to inspect a weigh-in", systemImage: "hand.draw")
                    .font(Theme.Typography.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weight trend chart")
        .accessibilityValue(accessibilityValue)
        .accessibilityIdentifier("body-weight-chart")
        .accessibilityAdjustableAction { direction in
            guard !days.isEmpty else { return }
            let index = days.firstIndex { $0.id == selectedID } ?? days.count
            let next = min(max(index + (direction == .increment ? 1 : -1), 0), days.count - 1)
            selectedID = days[next].id
        }
        .onChange(of: days) { _, _ in selectedID = nil }
    }

    private var accessibilityValue: String {
        let count = SharedFormatters.count(days.count, "weigh-in")
        guard let selected, let reading = selected.reading else { return count }
        return "\(count). \(BodyFormat.weekdayDate(selected.day)), \(BodyFormat.weight(reading))"
    }

    private var plot: some View {
        let weightDomain = weightDomain
        return Chart {
            if let line = trendLine {
                ForEach(line) { point in
                    AreaMark(
                        x: .value("Date", point.date),
                        yStart: .value("Chart floor", weightDomain.lowerBound),
                        yEnd: .value("Trend", point.value)
                    )
                    .foregroundStyle(.linearGradient(
                        colors: [BodyFormat.weightTint.opacity(0.23), BodyFormat.weightTint.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                }
            }

            ForEach(days) { day in
                if let pounds = day.reading {
                    PointMark(x: .value("Date", day.day), y: .value("Weight", pounds))
                        .symbolSize(25)
                        .foregroundStyle(Theme.Colors.textSecondary.opacity(0.70))
                }
            }

            if let line = trendLine, let endpoint = line.last {
                ForEach(line) { point in
                    LineMark(x: .value("Date", point.date), y: .value("Trend", point.value))
                        .foregroundStyle(BodyFormat.weightTint)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                PointMark(x: .value("Date", endpoint.date), y: .value("Trend", endpoint.value))
                    .symbolSize(55)
                    .foregroundStyle(BodyFormat.weightTint)
            }
            if let selected, let reading = selected.reading {
                RuleMark(x: .value("Selected date", selected.day))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .foregroundStyle(BodyFormat.weightTint.opacity(0.65))
                PointMark(x: .value("Date", selected.day), y: .value("Selected weight", reading))
                    .symbol {
                        Circle()
                            .fill(BodyFormat.weightTint)
                            .overlay(Circle().strokeBorder(Theme.Colors.panel, lineWidth: 2))
                            .frame(width: 13, height: 13)
                    }
            }
        }
        .chartXScale(domain: domain, range: .plotDimension(startPadding: 5, endPadding: 5))
        .chartYScale(domain: weightDomain)
        .chartXAxis {
            AxisMarks(values: tickDates) { _ in
                AxisValueLabel(format: axisDateFormat)
                    .font(Theme.Typography.caption2)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Theme.Colors.rule.opacity(0.6))
                AxisValueLabel()
                    .font(Theme.Typography.caption2)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .frame(height: 144)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let frame = proxy.plotFrame {
                    let rect = geometry[frame]
                    Color.clear
                        .contentShape(.rect)
                        .simultaneousGesture(SpatialTapGesture().onEnded { value in
                            select(x: value.location.x - rect.minX, proxy: proxy, toggle: true)
                        })
                        .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            select(x: value.location.x - rect.minX, proxy: proxy, toggle: false)
                        })
                }
            }
        }
    }

    private func select(x: CGFloat, proxy: ChartProxy, toggle: Bool) {
        guard let date: Date = proxy.value(atX: x),
              let nearest = days.min(by: {
                  abs($0.day.timeIntervalSince(date)) < abs($1.day.timeIntervalSince(date))
              }) else { return }
        let next = toggle && nearest.id == selectedID ? nil : nearest.id
        guard next != selectedID else { return }
        selectedID = next
        Haptics.selection()
    }

    private var trendLine: [TimeSeriesPoint]? {
        guard let rate, !rate.isSteady || abs(rate.change) < 0.5,
              let last = days.last, let endWeight = rate.fittedWeightAtEnd else { return nil }
        return [
            TimeSeriesPoint(date: domain.lowerBound, value: endWeight - rate.change),
            TimeSeriesPoint(date: last.day, value: endWeight)
        ]
    }

    private var tickDates: [Date] {
        let days = calendar.dateComponents([.day], from: domain.lowerBound, to: domain.upperBound).day ?? 0
        return [days / 5, days / 2, 4 * days / 5].compactMap {
            calendar.date(byAdding: .day, value: $0, to: domain.lowerBound)
        }
    }

    private var axisDateFormat: Date.FormatStyle {
        if domain.upperBound.timeIntervalSince(domain.lowerBound) > 365 * 86_400 {
            return .dateTime.month(.abbreviated).year(.twoDigits)
        }
        return .dateTime.month(.abbreviated).day()
    }

    private var weightDomain: ClosedRange<Double> {
        var values = days.compactMap(\.reading)
        if let line = trendLine { values.append(contentsOf: line.map(\.value)) }
        let low = values.min() ?? 0
        let high = values.max() ?? low
        let center = (low + high) / 2
        let halfSpan = max(2, (high - low) * 0.58)
        return (center - halfSpan)...(center + halfSpan)
    }
}

import Charts
import SwiftUI

/// A compact view of the readings behind the overview's plain-language direction.
struct BodyRecentChart: View {
    let days: [BodyTrendDay]
    let domain: ClosedRange<Date>
    let rate: BodyRate?
    let calendar: Calendar

    var body: some View {
        let weightDomain = weightDomain
        Chart {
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
        .frame(height: 151)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weight trend chart")
        .accessibilityValue(SharedFormatters.count(days.count, "weigh-in"))
        .accessibilityIdentifier("body-weight-chart")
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

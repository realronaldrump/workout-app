import SwiftUI
import Charts

/// The signature trend chart for health metrics.
///
/// What separates this from a stock line chart is context. Behind the data sits the
/// band your middle 50% of days actually occupy, so a glance answers "was that
/// normal for me?" rather than only "what was the number". Bars are shaded by where
/// they fall against that band, weekends are tinted, an in-progress today is drawn
/// as visibly incomplete, and the best day is marked.
struct MetricTrendChart: View {

    let metric: HealthMetric
    let analysis: MetricSeriesAnalysis
    let domain: ClosedRange<Date>
    var height: CGFloat = 220
    var showsBestDayMarker: Bool = true
    @Binding var selectedDate: Date?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var revealProgress: CGFloat = 0

    private let render: MetricChartRenderModel

    init(
        metric: HealthMetric,
        analysis: MetricSeriesAnalysis,
        domain: ClosedRange<Date>,
        height: CGFloat = 220,
        showsBestDayMarker: Bool = true,
        selectedDate: Binding<Date?>,
        render: MetricChartRenderModel? = nil
    ) {
        self.metric = metric
        self.analysis = analysis
        self.domain = domain
        self.height = height
        self.showsBestDayMarker = showsBestDayMarker
        _selectedDate = selectedDate
        self.render = render ?? MetricChartRenderModel(analysis: analysis, domain: domain)
    }

    private var selectedPoint: MetricChartRenderModel.Point? {
        guard let selectedDate else { return nil }
        return render.closestPoint(to: selectedDate)
    }

    var body: some View {
        let model = render

        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            readout

            chart(model: model)
                .frame(height: height)
                .mask(alignment: .leading) {
                    // A left-to-right reveal reads as the series being drawn rather
                    // than a static image snapping into place.
                    GeometryReader { geometry in
                        Rectangle()
                            .frame(width: geometry.size.width * revealProgress)
                    }
                }

            legend
        }
        .onChange(of: selectedPoint?.date) { oldValue, newValue in
            if oldValue != nil && newValue != nil { Haptics.selection() }
        }
        .onAppear {
            guard revealProgress == 0 else { return }
            if reduceMotion {
                revealProgress = 1
            } else {
                withAnimation(.easeOut(duration: 0.45)) { revealProgress = 1 }
            }
        }
    }

    // MARK: - Readout

    private var readout: some View {
        let point = selectedPoint
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Theme.Spacing.sm))

        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(point?.date.formatted(date: .abbreviated, time: .omitted) ?? domainLabel)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                if let point {
                    Text(metric.formatWithUnit(point.value))
                        .contentTransition(.numericText())
                } else if let range = analysis.typicalRange {
                    Text("Typical \(metric.formatDisplay(range.lowerBound))–\(metric.formatWithUnit(range.upperBound))")
                } else {
                    Text("Tap a reading to inspect it")
                }
            }
            .font(Theme.Typography.calloutStrong)
            .foregroundStyle(Theme.Colors.textPrimary)
            .layoutPriority(1)

            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            if let point {
                HStack(spacing: 2) {
                    if let comparison = comparisonText(for: point) {
                        Text(comparison)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .multilineTextAlignment(.trailing)
                    }
                    Button {
                        selectedDate = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(Theme.Iconography.title3)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(AppInteractionButtonStyle())
                    .accessibilityLabel("Clear reading")
                }
            }
        }
        .frame(minHeight: Theme.Layout.minimumTapTarget, alignment: .leading)
        .padding(.leading, Theme.Spacing.sm)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(metric.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
    }

    private var domainLabel: String {
        if !Calendar.current.isDate(domain.lowerBound, equalTo: domain.upperBound, toGranularity: .year) {
            return "\(domain.lowerBound.formatted(date: .abbreviated, time: .omitted)) – \(domain.upperBound.formatted(date: .abbreviated, time: .omitted))"
        }
        let start = domain.lowerBound.formatted(.dateTime.month(.abbreviated).day())
        let end = domain.upperBound.formatted(.dateTime.month(.abbreviated).day())
        return "\(start) – \(end)"
    }

    private func comparisonText(for point: MetricChartRenderModel.Point) -> String? {
        if point.isPartial { return "So far today" }
        guard let median = analysis.median, median != 0 else { return nil }
        let change = (point.value - median) / abs(median) * 100
        guard abs(change) >= 1 else { return "at median" }
        let direction = change > 0 ? "above" : "below"
        return "\(Int(abs(change).rounded()))% \(direction) median"
    }

    // MARK: - Chart

    private func chart(model: MetricChartRenderModel) -> some View {
        Chart {
            // The band the middle half of days occupy. Everything else is read against it.
            if let band = analysis.typicalRange, band.lowerBound < band.upperBound {
                RectangleMark(
                    yStart: .value("Typical low", band.lowerBound),
                    yEnd: .value("Typical high", band.upperBound)
                )
                .foregroundStyle(metric.accentColor.opacity(0.10))
            }

            if let median = analysis.median {
                RuleMark(y: .value("Median", median))
                    .foregroundStyle(metric.accentColor.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 5]))
            }

            // Weekends get a faint column wash so the weekly rhythm is visible in
            // the shape of the data itself.
            if model.showsWeekendShading {
                ForEach(model.weekendPoints) { point in
                    RectangleMark(
                        x: .value("Date", point.date, unit: .day),
                        yStart: .value("Floor", model.yDomain.lowerBound),
                        yEnd: .value("Ceiling", model.yDomain.upperBound)
                    )
                    .foregroundStyle(Theme.Colors.textPrimary.opacity(0.035))
                }
            }

            switch analysis.suggestedChartForm {
            case .bars:
                barMarks(model: model)
            case .ribbon:
                ribbonMarks(model: model)
            }

            if showsBestDayMarker, let best = model.bestPoint, model.points.count >= 7, selectedPoint == nil {
                PointMark(
                    x: .value("Date", best.date, unit: .day),
                    y: .value("Value", best.value)
                )
                .symbol {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Theme.Colors.gold)
                }
                .annotation(
                    position: .top,
                    spacing: 2,
                    // Without this the label is clipped when the best day sits at
                    // either edge of the range.
                    overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                ) {
                    Text(metric.polarity == .neutral ? "High" : "Best")
                        .font(Theme.Typography.microLabel)
                        .foregroundStyle(Theme.Colors.gold)
                }
            }

            if let point = selectedPoint {
                RuleMark(x: .value("Selected", point.date, unit: .day))
                    .foregroundStyle(metric.accentColor.opacity(0.65))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))

                PointMark(
                    x: .value("Selected", point.date, unit: .day),
                    y: .value("Value", point.value)
                )
                .symbol { ChartFocusMarker(tint: metric.accentColor) }
            }
        }
        .chartXScale(domain: model.plotDomain, range: .plotDimension(padding: 6))
        .chartYScale(domain: model.yDomain)
        .chartXSelection(value: $selectedDate)
        .chartXAxis {
            AxisMarks(preset: .aligned, values: .automatic(desiredCount: dynamicTypeSize.isAccessibilitySize ? 2 : 4)) { value in
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        if domain.upperBound.timeIntervalSince(domain.lowerBound) > 330 * 86_400 {
                            Text(date.formatted(.dateTime.month(.abbreviated).year(.twoDigits)))
                        } else {
                            Text(date.formatted(.dateTime.month(.abbreviated).day()))
                        }
                    }
                }
                .font(Theme.Typography.caption2)
                .foregroundStyle(Theme.Colors.textTertiary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                    .foregroundStyle(Theme.Colors.border)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(metric.formatDisplay(number))
                            .font(Theme.Typography.caption2)
                            .foregroundStyle(Theme.Colors.textTertiary)
                    }
                }
            }
        }
        .chartPlotStyle { $0.clipped() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(metric.title) trend")
        .accessibilityValue(accessibilitySummary)
        .accessibilityHint("Swipe up or down to inspect recorded days.")
        .accessibilityAdjustableAction(adjustSelection)
    }

    @ChartContentBuilder
    private func barMarks(model: MetricChartRenderModel) -> some ChartContent {
        ForEach(model.points) { point in
            BarMark(
                x: .value("Date", point.date, unit: .day),
                y: .value("Value", point.value),
                width: .ratio(model.barWidthRatio)
            )
            .foregroundStyle(barStyle(for: point))
            .cornerRadius(model.barCornerRadius)
            .opacity(point.isPartial ? 0.55 : 1)
        }
    }

    @ChartContentBuilder
    private func ribbonMarks(model: MetricChartRenderModel) -> some ChartContent {
        ForEach(model.points) { point in
            AreaMark(
                x: .value("Date", point.date, unit: .day),
                yStart: .value("Floor", model.yDomain.lowerBound),
                yEnd: .value("Value", point.value)
            )
            .foregroundStyle(
                chartAreaGradient(metric.accentColor)
            )
            .interpolationMethod(.monotone)
        }

        ForEach(model.points) { point in
            LineMark(
                x: .value("Date", point.date, unit: .day),
                y: .value("Value", point.value)
            )
            .foregroundStyle(LinearGradient(
                colors: [metric.accentColorSecondary, metric.accentColor],
                startPoint: .leading, endPoint: .trailing
            ))
            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .interpolationMethod(.monotone)
        }

        // A single emphasised dot on the most recent reading gives the series a
        // "you are here" anchor that a bare line never has.
        if let latest = model.points.last {
            PointMark(
                x: .value("Date", latest.date, unit: .day),
                y: .value("Value", latest.value)
            )
            .foregroundStyle(metric.accentColor)
            .symbolSize(70)
        }
    }

    private func barStyle(for point: MetricChartRenderModel.Point) -> AnyShapeStyle {
        switch point.band {
        case .above:
            return AnyShapeStyle(LinearGradient(
                colors: [metric.accentColor, metric.accentColor.opacity(0.78)],
                startPoint: .top, endPoint: .bottom
            ))
        case .typical:
            return AnyShapeStyle(metric.accentColor.opacity(0.62))
        case .below:
            return AnyShapeStyle(metric.accentColor.opacity(0.3))
        }
    }

    // MARK: - Legend

    @ViewBuilder
    private var legend: some View {
        if analysis.suggestedChartForm == .bars, analysis.typicalRange != nil {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
                : AnyLayout(HStackLayout(spacing: Theme.Spacing.md))
            layout {
                legendSwatch(color: metric.accentColor.opacity(0.3), label: "Below typical")
                legendSwatch(color: metric.accentColor.opacity(0.62), label: "Typical")
                legendSwatch(color: metric.accentColor, label: "Above")
            }
            .font(Theme.Typography.caption2)
            .foregroundStyle(Theme.Colors.textTertiary)
        }
    }

    private func legendSwatch(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(color)
                .frame(width: 9, height: 9)
            Text(label)
        }
    }

    private var accessibilitySummary: String {
        if let selectedPoint {
            return "Selected \(selectedPoint.date.formatted(date: .abbreviated, time: .omitted)), "
                + "\(metric.formatWithUnit(selectedPoint.value)). \(analysis.completed.count) recorded days."
        }
        guard let mean = analysis.mean else { return "No data in this range" }
        var parts = ["Average \(metric.formatWithUnit(mean)) over \(analysis.completed.count) days"]
        if let range = analysis.typicalRange {
            parts.append("typical range \(metric.formatWithUnit(range.lowerBound)) to \(metric.formatWithUnit(range.upperBound))")
        }
        if let best = analysis.bestDay {
            parts.append("best \(metric.formatWithUnit(best.value)) on \(best.date.formatted(date: .abbreviated, time: .omitted))")
        }
        return parts.joined(separator: ", ") + "."
    }

    private func adjustSelection(_ direction: AccessibilityAdjustmentDirection) {
        let points = render.readings
        guard !points.isEmpty else { return }
        let currentIndex = selectedPoint.flatMap { selected in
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
        selectedDate = points[nextIndex].date
    }
}

// MARK: - Render model

/// Pre-computes everything the chart needs so the view body stays cheap.
struct MetricChartRenderModel {

    enum Band {
        case below
        case typical
        case above
    }

    struct Point: Identifiable {
        let date: Date
        let value: Double
        let band: Band
        let isWeekend: Bool
        let isPartial: Bool

        var id: Date { date }
    }

    /// Touch and VoiceOver inspect every reading, even when rendering is decimated.
    let readings: [Point]
    let points: [Point]
    let plotDomain: ClosedRange<Date>
    let weekendPoints: [Point]
    let yDomain: ClosedRange<Double>
    let bestPoint: Point?
    let showsWeekendShading: Bool
    let barCornerRadius: CGFloat
    /// Dense charts need near-flush bars or the gaps swallow the data.
    let barWidthRatio: CGFloat

    init(analysis: MetricSeriesAnalysis, domain: ClosedRange<Date>) {
        let calendar = Calendar.current
        let band = analysis.typicalRange
        let partialDate = analysis.isTodayPartial ? analysis.todaySample?.date : nil

        // Day-binned marks occupy a whole day. Include the final day in the plot,
        // even when the supplied range is a single midnight.
        let end = calendar.date(byAdding: .day, value: 1, to: domain.upperBound) ?? domain.upperBound
        plotDomain = domain.lowerBound...end

        let allPoints: [Point] = analysis.samples.map { sample in
            let classification: Band
            if let band {
                if sample.value > band.upperBound {
                    classification = .above
                } else if sample.value < band.lowerBound {
                    classification = .below
                } else {
                    classification = .typical
                }
            } else {
                classification = .typical
            }

            return Point(
                date: sample.date,
                value: sample.value,
                band: classification,
                isWeekend: calendar.isDateInWeekend(sample.date),
                isPartial: partialDate.map { calendar.isDate(sample.date, inSameDayAs: $0) } ?? false
            )
        }

        readings = allPoints
        var builtPoints = HealthChartPointSampler.sampled(allPoints, limit: 180, value: \.value)
        if let best = analysis.bestDay, !builtPoints.contains(where: { $0.date == best.date }),
           let point = allPoints.first(where: { $0.date == best.date }) {
            builtPoints.append(point)
            builtPoints.sort { $0.date < $1.date }
        }
        points = builtPoints
        weekendPoints = builtPoints.filter(\.isWeekend)
        // Past roughly two months the weekend wash turns into visual noise.
        showsWeekendShading = builtPoints.count <= 62 && builtPoints.count >= 7
        barCornerRadius = builtPoints.count > 60 ? 1 : (builtPoints.count > 30 ? 2 : 4)
        barWidthRatio = builtPoints.count > 60 ? 0.94 : (builtPoints.count > 30 ? 0.8 : 0.68)

        bestPoint = analysis.bestDay.flatMap { best in
            builtPoints.first { calendar.isDate($0.date, inSameDayAs: best.date) }
        }

        yDomain = MetricChartRenderModel.makeYDomain(
            points: builtPoints,
            band: band,
            form: analysis.suggestedChartForm
        )
    }

    func closestPoint(to date: Date) -> Point? {
        let points = readings
        let date = Calendar.current.startOfDay(for: date)
        guard !points.isEmpty else { return nil }
        var lower = 0
        var upper = points.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if points[middle].date < date { lower = middle + 1 } else { upper = middle }
        }
        if lower == 0 { return points[0] }
        if lower == points.count { return points[points.count - 1] }
        let before = points[lower - 1]
        let after = points[lower]
        return date.timeIntervalSince(before.date) <= after.date.timeIntervalSince(date) ? before : after
    }

    private static func makeYDomain(
        points: [Point],
        band: ClosedRange<Double>?,
        form: MetricChartForm
    ) -> ClosedRange<Double> {
        let values = points.map(\.value)
        guard let minimum = values.min(), let maximum = values.max() else { return 0...1 }

        switch form {
        case .bars:
            // Bars must be read against zero or their heights lie about ratios.
            let top = maximum <= 0 ? 1 : maximum * 1.12
            return 0...top
        case .ribbon:
            // A continuous measure needs the band visible even when the line
            // wanders outside it, so the domain covers both.
            let low = min(minimum, band?.lowerBound ?? minimum)
            let high = max(maximum, band?.upperBound ?? maximum)
            if low == high {
                let padding = max(abs(low) * 0.05, 1)
                return (low - padding)...(high + padding)
            }
            let padding = (high - low) * 0.14
            return (low - padding)...(high + padding)
        }
    }
}

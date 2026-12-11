import SwiftUI
import Charts

struct WorkoutHRChart: View {
    private let samples: [HeartRateSample]
    private let domainY: ClosedRange<Double>
    private let average: Double
    @State private var selectedTime: Date?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(samples: [HeartRateSample]) {
        let ordered = samples.filter { $0.value.isFinite }.sorted { $0.timestamp < $1.timestamp }
        self.samples = ordered
        let values = ordered.map(\.value)
        domainY = ((values.min() ?? 60) - 5)...((values.max() ?? 180) + 5)
        average = values.reduce(0, +) / Double(max(values.count, 1))
    }

    private var selectedIndex: Int? {
        guard let selectedTime else { return nil }
        return samples.indices.min {
            abs(samples[$0].timestamp.timeIntervalSince(selectedTime)) <
                abs(samples[$1].timestamp.timeIntervalSince(selectedTime))
        }
    }

    var body: some View {
        let tint = HealthMetric.restingHeartRate.chartColor
        let selection = selectedIndex.map { samples[$0] }
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs))
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            layout {
                Label("Heart rate", systemImage: "waveform.path.ecg")
                    .font(Theme.Typography.subheadlineStrong)
                    .foregroundStyle(tint)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                if let selection {
                    let time = selection.timestamp.formatted(.dateTime.hour().minute().second())
                    Text("\(selection.value.rounded().formatted()) bpm · \(time)")
                        .monospacedDigit()
                } else {
                    Text("Drag for readings")
                }
            }
            .font(Theme.Typography.captionStrong)
            .foregroundStyle(Theme.Colors.textSecondary)

            Chart {
                ForEach(samples) { sample in
                    AreaMark(
                        x: .value("Time", sample.timestamp),
                        yStart: .value("Baseline", domainY.lowerBound),
                        yEnd: .value("BPM", sample.value)
                    )
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.25), tint.opacity(0.01)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)

                    LineMark(x: .value("Time", sample.timestamp), y: .value("BPM", sample.value))
                        .foregroundStyle(tint)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }

                if let focus = selection ?? (samples.count == 1 ? samples.first : nil) {
                    RuleMark(x: .value("Reading", focus.timestamp))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    PointMark(x: .value("Time", focus.timestamp), y: .value("BPM", focus.value))
                        .foregroundStyle(tint)
                        .symbolSize(64)
                }
            }
            .chartYScale(domain: domainY)
            .chartXSelection(value: $selectedTime)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: dynamicTypeSize.isAccessibilitySize ? 2 : 4)) { _ in
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(Theme.Typography.caption2)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .chartPlotStyle { $0.clipped() }
            .frame(height: Theme.ChartHeight.compact)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Heart rate trend")
        .accessibilityValue(accessibilitySummary(selection))
        .accessibilityAdjustableAction { direction in
            guard !samples.isEmpty else { return }
            let current = selectedIndex
            switch direction {
            case .increment:
                selectedTime = samples[min((current ?? -1) + 1, samples.count - 1)].timestamp
            case .decrement:
                selectedTime = samples[max((current ?? samples.count) - 1, 0)].timestamp
            @unknown default:
                return
            }
        }
    }

    private func accessibilitySummary(_ sample: HeartRateSample?) -> String {
        if let sample {
            return "\(sample.value.rounded().formatted()) beats per minute at \(sample.timestamp.formatted(.dateTime.hour().minute().second()))"
        }
        guard !samples.isEmpty else { return "No heart rate samples" }
        return "\(samples.count) samples. Average \(average.rounded().formatted()) beats per minute, "
            + "low \((domainY.lowerBound + 5).rounded().formatted()), high \((domainY.upperBound - 5).rounded().formatted())."
    }
}

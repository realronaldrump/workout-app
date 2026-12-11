import SwiftUI

nonisolated struct TrendDelta: Hashable, Sendable {
    let current: Double
    let previous: Double
    let higherIsBetter: Bool

    init?(current: Double, previous: Double, higherIsBetter: Bool = true) {
        guard previous != 0, current.isFinite, previous.isFinite else { return nil }
        self.current = current
        self.previous = previous
        self.higherIsBetter = higherIsBetter
    }

    var percentChange: Double {
        ((current - previous) / abs(previous)) * 100
    }

    var isFlat: Bool {
        abs(percentChange) < 0.5
    }

    @MainActor var tint: Color {
        guard !isFlat else { return Theme.Colors.textTertiary }
        let improved = higherIsBetter ? percentChange > 0 : percentChange < 0
        return improved ? Theme.Colors.success : Theme.Colors.warning
    }

    var arrowName: String {
        guard !isFlat else { return "arrow.right" }
        return percentChange > 0 ? "arrow.up.right" : "arrow.down.right"
    }

    var label: String {
        guard !isFlat else { return "0%" }
        let rounded = Int(percentChange.rounded())
        if rounded == 0 { return "0%" }
        return (rounded > 0 ? "+" : "−") + "\(abs(rounded))%"
    }
}

struct DeltaTag: View {
    let delta: TrendDelta
    var suffix: String?
    var tintOverride: Color?

    private var tint: Color { tintOverride ?? delta.tint }

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Image(systemName: delta.arrowName)
                .accessibilityHidden(true)

            Text(delta.label)
                .monospacedDigit()
                .contentTransition(.numericText())

            if let suffix, !suffix.isEmpty {
                Text(suffix)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .font(Theme.Typography.caption2Bold)
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: Theme.CornerRadius.tag, style: .continuous)
                .fill(tint.opacity(Theme.Opacity.subtleFill))
        )
        .accessibilityElement(children: .combine)
    }
}

/// The curve carries the value. A fade keeps the channel below it visually secondary.
func chartAreaGradient(_ tint: Color) -> LinearGradient {
    LinearGradient(
        colors: [tint.opacity(0.23), tint.opacity(0.07), tint.opacity(0.01)],
        startPoint: .top, endPoint: .bottom
    )
}

/// Target ring used for the single reading under inspection in every trend view.
struct ChartFocusMarker: View {
    let tint: Color

    var body: some View {
        Circle()
            .fill(Theme.Colors.panel)
            .frame(width: 11, height: 11)
            .overlay { Circle().strokeBorder(tint, lineWidth: 3) }
            .background { Circle().fill(tint.opacity(0.18)).padding(-5) }
            .accessibilityHidden(true)
    }
}

struct Sparkline: View {
    let values: [Double]
    var tint: Color = Theme.Colors.accent
    var areaFill = true
    /// Marks the latest value so the line has a "you are here" end.
    var showsEndDot = true

    var body: some View {
        GeometryReader { geometry in
            let points = normalizedPoints(in: geometry.size)

            if points.count >= 2 {
                if areaFill {
                    areaPath(points: points, size: geometry.size)
                        .fill(chartAreaGradient(tint))
                }

                linePath(points: points)
                    .stroke(
                        tint,
                        style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
                    )

                if showsEndDot, let last = points.last {
                    Circle()
                        .fill(tint)
                        .frame(width: 7, height: 7)
                        // A surface-colored ring keeps the dot legible where it meets the line.
                        .overlay(Circle().strokeBorder(Theme.Colors.cardBackground, lineWidth: 1.5).padding(-1.5))
                        .position(last)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func normalizedPoints(in size: CGSize) -> [CGPoint] {
        let finiteValues = values.filter(\.isFinite)
        guard finiteValues.count >= 2,
              let minimum = finiteValues.min(),
              let maximum = finiteValues.max(),
              size.width > 0,
              size.height > 0 else {
            return []
        }

        let span = maximum - minimum
        let inset = min(showsEndDot ? 5.0 : 1.0, min(size.width, size.height) / 4)
        let step = (size.width - inset * 2) / CGFloat(finiteValues.count - 1)

        return finiteValues.enumerated().map { index, value in
            let normalized = span == 0 ? 0.5 : (value - minimum) / span
            return CGPoint(
                x: inset + CGFloat(index) * step,
                y: size.height - inset - CGFloat(normalized) * (size.height - inset * 2)
            )
        }
    }

    private func linePath(points: [CGPoint]) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
        }
    }

    private func areaPath(points: [CGPoint], size: CGSize) -> Path {
        Path { path in
            guard let first = points.first, let last = points.last else { return }
            path.move(to: CGPoint(x: first.x, y: size.height))
            path.addLine(to: first)
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
            path.addLine(to: CGPoint(x: last.x, y: size.height))
            path.closeSubpath()
        }
    }
}

struct InlineStat: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let icon: String
    let value: String
    var label: String?
    var tint: Color = Theme.Colors.textTertiary

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Image(systemName: icon)
                .font(Theme.Typography.caption)
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            Text(value)
                .font(Theme.Typography.captionStrong)
                .foregroundStyle(Theme.Colors.textSecondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? value)
        .accessibilityValue(label == nil ? "" : value)
    }
}

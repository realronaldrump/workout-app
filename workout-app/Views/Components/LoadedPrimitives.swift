import SwiftUI

// MARK: - Plate Categories

/// What a session mostly trained, colored like IWF bumper plates so a week of sessions
/// reads as plates loaded on a bar.
enum PlateCategory: String, CaseIterable, Hashable, Identifiable {
    case push
    case pull
    case legs
    case fullBody
    case conditioning

    var id: String { rawValue }

    var title: String {
        switch self {
        case .push: return "Push"
        case .pull: return "Pull"
        case .legs: return "Legs"
        case .fullBody: return "Full body"
        case .conditioning: return "Conditioning"
        }
    }

    var color: Color {
        switch self {
        case .push: return Theme.Colors.plateRed
        case .pull: return Theme.Colors.plateBlue
        case .legs: return Theme.Colors.plateYellow
        case .fullBody: return Theme.Colors.plateGreen
        case .conditioning: return Theme.Colors.plateWhite
        }
    }

    static func region(for group: MuscleGroup) -> PlateCategory {
        switch group {
        case .chest, .shoulders, .triceps:
            return .push
        case .back, .biceps, .forearms, .traps:
            return .pull
        case .quads, .hamstrings, .glutes, .calves, .hipFlexors, .adductors:
            return .legs
        case .core:
            return .fullBody
        case .cardio:
            return .conditioning
        }
    }

    /// Scores each region by working sets on its primary muscles. A session takes the
    /// leading region's color only when that region did at least half the work;
    /// otherwise it was a full-body day.
    static func classify(
        _ workout: Workout,
        assignments: [String: [ExerciseMuscleAssignment]]
    ) -> PlateCategory {
        var scores: [PlateCategory: Double] = [:]
        for exercise in workout.exercises {
            guard let exerciseAssignments = assignments[exercise.name], !exercise.sets.isEmpty else { continue }
            let primary = exerciseAssignments.filter { $0.role == .primary }.compactMap(\.tag.builtInGroup)
            let groups = primary.isEmpty ? exerciseAssignments.compactMap(\.tag.builtInGroup) : primary
            guard !groups.isEmpty else { continue }
            let share = Double(exercise.sets.count) / Double(groups.count)
            for group in groups {
                scores[region(for: group), default: 0] += share
            }
        }

        let total = scores.values.reduce(0, +)
        guard total > 0, let leader = scores.max(by: { $0.value < $1.value }) else { return .fullBody }
        return leader.value / total >= 0.5 ? leader.key : .fullBody
    }
}

/// One loaded plate: a session and what it trained.
struct LoadedPlate: Identifiable, Hashable {
    let id: UUID
    let date: Date
    let category: PlateCategory
}

// MARK: - Barbell

/// Goal progress loads matched plate pairs around the central grip.
struct GoalBarbellView: View {
    let progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var steel: LinearGradient {
        LinearGradient(
            colors: [Theme.Colors.textMuted, Theme.Colors.panelStrong, .white, Theme.Colors.decorativeSubtle, Theme.Colors.textSecondary],
            startPoint: .top, endPoint: .bottom
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width, 460)
            let end = sleeve(plateWidth: width * 0.043, tipWidth: width * 0.055)

            ZStack {
                Capsule()
                    .fill(steel)
                    .frame(height: 8)

                HStack(spacing: 0) {
                    end.scaleEffect(x: -1, y: 1)
                    KnurlPattern()
                        .frame(height: 8)
                        .clipShape(Capsule())
                        .padding(.horizontal, Theme.Spacing.sm)
                    end
                }
            }
            .frame(width: width, height: proxy.size.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 56)
        .animation(reduceMotion ? nil : Theme.Animation.smooth, value: progress)
        .accessibilityHidden(true)
    }

    private func sleeve(plateWidth: CGFloat, tipWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2)
                .fill(steel)
                .frame(width: 6, height: 24)
                .padding(.trailing, 3)

            HStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { index in
                    plate(index, width: plateWidth)
                }
            }

            Color.clear.frame(width: tipWidth, height: 12)
        }
        .background {
            Capsule()
                .fill(steel)
                .frame(height: 12)
        }
    }

    private func plate(_ index: Int, width: CGFloat) -> some View {
        let height = 54 - CGFloat(index) * 4
        let fill = min(1, max(0, progress * 5 - Double(index)))
        let edge = RoundedRectangle(cornerRadius: 3, style: .continuous)

        return edge
            .fill(Theme.Colors.panelStrong)
            .frame(width: width, height: height)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Theme.accentGradient)
                    .frame(height: height * CGFloat(fill))
            }
            .overlay {
                LinearGradient(
                    colors: [.white.opacity(0.45), .clear, .clear, .black.opacity(0.24)],
                    startPoint: .leading, endPoint: .trailing
                )
            }
            .clipShape(edge)
            .overlay { edge.strokeBorder(Theme.Colors.ink.opacity(0.16), lineWidth: 1) }
    }
}

/// Diamond knurling, drawn once with a Canvas.
private struct KnurlPattern: View {
    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 4
            var path = Path()
            var x: CGFloat = -size.height
            while x < size.width + size.height {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x + size.height, y: size.height))
                path.move(to: CGPoint(x: x + size.height, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += spacing
            }
            context.stroke(path, with: .color(Theme.Colors.decorativeSubtle), lineWidth: 0.8)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Plate Mark

/// A plate seen edge-on, used as a small category marker in lists and legends.
struct PlateMark: View {
    let category: PlateCategory
    var height: CGFloat = 18

    var body: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(category.color)
            .overlay {
                if category == .conditioning {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .strokeBorder(Theme.Colors.decorativeSubtle, lineWidth: 1)
                }
            }
            .frame(width: max(height * 0.33, 5), height: height)
            .accessibilityHidden(true)
    }
}

// MARK: - Display Stat

/// A number at poster scale with its unit and what it counts.
struct DisplayStat: View {
    let value: String
    var unit: String?
    let label: String
    var valueFont: Font = Theme.Typography.number
    var tint: Color = Theme.Colors.textPrimary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(valueFont)
                    .contentTransition(.numericText())
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let unit {
                    Text(unit)
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(1)
                }
            }
            Text(label)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Columns for a row of `DisplayStat`s. Each column gets its natural width plus an even
/// share of the space left over, so a wide value like "1h 33m" never crowds its neighbor.
/// When even natural widths don't fit, every column falls back to an even share and
/// `DisplayStat` scales its value down instead of running into the next one.
struct StatColumns: Layout {
    var spacing: CGFloat = Theme.Spacing.md

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let ideals = subviews.map { $0.sizeThatFits(.unspecified).width }
        let width = proposal.width ?? (ideals.reduce(0, +) + spacing * CGFloat(subviews.count - 1))
        let widths = columnWidths(available: width, ideals: ideals)
        let height = zip(subviews, widths)
            .map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }
            .max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ideals = subviews.map { $0.sizeThatFits(.unspecified).width }
        let widths = columnWidths(available: bounds.width, ideals: ideals)
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
            x += width + spacing
        }
    }

    private func columnWidths(available: CGFloat, ideals: [CGFloat]) -> [CGFloat] {
        let count = ideals.count
        let usable = max(available - spacing * CGFloat(max(count - 1, 0)), 0)
        let leftover = usable - ideals.reduce(0, +)
        guard leftover >= 0 else {
            return Array(repeating: usable / CGFloat(max(count, 1)), count: count)
        }
        // Every column keeps its natural width and gets an even share of what is left.
        return ideals.map { $0 + leftover / CGFloat(count) }
    }
}

/// A short vertical bar in a metric's color, used to key a row to its chart hue.
struct TintMark: View {
    let tint: Color
    var height: CGFloat = 16

    var body: some View {
        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
            .fill(tint)
            .frame(width: 4, height: height)
            .accessibilityHidden(true)
    }
}

extension SleepStage {
    /// Sleep stages as steps of the sleep hue: deepest stage darkest, awake nearly ground.
    var tint: Color {
        let hue = HealthMetric.sleep.chartColor
        switch self {
        case .deep: return hue
        case .core: return hue.opacity(0.62)
        case .rem: return hue.opacity(0.36)
        case .awake: return Theme.Colors.decorativeSubtle
        case .inBed, .unknown: return Theme.Colors.rule
        }
    }
}

// MARK: - Ledger Rows

extension View {
    /// A row in a training log: content on the ground, a rule above it.
    func ledgerRow(showsRule: Bool = true, verticalPadding: CGFloat = Theme.Spacing.md) -> some View {
        self
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) {
                if showsRule {
                    Rectangle()
                        .fill(Theme.Colors.rule)
                        .frame(height: 1)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
    }
}

/// A switch on a ledger row. Green reads as "on" in both appearances; an ink
/// track would turn chalk-white in dark mode and hide the thumb.
struct LedgerToggleRow: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool
    var showsRule = true

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Theme.Colors.success)
        .padding(.trailing, 2)
        .ledgerRow(showsRule: showsRule)
    }
}

// MARK: - Lists

extension View {
    /// A `List` row that sits on the ground with a ruled separator, matching the
    /// app's log rows instead of iOS's white grouped cells.
    func loadedListRow() -> some View {
        self
            .listRowBackground(Theme.Colors.ground)
            .listRowSeparatorTint(Theme.Colors.rule)
            .listRowInsets(EdgeInsets(top: 2, leading: Theme.Layout.screenGutter, bottom: 2, trailing: Theme.Spacing.md))
    }

    /// Plain list chrome on the app ground.
    func loadedListStyle() -> some View {
        self
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(AdaptiveBackground())
    }
}

/// A section title inside a `List`, set in the display face.
struct LoadedListHeader: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            Text(title)
                .font(Theme.Typography.title3)
                .foregroundStyle(Theme.Colors.textPrimary)
            Spacer(minLength: Theme.Spacing.sm)
            if let detail {
                Text(detail)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .padding(.top, Theme.Spacing.md)
        .padding(.bottom, Theme.Spacing.xs)
        .textCase(nil)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Tag

/// A small stamped label. Tinted tags carry meaning; neutral tags carry facts.
struct TagLabel: View {
    let text: String
    var systemImage: String?
    var tint: Color = Theme.Colors.textSecondary
    var filled = false

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(Theme.Typography.microLabel)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(Theme.Typography.caption2Bold)
                .lineLimit(1)
        }
        .foregroundStyle(filled ? Theme.Colors.onAccent : tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: Theme.CornerRadius.tag, style: .continuous)
                .fill(filled ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(Theme.Opacity.mediumFill)))
        )
    }
}

// MARK: - Screen Header

/// A screen's own title block: the display face large, with one line of context.
struct ScreenHeader<Accessory: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    var subtitle: String?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Spacing.md))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Theme.Typography.screenTitle)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            accessory()
        }
    }
}

extension ScreenHeader where Accessory == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.accessory = { EmptyView() }
    }
}

// MARK: - Text Link

/// A short action link with a chevron when it navigates.
struct TextLinkLabel: View {
    let title: String
    var showsChevron = true

    var body: some View {
        HStack(spacing: 3) {
            Text(title)
                .font(Theme.Typography.subheadlineStrong)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(Theme.Typography.microLabel)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(Theme.Colors.accent)
        .frame(minHeight: Theme.Layout.minimumTapTarget)
        .contentShape(.rect)
    }
}

import SwiftUI

/// A tonal placeholder view for loading states.
/// Use `.skeleton()` modifier on any view, or use `SkeletonRect` for standalone placeholders.
struct SkeletonRect: View {
    var width: CGFloat? = nil
    var height: CGFloat = 16
    var cornerRadius: CGFloat = Theme.CornerRadius.small

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(LinearGradient(colors: [Theme.Colors.panelStrong, Theme.Colors.rule.opacity(0.55)], startPoint: .leading, endPoint: .trailing))
            .frame(width: width, height: height)
            .skeleton()
    }
}

/// A low-cost placeholder treatment. Loading screens can contain dozens of skeletons, so
/// this intentionally avoids one GeometryReader and one infinite animation per element.
struct SkeletonModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .opacity(0.72)
            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.small, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A skeleton that mimics a chart placeholder.
struct SkeletonChart: View {
    var height: CGFloat = Theme.ChartHeight.standard

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            SkeletonRect(width: 100, height: 14)
            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous)
                .fill(Theme.Colors.panelInset)
                .frame(height: height - 40)
                .skeleton()
        }
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 1)
    }
}

extension View {
    func skeleton() -> some View {
        modifier(SkeletonModifier())
    }
}

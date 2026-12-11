import SwiftUI

/// Interaction primitives for the analytics drill-down features.
/// A focus action changes the current chart. Source and navigation actions open a new page.
enum MetricInteractionRole: String, Hashable {
    case navigate
    case focus
    case revealSource

    var affordanceSymbol: String {
        switch self {
        case .navigate: return "chevron.right"
        case .focus: return "scope"
        case .revealSource: return "arrow.up.forward.square"
        }
    }

    func defaultHint(destination: String) -> String {
        switch self {
        case .navigate, .revealSource:
            return "Opens \(destination)."
        case .focus:
            return "Focuses this page on \(destination)."
        }
    }
}

struct AnalysisTile<Content: View>: View {
    let role: MetricInteractionRole
    let destination: String
    var accessibilityLabel: String?
    var accessibilityHint: String?
    var isSelected = false
    var tint: Color?
    var radius: CGFloat = Theme.CornerRadius.large
    var padding: CGFloat = Theme.Spacing.md
    var showsAffordance = true
    let action: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Theme.Spacing.sm) {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)

                if showsAffordance {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : role.affordanceSymbol)
                        .font(Theme.Iconography.mediumStrong)
                        .foregroundStyle(tint ?? Theme.Colors.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: Theme.Layout.minimumTapTarget)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill((tint ?? Theme.Colors.accent).opacity(isSelected ? 0.10 : 0))
            }
            .softCard(cornerRadius: radius, elevation: role == .focus ? 0 : 1)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(tint ?? Theme.Colors.accent, lineWidth: 2)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(AppInteractionButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel ?? destination)
        .accessibilityHint(accessibilityHint ?? role.defaultHint(destination: destination))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

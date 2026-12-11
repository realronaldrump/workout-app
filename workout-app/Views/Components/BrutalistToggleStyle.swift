import SwiftUI

/// A themed wrapper around the native switch so accessibility retains the Switch trait,
/// keyboard behavior, and platform-standard interaction feedback.
struct AppToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: configuration.$isOn) {
            configuration.label
                .font(Theme.Typography.calloutStrong)
                .foregroundStyle(Theme.Colors.textPrimary)
        }
        .toggleStyle(.switch)
        .tint(Theme.Colors.success)
        .frame(minHeight: Theme.Layout.minimumTapTarget)
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.xs)
        .background(Theme.Colors.panelInset, in: RoundedRectangle(cornerRadius: Theme.CornerRadius.medium, style: .continuous))
    }
}

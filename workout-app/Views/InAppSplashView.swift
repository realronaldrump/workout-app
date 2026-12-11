import SwiftUI

struct InAppSplashView: View {
    var statusText: String?

    var body: some View {
        VStack(spacing: Theme.Spacing.lg) {
            WordmarkLockup()
            if let statusText {
                HStack(spacing: Theme.Spacing.sm) {
                    ProgressView()
                    Text(statusText)
                        .font(Theme.Typography.callout)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
        }
        .padding(.horizontal, Theme.Layout.screenGutter)
        .contentColumn(maxWidth: 520)
        .frame(maxHeight: .infinity)
        .background(SplashBackground())
        .accessibilityAddTraits(.isModal)
    }
}

#Preview {
    InAppSplashView(statusText: "Loading workouts…")
}

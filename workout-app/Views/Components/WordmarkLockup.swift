import SwiftUI

/// The cobalt stripe is the same lockup as the app icon. The plate is decorative
/// here and carries a measured weekly value on Today and the workout receipt.
struct WordmarkLockup: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Davis’s")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(.white.opacity(0.78))
                Text("BIG")
                    .font(Theme.Typography.wordmarkHugeCompact)
                Text("BEAUTIFUL")
                    .font(Theme.Typography.wordmarkBig)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color(red: 0.08, green: 0.29, blue: 0.84))
                Text("WORKOUT APP")
                    .font(Theme.Typography.wordmarkBigCompact)
            }
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !typeSize.isAccessibilitySize {
                PlateSculpture(progress: 1)
                    .frame(minWidth: 100, maxWidth: 220, minHeight: 150, idealHeight: 176, maxHeight: 220)
            }
        }
        .padding(.leading, Theme.Spacing.lg)
        .padding(.trailing, Theme.Spacing.sm)
        .padding(.vertical, Theme.Spacing.lg)
        .background(WeeklyGoalBackdrop())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Davis’s Big Beautiful Workout App")
    }
}

#Preview {
    WordmarkLockup()
        .padding(Theme.Spacing.lg)
}

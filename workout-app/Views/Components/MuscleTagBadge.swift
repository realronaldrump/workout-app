import SwiftUI

struct MuscleTagBadge: View {
    let tag: MuscleTag
    var role: ExerciseMuscleRole?

    var body: some View {
        HStack(spacing: 5) {
            // Identity rides on the dot; the label stays in ink so light muscle
            // hues (shoulders, calves) never become unreadable text.
            Circle()
                .fill(tag.tint.gradient)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(tag.displayName)
                .font(Theme.Typography.caption2Bold)
                .foregroundColor(Theme.Colors.textPrimary)
                .lineLimit(1)
            if let role {
                Text(role == .primary ? "Primary" : "Secondary")
                    .font(Theme.Typography.microLabel)
                    .foregroundColor(Theme.Colors.textTertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            Capsule().fill(tag.tint.opacity(0.11))
        )
        .accessibilityLabel(
            role.map { "\(tag.displayName), \($0.displayName) muscle" } ?? tag.displayName
        )
    }
}

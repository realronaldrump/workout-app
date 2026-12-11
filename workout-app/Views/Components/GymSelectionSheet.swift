import SwiftUI

enum GymSelection: Hashable {
    case allGyms
    case unassigned
    case gym(UUID)
}

struct GymSelectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var shouldAddNewAfterDismiss = false

    let title: String
    let gyms: [GymProfile]
    let selected: GymSelection
    let showAllGyms: Bool
    let showUnassigned: Bool
    let lastUsedGymId: UUID?
    let showLastUsed: Bool
    let showAddNew: Bool
    let onSelect: (GymSelection) -> Void
    let onAddNew: (() -> Void)?

    private var otherGyms: [GymProfile] {
        showLastUsed ? gyms.filter { $0.id != lastUsedGymId } : gyms
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AdaptiveBackground()

                ScrollView {
                    VStack(spacing: Theme.Spacing.sm) {
                        if showAllGyms {
                            optionRow(
                                title: "All gyms",
                                subtitle: nil,
                                icon: "globe.americas.fill",
                                tint: Theme.Colors.accentSecondary,
                                selection: .allGyms
                            )
                        }

                        if showUnassigned {
                            optionRow(
                                title: "Unassigned",
                                subtitle: nil,
                                icon: "mappin.slash",
                                tint: Theme.Colors.textTertiary,
                                selection: .unassigned
                            )
                        }

                        if showLastUsed,
                           let lastUsedGymId,
                           let lastUsedGym = gyms.first(where: { $0.id == lastUsedGymId }) {
                            optionRow(
                                title: lastUsedGym.name,
                                subtitle: ["Last used", lastUsedGym.address].compactMap { $0 }.joined(separator: " · "),
                                icon: "clock.fill",
                                tint: Theme.Colors.accent,
                                selection: .gym(lastUsedGym.id)
                            )
                        }

                        if !otherGyms.isEmpty {
                            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                                SectionHeading(title: "Gyms")
                                    .padding(.top, Theme.Spacing.lg)

                                ForEach(otherGyms) { gym in
                                    optionRow(
                                        title: gym.name,
                                        subtitle: gym.address,
                                        icon: "mappin.and.ellipse",
                                        tint: Theme.Colors.accent,
                                        selection: .gym(gym.id)
                                    )
                                }
                            }
                        } else if gyms.isEmpty && !showAddNew {
                            EmptyStateCard(
                                icon: "mappin.and.ellipse",
                                tint: Theme.Colors.accentSecondary,
                                title: "No gyms yet",
                                message: "Add a gym in Settings > Gyms first."
                            )
                        }

                        if showAddNew {
                            Button {
                                shouldAddNewAfterDismiss = true
                                dismiss()
                            } label: {
                                HStack(spacing: Theme.Spacing.md) {
                                    Image(systemName: "plus.circle.fill")
                                        .font(Theme.Iconography.title2)
                                        .foregroundStyle(Theme.Colors.accent)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Add gym")
                                            .font(Theme.Typography.headline)
                                            .foregroundColor(Theme.Colors.textPrimary)
                                    }

                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(Theme.Colors.textTertiary)
                                }
                                .padding(Theme.Spacing.lg)
                                .softCard(elevation: 1)
                            }
                            .buttonStyle(PressableCardButtonStyle())
                        }
                    }
                    .padding(Theme.Layout.screenGutter)
                    .contentColumn(maxWidth: 640)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .cancellationAction) {
                    AppToolbarButton(title: "Close", systemImage: "xmark", variant: .subtle) {
                        dismiss()
                    }
                }
            }
        }
        .onDisappear {
            guard shouldAddNewAfterDismiss else { return }
            shouldAddNewAfterDismiss = false
            onAddNew?()
        }
    }

    private func optionRow(
        title: String,
        subtitle: String?,
        icon: String,
        tint: Color,
        selection: GymSelection
    ) -> some View {
        Button {
            onSelect(selection)
            dismiss()
        } label: {
            HStack(spacing: Theme.Spacing.md) {
                Image(systemName: icon)
                    .font(Theme.Iconography.title3)
                    .foregroundStyle(tint)
                    .frame(width: 30)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(Theme.Typography.headline)
                        .foregroundColor(Theme.Colors.textPrimary)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(Theme.Typography.caption)
                            .foregroundColor(Theme.Colors.textSecondary)
                    }
                }

                Spacer()

                if selected == selection {
                    Image(systemName: "checkmark.circle.fill")
                        .accessibilityHidden(true)
                        .font(Theme.Typography.bodyLarge)
                        .foregroundColor(Theme.Colors.accent)
                }
            }
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, Theme.Spacing.sm)
            .frame(minHeight: 56)
            .background(selected == selection ? Theme.Colors.accentTint : Theme.Colors.panel,
                        in: RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            .contentShape(.rect)
        }
        .buttonStyle(PressableCardButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected == selection ? .isSelected : [])
    }
}

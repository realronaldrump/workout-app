import SwiftUI

struct FeatureGuidesView: View {
    @ObservedObject var iCloudManager: iCloudDocumentManager
    @EnvironmentObject private var dataManager: WorkoutDataManager
    @StateObject private var guideManager = FeatureGuideManager.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showingOnboarding = false

    private var groupedGuides: [(GuideCategory, [FeatureGuide])] {
        GuideCategory.allCases
            .sorted { $0.sortOrder < $1.sortOrder }
            .compactMap { category in
                let guides = FeatureGuideManager.guides(for: category)
                return guides.isEmpty ? nil : (category, guides)
            }
    }

    var body: some View {
        ZStack {
            AdaptiveBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    progressSection

                    ForEach(groupedGuides, id: \.0) { group in
                        categorySection(group.0, guides: group.1)
                    }

                    replayOnboardingSection
                }
                .padding(.horizontal, Theme.Layout.screenGutter)
                .padding(.top, Theme.Spacing.xs)
                .padding(.bottom, Theme.Spacing.xxl)
                .contentColumn()
            }
            .scrollIndicators(.hidden)
        }
        .fullScreenCover(isPresented: $showingOnboarding) {
            OnboardingView(
                isPresented: $showingOnboarding,
                dataManager: dataManager,
                iCloudManager: iCloudManager,
                hasSeenOnboarding: $hasSeenOnboarding
            )
        }
        .navigationTitle("Feature guides")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - Progress

    private var progressSection: some View {
        let guides = groupedGuides.flatMap { $0.1 }
        let remaining = guides.filter { !guideManager.isCompleted($0) }
        let completed = guides.count - remaining.count
        let progress = Double(completed) / Double(max(1, guides.count))

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.md) {
                if !dynamicTypeSize.isAccessibilitySize {
                    ProgressRing(progress: progress, lineWidth: 5)
                        .frame(width: 52, height: 52)
                        .overlay {
                            Image(systemName: remaining.isEmpty ? "checkmark" : "book")
                                .font(Theme.Iconography.title3Strong)
                                .foregroundStyle(Theme.Colors.accent)
                                .accessibilityHidden(true)
                        }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(remaining.isEmpty ? "All guides complete" : "\(completed) of \(guides.count) complete")
                        .font(Theme.Typography.cardHeader)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    if remaining.isEmpty {
                        Text("Open any guide to review it.")
                            .font(Theme.Typography.subheadline)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                }
            }

            if let next = remaining.first {
                NavigationLink(destination: GuideDetailView(guide: next)) {
                    HStack(spacing: Theme.Spacing.md) {
                        Text(completed == 0 ? "Start with \(next.title)" : "Up next · \(next.title)")
                            .font(Theme.Typography.headline)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.right")
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(Theme.Colors.accent)
                    .frame(minHeight: Theme.Layout.minimumTapTarget)
                    .contentShape(.rect)
                }
                .buttonStyle(AppInteractionButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 2)
    }

    // MARK: - Category Section

    private func categorySection(_ category: GuideCategory, guides: [FeatureGuide]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            SectionHeading(title: category.rawValue)

            VStack(spacing: 0) {
                ForEach(Array(guides.enumerated()), id: \.element.id) { index, guide in
                    NavigationLink(destination: GuideDetailView(guide: guide)) {
                        guideRow(guide, showsRule: index > 0)
                    }
                    .buttonStyle(PressableCardButtonStyle())
                }
            }
        }
    }

    // MARK: - Guide Row

    private func guideRow(_ guide: FeatureGuide, showsRule: Bool) -> some View {
        let isCompleted = guideManager.isCompleted(guide)

        return HStack(alignment: .center, spacing: Theme.Spacing.md) {
            if !dynamicTypeSize.isAccessibilitySize {
                IconTile(systemImage: guide.icon, tint: guide.iconColor)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(guide.title)
                    .font(Theme.Typography.title4)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(guide.subtitle)
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: Theme.Spacing.sm)

            if isCompleted {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Colors.success)
                    .font(Theme.Iconography.title3)
                    .accessibilityLabel("Done")
            }

            Image(systemName: "chevron.right")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textTertiary)
                .accessibilityHidden(true)
        }
        .ledgerRow(showsRule: showsRule)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Replay Onboarding

    private var replayOnboardingSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            SectionHeading(title: "Getting started")

            Button {
                showingOnboarding = true
            } label: {
                HStack(alignment: .center, spacing: Theme.Spacing.md) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Replay onboarding")
                            .font(Theme.Typography.title4)
                            .foregroundStyle(Theme.Colors.textPrimary)
                        Text("Go through the welcome steps again")
                            .font(Theme.Typography.subheadline)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }

                    Spacer(minLength: Theme.Spacing.sm)

                    Image(systemName: "chevron.right")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textTertiary)
                        .accessibilityHidden(true)
                }
                .ledgerRow(showsRule: false)
                .contentShape(.rect)
            }
            .buttonStyle(PressableCardButtonStyle())
        }
    }
}

import SwiftUI

struct GuideDetailView: View {
    let guide: FeatureGuide
    @StateObject private var guideManager = FeatureGuideManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                ForEach(guide.sections) { section in
                    sectionView(for: section.content)
                }
            }
            .padding(.horizontal, Theme.Layout.screenGutter)
            .padding(.bottom, Theme.Spacing.xl)
            .contentColumn(maxWidth: 640)
        }
        .background(AdaptiveBackground())
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .navigationTitle(guide.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Section Router

    @ViewBuilder
    private func sectionView(for content: GuideSectionContent) -> some View {
        switch content {
        case .hero(let icon, let iconColor, let title, let subtitle):
            GuideHeroSection(icon: icon, iconColor: iconColor, title: title, subtitle: subtitle)

        case .narrative(let text):
            GuideNarrative(text: text)

        case .sectionHeader(let title):
            GuideSectionHeader(title: title)

        case .feature(let icon, let color, let title, let description):
            GuideFeatureCard(icon: icon, color: color, title: title, description: description)

        case .featureGrid(let items):
            GuideFeatureGrid(items: items)

        case .steps(let steps):
            GuideStepsList(steps: steps)

        case .tip(let icon, let text):
            GuideTipCallout(icon: icon, text: text)

        case .demoSetLogger:
            DemoSetLogger()

        case .demoRecoverySignals:
            DemoRecoverySignals()

        case .demoChartSwitcher:
            DemoChartSwitcher()

        case .demoHealthCategories:
            DemoHealthCategories()

        case .demoTimeRange:
            DemoTimeRange()

        case .demoSessionBar:
            DemoSessionBar()

        case .annotatedMockup(let mockup):
            GuideAnnotatedMockup(mockup: mockup)
        }
    }

    private var bottomBar: some View {
        let isCompleted = guideManager.isCompleted(guide)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.md))
        return layout {
            if isCompleted {
                Label("Guide complete", systemImage: "checkmark.seal.fill")
                    .font(Theme.Typography.subheadlineStrong)
                    .foregroundStyle(Theme.Colors.success)
                    .fixedSize(horizontal: false, vertical: true)
                AppPrimaryButton(title: "Done") { dismiss() }
            } else {
                AppPrimaryButton(title: "Complete", systemImage: "checkmark") {
                    withAnimation(reduceMotion ? nil : Theme.Animation.quick) {
                        guideManager.markCompleted(guide)
                    }
                    Haptics.impact(.medium)
                }
                .accessibilityHint("Marks this guide complete")
            }
        }
        .padding(.horizontal, Theme.Layout.screenGutter)
        .padding(.vertical, Theme.Spacing.sm)
        .contentColumn(maxWidth: 640)
        .background(.bar)
    }
}

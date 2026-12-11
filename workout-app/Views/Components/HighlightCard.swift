import SwiftUI

struct HighlightItem: Identifiable {
    let id: String
    let title: String
    let value: String
    let subtitle: String?
    let icon: String
    let tint: Color
    let action: (() -> Void)?
    var isRecord = false
}

/// One noteworthy result, written as a log line: what happened, when, and a stamp
/// when it was a personal record.
struct HighlightCardView: View {
    let item: HighlightItem
    var showsRule = true
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if let action = item.action {
                Button(
                    action: {
                        Haptics.selection()
                        action()
                    },
                    label: {
                        content
                    }
                )
                .buttonStyle(PressableCardButtonStyle())
            } else {
                content
            }
        }
    }

    private var content: some View {
        let labels = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.sm))
        return HStack(alignment: .center, spacing: Theme.Spacing.sm) {
            if !typeSize.isAccessibilitySize {
                IconTile(systemImage: item.icon, tint: item.isRecord ? Theme.Colors.gold : item.tint)
            }
            VStack(alignment: .leading, spacing: 4) {
                labels {
                    if item.isRecord {
                        PRTag()
                    } else {
                        Text(item.title)
                            .font(Theme.Typography.captionStrong)
                            .foregroundStyle(item.tint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let subtitle = item.subtitle {
                        Text(subtitle)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                }

                Text(item.value)
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            if item.action != nil {
                Image(systemName: "chevron.right")
                    .font(Theme.Typography.captionBold)
                    .foregroundStyle(Theme.Colors.textTertiary)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .ledgerRow(showsRule: showsRule)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.title): \(item.value)\(item.subtitle.map { ", \($0)" } ?? "")")
        .accessibilityAddTraits(item.action != nil ? .isButton : [])
        .accessibilityHint(item.action != nil ? "Opens details" : "")
    }
}

struct HighlightsSectionView: View {
    let items: [HighlightItem]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            SectionHeading(title: items.count > 1 ? "Highlights" : "Latest result") {
                if items.count > 1 {
                    Button {
                        withAnimation(reduceMotion ? nil : Theme.Animation.smooth) { expanded.toggle() }
                    } label: {
                        TextLinkLabel(title: expanded ? "Show less" : "Show all (\(items.count))", showsChevron: false)
                    }
                    .buttonStyle(AppInteractionButtonStyle())
                }
            }
            VStack(spacing: 0) {
                ForEach(Array(items.prefix(expanded ? items.count : 1).enumerated()), id: \.element.id) { index, item in
                    HighlightCardView(item: item, showsRule: index > 0)
                }
            }
            .padding(.horizontal, Theme.Spacing.md)
            .softCard()
        }
    }
}

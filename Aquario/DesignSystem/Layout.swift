import SwiftUI

struct AquaCard<Content: View>: View {
    var padding: CGFloat = 16
    var fill = AquaTheme.surface
    var radius: CGFloat = AquaTheme.cardRadius
    @ViewBuilder var content: () -> Content
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        content().frame(maxWidth: .infinity, alignment: .leading).padding(padding)
            .background { shape.fill(fill).shadow(color: AquaTheme.cardShadow, radius: 5, x: 0, y: 2) }
            .overlay { shape.strokeBorder(AquaTheme.border).allowsHitTesting(false) }
    }
}

struct AquaPanel<Header: View, Content: View>: View {
    var fill = AquaTheme.surface
    @ViewBuilder var header: () -> Header
    @ViewBuilder var content: () -> Content

    var body: some View {
        AquaCard(padding: 0, fill: fill) {
            VStack(alignment: .leading, spacing: 0) {
                header()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(AquaTheme.tint)
                content()
            }
            .clipShape(RoundedRectangle(cornerRadius: AquaTheme.cardRadius))
        }
    }
}

struct AquaGroup<Content: View>: View {
    let title: String
    var fill = AquaTheme.surface
    var spacing: CGFloat = 9
    var headerAction: (() -> Void)? = nil
    var centeredTitle = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        AquaPanel(fill: fill) {
            if let headerAction {
                Button(action: headerAction) {
                    heading.frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
            } else {
                heading.accessibilityAddTraits(.isHeader)
            }
        } content: {
            VStack(alignment: .leading, spacing: spacing, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(13)
        }
    }

    private var heading: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(AquaTheme.title(.title3))
                .foregroundStyle(AquaTheme.ink)
            if headerAction != nil {
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AquaTheme.muted)
                    .accessibilityHidden(true)
            }
        }
    }
}

struct AquaPage<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18, content: content)
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(AquaTheme.background.ignoresSafeArea())
        .foregroundStyle(AquaTheme.ink)
    }
}

struct PageHeading<Action: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    var detail: String? = nil
    var compact = false
    @ViewBuilder var action: () -> Action

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 12) {
                        heading.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        action().fixedSize(horizontal: true, vertical: false)
                    }

                    stacked
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading
            action()
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(AquaTheme.title(compact ? .title2 : .largeTitle))
                .tracking(-0.6)
                .accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).font(.subheadline).foregroundStyle(AquaTheme.muted) }
        }
    }
}

extension PageHeading where Action == EmptyView {
    init(title: String, detail: String? = nil) {
        self.init(title: title, detail: detail, action: { EmptyView() })
    }
}

struct EmptyCard: View {
    let title: String
    let icon: String
    let detail: String

    var body: some View {
        AquaCard(padding: 16) {
            HStack(alignment: .top, spacing: 12) {
                AquaIcon(symbol: icon)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(AquaTheme.muted)
                }
            }.accessibilityElement(children: .combine)
        }
    }
}

struct AquaIcon: View {
    let symbol: String
    var color = AquaTheme.accent
    var fill = AquaTheme.tint

    var body: some View {
        Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(color)
            .frame(width: 36, height: 36)
            .background(fill, in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
            .accessibilityHidden(true)
    }
}

struct AquaIconButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(width: 44, height: 44)
            .foregroundStyle(AquaTheme.accent)
            .background(AquaTheme.tint, in: RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
            .contentShape(RoundedRectangle(cornerRadius: AquaTheme.controlRadius))
            .opacity(enabled ? 1 : 0.5)
            .overlay {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: AquaTheme.controlRadius).fill(AquaTheme.accent.opacity(0.12)).allowsHitTesting(false)
                }
            }
    }
}

struct SectionHeading: View {
    var title: String
    var detail: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(AquaTheme.title(.title3)).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).font(.subheadline).foregroundStyle(AquaTheme.muted) }
        }
    }
}

struct StatusBadge: View {
    var title: String
    var icon: String = "circle.fill"
    var color: Color = AquaTheme.accent
    var body: some View {
        Label(title, systemImage: icon).font(.caption.weight(.semibold))
            .foregroundStyle(color).padding(.horizontal, 10).padding(.vertical, 7)
            .background(color.opacity(0.12), in: Capsule())
    }
}

struct DashboardTile: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(AquaTheme.muted) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold)).foregroundStyle(AquaTheme.muted)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

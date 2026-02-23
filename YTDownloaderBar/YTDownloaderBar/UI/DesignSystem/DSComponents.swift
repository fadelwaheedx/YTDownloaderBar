import SwiftUI

struct DSSectionCard<Content: View>: View {
    let title: String
    var subtitle: String?
    var icon: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                if let icon {
                    Image(systemName: icon)
                        .foregroundStyle(DS.Colors.primaryAccent)
                        .font(DS.Typography.sectionTitle)
                }
                Text(title)
                    .font(DS.Typography.sectionTitle.weight(.bold))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                }
            }
            
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .fill(DS.Colors.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .stroke(DS.Colors.divider.opacity(0.5), lineWidth: 0.5)
        )
        .shadow(color: DS.Colors.shadow, radius: 4, x: 0, y: 2)
    }
}

struct DSHelperText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(DS.Typography.caption)
            .foregroundStyle(DS.Colors.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, DS.Spacing.xxs)
    }
}

enum DSBadgeStyle {
    case outline
    case filled
}

struct DSBadge: View {
    let text: String
    let color: Color
    var icon: String? = nil
    var style: DSBadgeStyle = .outline

    var body: some View {
        HStack(spacing: DS.Spacing.xxs) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
            }
            Text(text.uppercased())
                .font(.system(size: 10, weight: .black))
        }
        .foregroundStyle(style == .filled ? .white : color)
        .padding(.horizontal, DS.Spacing.xs)
        .padding(.vertical, 2)
        .background(
            Capsule()
                .fill(style == .filled ? color : color.opacity(0.12))
        )
        .overlay(
            Capsule()
                .stroke(color.opacity(0.3), lineWidth: 1)
                .opacity(style == .filled ? 0 : 1)
        )
    }
}

enum DSButtonStyle {
    case primary
    case secondary
    case link
}

struct DSButton: View {
    let title: String
    var icon: String?
    var style: DSButtonStyle = .primary
    var isLoading: Bool = false
    let action: () -> Void
    
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.xs) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                } else if let icon {
                    Image(systemName: icon)
                }
                Text(title)
                    .font(DS.Typography.body.weight(style == .primary ? .bold : .semibold))
            }
            .padding(.horizontal, style == .link ? 0 : DS.Spacing.md)
            .padding(.vertical, style == .link ? 4 : DS.Spacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(DSButtonStyleModifier(style: style, isHovered: isHovered))
        .disabled(isLoading)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityLabel(title)
    }
}

private struct DSButtonStyleModifier: ButtonStyle {
    let style: DSButtonStyle
    let isHovered: Bool

    func makeBody(configuration: Configuration) -> some View {
        switch style {
        case .primary:
            configuration.label
                .background(
                    DS.Colors.primaryAccent
                        .brightness(isHovered ? 0.05 : 0)
                        .opacity(configuration.isPressed ? 0.8 : 1.0)
                )
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
                .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
                .animation(.easeOut(duration: 0.15), value: isHovered)
        case .secondary:
            configuration.label
                .background(
                    DS.Colors.secondaryBackground
                        .brightness(isHovered ? -0.02 : 0)
                        .opacity(configuration.isPressed ? 0.8 : 1.0)
                )
                .foregroundStyle(DS.Colors.text)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .stroke(DS.Colors.divider, lineWidth: 1)
                )
                .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
                .animation(.easeOut(duration: 0.15), value: isHovered)
        case .link:
            configuration.label
                .foregroundStyle(DS.Colors.primaryAccent)
                .brightness(isHovered ? 0.1 : 0)
                .opacity(configuration.isPressed ? 0.6 : 1.0)
                .animation(.easeOut(duration: 0.15), value: isHovered)
        }
    }
}

struct InstallDiagnosticConsole: View {
    let entries: [InstallDiagnosticEntry]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Spacing.xs) {
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        HStack(spacing: DS.Spacing.xs) {
                            Circle()
                                .fill(levelColor(entry.level))
                                .frame(width: 6, height: 6)
                            Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                .font(DS.Typography.caption)
                                .foregroundStyle(DS.Colors.secondaryText)
                        }
                        Text(entry.message)
                            .font(DS.Typography.mono)
                        if let action = entry.suggestedAction {
                            Text(action)
                                .font(DS.Typography.caption)
                                .foregroundStyle(DS.Colors.secondaryText)
                        }
                    }
                    .padding(.bottom, DS.Spacing.xs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Spacing.sm)
        }
        .frame(minHeight: 140, maxHeight: 240)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(DS.Colors.secondaryBackground)
        )
    }

    private func levelColor(_ level: InstallDiagnosticLevel) -> Color {
        switch level {
        case .info:
            return DS.Colors.primaryAccent
        case .warning:
            return DS.Colors.warning
        case .error:
            return DS.Colors.danger
        }
    }
}

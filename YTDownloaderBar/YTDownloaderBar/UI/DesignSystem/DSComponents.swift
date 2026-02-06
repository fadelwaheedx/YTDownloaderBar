import SwiftUI

struct DSSectionCard<Content: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                Text(title)
                    .font(DS.Typography.sectionTitle)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                }
            }
            content
        }
        .padding(DS.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .fill(DS.Colors.cardBackground)
        )
    }
}

struct DSHelperText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(DS.Typography.caption)
            .foregroundStyle(DS.Colors.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct DSBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(DS.Typography.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, DS.Spacing.xs)
            .padding(.vertical, DS.Spacing.xxs)
            .overlay(
                Capsule().stroke(color.opacity(0.4), lineWidth: 1)
            )
    }
}

struct InstallDiagnosticConsole: View {
    let entries: [InstallDiagnosticEntry]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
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
                .fill(DS.Colors.subtleBackground)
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

import SwiftUI

enum DS {
    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
    }

    enum Radius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
    }

    enum Typography {
        static let title = Font.system(size: 24, weight: .bold)
        static let sectionTitle = Font.system(size: 14, weight: .bold)
        static let body = Font.system(size: 13, weight: .regular)
        static let caption = Font.system(size: 11, weight: .medium)
        static let mono = Font.system(size: 11, weight: .regular, design: .monospaced)
    }

    enum Colors {
        static let primaryAccent = Color.accentColor
        static let background = Color(nsColor: .windowBackgroundColor)
        static let secondaryBackground = Color(nsColor: .controlBackgroundColor)
        static let tertiaryBackground = Color(nsColor: .underPageBackgroundColor)
        static let cardBackground = Color(nsColor: .textBackgroundColor).opacity(0.5)
        static let text = Color.primary
        static let secondaryText = Color.secondary
        static let tertiaryText = Color.secondary.opacity(0.7)
        
        static let success = Color.green
        static let warning = Color.orange
        static let danger = Color.red
        
        static let divider = Color(nsColor: .separatorColor)
        static let shadow = Color.black.opacity(0.1)
    }

    static func adaptiveSpacing(_ width: CGFloat) -> CGFloat {
        width > 600 ? Spacing.lg : Spacing.md
    }
}

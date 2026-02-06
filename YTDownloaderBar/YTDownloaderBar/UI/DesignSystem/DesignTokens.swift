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
        static let sectionTitle = Font.system(size: 16, weight: .semibold)
        static let body = Font.system(size: 14, weight: .regular)
        static let caption = Font.system(size: 12, weight: .regular)
        static let mono = Font.system(size: 12, weight: .regular, design: .monospaced)
    }

    enum Colors {
        static let primaryAccent = Color.blue
        static let cardBackground = Color(nsColor: .windowBackgroundColor).opacity(0.6)
        static let subtleBackground = Color(nsColor: .controlBackgroundColor)
        static let success = Color.green
        static let warning = Color.orange
        static let danger = Color.red
        static let secondaryText = Color.secondary
    }
}

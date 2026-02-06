import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case downloads
    case network
    case shortcuts
    case advanced
    case about
    case debug

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .downloads: return "Downloads"
        case .network: return "Network/Proxy"
        case .shortcuts: return "Shortcuts"
        case .advanced: return "Advanced"
        case .about: return "About"
        case .debug: return "Debug"
        }
    }

    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .downloads: return "square.grid.2x2"
        case .network: return "eye"
        case .shortcuts: return "command"
        case .advanced: return "slider.horizontal.3"
        case .about: return "info.circle"
        case .debug: return "ladybug"
        }
    }
}

struct SettingsRootView: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var urlText: String
    @State private var selectedTab: SettingsTab = .downloads

    private var availableTabs: [SettingsTab] {
        var tabs: [SettingsTab] = [.general, .downloads, .network, .shortcuts, .advanced, .about]
        if viewModel.settingsStore.model.showDebugSettings {
            tabs.append(.debug)
        }
        return tabs
    }

    var body: some View {
        VStack(spacing: 0) {
            topTabs
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    content
                }
                .padding(DS.Spacing.lg)
            }
        }
        .frame(minWidth: 880, minHeight: 640)
    }

    private var topTabs: some View {
        HStack(spacing: DS.Spacing.sm) {
            ForEach(availableTabs) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: DS.Spacing.xs) {
                        Image(systemName: tab.icon)
                        Text(tab.title)
                    }
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, DS.Spacing.xs)
                    .foregroundStyle(selectedTab == tab ? DS.Colors.primaryAccent : .primary)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Radius.sm)
                            .fill(selectedTab == tab ? DS.Colors.primaryAccent.opacity(0.12) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings-tab-\(tab.rawValue)")
            }
            Spacer()
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
    }

    @ViewBuilder
    private var content: some View {
        switch selectedTab {
        case .general:
            GeneralTabView(viewModel: viewModel)
        case .downloads:
            DownloadsTabView(viewModel: viewModel, urlText: $urlText)
        case .network:
            NetworkTabView(viewModel: viewModel)
        case .shortcuts:
            ShortcutsTabView(viewModel: viewModel)
        case .advanced:
            AdvancedTabView(viewModel: viewModel)
        case .about:
            AboutTabView(viewModel: viewModel)
        case .debug:
            DebugTabView(viewModel: viewModel)
        }
    }
}

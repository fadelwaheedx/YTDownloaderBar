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
    @State private var selectedTab: SettingsTab? = .downloads

    private var availableTabs: [SettingsTab] {
        var tabs: [SettingsTab] = [.general, .downloads, .network, .shortcuts, .advanced, .about]
        if viewModel.settingsStore.model.showDebugSettings {
            tabs.append(.debug)
        }
        return tabs
    }

    var body: some View {
        NavigationSplitView {
            List(availableTabs, selection: $selectedTab) { tab in
                Label(tab.title, systemImage: tab.icon)
                    .tag(Optional(tab))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selectedTab = tab
                    }
                    .accessibilityIdentifier("settings-tab-\(tab.rawValue)")
            }
            .navigationTitle("Settings")
            .listStyle(.sidebar)
            .frame(minWidth: 220)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    content(for: selectedTab ?? .downloads)
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 880, minHeight: 640)
        .onAppear {
            normalizeSelectedTab()
        }
        .onChange(of: viewModel.settingsStore.model.showDebugSettings) { _, _ in
            normalizeSelectedTab()
        }
    }

    @ViewBuilder
    private func content(for tab: SettingsTab) -> some View {
        switch tab {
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

    private func normalizeSelectedTab() {
        guard let selectedTab else {
            self.selectedTab = .downloads
            return
        }
        if selectedTab == .debug && !viewModel.settingsStore.model.showDebugSettings {
            self.selectedTab = .downloads
        }
    }
}

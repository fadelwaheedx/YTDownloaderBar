import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case library
    case sitesProfiles
    case general
    case downloads
    case network
    case shortcuts
    case advanced
    case about
    case diagnostics
    case debug

    var id: String { rawValue }

    var title: String {
        switch self {
        case .library: return "Library / History"
        case .sitesProfiles: return "Sites & Profiles"
        case .general: return "General"
        case .downloads: return "Downloads"
        case .network: return "Network/Proxy"
        case .shortcuts: return "Shortcuts"
        case .advanced: return "Advanced"
        case .about: return "About"
        case .diagnostics: return "Diagnostics"
        case .debug: return "Debug"
        }
    }

    var icon: String {
        switch self {
        case .library: return "books.vertical"
        case .sitesProfiles: return "globe"
        case .general: return "gearshape"
        case .downloads: return "square.grid.2x2"
        case .network: return "eye"
        case .shortcuts: return "command"
        case .advanced: return "slider.horizontal.3"
        case .about: return "info.circle"
        case .diagnostics: return "stethoscope"
        case .debug: return "ladybug"
        }
    }
}

struct SettingsRootView: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject private var settingsStore: SettingsStore
    @Binding var urlText: String
    @State private var selectedTab: SettingsTab? = .downloads

    init(viewModel: AppViewModel, urlText: Binding<String>) {
        self.viewModel = viewModel
        self._settingsStore = ObservedObject(wrappedValue: viewModel.settingsStore)
        self._urlText = urlText
    }

    private var availableTabs: [SettingsTab] {
        var tabs: [SettingsTab] = [.downloads, .library, .sitesProfiles, .general, .network, .shortcuts, .advanced]
        if viewModel.diagnosticsTabVisible {
            tabs.append(.diagnostics)
        }
        tabs.append(.about)
        #if DEBUG
        tabs.append(.debug)
        #else
        if settingsStore.model.showDebugSettings || ProcessInfo.processInfo.arguments.contains("--uitest") {
            tabs.append(.debug)
        }
        #endif
        return tabs
    }

    var body: some View {
        NavigationSplitView {
            ZStack {
                DS.Colors.secondaryBackground
                    .ignoresSafeArea()
                
                List(availableTabs, selection: $selectedTab) { tab in
                    Label(tab.title, systemImage: tab.icon)
                        .tag(tab)
                        .accessibilityIdentifier("settings-tab-\(tab.rawValue)")
                        .accessibilityLabel(tab.title)
                        .accessibilityAddTraits(.isButton)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Settings")
            .frame(minWidth: 240)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    content(for: selectedTab ?? .downloads)
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .background(DS.Colors.background)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 920, minHeight: 680)
        .onAppear {
            normalizeSelectedTab()
        }
        .onChange(of: settingsStore.model.showDebugSettings) { _, _ in
            normalizeSelectedTab()
        }
        .onChange(of: settingsStore.model.appMode) { _, _ in
            normalizeSelectedTab()
        }
    }

    @ViewBuilder
    private func content(for tab: SettingsTab) -> some View {
        switch tab {
        case .library:
            LibraryHistoryTabView(viewModel: viewModel)
        case .sitesProfiles:
            SitesProfilesTabView(viewModel: viewModel)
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
        case .diagnostics:
            DiagnosticsTabView(viewModel: viewModel)
        case .debug:
            DebugTabView(viewModel: viewModel)
        }
    }

    private func normalizeSelectedTab() {
        guard let selectedTab else {
            self.selectedTab = .downloads
            return
        }
        if selectedTab == .diagnostics && !viewModel.diagnosticsTabVisible {
            self.selectedTab = .downloads
            return
        }
        if selectedTab == .debug && !settingsStore.model.showDebugSettings {
            self.selectedTab = .downloads
        }
    }
}

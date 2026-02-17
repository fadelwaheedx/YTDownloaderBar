import SwiftUI
import AppKit

private enum OnboardingStep: Int, CaseIterable {
    case welcome
    case toolCheck
    case quickStart

    var title: String {
        switch self {
        case .welcome: return "Welcome"
        case .toolCheck: return "Tool Check"
        case .quickStart: return "Quick Start"
        }
    }
}

struct OnboardingView: View {
    @ObservedObject var viewModel: AppViewModel
    let onComplete: () -> Void
    let onOpenPanel: () -> Void

    @State private var toolStatus = ToolStatus()
    @State private var copied = false
    @State private var step: OnboardingStep = .welcome
    @State private var showInstallerOutput = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("YT Downloader Setup")
                .font(DS.Typography.title)
                .accessibilityIdentifier("onboarding-title")

            HStack(spacing: DS.Spacing.xs) {
                ForEach(OnboardingStep.allCases, id: \.self) { item in
                    Button {
                        step = item
                    } label: {
                        Text(item.title)
                            .font(DS.Typography.caption)
                            .padding(.horizontal, DS.Spacing.sm)
                            .padding(.vertical, DS.Spacing.xs)
                            .foregroundStyle(step == item ? DS.Colors.primaryAccent : .primary)
                            .background(
                                RoundedRectangle(cornerRadius: DS.Radius.sm)
                                    .fill(step == item ? DS.Colors.primaryAccent.opacity(0.12) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            Group {
                switch step {
                case .welcome:
                    welcomeContent
                case .toolCheck:
                    toolCheckContent
                case .quickStart:
                    quickStartContent
                }
            }

            HStack {
                Button("Back") {
                    if let previous = OnboardingStep(rawValue: max(0, step.rawValue - 1)) {
                        step = previous
                    }
                }
                .disabled(step == .welcome)

                Button("Open Panel…") { onOpenPanel() }

                Spacer()

                Button(step == .quickStart ? "Continue" : "Next") {
                    if step == .quickStart {
                        viewModel.settingsStore.didCompleteOnboarding = true
                        onComplete()
                    } else if let next = OnboardingStep(rawValue: min(OnboardingStep.allCases.count - 1, step.rawValue + 1)) {
                        step = next
                    }
                }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("onboarding-continue")
            }
        }
        .padding(20)
        .frame(minWidth: 680, minHeight: 500)
        .onAppear {
            viewModel.refreshInstallerToolScan()
            refresh()
        }
    }

    private var welcomeContent: some View {
        DSSectionCard(title: "Menu bar downloader", subtitle: "Agent-style workflow") {
            Text("This app runs in your menu bar and executes yt-dlp with process arguments for predictable, script-free downloads.")
            DSHelperText(text: "You can always return to this setup flow from the menu using Onboarding…")
            DSHelperText(text: "When you choose Open Command, macOS may ask permission to control Terminal. This is used only to prefill install commands.")
            HStack {
                DSBadge(text: "No Dock icon", color: DS.Colors.primaryAccent)
                DSBadge(text: "Process-based runner", color: DS.Colors.primaryAccent)
                DSBadge(text: "Install diagnostics", color: DS.Colors.primaryAccent)
            }
        }
    }

    private var toolCheckContent: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            DSSectionCard(title: "Tool status", subtitle: "Required before first real download") {
                ForEach(ToolPolicy.requiredTools, id: \.self) { tool in
                    statusRow(
                        title: "\(tool.rawValue) (required)",
                        path: toolStatus.path(for: tool),
                        required: true
                    )
                }
                if !ToolPolicy.optionalTools.isEmpty {
                    ForEach(ToolPolicy.optionalTools, id: \.self) { tool in
                        statusRow(
                            title: "\(tool.rawValue) (optional)",
                            path: toolStatus.path(for: tool),
                            required: false
                        )
                    }
                }
                DSHelperText(text: "Required tools block first-run downloads.")
                Button("Refresh status") { refresh() }
            }

            DSSectionCard(title: "Install with Homebrew", subtitle: "One-click actions") {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Install command")
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                    Text(commandText)
                        .font(DS.Typography.mono)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: DS.Radius.sm)
                                .fill(DS.Colors.subtleBackground)
                        )
                    Text("Update command")
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                    Text(updateCommandText)
                        .font(DS.Typography.mono)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: DS.Radius.sm)
                                .fill(DS.Colors.subtleBackground)
                        )
                }

                HStack {
                    Button("Install Only Missing Tools") { viewModel.installDependencies(mode: .missingOnly) }
                        .accessibilityIdentifier("onboarding-install-only-missing-tools")
                    Button("Update Dependencies") { viewModel.updateDependencies(mode: .missingOnly) }
                        .accessibilityIdentifier("onboarding-update-dependencies")
                    Button("Open Command…") { viewModel.installDependencies(mode: .prefilledTerminal) }
                        .accessibilityIdentifier("open-install-command")
                    Button("Open Update Command…") { viewModel.updateDependencies(mode: .prefilledTerminal) }
                        .accessibilityIdentifier("open-update-command")
                    Button(copied ? "Copied" : "Copy Install Command") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(commandText, forType: .string)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    }
                    Button("Copy Update Command") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(updateCommandText, forType: .string)
                    }
                    Button("Open brew.sh") { viewModel.openBrewWebsite() }
                }

                Button(showInstallerOutput ? "Hide Installer Output" : "Show Installer Output") {
                    showInstallerOutput.toggle()
                }
                .buttonStyle(.link)

                if !toolStatus.missingRequired.isEmpty {
                    DSHelperText(text: "Missing required tools: \(toolStatus.missingRequired.joined(separator: ", ")).")
                } else if !toolStatus.missingOptional.isEmpty {
                    DSHelperText(text: "Required tools are installed. Additional tools still missing: \(toolStatus.missingOptional.joined(separator: ", ")).")
                }

                if showInstallerOutput {
                    InstallDiagnosticConsole(entries: viewModel.installDiagnostics)
                }
            }
        }
    }

    private var quickStartContent: some View {
            DSSectionCard(title: "Quick start", subtitle: "First-run flow") {
            Text("1. Open panel and paste one or more URLs")
            Text("2. Confirm output folder and compatibility preset")
            Text("3. Start download and monitor progress in popover")
            DSHelperText(text: "If required tools are still missing, install them before first download.")

            HStack {
                Button("Open Downloads Folder") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: viewModel.settingsStore.model.outputFolder))
                }
                Button("View Install Log") {
                    viewModel.viewInstallLog()
                }
            }
        }
    }

    private func refresh() {
        let scan = viewModel.toolLocator.scan()
        toolStatus = ToolStatus(ytDlp: scan.ytDlp, ffmpeg: scan.ffmpeg, aria2c: scan.aria2c)
    }

    private var commandText: String {
        viewModel.installCommandPreview()
    }

    private var updateCommandText: String {
        viewModel.updateCommandPreview()
    }

    private func statusRow(title: String, path: URL?, required: Bool) -> some View {
        HStack {
            Image(systemName: path == nil ? "xmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(path == nil ? (required ? DS.Colors.danger : DS.Colors.warning) : DS.Colors.success)
            Text(title)
            Spacer()
            Text(path?.path ?? "Not found")
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
                .lineLimit(1)
        }
        .accessibilityLabel("\(title) \(path == nil ? "not found" : "found")")
    }
}

private struct ToolStatus {
    var ytDlp: URL?
    var ffmpeg: URL?
    var aria2c: URL?

    func path(for tool: ToolID) -> URL? {
        switch tool {
        case .ytDlp:
            return ytDlp
        case .ffmpeg:
            return ffmpeg
        case .aria2c:
            return aria2c
        }
    }

    var missingRequired: [String] {
        ToolPolicy.requiredTools.compactMap { path(for: $0) == nil ? $0.rawValue : nil }
    }

    var missingOptional: [String] {
        ToolPolicy.optionalTools.compactMap { path(for: $0) == nil ? $0.rawValue : nil }
    }

    var missingInstallable: [String] {
        ToolPolicy.installableTools.compactMap { path(for: $0) == nil ? $0.rawValue : nil }
    }
}

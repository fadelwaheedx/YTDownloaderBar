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
        .onAppear { refresh() }
    }

    private var welcomeContent: some View {
        DSSectionCard(title: "Menu bar downloader", subtitle: "Agent-style workflow") {
            Text("This app runs in your menu bar and executes yt-dlp with process arguments for predictable, script-free downloads.")
            DSHelperText(text: "You can always return to this setup flow from the menu using Onboarding…")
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
                statusRow("yt-dlp (required)", path: toolStatus.ytDlp)
                statusRow("ffmpeg (recommended)", path: toolStatus.ffmpeg)
                statusRow("aria2c (optional)", path: toolStatus.aria2c)
                Button("Refresh status") { refresh() }
            }

            DSSectionCard(title: "Install with Homebrew", subtitle: "One-click actions") {
                Text(commandText)
                    .font(DS.Typography.mono)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Radius.sm)
                            .fill(DS.Colors.subtleBackground)
                    )

                HStack {
                    Button("Install Missing") { viewModel.installDependencies(mode: .missingOnly) }
                    Button("Open Command…") { viewModel.installDependencies(mode: .silentMissingOnly) }
                    Button(copied ? "Copied" : "Copy Command") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(commandText, forType: .string)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    }
                    Button("Open brew.sh") { viewModel.openBrewWebsite() }
                }

                Button(showInstallerOutput ? "Hide Installer Output" : "Show Installer Output") {
                    showInstallerOutput.toggle()
                }
                .buttonStyle(.link)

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
            DSHelperText(text: "If tools are still missing, you can continue and install later. Optional tools can be skipped.")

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
        let missing = toolStatus.missing
        if missing.isEmpty {
            return "All tools are installed"
        }
        return "brew install " + missing.joined(separator: " ")
    }

    private func statusRow(_ title: String, path: URL?) -> some View {
        HStack {
            Image(systemName: path == nil ? "xmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(path == nil ? DS.Colors.danger : DS.Colors.success)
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

    var missing: [String] {
        var items: [String] = []
        if ytDlp == nil { items.append("yt-dlp") }
        if ffmpeg == nil { items.append("ffmpeg") }
        if aria2c == nil { items.append("aria2c") }
        return items
    }
}

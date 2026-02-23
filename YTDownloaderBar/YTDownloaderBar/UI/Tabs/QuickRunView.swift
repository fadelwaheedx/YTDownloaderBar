import SwiftUI

struct QuickRunView: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var urlText: String
    
    var body: some View {
        let inputAnalysis = viewModel.latestInputAnalysis
        let settings = viewModel.settingsStore.model
        
        DSSectionCard(title: "Quick Run", subtitle: "Muscle-memory lane: input, verify, run, cancel", icon: "bolt.fill") {
            if !ABTestingService.shared.isEnabled(.minimalistInput) {
                Picker("Mode", selection: viewModel.settingsStore.binding(for: \.appMode)) {
                    Text("Simple").tag(AppMode.casual)
                    Text("Pro").tag(AppMode.pro)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("downloads-mode-picker")
                .accessibilityHint("Switches between casual and professional interface modes.")

                Picker("Start behavior", selection: viewModel.settingsStore.binding(for: \.jobStartPolicy)) {
                    Text("Auto-start").tag(JobStartPolicy.autoAfterValidation)
                    Text("Manual queue").tag(JobStartPolicy.manual)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("start-policy-picker")
                .accessibilityHint("Configures whether downloads start immediately or are added to the queue.")
            }

            HStack {
                DSButton(title: "New Download…", icon: "plus", style: .secondary) {
                    NotificationCenter.default.post(name: NSNotification.Name("OpenNewDownloadModal"), object: nil)
                }
                .accessibilityIdentifier("new-download-modal-open")
                Spacer()
            }

            TextEditor(text: $urlText)
                .font(DS.Typography.body)
                .frame(minHeight: 90)
                .padding(DS.Spacing.xs)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .stroke(Color.gray.opacity(0.25), lineWidth: 1)
                )
                .accessibilityIdentifier("input-urls")
                .accessibilityLabel("URL Input")

            analysisSummary(analysis: inputAnalysis)
            
            if !inputAnalysis.rows.isEmpty {
                analysisList(rows: inputAnalysis.rows)
            }

            actionsRow(analysis: inputAnalysis, policy: settings.jobStartPolicy)
        }
    }
    
    private func analysisSummary(analysis: URLInputAnalysis) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Text("\(analysis.readyLinks.count) links ready")
                .font(DS.Typography.sectionTitle)
                .accessibilityIdentifier("links-ready")
            if !analysis.invalidLinks.isEmpty {
                DSBadge(text: "\(analysis.invalidLinks.count) invalid", color: DS.Colors.danger)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                    .accessibilityLabel("\(analysis.invalidLinks.count) invalid links")
            }
            if !analysis.duplicateLinks.isEmpty {
                DSBadge(text: "\(analysis.duplicateLinks.count) duplicates", color: DS.Colors.warning)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                    .accessibilityLabel("\(analysis.duplicateLinks.count) duplicate links")
            }
            if !analysis.blockedLinks.isEmpty {
                DSBadge(text: "\(analysis.blockedLinks.count) blocked", color: DS.Colors.danger)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                    .accessibilityLabel("\(analysis.blockedLinks.count) blocked links")
            }
            Spacer()
        }
    }
    
    private func analysisList(rows: [URLInputRow]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                ForEach(rows) { row in
                    HStack(spacing: DS.Spacing.xs) {
                        Image(systemName: rowIcon(row.state))
                            .foregroundStyle(rowColor(row.state))
                            .accessibilityLabel(row.state.rawValue)
                        Text(row.token)
                            .font(DS.Typography.caption)
                            .lineLimit(1)
                        Spacer()
                        Text(row.state.rawValue.capitalized)
                            .font(DS.Typography.caption)
                            .foregroundStyle(rowColor(row.state))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(row.state.rawValue): \(row.token)")
                }
            }
            .padding(DS.Spacing.xs)
        }
        .frame(minHeight: 60, maxHeight: 140)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(DS.Colors.secondaryBackground)
        )
        .accessibilityIdentifier("url-analysis-list")
    }
    
    private func actionsRow(analysis: URLInputAnalysis, policy: JobStartPolicy) -> some View {
        HStack {
            DSButton(title: "Paste", icon: "doc.on.clipboard", style: .primary) {
                urlText = viewModel.readClipboardText()
                viewModel.syncInputAnalysis(raw: urlText)
            }
            .accessibilityIdentifier("paste-from-clipboard")

            DSButton(title: policy == .manual ? "Add to Queue" : "Start Download", 
                     icon: policy == .manual ? "plus.circle" : "arrow.down.circle",
                     style: .primary) {
                let urls = URLParser.split(raw: urlText)
                viewModel.startDownload(urls: urls)
            }
            .tint(DS.Colors.success)
            .disabled(analysis.readyLinks.isEmpty || viewModel.largePlaylistConfirmationRequired)
            .accessibilityIdentifier("start-download")
            
            Spacer()
            
            if viewModel.downloadUIState.phase == .canceling {
                Text("Canceling...")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.warning)
                    .accessibilityIdentifier("cancelling-state")
            } else if viewModel.downloadUIState.isCancelable {
                DSButton(title: "Cancel", icon: "xmark.circle", style: .secondary) {
                    viewModel.cancel()
                }
                .accessibilityIdentifier("panel-cancel-download")
            }
        }
    }
    
    private func rowColor(_ state: URLInputRowState) -> Color {
        switch state {
        case .valid: return DS.Colors.success
        case .duplicate: return DS.Colors.warning
        case .invalid, .blocked: return DS.Colors.danger
        }
    }

    private func rowIcon(_ state: URLInputRowState) -> String {
        switch state {
        case .valid: return "checkmark.circle.fill"
        case .duplicate: return "doc.on.doc.fill"
        case .invalid: return "xmark.circle.fill"
        case .blocked: return "hand.raised.fill"
        }
    }
}

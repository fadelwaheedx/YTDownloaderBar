import SwiftUI
import UniformTypeIdentifiers

private enum DownloadDetailsTab: String, CaseIterable, Identifiable {
    case download = "Download"
    case options = "Options"
    case connections = "Connections"

    var id: String { rawValue }
}

struct DownloadsTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var urlText: String
    @State private var showAdvancedOptions = false
    @State private var showAuthAdvanced = false
    @State private var forcePlaylistUI = false
    @State private var showNewDownloadModal = false
    @State private var newDownloadURL = ""
    @State private var selectedDetailsItemID: UUID?
    @State private var selectedDetailsTab: DownloadDetailsTab = .download
    @State private var detailsBandwidthLimit = "0"
    @State private var detailsConnectionsCount = 8
    @State private var detailsRememberOnResume = false
    @State private var detailsShowCompletionDialog = true
    @State private var showingCookiesFileImporter = false
    @State private var showingOutputFolderImporter = false

    var body: some View {
        let settings = $viewModel.settingsStore.model
        let visibility = viewModel.panelVisibility(
            showAdvanced: showAdvancedOptions,
            showAuthAdvanced: showAuthAdvanced,
            forcePlaylistUI: forcePlaylistUI
        )

        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            DownloadsInputSection(viewModel: viewModel, urlText: $urlText)
            
            DownloadsAdvancedOptionsSection(
                viewModel: viewModel,
                visibility: visibility,
                showAdvancedOptions: $showAdvancedOptions,
                showAuthAdvanced: $showAuthAdvanced,
                forcePlaylistUI: $forcePlaylistUI,
                showingCookiesFileImporter: $showingCookiesFileImporter
            )

            smartPresetsCard

            DownloadsQueueSection(viewModel: viewModel, onOpenDetails: { id in openDetails(for: id) })

            if let category = viewModel.lastErrorCategory, let message = viewModel.lastErrorMessage {
                lastErrorCard(category: category, message: message)
                    .transition(ABTestingService.shared.isEnabled(.enhancedAnimations) 
                                ? .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), 
                                             removal: .scale.combined(with: .opacity))
                                : .move(edge: .top).combined(with: .opacity))
            }

            outputCard(settings: settings)
        }
        .onAppear {
            viewModel.syncInputAnalysis(raw: urlText)
        }
        .onChange(of: urlText) { _, newValue in
            viewModel.syncInputAnalysis(raw: newValue)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenNewDownloadModal"))) { _ in
            newDownloadURL = ""
            showNewDownloadModal = true
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: viewModel.latestInputAnalysis.blockedLinks.count)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: viewModel.downloadUIState.phase)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: viewModel.queueFailedCount)
        .sheet(isPresented: $showNewDownloadModal) {
            newDownloadModal
        }
        .sheet(isPresented: Binding(
            get: { selectedDetailsItemID != nil },
            set: { newValue in
                if !newValue {
                    selectedDetailsItemID = nil
                }
            }
        )) {
            if let detailsID = selectedDetailsItemID,
               let details = viewModel.downloadDetails(for: detailsID) {
                detailsSheet(details: details)
            } else {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text("Details unavailable")
                        .font(DS.Typography.sectionTitle)
                    Button("Close") {
                        selectedDetailsItemID = nil
                    }
                }
                .padding(DS.Spacing.lg)
            }
        }
        .sheet(isPresented: Binding(
            get: { viewModel.showingCompletionDialog },
            set: { newValue in
                if !newValue {
                    viewModel.dismissCompletionDialog()
                }
            }
        )) {
            completionDialogSheet
        }
        .fileImporter(
            isPresented: $showingCookiesFileImporter,
            allowedContentTypes: [.plainText],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            viewModel.settingsStore.model.cookiesFilePath = url.path
        }
        .fileImporter(
            isPresented: $showingOutputFolderImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            viewModel.settingsStore.model.outputFolder = url.path
        }
    }

    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(title)
                .font(DS.Typography.sectionTitle)
            Text(subtitle)
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
        }
    }

    private var smartPresetsCard: some View {
        DSSectionCard(title: "Smart Presets", subtitle: "Choose speed/quality profile before starting", icon: "wand.and.stars") {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Picker("Preset", selection: $viewModel.selectedPreset) {
                    ForEach(SmartPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("preset-picker")

                HStack {
                    DSButton(title: "Apply Preset", icon: "checkmark.circle", style: .secondary) {
                        viewModel.applySmartPreset(viewModel.selectedPreset)
                    }
                    .accessibilityIdentifier("apply-preset")
                    Spacer()
                }

                if let recommendation = viewModel.localRecommendation {
                    recommendationView(recommendation)
                }

                Text("Args summary: \(viewModel.presetArgumentSummary(viewModel.selectedPreset))")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
                    .accessibilityIdentifier("preset-arg-summary")
            }
        }
    }

    private func recommendationView(_ recommendation: LocalRecommendation) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(spacing: DS.Spacing.xs) {
                DSBadge(text: "Local Recommendation", color: DS.Colors.primaryAccent, style: .filled)
                Text(recommendation.preset.title)
                    .font(DS.Typography.sectionTitle)
            }

            Text(recommendation.reason)
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)

            ViewThatFits {
                HStack {
                    applyRecommendationButton
                    Spacer()
                    recommendationPathView(recommendation.outputFolder)
                }
                VStack(alignment: .leading) {
                    applyRecommendationButton
                    recommendationPathView(recommendation.outputFolder)
                }
            }
        }
        .padding(DS.Spacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(DS.Colors.secondaryBackground)
        )
    }

    private var applyRecommendationButton: some View {
        DSButton(title: "Apply Recommendation", icon: "sparkles", style: .primary) {
            _ = viewModel.applyLocalRecommendation()
        }
        .accessibilityIdentifier("apply-local-recommendation")
    }

    private func recommendationPathView(_ path: String) -> some View {
        Group {
            if path != "<redacted>" {
                Text(path)
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
                    .lineLimit(1)
            }
        }
    }

    private func lastErrorCard(category: DownloadErrorCategory, message: String) -> some View {
        DSSectionCard(title: "Last Error", subtitle: viewModel.errorCategoryTitle(category), icon: "exclamationmark.triangle.fill") {
            Text(message)
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
                .lineLimit(3)
            HStack {
                DSButton(title: viewModel.errorActionTitle(category), icon: "wrench.and.screwdriver.fill", style: .primary) {
                    viewModel.performErrorAction(for: category)
                }
                .accessibilityIdentifier("error-action-button")
                Spacer()
            }
        }
    }

    private func outputCard(settings: Binding<SettingsModel>) -> some View {
        DSSectionCard(title: "Output", subtitle: "Path, naming, and runtime behavior", icon: "folder.fill") {
            let outputRecipe = Binding<OutputRecipe>(
                get: { settings.outputRecipe.wrappedValue },
                set: { settings.outputRecipe.wrappedValue = $0 }
            )
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                HStack {
                    TextField("Output folder", text: settings.outputFolder)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("output-folder")
                    
                    DSButton(title: "Choose…", icon: "folder.badge.plus", style: .secondary) {
                        showingOutputFolderImporter = true
                    }
                }
                
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text("Filename template")
                        .font(DS.Typography.caption)
                    TextField("", text: settings.outputTemplate)
                        .textFieldStyle(.roundedBorder)
                }
                
                ViewThatFits {
                    HStack(spacing: DS.Spacing.md) {
                        containerPicker(outputRecipe)
                        processingPicker(outputRecipe)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        containerPicker(outputRecipe)
                        processingPicker(outputRecipe)
                    }
                }
                
                Toggle("Extract audio", isOn: Binding(
                    get: { outputRecipe.wrappedValue.extractAudio },
                    set: {
                        var next = outputRecipe.wrappedValue
                        next.extractAudio = $0
                        outputRecipe.wrappedValue = next
                    }
                ))
                
                if outputRecipe.wrappedValue.extractAudio {
                    audioOutputPicker(outputRecipe)
                }
                
                Picker("If file exists", selection: settings.outputConflictPolicy) {
                    Text("Skip").tag(OutputConflictPolicy.skip)
                    Text("Overwrite").tag(OutputConflictPolicy.overwrite)
                    Text("Auto-rename").tag(OutputConflictPolicy.autoRename)
                }
                .accessibilityIdentifier("output-conflict-policy")
                
                DSHelperText(text: "Auto-rename appends a unique suffix per queued link.")

                ViewThatFits {
                    HStack(spacing: DS.Spacing.lg) {
                        Toggle("Run in background", isOn: settings.runInBackground)
                        Toggle("Open folder when done", isOn: settings.openFolderWhenDone)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Toggle("Run in background", isOn: settings.runInBackground)
                        Toggle("Open folder when done", isOn: settings.openFolderWhenDone)
                    }
                }
            }
        }
    }

    private func containerPicker(_ recipe: Binding<OutputRecipe>) -> some View {
        Picker("Container", selection: Binding(
            get: { recipe.wrappedValue.container },
            set: {
                var next = recipe.wrappedValue
                next.container = $0
                recipe.wrappedValue = next
            }
        )) {
            Text("MP4").tag(OutputContainer.mp4)
            Text("MKV").tag(OutputContainer.mkv)
        }
    }

    private func processingPicker(_ recipe: Binding<OutputRecipe>) -> some View {
        Picker("Video processing", selection: Binding(
            get: { recipe.wrappedValue.transcodeMode },
            set: {
                var next = recipe.wrappedValue
                next.transcodeMode = $0
                recipe.wrappedValue = next
            }
        )) {
            Text("Remux").tag(OutputTranscodeMode.remux)
            Text("Recode").tag(OutputTranscodeMode.recode)
        }
    }

    private func audioOutputPicker(_ recipe: Binding<OutputRecipe>) -> some View {
        Picker("Audio output", selection: Binding(
            get: { recipe.wrappedValue.extractedAudioFormat },
            set: {
                var next = recipe.wrappedValue
                next.extractedAudioFormat = $0
                recipe.wrappedValue = next
            }
        )) {
            Text("M4A").tag(AudioFormat.m4a)
            Text("MP3").tag(AudioFormat.mp3)
            Text("Opus").tag(AudioFormat.opus)
            Text("FLAC").tag(AudioFormat.flac)
        }
    }

    private var newDownloadModal: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(spacing: DS.Spacing.xs) {
                Text("URL:")
                    .font(DS.Typography.sectionTitle)
                TextField("", text: $newDownloadURL)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("new-download-url-field")
            }
            HStack {
                Spacer()
                Button("Download") {
                    let urls = URLParser.split(raw: newDownloadURL)
                    if !urls.isEmpty {
                        urlText = urls.joined(separator: "\n")
                        viewModel.syncInputAnalysis(raw: urlText)
                        viewModel.startDownload(urls: urls)
                    }
                    showNewDownloadModal = false
                }
                .disabled(newDownloadURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("new-download-submit")
                Button("Cancel") {
                    showNewDownloadModal = false
                }
                .accessibilityIdentifier("new-download-cancel")
            }
        }
        .padding(DS.Spacing.lg)
        .frame(minWidth: 520)
    }

    private func detailsSheet(details: DownloadDetailsViewModel) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text(details.title)
                .font(.title2.weight(.semibold))
                .accessibilityIdentifier("download-details-title")
            Picker("Details Tab", selection: $selectedDetailsTab) {
                ForEach(DownloadDetailsTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("download-details-tabs")

            switch selectedDetailsTab {
            case .download:
                downloadDetailsTab(details: details)
            case .options:
                optionsDetailsTab(details: details)
            case .connections:
                connectionsDetailsTab(details: details)
            }
        }
        .padding(DS.Spacing.lg)
        .frame(minWidth: 760, minHeight: 560)
        .onAppear {
            syncDetailsDraft(from: details)
        }
    }

    private func downloadDetailsTab(details: DownloadDetailsViewModel) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            if let sourceURL = URL(string: details.sourceURL) {
                Link(details.sourceURL, destination: sourceURL)
                    .font(DS.Typography.sectionTitle)
                    .accessibilityIdentifier("details-url-link")
            } else {
                Text(details.sourceURL)
                    .font(DS.Typography.sectionTitle)
            }

            Grid(alignment: .leading, horizontalSpacing: DS.Spacing.md, verticalSpacing: DS.Spacing.xs) {
                GridRow {
                    Text("Status")
                    Text(details.status)
                        .foregroundStyle(details.status == "Failed" ? DS.Colors.danger : DS.Colors.primaryAccent)
                }
                GridRow {
                    Text("File Size")
                    Text(details.fileSizeDisplay)
                }
                GridRow {
                    Text("Downloaded")
                    Text("\(readableByteCount(details.downloadedBytes)) (\(String(format: "%.2f", details.percent))%)")
                }
                GridRow {
                    Text("Bandwidth")
                    Text(details.speedBps > 0 ? "\(Int64(Double(details.speedBps) / 1024.0)) KB/sec" : "Unknown")
                }
                GridRow {
                    Text("Remaining Time")
                    Text(details.etaSec.map { "\($0) sec" } ?? "Unknown")
                }
                GridRow {
                    Text("Resumable")
                    Text(details.resumable ? "Yes" : "No")
                        .foregroundStyle(details.resumable ? DS.Colors.success : DS.Colors.secondaryText)
                }
            }
            .font(DS.Typography.sectionTitle)

            ProgressView(value: max(0, min(details.percent, 100)), total: 100)
                .controlSize(.large)
                .accessibilityIdentifier("details-main-progress")

            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Segments: \(details.connectionsCount)")
                    .font(DS.Typography.sectionTitle)
                    .foregroundStyle(DS.Colors.primaryAccent)
                HStack(spacing: 2) {
                    ForEach(Array(details.segments.enumerated()), id: \.offset) { _, level in
                        Rectangle()
                            .fill(DS.Colors.primaryAccent.opacity(max(0.1, min(1.0, level))))
                            .frame(maxWidth: .infinity, minHeight: 14, maxHeight: 14)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(Color.black.opacity(0.4), lineWidth: 1)
                )
            }

            HStack(spacing: DS.Spacing.md) {
                if details.canPause || details.canResume {
                    Button(details.pauseOrResumeLabel) {
                        if details.pauseOrResumeLabel == "Pause" {
                            viewModel.pauseQueueItem(details.jobID)
                        } else {
                            viewModel.resumeQueueItem(details.jobID)
                        }
                    }
                    .accessibilityIdentifier("details-pause-resume")
                }
                Button("Cancel") {
                    viewModel.cancelQueueItem(details.jobID)
                }
                .disabled(!details.canCancel)
                .accessibilityIdentifier("details-cancel")
                if viewModel.settingsStore.model.appMode == .pro {
                    Button("Remove & Delete Partial Files") {
                        viewModel.removeAndDeletePartialFiles(for: details.jobID)
                        selectedDetailsItemID = nil
                    }
                    .accessibilityIdentifier("details-remove-delete-partials")
                }
                Spacer()
                if details.status == "Completed", details.finalFilePath != nil {
                    Button("Open Folder") {
                        viewModel.openFolderForQueueItem(details.jobID)
                    }
                    Button("Open") {
                        viewModel.openFileForQueueItem(details.jobID)
                    }
                }
            }
        }
    }

    private func optionsDetailsTab(details: DownloadDetailsViewModel) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Bandwidth")
                    .font(DS.Typography.sectionTitle)
                HStack(spacing: DS.Spacing.sm) {
                    Text("Limit Bandwidth to")
                    TextField("0", text: $detailsBandwidthLimit)
                        .frame(width: 120)
                        .textFieldStyle(.roundedBorder)
                    Text("KB/sec")
                    Button("Apply") {
                        let limit = Int(detailsBandwidthLimit) ?? 0
                        viewModel.applyDetailsOptions(
                            jobID: details.jobID,
                            bandwidthLimitKBps: limit,
                            rememberOnResume: detailsRememberOnResume,
                            showCompletionDialog: detailsShowCompletionDialog
                        )
                    }
                }
                Text("(0 or blank = No limit)")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.primaryAccent)
                Toggle("Remember on Resume", isOn: $detailsRememberOnResume)
            }
            Toggle("Show Completion Dialog", isOn: $detailsShowCompletionDialog)
        }
    }

    private func connectionsDetailsTab(details: DownloadDetailsViewModel) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                HStack {
                    Text("No")
                        .frame(width: 40, alignment: .leading)
                    Text("Status")
                    Spacer()
                }
                .font(DS.Typography.sectionTitle)
                Divider()
                ForEach(details.connectionRows) { row in
                    HStack {
                        Text("\(row.index)")
                            .frame(width: 40, alignment: .leading)
                        Text(row.status)
                        Spacer()
                    }
                    .font(DS.Typography.body)
                }
            }
            .padding(DS.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.sm)
                    .fill(DS.Colors.secondaryBackground)
            )

            HStack(spacing: DS.Spacing.sm) {
                Text("Connections")
                Stepper(value: $detailsConnectionsCount, in: 1...32) {
                    Text("\(detailsConnectionsCount)")
                        .frame(width: 36)
                }
                Button("Apply") {
                    viewModel.applyDetailsConnections(
                        jobID: details.jobID,
                        connectionsCount: detailsConnectionsCount,
                        rememberOnResume: detailsRememberOnResume
                    )
                }
                Spacer()
            }

            Toggle("Remember on Resume", isOn: $detailsRememberOnResume)
        }
    }

    private var completionDialogSheet: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Download Completed")
                .font(.title2.weight(.semibold))
                .accessibilityIdentifier("completion-dialog-title")
            Text(viewModel.completionDialogFileName)
                .font(DS.Typography.sectionTitle)
            Text(viewModel.completionDialogFileSize)
                .font(DS.Typography.body)
                .foregroundStyle(DS.Colors.primaryAccent)
            HStack {
                Button("Open Folder") {
                    viewModel.openCompletionDialogFolder()
                }
                Button("Open") {
                    viewModel.openCompletionDialogFile()
                }
                Button("Close") {
                    viewModel.dismissCompletionDialog()
                }
                Spacer()
            }
        }
        .padding(DS.Spacing.lg)
        .frame(minWidth: 520)
    }

    private func openDetails(for itemID: UUID) {
        guard let details = viewModel.downloadDetails(for: itemID) else { return }
        syncDetailsDraft(from: details)
        selectedDetailsTab = .download
        selectedDetailsItemID = itemID
    }

    private func syncDetailsDraft(from details: DownloadDetailsViewModel) {
        detailsBandwidthLimit = "\(max(0, details.bandwidthLimitKBps))"
        detailsConnectionsCount = max(1, details.connectionsCount)
        detailsRememberOnResume = details.rememberOnResume
        detailsShowCompletionDialog = details.showCompletionDialog
    }

    private func readableByteCount(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "Unknown" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    private func rowColor(_ state: URLInputRowState) -> Color {
        switch state {
        case .valid:
            return DS.Colors.success
        case .duplicate:
            return DS.Colors.warning
        case .invalid:
            return DS.Colors.danger
        case .blocked:
            return DS.Colors.danger
        }
    }

    private func rowIcon(_ state: URLInputRowState) -> String {
        switch state {
        case .valid:
            return "checkmark.circle.fill"
        case .duplicate:
            return "doc.on.doc.fill"
        case .invalid:
            return "xmark.circle.fill"
        case .blocked:
            return "hand.raised.fill"
        }
    }

    private func queueColor(_ state: QueueItemState) -> Color {
        switch state {
        case .queued:
            return DS.Colors.primaryAccent
        case .running:
            return DS.Colors.warning
        case .paused:
            return DS.Colors.warning
        case .canceling:
            return DS.Colors.warning
        case .success:
            return DS.Colors.success
        case .failed:
            return DS.Colors.danger
        case .canceled:
            return DS.Colors.secondaryText
        }
    }

    private func queueLabel(_ state: QueueItemState) -> String {
        switch state {
        case .queued:
            return "Queued"
        case .running:
            return "Running"
        case .paused:
            return "Paused"
        case .canceling:
            return "Canceling"
        case .success:
            return "Done"
        case .failed:
            return "Failed"
        case .canceled:
            return "Canceled"
        }
    }

    private func profileSummaryText(_ profile: PerformanceProfile) -> String {
        switch profile {
        case .balanced:
            return "Normal profile: 8-way transfer defaults with moderate retry tuning."
        case .highThroughput:
            return "Fast LAN profile: higher split count and aggressive connection strategy."
        case .batterySaver:
            return "Unstable profile: fewer connections with larger segments for flaky links."
        case .custom:
            return "Custom profile: uses explicit fragment/concurrency settings."
        }
    }
}

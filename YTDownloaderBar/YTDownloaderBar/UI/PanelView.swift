import SwiftUI
import UniformTypeIdentifiers

struct PanelView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var urlText: String = ""

    var body: some View {
        if viewModel.settingsStore.model.newSettingsUI {
            SettingsRootView(viewModel: viewModel, urlText: $urlText)
        } else {
            LegacyPanelView(viewModel: viewModel, urlText: $urlText)
        }
    }
}

private struct LegacyPanelView: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var urlText: String
    @State private var showingOutputFolderImporter = false

    var body: some View {
        let settings = $viewModel.settingsStore.model

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GroupBox(label: Text("Input & URLs")) {
                    VStack(alignment: .leading) {
                        TextEditor(text: $urlText)
                            .frame(minHeight: 80)
                            .border(Color.gray.opacity(0.3))
                            .onAppear {
                                viewModel.syncInputAnalysis(raw: urlText)
                            }
                            .onChange(of: urlText) { _, newValue in
                                viewModel.syncInputAnalysis(raw: newValue)
                            }
                            .accessibilityIdentifier("input-urls")
                        HStack {
                            Button("Paste from Clipboard") {
                                urlText = viewModel.readClipboardText()
                                viewModel.syncInputAnalysis(raw: urlText)
                            }
                            .accessibilityIdentifier("paste-from-clipboard")
                            Button("Start Download") {
                                startDownloadFromEditorInput()
                            }
                            .accessibilityIdentifier("start-download")
                        }
                    }.padding(6)
                }

                GroupBox(label: Text("Media & Quality")) {
                    VStack(alignment: .leading) {
                        Picker("Media Type", selection: settings.mediaType) {
                            Text("Video with Audio").tag(MediaType.videoWithAudio)
                            Text("Audio Only").tag(MediaType.audioOnly)
                        }

                        if settings.mediaType.wrappedValue == .videoWithAudio {
                            Picker("Quality", selection: settings.videoQuality) {
                                Text("Best").tag(VideoQuality.best)
                                Text("1440p Max").tag(VideoQuality.max1440)
                                Text("1080p Max").tag(VideoQuality.max1080)
                                Text("720p Max").tag(VideoQuality.max720)
                                Text("480p Max").tag(VideoQuality.max480)
                                Text("360p Max").tag(VideoQuality.max360)
                            }
                            Picker("Compatibility", selection: settings.compatibility) {
                                Text("Default").tag(CompatibilityPreset.default)
                                Text("Apple compatible (H.264)").tag(CompatibilityPreset.appleCompatible)
                                Text("Android workaround").tag(CompatibilityPreset.androidWorkaround)
                                Text("Force H.264 recode").tag(CompatibilityPreset.forceH264Recode)
                            }
                        } else {
                            Picker("Audio Format", selection: settings.audioFormat) {
                                Text("MP3").tag(AudioFormat.mp3)
                                Text("M4A").tag(AudioFormat.m4a)
                                Text("Opus").tag(AudioFormat.opus)
                                Text("FLAC").tag(AudioFormat.flac)
                            }
                        }
                    }.padding(6)
                }

                GroupBox(label: Text("Output")) {
                    VStack(alignment: .leading) {
                        HStack {
                            TextField("Folder", text: settings.outputFolder)
                                .accessibilityIdentifier("output-folder")
                            Button("Choose…") {
                                showingOutputFolderImporter = true
                            }
                        }
                        TextField("Template", text: settings.outputTemplate)
                    }.padding(6)
                }

                GroupBox(label: Text("Run Options")) {
                    VStack(alignment: .leading) {
                        Toggle("Run in background", isOn: settings.runInBackground)
                        Toggle("Open folder when done", isOn: settings.openFolderWhenDone)
                    }.padding(6)
                }

                GroupBox(label: Text("Onboarding")) {
                    VStack(alignment: .leading) {
                        Toggle("Show onboarding on next launch", isOn: Binding(
                            get: { !viewModel.settingsStore.didCompleteOnboarding },
                            set: { viewModel.settingsStore.didCompleteOnboarding = !$0 }
                        ))
                        Button("Open Onboarding…") {
                            viewModel.requestOnboarding()
                        }
                    }.padding(6)
                }
            }
            .padding(16)
        }
        .frame(minWidth: 520, minHeight: 600)
        .fileImporter(
            isPresented: $showingOutputFolderImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            viewModel.settingsStore.model.outputFolder = url.path
        }
    }

    private func startDownloadFromEditorInput() {
        let urls = URLParser.split(raw: urlText)
        viewModel.startDownload(urls: urls)
    }
}

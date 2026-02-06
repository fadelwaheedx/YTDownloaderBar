import SwiftUI
import AppKit

struct DownloadsTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var urlText: String

    var body: some View {
        let settings = $viewModel.settingsStore.model

        DSSectionCard(title: "Quick Run", subtitle: "Paste links and start immediately") {
            TextEditor(text: $urlText)
                .font(DS.Typography.body)
                .frame(minHeight: 90)
                .padding(DS.Spacing.xs)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .stroke(Color.gray.opacity(0.25), lineWidth: 1)
                )
                .accessibilityIdentifier("input-urls")

            HStack {
                Button("Paste from Clipboard") {
                    urlText = NSPasteboard.general.string(forType: .string) ?? ""
                }
                Button("Start Download") {
                    let urls = URLParser.split(raw: urlText)
                    viewModel.startDownload(urls: urls)
                }
                .accessibilityIdentifier("start-download")
                Spacer()
                if viewModel.downloadUIState.isCancelable {
                    Button("Cancel") {
                        viewModel.cancel()
                    }
                }
            }
        }

        DSSectionCard(title: "Media", subtitle: "Format and compatibility") {
            Picker("Media Type", selection: settings.mediaType) {
                Text("Video with Audio").tag(MediaType.videoWithAudio)
                Text("Audio Only").tag(MediaType.audioOnly)
            }
            .pickerStyle(.segmented)

            if settings.mediaType.wrappedValue == .videoWithAudio {
                Picker("Quality", selection: settings.videoQuality) {
                    Text("Best").tag(VideoQuality.best)
                    Text("1440p").tag(VideoQuality.max1440)
                    Text("1080p").tag(VideoQuality.max1080)
                    Text("720p").tag(VideoQuality.max720)
                    Text("480p").tag(VideoQuality.max480)
                    Text("360p").tag(VideoQuality.max360)
                }
                Picker("Compatibility", selection: settings.compatibility) {
                    Text("Default").tag(CompatibilityPreset.default)
                    Text("Apple compatible").tag(CompatibilityPreset.appleCompatible)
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
        }

        DSSectionCard(title: "Playlist and Subtitles", subtitle: "Scope and caption options") {
            Picker("Playlist Mode", selection: settings.playlistMode) {
                Text("Single").tag(PlaylistMode.single)
                Text("Full Playlist").tag(PlaylistMode.full)
                Text("Range").tag(PlaylistMode.range)
            }
            .pickerStyle(.segmented)

            if settings.playlistMode.wrappedValue == .range {
                Stepper("Start: \(settings.playlistStart.wrappedValue ?? 1)", value: Binding(
                    get: { settings.playlistStart.wrappedValue ?? 1 },
                    set: { settings.playlistStart.wrappedValue = $0 }
                ), in: 1...10000)
                TextField("End (optional)", text: Binding(
                    get: { settings.playlistEnd.wrappedValue.map(String.init) ?? "" },
                    set: { settings.playlistEnd.wrappedValue = Int($0) }
                ))
            }

            Picker("Subtitle Mode", selection: settings.subtitleMode) {
                Text("None").tag(SubtitleMode.none)
                Text("Auto").tag(SubtitleMode.auto)
                Text("All").tag(SubtitleMode.all)
            }
            .pickerStyle(.segmented)

            if settings.subtitleMode.wrappedValue == .auto {
                TextField("Subtitle language code", text: Binding(
                    get: { settings.subtitleLanguage.wrappedValue ?? "en" },
                    set: { settings.subtitleLanguage.wrappedValue = $0 }
                ))
            }
        }

        DSSectionCard(title: "Performance", subtitle: "Parallelism and limits") {
            Picker("Profile", selection: settings.performanceProfile) {
                Text("Balanced").tag(PerformanceProfile.balanced)
                Text("High Throughput").tag(PerformanceProfile.highThroughput)
                Text("Battery Saver").tag(PerformanceProfile.batterySaver)
                Text("Custom").tag(PerformanceProfile.custom)
            }

            if settings.performanceProfile.wrappedValue == .custom {
                Stepper("Fragments: \(settings.fragments.wrappedValue)", value: settings.fragments, in: 1...32)
                Stepper("Parallel downloads: \(settings.concurrentDownloads.wrappedValue)", value: settings.concurrentDownloads, in: 1...12)
                Stepper("aria2c connections: \(settings.aria2cConnections.wrappedValue)", value: settings.aria2cConnections, in: 1...16)
                TextField("Rate limit (e.g. 1M or 500K)", text: Binding(
                    get: { settings.rateLimit.wrappedValue ?? "" },
                    set: { settings.rateLimit.wrappedValue = $0.isEmpty ? nil : $0 }
                ))
            }
        }

        DSSectionCard(title: "Output", subtitle: "Path, naming, and runtime behavior") {
            HStack {
                TextField("Output folder", text: settings.outputFolder)
                    .accessibilityIdentifier("output-folder")
                Button("Choose…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK, let url = panel.url {
                        settings.outputFolder.wrappedValue = url.path
                    }
                }
            }
            TextField("Filename template", text: settings.outputTemplate)

            Toggle("Run in background", isOn: settings.runInBackground)
            Toggle("Open folder when done", isOn: settings.openFolderWhenDone)
        }
    }
}

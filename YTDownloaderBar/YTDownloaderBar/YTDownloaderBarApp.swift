import SwiftUI

@main
struct YTDownloaderBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    dispatch(AppCommandBus.shared.openPanel)
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandGroup(after: .newItem) {
                Button("Open Panel…") {
                    dispatch(AppCommandBus.shared.openPanel)
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("Download from Clipboard") {
                    dispatch(AppCommandBus.shared.startDownloadFromClipboard)
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Button("Install Missing Tools") {
                    dispatch(AppCommandBus.shared.installMissingTools)
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            }

            CommandMenu("Downloader") {
                Button("Update All (App + Engine + Dependencies)") {
                    dispatch(AppCommandBus.shared.runUpdateAll)
                }
                .keyboardShortcut("u", modifiers: [.command, .shift])

                Button("Run Recovery Action") {
                    dispatch(AppCommandBus.shared.runRecoveryAction)
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Button("Copy Debug Info") {
                    dispatch(AppCommandBus.shared.copyDebugInfo)
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
            }
        }
    }

    private func dispatch(_ action: (() -> Void)?) {
        guard let action else { return }
        DispatchQueue.main.async {
            action()
        }
    }

    private func dispatch(_ action: (() -> Bool)?) {
        guard let action else { return }
        DispatchQueue.main.async {
            _ = action()
        }
    }
}

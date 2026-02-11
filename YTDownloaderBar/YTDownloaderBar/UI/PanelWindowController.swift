import AppKit
import SwiftUI

final class PanelWindowController: NSWindowController {
    init(viewModel: AppViewModel) {
        let panelView = PanelView(viewModel: viewModel)
        let hosting = NSHostingController(rootView: panelView)
        let window = NSWindow(contentViewController: hosting)
        window.title = "YT Downloader"
        window.styleMask = [.titled, .closable, .resizable]
        window.setContentSize(NSSize(width: 560, height: 640))
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.isRestorable = false
        window.center()
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

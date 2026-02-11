import AppKit
import SwiftUI

final class OnboardingWindowController: NSWindowController {
    init(viewModel: AppViewModel, onComplete: @escaping () -> Void, onOpenPanel: @escaping () -> Void) {
        let onboardingView = OnboardingView(viewModel: viewModel, onComplete: onComplete, onOpenPanel: onOpenPanel)
        let hosting = NSHostingController(rootView: onboardingView)

        let window = NSWindow(contentViewController: hosting)
        window.title = "Get Started"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.isRestorable = false
        window.center()
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

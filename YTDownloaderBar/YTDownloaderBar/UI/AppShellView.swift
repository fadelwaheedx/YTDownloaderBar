import SwiftUI

struct AppShellView: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var urlText: String

    var body: some View {
        SettingsRootView(viewModel: viewModel, urlText: $urlText)
    }
}

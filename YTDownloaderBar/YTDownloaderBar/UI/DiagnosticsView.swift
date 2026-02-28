import SwiftUI

struct DiagnosticsView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        DiagnosticsTabView(viewModel: viewModel)
    }
}

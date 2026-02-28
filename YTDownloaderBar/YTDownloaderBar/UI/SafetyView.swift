import SwiftUI

struct SafetyView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        SafetyTabView(viewModel: viewModel)
    }
}

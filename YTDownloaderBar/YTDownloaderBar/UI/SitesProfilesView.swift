import SwiftUI

struct SitesProfilesView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        SitesProfilesTabView(viewModel: viewModel)
    }
}

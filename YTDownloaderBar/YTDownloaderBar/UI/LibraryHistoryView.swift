import SwiftUI

struct LibraryHistoryView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        LibraryHistoryTabView(viewModel: viewModel)
    }
}

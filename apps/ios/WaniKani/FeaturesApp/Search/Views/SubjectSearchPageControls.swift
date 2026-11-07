import SwiftUI

struct SubjectSearchPageControls: View {
    @ObservedObject var viewModel: SubjectSearchViewModel

    var body: some View {
        if viewModel.state == .loaded, viewModel.pageInfo != nil {
            VStack(alignment: .leading, spacing: 10) {
                if let notice = viewModel.pageNotice {
                    Text(notice).font(.subheadline)
                        .accessibilityIdentifier("subject-search-page-notice")
                    Button("Search again") { Task { await viewModel.submitCurrentQuery() } }
                        .disabled(!viewModel.canSubmitCurrentQuery)
                        .accessibilityIdentifier("subject-search-page-search-again")
                }
                if let failure = viewModel.pageFailure {
                    Text(failure.message).font(.subheadline)
                        .accessibilityIdentifier("subject-search-page-failure")
                    if viewModel.pageNotice == nil {
                        Button(viewModel.isRetryAvailable ? "Retry page" : "Retry after wait") {
                            Task { await viewModel.retryPage() }
                        }
                        .disabled(!viewModel.canRetryPage)
                        .accessibilityIdentifier("subject-search-page-retry")
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { navigationButtons }
                    VStack(alignment: .leading, spacing: 12) { navigationButtons }
                }
                if viewModel.isLoadingPage { ProgressView("Loading results...") }
            }
        }
    }

    @ViewBuilder private var navigationButtons: some View {
        Button("Previous results") { Task { await viewModel.loadPreviousPage() } }
            .disabled(!viewModel.canGoToPreviousPage)
            .accessibilityIdentifier("subject-search-page-previous")
        Button("Next results") { Task { await viewModel.loadNextPage() } }
            .disabled(!viewModel.canGoToNextPage)
            .accessibilityIdentifier("subject-search-page-next")
    }
}

import SwiftUI

struct NativeSubjectSearchView: View {
    @ObservedObject private var viewModel: SubjectSearchViewModel
    private let makeDetailViewModel: @MainActor (Int) -> SubjectDetailViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var isSearchFieldFocused: Bool

    init(
        viewModel: SubjectSearchViewModel,
        makeDetailViewModel: @escaping @MainActor (Int) -> SubjectDetailViewModel
    ) {
        self.viewModel = viewModel
        self.makeDetailViewModel = makeDetailViewModel
    }

    var body: some View {
        AppScreen(title: "Search", subtitle: "Find by characters, meaning, reading, slug, or word type") {
            SubjectContextualHelpSectionTitle(
                icon: "magnifyingglass",
                text: "Subject Search",
                context: .search
            )
            TextField("Try: room, へや, or 部屋", text: $viewModel.query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isSearchFieldFocused)
                .padding(12)
                .background(Color(.tertiarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityIdentifier("subject-search-field")
                .onChange(of: viewModel.query) { _, query in
                    viewModel.updateQuery(query)
                }
                .onSubmit {
                    submitSearch()
                }

            SubjectSearchFiltersView(filter: viewModel.filter, update: viewModel.updateFilter)

            AppPrimaryButton(title: "Search") {
                submitSearch()
            }
            .disabled(!viewModel.canSubmitCurrentQuery)
            .accessibilityHint(
                "Searches radicals, kanji, and vocabulary using the entered query"
            )
            .accessibilityIdentifier("subject-search-submit")

            if viewModel.state == .loaded || viewModel.state == .empty {
                Text("Results use: \(viewModel.submittedFilter.searchDescription)")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("subject-search-submitted-filters")
            }
            searchContent
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Int.self) { subjectID in
            SubjectDetailView(
                viewModel: makeDetailViewModel(subjectID),
                makeDetailViewModel: makeDetailViewModel
            )
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { viewModel.refreshPageAvailability() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)) { _ in
            viewModel.refreshPageAvailability()
        }
        .onDisappear {
            isSearchFieldFocused = false
        }
        .task {
            await viewModel.resumeRecoveredSearchIfNeeded()
        }
    }

    @ViewBuilder
    private var searchContent: some View {
        switch viewModel.state {
        case .idle,
             .failed(.rateLimited(retryAfter: 0)) where !viewModel.canSubmitCurrentQuery:
            AppCard {
                Text(viewModel.guidanceMessage ?? "Use the search bar to perform a search.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        case .shortQuery:
            AppCard {
                Text(
                    viewModel.guidanceMessage
                        ?? "Enter at least two Latin characters, or use a Japanese character."
                )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("subject-search-short-query-guidance")
            }
        case .searching:
            ProgressView("Searching...")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .accessibilityIdentifier("subject-search-loading")
        case .empty:
            AppCard {
                Text(viewModel.resultSummary ?? "Nothing was found")
                    .font(.headline.weight(.semibold))
                    .accessibilityIdentifier("subject-search-summary")
            }
        case .failed(let failure):
            AppCard {
                Label(failure.title, systemImage: failure.systemImage)
                    .font(.headline.weight(.semibold))
                Text(failure.message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                AppPrimaryButton(
                    title: viewModel.isRetryAvailable ? "Retry" : "Retry after wait"
                ) {
                    retrySearch()
                }
                .disabled(!viewModel.isRetryAvailable)
                .accessibilityHint(
                    viewModel.isRetryAvailable
                        ? "Searches again using the retained query"
                        : "Available after WaniKani’s wait period"
                )
                .accessibilityIdentifier("subject-search-retry")
            }
            .accessibilityIdentifier(failure.accessibilityIdentifier)
        case .loaded:
            VStack(alignment: .leading, spacing: 4) {
                if let summary = viewModel.resultSummary {
                    Text(summary)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .accessibilityIdentifier("subject-search-summary")
                }
                if let limitSummary = viewModel.resultLimitSummary {
                    Text(limitSummary)
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .accessibilityIdentifier("subject-search-limit-summary")
                }
            }

            SubjectSearchPageControls(viewModel: viewModel)

            LazyVStack(alignment: .leading, spacing: AppTheme.spacing) {
                ForEach(viewModel.results) { subject in
                    NavigationLink(value: subject.id) {
                        SubjectResultCard(subject: subject, displayedReading: subject.primaryReading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("subject-search-result-\(subject.id)")
                }
            }
        }
    }

    private func submitSearch() {
        isSearchFieldFocused = false
        Task { await viewModel.submitCurrentQuery() }
    }

    private func retrySearch() {
        isSearchFieldFocused = false
        Task { await viewModel.retrySubmittedQuery() }
    }
}

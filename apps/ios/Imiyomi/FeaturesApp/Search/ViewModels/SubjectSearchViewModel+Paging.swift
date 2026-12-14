import Foundation
import WaniKaniCore

extension SubjectSearchViewModel {
    var canGoToNextPage: Bool { canNavigatePages && pageInfo?.next != nil }
    var canGoToPreviousPage: Bool { canNavigatePages && pageInfo?.previous != nil }
    var canRetryPage: Bool { canNavigatePages && pageRetry != nil }

    var canNavigatePages: Bool {
        state == .loaded && paginationAllowed && !isLoadingPage && isRetryAvailable && pageInputsMatch
    }

    var pageInputsMatch: Bool {
        normalizedQuery(query) == submittedQuery && filter == submittedFilter
            && submittedLocale?.identifier == localeProvider().identifier
    }

    func refreshPageAvailability() {
        if paginationAllowed && !pageInputsMatch { retirePagination() }
    }

    func retirePagination(notice: String? = "Search again to use the current query, filters and catalog.") {
        let hadPage = pageInfo != nil
        pageTask?.cancel()
        pageTask = nil
        pageAttempt = UUID()
        isLoadingPage = false
        paginationAllowed = false
        pageRetry = nil
        if case .rateLimited = pageFailure {} else { pageFailure = nil }
        pageNotice = hadPage ? notice : nil
    }

    func loadNextPage() async {
        refreshPageAvailability()
        guard canGoToNextPage, let cursor = pageInfo?.next, let offset = pageInfo?.offset else { return }
        await loadPage(PageRequest(cursor: cursor, offset: offset + SubjectSearchPaginator.batchSize))
    }

    func loadPreviousPage() async {
        refreshPageAvailability()
        guard canGoToPreviousPage, let cursor = pageInfo?.previous, let offset = pageInfo?.offset else { return }
        await loadPage(PageRequest(cursor: cursor, offset: offset - SubjectSearchPaginator.batchSize))
    }

    func retryPage() async {
        refreshPageAvailability()
        guard canRetryPage, let request = pageRetry else { return }
        await loadPage(request)
    }

    func loadPage(_ request: PageRequest) async {
        guard let locale = submittedLocale, let frame = pageInfo?.frameID else { return }
        let attempt = UUID()
        pageAttempt = attempt
        let generation = searchGeneration
        let query = submittedQuery
        let filter = submittedFilter
        isLoadingPage = true
        pageFailure = nil
        pageRetry = request
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.pageAttempt == attempt { self.isLoadingPage = false; self.pageTask = nil }
            }
            do {
                let page = try await self.repository.searchSubjectPage(query: query, filter: filter,
                    locale: locale, after: request.cursor)
                guard self.ownsPage(attempt, generation: generation) else { return }
                guard page.pageInfo?.frameID == frame, page.pageInfo?.offset == request.offset,
                      page.totalCount == self.totalResultCount else {
                    self.retirePagination(notice: "The search results changed. Search again to continue.")
                    return
                }
                self.results = page.subjects
                self.pageInfo = page.pageInfo
                self.pageRetry = nil
                self.publishRecoverySnapshot()
            } catch is CancellationError {
                return
            } catch {
                guard self.ownsPage(attempt, generation: generation) else { return }
                if error is SubjectSearchPageError {
                    self.retirePagination(notice: "The search results changed. Search again to continue.")
                } else {
                    let failure = SubjectSearchFailure(error: error)
                    self.pageFailure = failure
                    self.configureRetry(for: failure, generation: generation, isPageFailure: true)
                }
            }
        }
        pageTask = task
        await task.value
    }

    func ownsPage(_ attempt: UUID, generation: UInt) -> Bool {
        guard !Task.isCancelled, pageAttempt == attempt, searchGeneration == generation else { return false }
        refreshPageAvailability()
        return paginationAllowed && pageInputsMatch
    }
}

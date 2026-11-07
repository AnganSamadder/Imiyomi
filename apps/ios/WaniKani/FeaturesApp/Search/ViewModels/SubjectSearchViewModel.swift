import Foundation
import WaniKaniCore

@MainActor
final class SubjectSearchViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case shortQuery
        case searching
        case loaded
        case empty
        case failed(SubjectSearchFailure)
    }

    @Published var state: State = .idle
    @Published var results: [SubjectSnapshot] = []
    @Published var totalResultCount = 0
    @Published var query = ""
    @Published var filter = SubjectSearchFilter.all
    var submittedFilter = SubjectSearchFilter.all
    var submittedQuery = ""
    @Published var isRetryAvailable = true
    @Published var pageInfo: SubjectSearchPageInfo?
    @Published var isLoadingPage = false
    @Published var pageFailure: SubjectSearchFailure?
    @Published var pageNotice: String?
    var paginationAllowed = false
    var submittedLocale: Locale?
    var pageTask: Task<Void, Never>?
    var pageAttempt = UUID()
    var pageRetry: PageRequest?
    struct PageRequest { let cursor: SubjectSearchCursor; let offset: Int }
    var recoverySnapshot: SubjectSearchRecoverySnapshot?

    var resultSummary: String? {
        switch state {
        case .loaded:
            let noun = totalResultCount == 1 ? "result" : "results"
            return "\(totalResultCount) \(noun) found for \(submittedQuery)"
        case .empty:
            return "Nothing was found for \(submittedQuery)"
        case .idle, .shortQuery, .searching, .failed:
            return nil
        }
    }

    var guidanceMessage: String? {
        switch state {
        case .idle:
            "Use the search bar to perform a search."
        case .shortQuery:
            "Enter at least two Latin characters, or use a Japanese character."
        case .searching, .loaded, .empty, .failed:
            nil
        }
    }

    var resultLimitSummary: String? {
        guard state == .loaded, totalResultCount > results.count else { return nil }
        if let pageInfo {
            return "Showing \(pageInfo.offset + 1)–\(pageInfo.offset + results.count) of \(totalResultCount) results."
        }
        return "Showing the first \(results.count) results."
    }

    var canSubmitCurrentQuery: Bool {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return isRetryAvailable
            && !trimmedQuery.isEmpty
    }

    let localeProvider: @MainActor () -> Locale
    let repository: SearchRepositoryProtocol
    private let retryDelay: SubjectSearchRetryDelaying
    let dateProvider: SubjectSearchDateProviding
    let recoveryDidChange: (SubjectSearchRecoverySnapshot?) -> Void
    private var searchTask: Task<Void, Never>?
    private var rateLimitTask: Task<Void, Never>?
    var rateLimitRetryAt: Date?
    var searchGeneration: UInt = 0
    private var activeSearchQuery: String?
    private var pendingRecoveredSearchQuery: String?
    var recoveredCompletedState: SubjectSearchRecoverySnapshot.CompletedState?

    private struct AuthoritativeSearch {
        let query: String
        let generation: UInt
        let filter: SubjectSearchFilter
        let locale: Locale
    }

    init(
        repository: SearchRepositoryProtocol,
        retryDelay: SubjectSearchRetryDelaying = SystemSubjectSearchRetryDelay(),
        dateProvider: SubjectSearchDateProviding = SystemSubjectSearchDateProvider(),
        localeProvider: @escaping @MainActor () -> Locale = { .current },
        recoverySnapshot: SubjectSearchRecoverySnapshot? = nil,
        recoveryDidChange: @escaping (SubjectSearchRecoverySnapshot?) -> Void = { _ in }
    ) {
        self.localeProvider = localeProvider
        self.repository = repository
        self.retryDelay = retryDelay
        self.dateProvider = dateProvider
        self.recoveryDidChange = recoveryDidChange
        restore(recoverySnapshot)
    }

    deinit {
        searchTask?.cancel()
        pageTask?.cancel()
        rateLimitTask?.cancel()
    }

    func updateQuery(_ query: String) {
        let normalizedIncomingQuery = normalizedQuery(query)
        let isReplacingVisibleQuery = normalizedIncomingQuery
            != normalizedQuery(self.query)
        let isReplacingRecoveredQuery = recoveredQueryOwner.map {
            normalizedQuery($0) != normalizedIncomingQuery
        } ?? false
        if isReplacingVisibleQuery || isReplacingRecoveredQuery {
            pendingRecoveredSearchQuery = nil
            recoveredCompletedState = nil
        }
        self.query = query
        if normalizedIncomingQuery != submittedQuery { retirePagination() }

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isRetryAvailable else {
            publishRecoverySnapshot()
            return
        }
        guard activeSearchQuery != trimmedQuery else {
            publishRecoverySnapshot()
            return
        }
        if pendingRecoveredSearchQuery.map({ normalizedQuery($0) }) == trimmedQuery {
            return
        }

        if activeSearchQuery != nil || state == .searching {
            searchTask?.cancel()
            _ = beginSearchGeneration()
            activeSearchQuery = nil
            results = []
            totalResultCount = 0
            submittedQuery = ""
            state = .idle
        }

        guard !trimmedQuery.isEmpty else {
            searchTask?.cancel()
            _ = beginSearchGeneration()
            activeSearchQuery = nil
            results = []
            totalResultCount = 0
            submittedQuery = ""
            state = .idle
            publishRecoverySnapshot()
            return
        }

        guard !isSingleLatinCharacter(trimmedQuery) else {
            searchTask?.cancel()
            _ = beginSearchGeneration()
            activeSearchQuery = nil
            self.query = trimmedQuery
            if state != .loaded, state != .empty {
                results = []
                totalResultCount = 0
                submittedQuery = ""
                state = .idle
            }
            publishRecoverySnapshot()
            return
        }

        publishRecoverySnapshot()
    }

    func updateFilter(_ value: SubjectSearchFilter) {
        guard value != filter, (try? value.validate()) != nil else { return }
        filter = value
        retirePagination()
        pendingRecoveredSearchQuery = nil
        recoveredCompletedState = nil
        if isRetryAvailable, activeSearchQuery != nil || state == .searching {
            searchTask?.cancel()
            _ = beginSearchGeneration()
            activeSearchQuery = nil
            results = []
            totalResultCount = 0
            submittedQuery = ""
            state = .idle
        }
        publishRecoverySnapshot()
    }

    func searchImmediately(query: String) async {
        pendingRecoveredSearchQuery = nil
        recoveredCompletedState = nil
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        self.query = trimmedQuery
        guard isRetryAvailable else {
            publishRecoverySnapshot()
            return
        }
        await startAuthoritativeSearch(query: trimmedQuery)
    }

    func submitCurrentQuery() async {
        guard isRetryAvailable else { return }
        pendingRecoveredSearchQuery = nil
        recoveredCompletedState = nil
        await startAuthoritativeSearch(query: query)
    }

    func retrySubmittedQuery() async {
        guard isRetryAvailable else { return }
        pendingRecoveredSearchQuery = nil
        recoveredCompletedState = nil
        await startAuthoritativeSearch(query: query)
    }

    func resumeRecoveredSearchIfNeeded() async {
        guard let query = pendingRecoveredSearchQuery else { return }
        pendingRecoveredSearchQuery = nil
        guard let request = prepareAuthoritativeSearch(query: query, filter: submittedFilter) else { return }
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performSearch(
                query: request.query,
                generation: request.generation,
                filter: request.filter, locale: request.locale
            )
        }
        searchTask = task
        await task.value
        recoveredCompletedState = nil
    }

    func startAuthoritativeSearch(query: String) async {
        guard let request = prepareAuthoritativeSearch(query: query) else { return }
        // Keep explicit submissions under the same owner as recovered reads so replacing the
        // query cancels repository work instead of only rejecting late publication.
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performSearch(
                query: request.query,
                generation: request.generation,
                filter: request.filter, locale: request.locale
            )
        }
        searchTask = task
        await task.value
    }

    private func prepareAuthoritativeSearch(
        query: String, filter requestedFilter: SubjectSearchFilter? = nil
    ) -> AuthoritativeSearch? {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard activeSearchQuery != trimmedQuery else { return nil }
        searchTask?.cancel()
        let generation = beginSearchGeneration()
        // Publish ownership before the child task can yield so SwiftUI's matching
        // binding onChange cannot cancel the explicit submission.
        activeSearchQuery = trimmedQuery
        return AuthoritativeSearch(query: trimmedQuery, generation: generation, filter: requestedFilter ?? filter,
            locale: Locale(identifier: localeProvider().identifier))
    }

    func beginSearchGeneration() -> UInt {
        retirePagination(notice: nil)
        pageFailure = nil
        rateLimitTask?.cancel()
        rateLimitTask = nil
        rateLimitRetryAt = nil
        isRetryAvailable = true
        searchGeneration &+= 1
        return searchGeneration
    }

    func performSearch(query: String, generation: UInt, filter: SubjectSearchFilter, locale: Locale) async {
        guard generation == searchGeneration else { return }
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        defer {
            if generation == searchGeneration, activeSearchQuery == trimmedQuery {
                activeSearchQuery = nil
            }
        }
        guard !trimmedQuery.isEmpty else {
            results = []
            totalResultCount = 0
            submittedQuery = ""
            state = .idle
            publishRecoverySnapshot()
            return
        }
        guard !isSingleLatinCharacter(trimmedQuery) else {
            results = []
            totalResultCount = 0
            submittedQuery = trimmedQuery
            state = .shortQuery
            publishRecoverySnapshot()
            return
        }

        submittedQuery = trimmedQuery
        submittedFilter = filter
        submittedLocale = locale
        activeSearchQuery = trimmedQuery
        state = .searching
        publishRecoverySnapshot()
        do {
            let searchResults = try await repository.searchSubjectPage(query: trimmedQuery, filter: filter,
                locale: locale, after: nil)
            guard generation == searchGeneration, !Task.isCancelled else { return }
            results = searchResults.subjects
            totalResultCount = searchResults.totalCount
            pageInfo = searchResults.pageInfo
            paginationAllowed = pageInfo != nil
            refreshPageAvailability()
            state = results.isEmpty ? .empty : .loaded
            publishRecoverySnapshot()
        } catch is CancellationError {
            return
        } catch {
            guard generation == searchGeneration, !Task.isCancelled else { return }
            let failure = SubjectSearchFailure(error: error)
            state = .failed(failure)
            configureRetry(for: failure, generation: generation)
        }
    }

    func configureRetry(
        for failure: SubjectSearchFailure,
        generation: UInt,
        retryAt restoredRetryAt: Date? = nil,
        isPageFailure: Bool = false
    ) {
        rateLimitTask?.cancel()
        rateLimitTask = nil

        guard case let .rateLimited(retryAfter) = failure, retryAfter > 0 else {
            rateLimitRetryAt = nil
            isRetryAvailable = true
            publishRecoverySnapshot()
            return
        }

        let retryAt = restoredRetryAt
            ?? dateProvider.currentDate().addingTimeInterval(TimeInterval(retryAfter))
        rateLimitRetryAt = retryAt
        isRetryAvailable = false
        publishRecoverySnapshot()
        let retryDelay = self.retryDelay
        rateLimitTask = Task { @MainActor [weak self] in
            do {
                try await retryDelay.wait(seconds: retryAfter)
            } catch {
                return
            }
            guard !Task.isCancelled,
                  let self,
                  generation == self.searchGeneration,
                  (isPageFailure ? self.pageFailure == failure : self.state == .failed(failure)) else {
                return
            }
            self.isRetryAvailable = true
            self.rateLimitRetryAt = nil
            if isPageFailure {
                self.pageFailure = .rateLimited(retryAfter: 0)
            } else {
                self.state = .failed(.rateLimited(retryAfter: 0))
            }
            self.publishRecoverySnapshot()
        }
    }

    private func restore(_ snapshot: SubjectSearchRecoverySnapshot?) {
        guard let snapshot else { return }
        guard SubjectSearchRecoverySnapshot.supportsVersion(snapshot.version) else {
            recoveryDidChange(nil)
            return
        }

        filter = snapshot.filter ?? .all
        submittedFilter = snapshot.submittedFilter ?? .all
        let filtersAreValid = (try? filter.validate()) != nil && (try? submittedFilter.validate()) != nil
        if !filtersAreValid { filter = .all; submittedFilter = .all }

        let trimmedQuery = snapshot.query.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let restoresRateLimit: Bool
        if case .rateLimited = snapshot.failure {
            restoresRateLimit = true
        } else {
            restoresRateLimit = false
        }
        guard !trimmedQuery.isEmpty || restoresRateLimit || filter != .all else {
            recoveryDidChange(nil)
            return
        }

        query = snapshot.query
        submittedQuery = snapshot.submittedQuery
        results = []
        totalResultCount = 0
        activeSearchQuery = nil

        let trimmedSubmittedQuery = snapshot.submittedQuery.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        if isSingleLatinCharacter(trimmedQuery), !restoresRateLimit {
            query = trimmedQuery
            if filtersAreValid, snapshot.failure == nil,
               let completedState = snapshot.completedState,
               !trimmedSubmittedQuery.isEmpty,
               !isSingleLatinCharacter(trimmedSubmittedQuery) {
                pendingRecoveredSearchQuery = snapshot.submittedQuery
                recoveredCompletedState = completedState
                state = .searching
                recoverySnapshot = snapshot
                return
            }
            if snapshot.failure == nil,
               snapshot.completedState == nil,
               trimmedSubmittedQuery == trimmedQuery {
                submittedQuery = trimmedQuery
                state = .shortQuery
            } else {
                submittedQuery = ""
                state = .idle
            }
            publishRecoverySnapshot()
            return
        }

        if filtersAreValid, snapshot.failure == nil,
           let completedState = snapshot.completedState,
           !trimmedSubmittedQuery.isEmpty,
           !isSingleLatinCharacter(trimmedSubmittedQuery),
           trimmedSubmittedQuery == trimmedQuery
               || snapshot.draftPreservesSubmittedOwner == true {
            pendingRecoveredSearchQuery = snapshot.submittedQuery
            recoveredCompletedState = completedState
            state = .searching
            recoverySnapshot = snapshot
            return
        }

        if snapshot.failure == nil, snapshot.completedState != nil {
            submittedQuery = ""
            state = .idle
            publishRecoverySnapshot()
            return
        }

        guard let failure = snapshot.failure else {
            state = .idle
            publishRecoverySnapshot()
            return
        }

        switch failure {
        case .rateLimited(let persistedRetryAfter):
            let now = dateProvider.currentDate()
            let retryAt: Date?
            if let persistedRetryAt = snapshot.retryAt {
                retryAt = persistedRetryAt
            } else if persistedRetryAfter > 0 {
                retryAt = now.addingTimeInterval(TimeInterval(persistedRetryAfter))
            } else {
                retryAt = nil
            }
            let remainingSeconds = retryAt.map {
                max(0, Int(ceil($0.timeIntervalSince(now))))
            } ?? 0
            let restoredFailure = SubjectSearchFailure.rateLimited(
                retryAfter: remainingSeconds
            )
            state = .failed(restoredFailure)
            if remainingSeconds > 0 {
                let generation = beginSearchGeneration()
                configureRetry(
                    for: restoredFailure,
                    generation: generation,
                    retryAt: retryAt
                )
            } else {
                isRetryAvailable = true
                rateLimitRetryAt = nil
                publishRecoverySnapshot()
            }
        case .offline, .serverError:
            state = .failed(failure)
            isRetryAvailable = true
            rateLimitRetryAt = nil
            publishRecoverySnapshot()
        case .unavailable:
            state = .idle
            isRetryAvailable = true
            rateLimitRetryAt = nil
            publishRecoverySnapshot()
        }
    }

    private func isSingleLatinCharacter(_ query: String) -> Bool {
        query.count == 1
            && query.range(of: #"^\p{Latin}$"#, options: .regularExpression) != nil
    }

    func normalizedQuery(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var recoveredQueryOwner: String? {
        if let pendingRecoveredSearchQuery {
            return pendingRecoveredSearchQuery
        }
        guard recoveredCompletedState != nil,
              !submittedQuery.isEmpty else {
            return nil
        }
        return submittedQuery
    }
}

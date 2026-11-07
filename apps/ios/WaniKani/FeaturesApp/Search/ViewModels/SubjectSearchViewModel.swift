import Foundation
import WaniKaniCore

protocol SubjectSearchRetryDelaying: Sendable {
    func wait(seconds: Int) async throws
}

struct SystemSubjectSearchRetryDelay: SubjectSearchRetryDelaying {
    func wait(seconds: Int) async throws {
        try await Task.sleep(for: .seconds(max(0, seconds)))
    }
}

protocol SubjectSearchDateProviding: Sendable {
    func currentDate() -> Date
}

struct SystemSubjectSearchDateProvider: SubjectSearchDateProviding {
    func currentDate() -> Date {
        Date()
    }
}

enum SubjectSearchFailure: Codable, Equatable, Sendable {
    case offline
    case serverError(statusCode: Int)
    case rateLimited(retryAfter: Int)
    case unavailable(message: String)

    init(error: Error) {
        if error is SubjectSearchFilterError {
            self = .unavailable(message: "These filters need a complete catalog. "
                + "Clear filters or reconnect and search again.")
            return
        }
        guard let networkError = error as? NetworkError else {
            self = .unavailable(message: error.localizedDescription)
            return
        }

        switch networkError {
        case .noConnection:
            self = .offline
        case .serverError(let statusCode):
            self = .serverError(statusCode: statusCode)
        case .rateLimited(let retryAfter):
            self = .rateLimited(retryAfter: max(0, retryAfter))
        default:
            self = .unavailable(message: error.localizedDescription)
        }
    }

    var title: String {
        switch self {
        case .offline:
            "You’re offline"
        case .serverError:
            "WaniKani is unavailable"
        case .rateLimited:
            "Search is rate limited"
        case .unavailable:
            "Search unavailable"
        }
    }

    var message: String {
        switch self {
        case .offline:
            "Reconnect and retry. Your query is still here."
        case .serverError(let statusCode):
            "WaniKani returned server error \(statusCode). Your query is still here."
        case .rateLimited(let retryAfter) where retryAfter > 0:
            "WaniKani asked the app to wait \(retryAfter) seconds. Your query is still here."
        case .rateLimited:
            "The wait is over. Retry your retained query."
        case .unavailable(let message):
            message
        }
    }

    var systemImage: String {
        switch self {
        case .offline:
            "wifi.slash"
        case .serverError:
            "server.rack"
        case .rateLimited:
            "clock.badge.exclamationmark"
        case .unavailable:
            "exclamationmark.triangle.fill"
        }
    }

    var accessibilityIdentifier: String {
        switch self {
        case .offline:
            "subject-search-failure-offline"
        case .serverError:
            "subject-search-failure-server"
        case .rateLimited:
            "subject-search-failure-rate-limited"
        case .unavailable:
            "subject-search-failure-unavailable"
        }
    }
}

struct SubjectSearchRecoverySnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 2

    static func supportsVersion(_ version: Int) -> Bool { version == 1 || version == currentVersion }

    enum CompletedState: String, Codable, Equatable, Sendable {
        case loaded
        case empty
    }

    let version: Int
    let query: String
    let submittedQuery: String
    let failure: SubjectSearchFailure?
    let retryAt: Date?
    let completedState: CompletedState?
    let draftPreservesSubmittedOwner: Bool?
    let filter: SubjectSearchFilter?
    let submittedFilter: SubjectSearchFilter?

    init(
        version: Int = SubjectSearchRecoverySnapshot.currentVersion,
        query: String,
        submittedQuery: String,
        failure: SubjectSearchFailure?,
        retryAt: Date?,
        completedState: CompletedState? = nil,
        draftPreservesSubmittedOwner: Bool? = nil,
        filter: SubjectSearchFilter? = nil,
        submittedFilter: SubjectSearchFilter? = nil
    ) {
        self.version = version
        self.query = query
        self.submittedQuery = submittedQuery
        self.failure = failure
        self.retryAt = retryAt
        self.completedState = completedState
        self.draftPreservesSubmittedOwner = draftPreservesSubmittedOwner
        self.filter = filter
        self.submittedFilter = submittedFilter
    }
}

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

    @Published private(set) var state: State = .idle
    @Published private(set) var results: [SubjectSnapshot] = []
    @Published private(set) var totalResultCount = 0
    @Published var query = ""
    @Published private(set) var filter = SubjectSearchFilter.all
    private(set) var submittedFilter = SubjectSearchFilter.all
    private(set) var submittedQuery = ""
    @Published private(set) var isRetryAvailable = true
    private(set) var recoverySnapshot: SubjectSearchRecoverySnapshot?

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
        return "Showing the first \(results.count) results."
    }

    var canSubmitCurrentQuery: Bool {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return isRetryAvailable
            && !trimmedQuery.isEmpty
    }

    private let repository: SearchRepositoryProtocol
    private let retryDelay: SubjectSearchRetryDelaying
    private let dateProvider: SubjectSearchDateProviding
    private let recoveryDidChange: (SubjectSearchRecoverySnapshot?) -> Void
    private var searchTask: Task<Void, Never>?
    private var rateLimitTask: Task<Void, Never>?
    private var rateLimitRetryAt: Date?
    private var searchGeneration: UInt = 0
    private var activeSearchQuery: String?
    private var pendingRecoveredSearchQuery: String?
    private var recoveredCompletedState: SubjectSearchRecoverySnapshot.CompletedState?

    private struct AuthoritativeSearch {
        let query: String
        let generation: UInt
        let filter: SubjectSearchFilter
    }

    init(
        repository: SearchRepositoryProtocol,
        retryDelay: SubjectSearchRetryDelaying = SystemSubjectSearchRetryDelay(),
        dateProvider: SubjectSearchDateProviding = SystemSubjectSearchDateProvider(),
        recoverySnapshot: SubjectSearchRecoverySnapshot? = nil,
        recoveryDidChange: @escaping (SubjectSearchRecoverySnapshot?) -> Void = { _ in }
    ) {
        self.repository = repository
        self.retryDelay = retryDelay
        self.dateProvider = dateProvider
        self.recoveryDidChange = recoveryDidChange
        restore(recoverySnapshot)
    }

    deinit {
        searchTask?.cancel()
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
                filter: request.filter
            )
        }
        searchTask = task
        await task.value
        recoveredCompletedState = nil
    }

    private func startAuthoritativeSearch(query: String) async {
        guard let request = prepareAuthoritativeSearch(query: query) else { return }
        // Keep explicit submissions under the same owner as recovered reads so replacing the
        // query cancels repository work instead of only rejecting late publication.
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performSearch(
                query: request.query,
                generation: request.generation,
                filter: request.filter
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
        return AuthoritativeSearch(query: trimmedQuery, generation: generation, filter: requestedFilter ?? filter)
    }

    private func beginSearchGeneration() -> UInt {
        rateLimitTask?.cancel()
        rateLimitTask = nil
        rateLimitRetryAt = nil
        isRetryAvailable = true
        searchGeneration &+= 1
        return searchGeneration
    }

    private func performSearch(query: String, generation: UInt, filter: SubjectSearchFilter) async {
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
        activeSearchQuery = trimmedQuery
        state = .searching
        publishRecoverySnapshot()
        do {
            let searchResults = try await repository.searchSubjectResults(query: trimmedQuery, filter: filter)
            guard generation == searchGeneration, !Task.isCancelled else { return }
            results = searchResults.subjects
            totalResultCount = searchResults.totalCount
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

    private func configureRetry(
        for failure: SubjectSearchFailure,
        generation: UInt,
        retryAt restoredRetryAt: Date? = nil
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
                  self.state == .failed(.rateLimited(retryAfter: retryAfter)) else {
                return
            }
            self.isRetryAvailable = true
            self.rateLimitRetryAt = nil
            self.state = .failed(.rateLimited(retryAfter: 0))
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

    private func publishRecoverySnapshot() {
        let failure: SubjectSearchFailure?
        switch state {
        case .failed(.unavailable):
            failure = nil
        case .failed(let currentFailure):
            failure = currentFailure
        case .idle, .shortQuery, .searching, .loaded, .empty:
            failure = nil
        }

        let completedState: SubjectSearchRecoverySnapshot.CompletedState?
        switch state {
        case .loaded:
            completedState = .loaded
        case .empty:
            completedState = .empty
        case .searching:
            completedState = recoveredCompletedState
        case .idle, .shortQuery, .failed:
            completedState = nil
        }

        let nextSnapshot: SubjectSearchRecoverySnapshot?
        if query.isEmpty, submittedQuery.isEmpty, failure == nil, filter == .all {
            nextSnapshot = nil
        } else {
            let draftPreservesSubmittedOwner: Bool? = if completedState != nil,
                !submittedQuery.isEmpty,
                (normalizedQuery(query) != normalizedQuery(submittedQuery) || filter != submittedFilter) {
                true
            } else {
                nil
            }
            nextSnapshot = SubjectSearchRecoverySnapshot(
                query: query,
                submittedQuery: submittedQuery,
                failure: failure,
                retryAt: rateLimitRetryAt,
                completedState: completedState,
                draftPreservesSubmittedOwner: draftPreservesSubmittedOwner,
                filter: filter == .all ? nil : filter,
                submittedFilter: submittedFilter == .all ? nil : submittedFilter
            )
        }

        guard recoverySnapshot != nextSnapshot else { return }
        recoverySnapshot = nextSnapshot
        recoveryDidChange(nextSnapshot)
    }

    private func isSingleLatinCharacter(_ query: String) -> Bool {
        query.count == 1
            && query.range(of: #"^\p{Latin}$"#, options: .regularExpression) != nil
    }

    private func normalizedQuery(_ query: String) -> String {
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

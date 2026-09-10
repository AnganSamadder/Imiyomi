import Combine
import Foundation

@MainActor
public final class SubjectSearchModel: ObservableObject {
    public enum State: Equatable { case idle, shortQuery, searching, loaded, empty, failed }
    public enum Failure: Equatable { case offline, unauthorized, server, rateLimited, unavailable }
    @Published public private(set) var state: State = .idle
    @Published public private(set) var query = ""
    @Published public private(set) var submittedQuery = ""
    @Published public private(set) var results: [SubjectSnapshot] = []
    @Published public private(set) var totalResultCount = 0
    @Published public private(set) var failure: Failure?
    @Published public private(set) var retryNotBefore: Date?
    private let clock: any TodayCountsClock
    private var repository: (any SearchRepositoryProtocol)?
    private var scope: UUID?
    private var generation = UUID()
    private var activeQuery: String?
    private var searchTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?

    public init(clock: any TodayCountsClock) { self.clock = clock }

    public func bind(scope: UUID, repository: any SearchRepositoryProtocol) {
        clearAccountState()
        self.scope = scope
        self.repository = repository
    }

    public func clearAccountState() {
        generation = UUID()
        searchTask?.cancel()
        retryTask?.cancel()
        searchTask = nil
        retryTask = nil
        repository = nil
        scope = nil
        activeQuery = nil
        query = ""
        submittedQuery = ""
        results = []
        totalResultCount = 0
        failure = nil
        retryNotBefore = nil
        state = .idle
    }

    public var canSubmit: Bool {
        repository != nil && retryNotBefore == nil && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var failureMessage: String? {
        switch failure {
        case .offline: "Reconnect and retry. Your query is still here."
        case .unauthorized: "WaniKani rejected this credential. Check your account connection."
        case .server: "WaniKani could not complete the search. Retry your retained query."
        case .rateLimited: retryNotBefore == nil ? "The wait is over. Retry your retained query." : "WaniKani asked the app to wait before retrying."
        case .unavailable: "Search is unavailable. Please retry."
        case nil: nil
        }
    }

    public func updateQuery(_ value: String) {
        query = value
        // The source cooldown guard retains the failure/deadline, even for a blank edit.
        guard retryNotBefore == nil else { return }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard activeQuery != trimmed else { return }
        if activeQuery != nil || state == .searching {
            invalidateSearch()
            resetResults()
        }
        if trimmed.isEmpty {
            invalidateSearch()
            resetResults()
        }
        // Nonblank drafts retain completed results and their submitted owner.
    }

    public func submitCurrentQuery() async {
        refreshRetryAvailability()
        guard retryNotBefore == nil, let scope, let repository else { return }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard activeQuery != trimmed else { return }
        invalidateSearch()
        query = trimmed
        guard trimmed.isEmpty == false else { resetResults(); return }
        guard Self.isSingleLatinCharacter(trimmed) == false else {
            results = []
            totalResultCount = 0
            submittedQuery = trimmed
            failure = nil
            state = .shortQuery
            return
        }
        let owner = generation
        // Publish ownership before suspension; the matching binding update must
        // not cancel this explicit submission.
        activeQuery = trimmed
        submittedQuery = trimmed
        failure = nil
        state = .searching
        let task = Task { [weak self] in
            do {
                let result = try await repository.searchSubjectResults(query: trimmed)
                guard let self, self.owns(owner, scope: scope), !Task.isCancelled else { return }
                self.results = result.subjects
                self.totalResultCount = result.totalCount
                self.state = result.subjects.isEmpty ? .empty : .loaded
                self.finish(owner)
            } catch is CancellationError {
                guard let self, self.owns(owner, scope: scope) else { return }
                self.resetResults()
                self.finish(owner)
            } catch {
                guard let self, self.owns(owner, scope: scope), !Task.isCancelled else { return }
                self.acceptFailure(error, owner: owner, scope: scope)
                self.finish(owner)
            }
        }
        searchTask = task
        // Cancelling a transient view's await does not cancel this account-owned task.
        await task.value
    }

    public func refreshRetryAvailability() {
        guard let deadline = retryNotBefore, clock.currentDate() >= deadline else { return }
        retryTask?.cancel()
        retryTask = nil
        retryNotBefore = nil
    }

    private func owns(_ owner: UUID, scope: UUID) -> Bool { generation == owner && self.scope == scope }
    private func finish(_ owner: UUID) {
        guard generation == owner else { return }
        activeQuery = nil
        searchTask = nil
    }
    private func invalidateSearch() {
        generation = UUID()
        searchTask?.cancel()
        searchTask = nil
        activeQuery = nil
    }
    private func resetResults() {
        results = []
        totalResultCount = 0
        submittedQuery = ""
        failure = nil
        state = .idle
    }
    private func acceptFailure(_ error: Error, owner: UUID, scope: UUID) {
        switch error as? NetworkError {
        case .noConnection: failure = .offline
        case .unauthorized: failure = .unauthorized
        case .serverError: failure = .server
        case .rateLimited(let seconds):
            failure = .rateLimited
            if seconds > 0 {
                let deadline = clock.currentDate().addingTimeInterval(TimeInterval(min(seconds, 86_400)))
                retryNotBefore = deadline
                let clock = self.clock
                retryTask = Task { [weak self] in
                    while !Task.isCancelled {
                        do { try await clock.sleep(until: deadline) } catch { return }
                        guard let self, self.owns(owner, scope: scope), !Task.isCancelled else { return }
                        self.refreshRetryAvailability()
                        if self.retryNotBefore == nil { return }
                        // A backward wall-clock change can make a duration-based
                        // wake early. Keep the same deadline and wait again.
                    }
                }
            }
        default: failure = .unavailable
        }
        state = .failed
    }

    private static func isSingleLatinCharacter(_ query: String) -> Bool {
        query.count == 1 && query.range(of: #"^\p{Latin}$"#, options: .regularExpression) != nil
    }
}

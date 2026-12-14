import Combine
import Foundation
import Testing
@testable import WaniKaniCore

@MainActor
struct SubjectSearchModelTests {
    @Test(.timeLimit(.minutes(1)))
    func earlyRetryWakeRearmsOriginalDeadlineAfterBackwardClockChange() async {
        let clock = DeliveredSearchClock()
        let repository = HeldSearchRepository()
        let model = SubjectSearchModel(clock: clock)
        model.bind(scope: UUID(), repository: repository)
        model.updateQuery("room")
        let submit = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(1)
        repository.complete(1, result: .failure(NetworkError.rateLimited(retryAfter: 15)))
        await submit.value
        await clock.waitForSleep(1)
        let deadline = clock.now.addingTimeInterval(15)
        clock.resume(1, at: clock.now.addingTimeInterval(-30))
        await clock.waitForSleep(2)
        #expect(clock.deadlines == [deadline, deadline])
        #expect(model.retryNotBefore == deadline && !model.canSubmit)
        let expiration = Task {
            for await value in model.$retryNotBefore.values where value == nil { return }
        }
        clock.resume(2, at: deadline)
        await expiration.value
        #expect(model.retryNotBefore == nil && model.canSubmit && model.state == .failed)
        #expect(repository.queries == ["room"])
        model.clearAccountState()
    }

    @Test(.timeLimit(.minutes(1)))
    func cleanupCancelsRearmedWaitAndClearsRetryState() async {
        let clock = DeliveredSearchClock()
        let repository = HeldSearchRepository()
        let model = SubjectSearchModel(clock: clock)
        model.bind(scope: UUID(), repository: repository)
        model.updateQuery("room")
        let submit = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(1)
        repository.complete(1, result: .failure(NetworkError.rateLimited(retryAfter: 15)))
        await submit.value
        await clock.waitForSleep(1)
        clock.resume(1, at: clock.now)
        await clock.waitForSleep(2)
        model.clearAccountState()
        await clock.waitForCancellation()
        #expect(clock.deadlines.count == 2 && clock.pending.isEmpty)
        #expect(model.retryNotBefore == nil && model.failure == nil && model.state == .idle)
        #expect(repository.queries == ["room"])
    }

    @Test(.timeLimit(.minutes(1)))
    func explicitOwnerSurvivesMatchingBindingAndCancelledViewAwaiter() async {
        let (model, repository, _) = makeModel()
        defer { model.clearAccountState() }
        model.updateQuery(" room ")
        #expect(repository.queries.isEmpty)
        let view = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(1)
        model.updateQuery("room")
        await model.submitCurrentQuery()
        #expect(repository.queries == ["room"])
        view.cancel()
        repository.succeed(1)
        await view.value
        #expect(model.state == .loaded && model.submittedQuery == "room")
        #expect(model.results.map(\.id) == [1])
    }

    @Test(.timeLimit(.minutes(1)))
    func completedNonblankDraftKeepsOwnerAndBlankDraftClearsIt() async {
        let (model, repository, _) = makeModel()
        defer { model.clearAccountState() }
        model.updateQuery("room")
        let submit = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(1)
        repository.succeed(1)
        await submit.value
        model.updateQuery("another")
        #expect(model.state == .loaded && model.submittedQuery == "room" && model.results.count == 1)
        model.updateQuery(" \n")
        #expect(model.state == .idle && model.submittedQuery.isEmpty && model.results.isEmpty)
        #expect(model.totalResultCount == 0 && !model.canSubmit && repository.queries == ["room"])
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["a", "é", "Ｚ"])
    func singleUnicodeLatinCharacterDoesNotRequest(_ query: String) async {
        let (model, repository, _) = makeModel()
        model.updateQuery(query)
        await model.submitCurrentQuery()
        #expect(model.state == .shortQuery && repository.queries.isEmpty)
        model.clearAccountState()
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["部", "へ", "12", "room"])
    func validSubmissionCanProduceAnEmptyResult(_ query: String) async {
        let (model, repository, _) = makeModel()
        model.updateQuery(query)
        let submit = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(1)
        repository.complete(1, result: .success(.init(subjects: [], totalCount: 0)))
        await submit.value
        #expect(model.state == .empty && model.submittedQuery == query)
        model.clearAccountState()
    }

    @Test(.timeLimit(.minutes(1)))
    func supersededWorkerCannotOverwriteNewResultsEvenWhenItIgnoresCancellation() async {
        let (model, repository, _) = makeModel()
        model.updateQuery("old")
        let old = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(1)
        model.updateQuery("new")
        #expect(model.state == .idle && model.results.isEmpty)
        let new = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(2)
        repository.succeed(2)
        await new.value
        repository.succeed(1)
        await old.value
        #expect(model.results.map(\.id) == [2] && model.submittedQuery == "new")
        model.clearAccountState()
    }

    @Test(.timeLimit(.minutes(1)))
    func cleanupRejectsLateOldScopeAndBindingNeverSubmits() async {
        let (model, oldRepository, _) = makeModel()
        model.updateQuery("room")
        let old = Task { await model.submitCurrentQuery() }
        await oldRepository.waitForRequest(1)
        model.clearAccountState()
        #expect(model.query.isEmpty && model.submittedQuery.isEmpty && model.results.isEmpty && model.state == .idle)
        let newRepository = HeldSearchRepository()
        model.bind(scope: UUID(), repository: newRepository)
        model.refreshRetryAvailability()
        oldRepository.succeed(1)
        await old.value
        #expect(model.state == .idle && model.totalResultCount == 0 && newRepository.queries.isEmpty)
        model.updateQuery("new")
        let new = Task { await model.submitCurrentQuery() }
        await newRepository.waitForRequest(1)
        newRepository.succeed(1)
        await new.value
        #expect(model.state == .loaded && model.submittedQuery == "new")
        model.clearAccountState()
    }

    @Test(.timeLimit(.minutes(1)))
    func cooldownBlankEditRetainsFailureAndExpiryDoesNotRetry() async {
        let (model, repository, clock) = makeModel()
        model.updateQuery("room")
        let submit = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(1)
        repository.complete(1, result: .failure(NetworkError.rateLimited(retryAfter: 15)))
        await submit.value
        let deadline = clock.now.addingTimeInterval(15)
        model.updateQuery(" ")
        await model.submitCurrentQuery()
        model.refreshRetryAvailability()
        #expect(model.state == .failed && model.failure == .rateLimited && model.retryNotBefore == deadline)
        #expect(model.submittedQuery == "room" && !model.canSubmit)
        clock.now = deadline
        model.refreshRetryAvailability()
        #expect(model.retryNotBefore == nil && repository.queries == ["room"])
        model.updateQuery("")
        #expect(model.state == .idle && model.submittedQuery.isEmpty)
        model.clearAccountState()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [0, -1, Int.max])
    func rateLimitArithmeticIsBoundedAndCleanupRemovesDeadline(_ seconds: Int) async {
        let (model, repository, clock) = makeModel()
        model.updateQuery("room")
        let submit = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(1)
        repository.complete(1, result: .failure(NetworkError.rateLimited(retryAfter: seconds)))
        await submit.value
        #expect(model.retryNotBefore == (seconds > 0 ? clock.now.addingTimeInterval(86_400) : nil))
        model.clearAccountState()
        #expect(model.retryNotBefore == nil && model.failure == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func failureCopyDoesNotDiscloseAssociatedErrorAndRetryUsesCurrentDraft() async {
        let (model, repository, _) = makeModel()
        model.updateQuery("room")
        let submit = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(1)
        repository.complete(1, result: .failure(NSError(domain: "private-token", code: 1,
            userInfo: [NSLocalizedDescriptionKey: "private-token"])))
        await submit.value
        #expect(model.failure == .unavailable && model.failureMessage == "Search is unavailable. Please retry.")
        model.updateQuery("new")
        let retry = Task { await model.submitCurrentQuery() }
        await repository.waitForRequest(2)
        #expect(repository.queries == ["room", "new"])
        repository.succeed(2)
        await retry.value
        #expect(model.failure == nil && model.submittedQuery == "new")
        model.clearAccountState()
    }

    private func makeModel() -> (SubjectSearchModel, HeldSearchRepository, SearchModelClock) {
        let clock = SearchModelClock()
        let repository = HeldSearchRepository()
        let model = SubjectSearchModel(clock: clock)
        model.bind(scope: UUID(), repository: repository)
        return (model, repository, clock)
    }
}

@MainActor
private final class SearchModelClock: TodayCountsClock {
    var now = Date(timeIntervalSince1970: 1_700_000_000)
    func currentDate() -> Date { now }
    func sleep(until deadline: Date) async throws {
        // Tests advance time explicitly. Cancellation releases every owned timer.
        try await Task.sleep(for: .seconds(3_600))
    }
}

@MainActor
private final class DeliveredSearchClock: TodayCountsClock {
    var now = Date(timeIntervalSince1970: 1_700_000_000)
    private(set) var deadlines: [Date] = []
    private(set) var pending: [Int: CheckedContinuation<Void, Error>] = [:]
    private var arrivals: [Int: CheckedContinuation<Void, Never>] = [:]
    private var cancellation: CheckedContinuation<Void, Never>?
    private var cancelled = false
    func currentDate() -> Date { now }
    func sleep(until deadline: Date) async throws {
        let id = deadlines.count + 1
        deadlines.append(deadline)
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { continuation in
                pending[id] = continuation
                arrivals.removeValue(forKey: id)?.resume()
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.pending.removeValue(forKey: id)?.resume(throwing: CancellationError())
                self.cancelled = true
                self.cancellation?.resume()
                self.cancellation = nil
            }
        }
    }
    func waitForSleep(_ id: Int) async {
        if deadlines.count >= id { return }
        await withCheckedContinuation { arrivals[id] = $0 }
    }
    func resume(_ id: Int, at date: Date) {
        now = date
        pending.removeValue(forKey: id)?.resume()
    }
    func waitForCancellation() async {
        if cancelled { return }
        await withCheckedContinuation { cancellation = $0 }
    }
}

@MainActor
private final class HeldSearchRepository: SearchRepositoryProtocol {
    private(set) var queries: [String] = []
    private var pending: [Int: CheckedContinuation<SubjectSearchResults, Error>] = [:]
    private var arrivals: [Int: CheckedContinuation<Void, Never>] = [:]
    func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        try await searchSubjectResults(query: query).subjects
    }
    func searchSubjectResults(query: String) async throws -> SubjectSearchResults {
        queries.append(query)
        let id = queries.count
        return try await withCheckedThrowingContinuation { continuation in
            pending[id] = continuation
            arrivals.removeValue(forKey: id)?.resume()
        }
    }
    func waitForRequest(_ id: Int) async {
        if queries.count >= id { return }
        await withCheckedContinuation { arrivals[id] = $0 }
    }
    func succeed(_ id: Int) {
        complete(id, result: .success(.init(subjects: [SubjectSearchTestData.snapshot(id)], totalCount: 1)))
    }
    func complete(_ id: Int, result: Result<SubjectSearchResults, Error>) {
        pending.removeValue(forKey: id)?.resume(with: result)
    }
}

import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct ReviewSessionLoadRefusalTests {
    @Test
    func test_retryLoad_whenPermanentlyUnavailable_preservesRecoveryWithoutAnotherQueueRequest() async throws {
        let saved = ReviewSessionSnapshot.empty()
        let repository = ReviewLoadRefusalRepository(failure: LoadRestriction.permanent, savedSession: saved)
        let sut = makeViewModel(repository: repository)

        await sut.load()

        try #require(await repository.queueRequestCount == 1)
        #expect(sut.state == .failed(LoadRestriction.reason))
        #expect(sut.retryAvailableAt == nil)
        #expect(sut.loadUnavailableReason == LoadRestriction.reason)
        #expect(sut.canRetryLoad() == false)
        #expect(await repository.savedSession == saved)
        #expect(await repository.sessionSaveCount == 0)
        #expect(await repository.sessionClearCount == 0)

        await sut.retryLoad()

        #expect(await repository.queueRequestCount == 1)
        #expect(sut.state == .failed(LoadRestriction.reason))
        #expect(sut.canRetryLoad() == false)
        #expect(await repository.savedSession == saved)
        #expect(await repository.sessionSaveCount == 0)
        #expect(await repository.sessionClearCount == 0)

        // An explicit fresh load may re-evaluate dependencies. Cancellation is
        // lifecycle control and must not keep an earlier permanent restriction.
        await repository.setFailure(CancellationError())
        await sut.load()
        #expect(await repository.queueRequestCount == 2)
        #expect(sut.state == .idle)
        #expect(sut.retryAvailableAt == nil)
        #expect(sut.loadUnavailableReason == nil)
        #expect(sut.canRetryLoad())
        #expect(await repository.savedSession == saved)
        #expect(await repository.sessionSaveCount == 0)
        #expect(await repository.sessionClearCount == 0)

        await repository.setFailure(nil)
        await sut.retryLoad()
        #expect(await repository.queueRequestCount == 3)
        #expect(sut.state == .empty)
        #expect(sut.loadUnavailableReason == nil)
        #expect(sut.canRetryLoad())
        #expect(await repository.savedSession == saved)
        #expect(await repository.sessionSaveCount == 0)
        #expect(await repository.sessionClearCount == 0)
        #expect(sut.sessionPersistenceNotice == nil)

        await sut.load(restoreSavedSession: false)
        #expect(await repository.queueRequestCount == 4)
        #expect(sut.state == .empty)
        #expect(await repository.savedSession == nil)
        #expect(await repository.sessionSaveCount == 0)
        #expect(await repository.sessionClearCount == 1)
        #expect(sut.sessionPersistenceNotice == nil)
    }

    @Test
    func test_retryLoad_whenRateLimited_waitsForDeadlineThenLoadsEmptyQueue() async throws {
        var clock = Date(timeIntervalSince1970: 1_000)
        let deadline = clock.addingTimeInterval(3)
        let repository = ReviewLoadRefusalRepository(failure: NetworkError.rateLimited(retryAfter: 3))
        let sut = makeViewModel(repository: repository, now: { clock })
        await sut.load()
        try #require(await repository.queueRequestCount == 1)
        #expect(sut.state == .failed("Rate limited. Try again in 3 seconds."))
        #expect(sut.retryAvailableAt == deadline)
        #expect(sut.loadUnavailableReason == nil)
        #expect(sut.canRetryLoad(at: clock) == false)
        let cooldown = try #require(await repository.savedSession)
        #expect(cooldown.retryAvailableAt == deadline)
        #expect(await repository.sessionSaveCount == 1)
        #expect(await repository.sessionClearCount == 0)

        await repository.setFailure(nil)
        await sut.retryLoad()
        #expect(await repository.queueRequestCount == 1)
        #expect(await repository.savedSession == cooldown)
        #expect(await repository.sessionSaveCount == 1)
        #expect(await repository.sessionClearCount == 0)

        clock = deadline
        #expect(sut.canRetryLoad(at: clock))
        await sut.retryLoad()
        #expect(await repository.queueRequestCount == 2)
        #expect(sut.state == .empty)
        #expect(sut.retryAvailableAt == nil)
        #expect(sut.canRetryLoad(at: clock))
        #expect(await repository.savedSession == nil)
        #expect(await repository.sessionSaveCount == 1)
        #expect(await repository.sessionClearCount == 1)
        #expect(sut.sessionPersistenceNotice == nil)
    }

    @Test(arguments: [false, true])
    func test_retryLoad_whenTransientOrUnrelatedUnavailableError_retriesQueue(
        unrelatedUnavailableError: Bool
    ) async throws {
        let failure: any Error = unrelatedUnavailableError
            ? LoadRestriction.unrelated : NetworkError.noConnection
        let repository = ReviewLoadRefusalRepository(failure: failure)
        let sut = makeViewModel(repository: repository)
        await sut.load()
        try #require(await repository.queueRequestCount == 1)
        #expect(sut.state == .failed(failure.localizedDescription))
        #expect(sut.retryAvailableAt == nil)
        #expect(sut.loadUnavailableReason == nil)
        #expect(sut.canRetryLoad())
        #expect(await repository.savedSession == nil)
        #expect(await repository.sessionSaveCount == 0)
        #expect(await repository.sessionClearCount == 0)

        await repository.setFailure(nil)
        await sut.retryLoad()

        #expect(await repository.queueRequestCount == 2)
        #expect(sut.state == .empty)
        #expect(await repository.sessionSaveCount == 0)
        #expect(await repository.sessionClearCount == 1)
        #expect(await repository.savedSession == nil)
        #expect(sut.sessionPersistenceNotice == nil)
    }

    private func makeViewModel(
        repository: ReviewLoadRefusalRepository, now: @escaping () -> Date = { Date() }
    ) -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: MockSubjectDetailRepository(),
            subjectRelationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: MockStudyMaterialRepository(),
            reviewTTL: 0, now: now
        )
    }
}

private enum LoadRestriction: StudySessionUnavailableError, Sendable, Equatable {
    case permanent, unrelated

    static let reason = "This declared fixture supports read-only initial statistics, not Reviews."

    var unavailableReason: String? { self == .permanent ? Self.reason : nil }

    // Deliberately distinct from the supported restriction's safe explanation.
    var errorDescription: String? { "The queue request failed." }
}

private actor ReviewLoadRefusalRepository: ReviewSessionRepositoryProtocol {
    private var failure: (any Error)?
    private(set) var savedSession: ReviewSessionSnapshot?
    private(set) var queueRequestCount = 0
    private(set) var sessionSaveCount = 0
    private(set) var sessionClearCount = 0

    init(failure: any Error, savedSession: ReviewSessionSnapshot? = nil) {
        self.failure = failure
        self.savedSession = savedSession
    }

    func setFailure(_ failure: (any Error)?) { self.failure = failure }

    func startReviewSession() async throws -> [AssignmentSnapshot] {
        queueRequestCount += 1
        if let failure { throw failure }
        return []
    }

    func fetchReviewSession() async throws -> ReviewSessionSnapshot? { savedSession }
    func saveReviewSession(_ snapshot: ReviewSessionSnapshot) async throws {
        sessionSaveCount += 1
        savedSession = snapshot
    }
    func clearReviewSession() async throws {
        sessionClearCount += 1
        savedSession = nil
    }
    func fetchPendingReviews() async throws -> [PendingReviewSnapshot] { [] }
    func countHalfCompletions() async throws -> Int { 0 }
    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? { nil }
    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] { [] }
    func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws {}
    func pruneActiveQueue(validAssignmentIDs: Set<Int>) async throws {}

    private enum UnexpectedMutation: Error { case attempted }
    func submitReview(assignmentId: Int, incorrectMeaningAnswers: Int,
                      incorrectReadingAnswers: Int) async throws -> Review {
        throw UnexpectedMutation.attempted
    }
    func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws { throw UnexpectedMutation.attempted }
    func deletePendingReview(assignmentId: Int) async throws { throw UnexpectedMutation.attempted }
    func upsertActiveQueueItem(_ item: ActiveQueueItemSnapshot) async throws { throw UnexpectedMutation.attempted }
    func deleteActiveQueueItem(assignmentID: Int, questionType: String) async throws { throw UnexpectedMutation.attempted }
    func clearActiveQueue() async throws { throw UnexpectedMutation.attempted }
}

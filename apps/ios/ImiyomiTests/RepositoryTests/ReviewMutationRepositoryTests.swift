import Foundation
import Testing
@testable import WaniKaniCore

@MainActor
struct ReviewMutationRepositoryTests {
    @Test("A prepared Review mutation freezes its payload before transport")
    func preparedMutationPersistsByteStablePayloadBeforeTransport() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: remote,
            persistenceManager: persistence
        )
        let completedAt = Date(timeIntervalSince1970: 1_700_000_000.125)
        let payload = ReviewMutationPayload(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "kanji",
            incorrectMeaningAnswers: 2,
            incorrectReadingAnswers: 1,
            createdAt: completedAt
        )

        let prepared = try await repository.prepareReviewMutation(payload)
        let restoredMutation = try await repository.fetchReviewMutation(assignmentID: 42)
        let restored = try #require(restoredMutation)

        #expect(prepared == restored)
        #expect(restored.phase == .prepared)
        #expect(restored.payload == payload)
        #expect(remote.submitReviewCallCount == 0)
        #expect(try WaniKaniAPI.reviewRequestBody(for: restored.payload) == WaniKaniAPI.reviewRequestBody(for: payload))
    }

    @Test("An ambiguous POST response is durable and cannot be posted again")
    func ambiguousSubmissionRequiresReadOnlyReconciliationAcrossRelaunch() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        remote.error = NetworkError.noConnection
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: remote,
            persistenceManager: persistence
        )
        let prepared = try await repository.prepareReviewMutation(makePayload())

        let result = try await repository.submitReviewMutation(prepared)
        let restoredMutation = try await repository.fetchReviewMutation(assignmentID: 42)
        let restored = try #require(restoredMutation)

        guard case .reconciliationRequired(let ambiguous) = result else {
            Issue.record("Expected an ambiguous, non-POSTable result")
            return
        }
        #expect(ambiguous == restored)
        #expect(restored.phase == .reconciliationRequired)
        #expect(remote.submitReviewCallCount == 1)

        remote.currentAssignment = makeAssignment(stage: 5, availableAt: .distantPast)
        let check = try await repository.reconcileReviewMutation(restored)
        guard case .unknown(let checked) = check else {
            Issue.record("Deprecated Review reads must not manufacture acceptance")
            return
        }
        #expect(checked.statusMessage?.contains("You can continue") == true)
        #expect(remote.checkedAssignmentIDs == [42])
        #expect(remote.submitReviewCallCount == 1)

        await #expect(throws: ReviewMutationError.postForbidden(.reconciliationRequired)) {
            _ = try await repository.submitReviewMutation(checked)
        }
        #expect(remote.submitReviewCallCount == 1)
    }

    @Test("Incoherent accepted resources retain a non-POSTable uncertain journal")
    func incoherentAcceptedResourcesNeverPersistAcceptedOrRepost() async throws {
        enum Corruption: String, CaseIterable {
            case reviewAssignmentID
            case reviewSubjectID
            case createdAt
            case incorrectMeaningAnswers
            case incorrectReadingAnswers
            case updatedAssignmentID
            case updatedAssignmentSubjectID
            case updatedAssignmentSubjectType
        }

        for corruption in Corruption.allCases {
            let persistence = PersistenceManager(inMemory: true)
            let remote = MockReviewRepository()
            let payload = makePayload()
            let review = makeReview(
                assignmentID: corruption == .reviewAssignmentID
                    ? payload.assignmentID + 1
                    : payload.assignmentID,
                subjectID: corruption == .reviewSubjectID
                    ? payload.subjectID + 1
                    : payload.subjectID,
                createdAt: corruption == .createdAt
                    ? payload.createdAt.addingTimeInterval(1)
                    : payload.createdAt,
                incorrectMeaningAnswers: corruption == .incorrectMeaningAnswers
                    ? payload.incorrectMeaningAnswers + 1
                    : payload.incorrectMeaningAnswers,
                incorrectReadingAnswers: corruption == .incorrectReadingAnswers
                    ? payload.incorrectReadingAnswers + 1
                    : payload.incorrectReadingAnswers
            )
            let updatedAssignment = makeAssignment(
                id: corruption == .updatedAssignmentID ? payload.assignmentID + 1 : payload.assignmentID,
                subjectID: corruption == .updatedAssignmentSubjectID
                    ? payload.subjectID + 1
                    : payload.subjectID,
                subjectType: corruption == .updatedAssignmentSubjectType
                    ? .vocabulary
                    : .kanji,
                stage: 6
            )
            remote.mockSubmission = ReviewSubmission(
                review: review,
                updatedAssignment: updatedAssignment
            )
            let repository = ReviewSessionRepository(
                assignmentRepository: MockAssignmentRepository(),
                reviewRepository: remote,
                persistenceManager: persistence
            )
            let prepared = try await repository.prepareReviewMutation(payload)

            let result = try await repository.submitReviewMutation(prepared)

            guard case .reconciliationRequired(let uncertain) = result else {
                Issue.record("Expected uncertain result for \(corruption.rawValue)")
                continue
            }
            #expect(uncertain.phase == .reconciliationRequired)
            #expect(uncertain.acceptedResult == nil)
            #expect(
                try await repository.fetchReviewMutation(assignmentID: payload.assignmentID)
                    == uncertain,
                "variant: \(corruption.rawValue)"
            )
            #expect(remote.submitReviewCallCount == 1)

            await #expect(throws: ReviewMutationError.postForbidden(.reconciliationRequired)) {
                _ = try await repository.submitReviewMutation(uncertain)
            }
            #expect(remote.submitReviewCallCount == 1)
        }
    }

    @Test("A stale prepared snapshot cannot POST after the durable journal becomes ambiguous")
    func stalePreparedSnapshotCannotPostAfterDurablePhaseChanges() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: remote,
            persistenceManager: persistence
        )
        let prepared = try await repository.prepareReviewMutation(makePayload())
        let ambiguous = prepared.transitioning(
            to: .reconciliationRequired,
            statusMessage: "Response lost",
            updatedAt: prepared.updatedAt.addingTimeInterval(1)
        )
        try persistence.saveReviewMutation(ambiguous)

        await #expect(throws: ReviewMutationError.journalMismatch) {
            _ = try await repository.submitReviewMutation(prepared)
        }

        #expect(remote.submitReviewCallCount == 0)
        #expect(try await repository.fetchReviewMutation(assignmentID: 42) == ambiguous)
    }

    @Test("A denied online review keeps the exact answers and only retries on request")
    func deniedSubmissionPreservesPayloadAcrossRelaunch() async throws {
        let client = MockNetworkClient()
        client.responses = [
            NetworkError.unknown(NSError(domain: "NetworkClient", code: 403)),
            NetworkError.noConnection,
            NetworkError.unknown(NSError(domain: "NetworkClient", code: 403))
        ]
        let persistence = PersistenceManager(inMemory: true)
        func makeRepository() -> ReviewSessionRepository {
            ReviewSessionRepository(
                assignmentRepository: MockAssignmentRepository(),
                reviewRepository: ReviewRepository(api: WaniKaniAPI(networkClient: client, apiToken: "synthetic")),
                persistenceManager: persistence
            )
        }
        let repository = makeRepository()
        let prepared = try await repository.prepareReviewMutation(makePayload())
        guard case .retryable(let denied) = try await repository.submitReviewMutation(prepared) else {
            Issue.record("A denied POST must not require reconciliation")
            return
        }
        let resumed = makeRepository()
        #expect(try await resumed.fetchReviewMutation(assignmentID: 42) == denied)
        #expect(denied.submissionDeferral == .denied)
        #expect(denied.payload == prepared.payload)
        #expect(denied.acceptedResult == nil)
        #expect(denied.retryAvailableAt == nil)
        #expect(denied.statusMessage?.contains("review") == true)
        #expect(denied.statusMessage?.contains("Manage API Tokens") == true)
        #expect(client.capturedEndpoints.map(\.path) == ["/reviews"])

        guard case .reconciliationRequired(let uncertain) = try await resumed.submitReviewMutation(denied) else {
            Issue.record("Losing the retry response must prevent another POST")
            return
        }
        await #expect(throws: WaniKaniAccessDenial.checkReview) {
            _ = try await resumed.reconcileReviewMutation(uncertain)
        }
        #expect(try await resumed.fetchReviewMutation(assignmentID: 42) == uncertain)
        #expect(uncertain.submissionDeferral == .unconfirmed)
        await #expect(throws: ReviewMutationError.postForbidden(.reconciliationRequired)) {
            _ = try await resumed.submitReviewMutation(uncertain)
        }
        #expect(client.capturedEndpoints.map(\.method) == [.post, .post, .get])
        let bodies = client.capturedEndpoints.compactMap(\.body)
        #expect(bodies.count == 2)
        #expect(bodies.first == bodies.last)
    }

    @Test func deniedReviewCannotBecomeRetryableForAnInvalidatedAccount() async throws {
        let remote = MockReviewRepository()
        var current = true
        remote.submit = { _ in
            current = false
            throw NetworkError.unknown(NSError(domain: "NetworkClient", code: 403))
        }
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(), reviewRepository: remote,
            persistenceManager: PersistenceManager(inMemory: true), isCurrentAccount: { current }
        )
        let prepared = try await repository.prepareReviewMutation(makePayload())
        await #expect(throws: CancellationError.self) {
            _ = try await repository.submitReviewMutation(prepared)
        }
        #expect(try await repository.fetchReviewMutation(assignmentID: 42)?.phase == .reconciliationRequired)
        #expect(remote.submitReviewCallCount == 1)
    }

    @Test("A matching numeric code outside the HTTP client cannot make a review retryable")
    func unrelated403RemainsUnconfirmed() async throws {
        let remote = MockReviewRepository()
        remote.error = NetworkError.unknown(NSError(domain: "LocalStore", code: 403))
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(), reviewRepository: remote,
            persistenceManager: PersistenceManager(inMemory: true)
        )
        let prepared = try await repository.prepareReviewMutation(makePayload())
        _ = try await repository.submitReviewMutation(prepared)
        #expect(try await repository.fetchReviewMutation(assignmentID: 42)?.phase == .reconciliationRequired)
        #expect(remote.submitReviewCallCount == 1)
    }

    @Test("HTTP 429 is durably retryable after its deadline with the original payload")
    func rateLimitPersistsRetryDeadlineAndRetriesFrozenPayloadOnceEligible() async throws {
        var currentDate = Date(timeIntervalSince1970: 1_700_001_000)
        let persistence = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        remote.error = NetworkError.rateLimited(retryAfter: 30)
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: remote,
            persistenceManager: persistence,
            now: { currentDate }
        )
        let payload = makePayload(createdAt: Date(timeIntervalSince1970: 1_700_000_000.125))
        let prepared = try await repository.prepareReviewMutation(payload)

        let firstResult = try await repository.submitReviewMutation(prepared)
        guard case .retryable(let retryable) = firstResult else {
            Issue.record("Expected 429 to be an authoritative retryable result")
            return
        }
        #expect(retryable.phase == .retryable)
        #expect(retryable.submissionDeferral == nil)
        #expect(retryable.payload == payload)
        #expect(retryable.retryAvailableAt == currentDate.addingTimeInterval(30))
        #expect(try await repository.fetchReviewMutation(assignmentID: 42) == retryable)
        #expect(remote.submitReviewCallCount == 1)

        await #expect(throws: NetworkError.rateLimited(retryAfter: 30)) {
            _ = try await repository.submitReviewMutation(retryable)
        }
        #expect(remote.submitReviewCallCount == 1)

        currentDate.addTimeInterval(30)
        remote.error = nil
        remote.mockSubmission = ReviewSubmission(
            review: makeReview(createdAt: payload.createdAt),
            updatedAssignment: makeAssignment(stage: 6)
        )

        let secondResult = try await repository.submitReviewMutation(retryable)

        guard case .accepted(let accepted) = secondResult else {
            Issue.record("Expected an eligible retry to preserve and submit the frozen payload")
            return
        }
        #expect(accepted.payload == payload)
        #expect(remote.submitReviewCallCount == 2)
        #expect(remote.lastSubmittedCreatedAt == payload.createdAt)
    }

    @Test("A stale reconciliation snapshot cannot overwrite a newer accepted journal")
    func staleReconciliationCannotOverwriteAcceptedJournal() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: remote,
            persistenceManager: persistence
        )
        let prepared = try await repository.prepareReviewMutation(makePayload())
        let ambiguous = prepared.transitioning(
            to: .reconciliationRequired,
            statusMessage: "Response lost",
            updatedAt: prepared.updatedAt.addingTimeInterval(1)
        )
        let accepted = ambiguous.transitioning(
            to: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: makeReview(createdAt: prepared.payload.createdAt),
                updatedAssignment: makeAssignment(stage: 6)
            ),
            updatedAt: ambiguous.updatedAt.addingTimeInterval(1)
        )
        try persistence.saveReviewMutation(accepted)

        await #expect(throws: ReviewMutationError.journalMismatch) {
            _ = try await repository.reconcileReviewMutation(ambiguous)
        }

        #expect(try await repository.fetchReviewMutation(assignmentID: 42) == accepted)
        #expect(remote.submitReviewCallCount == 0)
    }

    @Test("An accepted response survives accepted-marker write failure without another POST")
    func acceptedMarkerWriteFailureRetriesOnlyLocalJournalAndFinalization() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        let payload = makePayload()
        remote.mockSubmission = ReviewSubmission(
            review: makeReview(createdAt: payload.createdAt),
            updatedAssignment: makeAssignment(stage: 6)
        )
        var shouldFailAcceptedMarker = true
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: remote,
            persistenceManager: persistence,
            persistSubmission: { _ in },
            persistMutation: { snapshot in
                if snapshot.phase == .accepted, shouldFailAcceptedMarker {
                    shouldFailAcceptedMarker = false
                    throw LocalMarkerFailure.unavailable
                }
                try persistence.saveReviewMutation(snapshot)
            }
        )
        let prepared = try await repository.prepareReviewMutation(payload)

        let result = try await repository.submitReviewMutation(prepared)
        guard case .accepted(let accepted) = result else {
            Issue.record("The authoritative response must remain accepted in memory")
            return
        }
        let durableMutation = try await repository.fetchReviewMutation(
            assignmentID: payload.assignmentID
        )
        let durableAfterFailure = try #require(durableMutation)
        #expect(durableAfterFailure.phase == .reconciliationRequired)
        #expect(remote.submitReviewCallCount == 1)

        await #expect(throws: ReviewMutationError.journalMismatch) {
            _ = try await repository.submitReviewMutation(prepared)
        }
        #expect(remote.submitReviewCallCount == 1)

        try await repository.saveReviewMutation(accepted)
        let safeSession = ReviewSessionSnapshot.empty()
        try await repository.finalizeAcceptedReviewMutation(
            accepted,
            sessionSnapshot: safeSession
        )

        #expect(try await repository.fetchReviewMutation(assignmentID: payload.assignmentID) == nil)
        #expect(try persistence.fetchReviewSession() == safeSession)
        #expect(remote.submitReviewCallCount == 1)
    }

    @Test("A received success is journaled before one atomic local finalization")
    func acceptedSubmissionFinalizesWithoutLeavingRetryableWork() async throws {
        let persistence = PersistenceManager(inMemory: true)
        let remote = MockReviewRepository()
        let completedAt = Date(timeIntervalSince1970: 1_700_000_000.125)
        let review = makeReview(createdAt: completedAt)
        let assignment = makeAssignment(stage: 6)
        remote.mockSubmission = ReviewSubmission(review: review, updatedAssignment: assignment)
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(),
            reviewRepository: remote,
            persistenceManager: persistence
        )
        try persistence.upsertPendingReview(
            PendingReviewSnapshot(
                assignmentID: 42,
                subjectID: 420,
                subjectType: "kanji",
                hasReadings: true,
                meaningCompleted: true,
                readingCompleted: true,
                incorrectMeaningAnswers: 2,
                incorrectReadingAnswers: 1,
                updatedAt: completedAt
            )
        )
        let prepared = try await repository.prepareReviewMutation(makePayload(createdAt: completedAt))

        let result = try await repository.submitReviewMutation(prepared)
        let acceptedMutation = try await repository.fetchReviewMutation(assignmentID: 42)
        let accepted = try #require(acceptedMutation)

        guard case .accepted = result else {
            Issue.record("Expected the received response to be journaled as accepted")
            return
        }
        #expect(accepted.phase == .accepted)
        #expect(accepted.acceptedResult?.review == review)
        #expect(persistence.fetchPendingReview(assignmentID: 42) != nil)
        #expect(remote.submitReviewCallCount == 1)

        let staleAccepted = accepted.transitioning(
            to: .accepted,
            acceptedResult: accepted.acceptedResult,
            updatedAt: accepted.updatedAt.addingTimeInterval(1)
        )
        await #expect(throws: ReviewMutationError.journalMismatch) {
            try await repository.finalizeAcceptedReviewMutation(staleAccepted)
        }
        #expect(try await repository.fetchReviewMutation(assignmentID: 42) == accepted)
        #expect(persistence.fetchPendingReview(assignmentID: 42) != nil)

        try await repository.finalizeAcceptedReviewMutation(accepted)

        #expect(try await repository.fetchReviewMutation(assignmentID: 42) == nil)
        #expect(persistence.fetchPendingReview(assignmentID: 42) == nil)
        #expect(persistence.fetchAssignmentSnapshot(id: 42)?.srsStage == 6)
        #expect(
            persistence.fetchDailyReviewCounts(
                from: completedAt.addingTimeInterval(-1),
                to: completedAt.addingTimeInterval(1)
            ).values.reduce(0, +) == 1
        )
        #expect(remote.submitReviewCallCount == 1)
    }

    @Test("Account clearing removes Review mutation and session journals")
    func accountClearingRemovesReviewRecoveryState() async throws {
        let persistence = PersistenceManager(inMemory: true)
        try persistence.saveReviewMutation(.prepared(makePayload(), updatedAt: Date()))
        try persistence.saveReviewSession(
            ReviewSessionSnapshot.empty(version: ReviewSessionSnapshot.currentVersion)
        )

        try persistence.clearAccountData()

        #expect(try persistence.fetchReviewMutations().isEmpty)
        #expect(try persistence.fetchReviewSession() == nil)
    }

    private func makePayload(
        createdAt: Date = Date(timeIntervalSince1970: 1_700_000_000.125)
    ) -> ReviewMutationPayload {
        ReviewMutationPayload(
            assignmentID: 42,
            subjectID: 420,
            subjectType: "kanji",
            incorrectMeaningAnswers: 2,
            incorrectReadingAnswers: 1,
            createdAt: createdAt
        )
    }

    private func makeReview(
        assignmentID: Int = 42,
        subjectID: Int = 420,
        createdAt: Date,
        incorrectMeaningAnswers: Int = 2,
        incorrectReadingAnswers: Int = 1
    ) -> Review {
        Review(
            id: 0,
            object: "review",
            url: "https://api.wanikani.com/v2/reviews/0",
            dataUpdatedAt: createdAt,
            data: ReviewData(
                createdAt: createdAt,
                assignmentID: assignmentID,
                subjectID: subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 5,
                endingSRSStage: 6,
                incorrectMeaningAnswers: incorrectMeaningAnswers,
                incorrectReadingAnswers: incorrectReadingAnswers
            )
        )
    }

    private func makeAssignment(
        id: Int = 42,
        subjectID: Int = 420,
        subjectType: SubjectType = .kanji,
        stage: Int,
        availableAt: Date? = nil
    ) -> Assignment {
        Assignment(
            id: id,
            object: "assignment",
            url: "https://api.wanikani.com/v2/assignments/42",
            dataUpdatedAt: nil,
            data: AssignmentData(
                createdAt: Date(timeIntervalSince1970: 1_600_000_000),
                subjectID: subjectID,
                subjectType: subjectType,
                srsStage: stage,
                unlockedAt: Date(timeIntervalSince1970: 1_600_000_000),
                startedAt: Date(timeIntervalSince1970: 1_600_000_000),
                availableAt: availableAt
            )
        )
    }

    private enum LocalMarkerFailure: Error {
        case unavailable
    }
}

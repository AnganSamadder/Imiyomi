import XCTest
@testable import WaniKaniCore
@testable import WaniKani

@MainActor
final class ReviewCooldownIntervalRecoveryTests: XCTestCase {
    let answeredAt = Date(timeIntervalSince1970: 1_777_000_000)

    private func journalOnlyContext(phase: ReviewMutationPhase = .accepted) async throws -> Context {
        let context = try await acceptedCooldownContext(wrapUp: false, now: { self.answeredAt })
        let id = context.first.id
        let saved = try XCTUnwrap(context.repository.reviewMutations[id])
        context.repository.reviewMutations[id] = saved.transitioning(
            to: phase, acceptedResult: phase == .accepted ? saved.acceptedResult : nil,
            updatedAt: answeredAt
        )
        context.repository.reviewSessionSnapshot = nil
        context.repository.mockAssignments = [context.second]
        return context
    }

    func test_journalOnlyRecoverySurvivesAnotherRelaunchWhenAssignmentIsNoLongerDue() async throws {
        for phase in [ReviewMutationPhase.accepted, .reconciliationRequired] {
            let context = try await journalOnlyContext(phase: phase)
            let id = context.first.id
            let mutation = try XCTUnwrap(context.repository.reviewMutations[id])
            let pending = try XCTUnwrap(context.repository.pendingReviews[id])
            let now = answeredAt.addingTimeInterval(31)
            let postCount = context.repository.submitReviewCalls.count

            for _ in 0..<2 {
                let restored = context.makeViewModel(now: { now })
                await restored.load()

                switch (phase, restored.state) {
                case (.accepted, .pendingSubmission):
                    XCTAssertEqual(restored.pendingSubmissionActionTitle, "Finish on Device")
                case (.reconciliationRequired, .reconciliationRequired):
                    XCTAssertEqual(restored.pendingSubmissionActionTitle, "Check Status")
                default:
                    XCTFail("The previous submission must remain recoverable without another POST")
                }
                XCTAssertNil(restored.prompt)
                XCTAssertEqual(context.repository.pendingReviews[id], pending)
                XCTAssertEqual(context.repository.reviewMutations[id], mutation)
                XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
                XCTAssertEqual(context.repository.acceptedMutationFinalizationAttemptCount, 0)

                let session = try XCTUnwrap(context.repository.reviewSessionSnapshot)
                XCTAssertEqual(session.pendingCommitAssignmentID, id)
                XCTAssertNoThrow(try session.validatePendingRecoveryIdentity(
                    assignmentID: id, subjectID: pending.subjectID, subjectType: pending.subjectType
                ))
                XCTAssertEqual(try session.validatedLocalSubjects()[pending.subjectID]?.id, pending.subjectID)
                XCTAssertFalse((session.unseenQueue + session.activeQueue).contains { $0.assignmentID == id })
                XCTAssertTrue(session.unseenQueue.contains { $0.assignmentID == context.second.id })
            }
        }
    }

    func test_missingSubjectCannotStrandRecoveryAfterTheSubjectReturns() async throws {
        for phase in [ReviewMutationPhase.accepted, .reconciliationRequired] {
            let context = try await journalOnlyContext(phase: phase)
            let id = context.first.id
            let mutation = try XCTUnwrap(context.repository.reviewMutations[id])
            let pending = try XCTUnwrap(context.repository.pendingReviews[id])
            let otherSubject = try XCTUnwrap(context.relations.subjectsByID[context.second.subjectID])
            let subject = try XCTUnwrap(context.relations.subjectsByID.removeValue(forKey: pending.subjectID))
            let postCount = context.repository.submitReviewCalls.count
            let now = answeredAt.addingTimeInterval(31)

            // Both the batch and fallback reads must resolve the right subject.
            for unavailable in [nil, otherSubject] {
                context.details.subjectsByID[pending.subjectID] = unavailable
                let interrupted = context.makeViewModel(now: { now })
                await interrupted.load()
                await interrupted.persistVisibleSessionFromView()
                XCTAssertNil(context.repository.reviewSessionSnapshot)
                XCTAssertNil(interrupted.prompt)
                XCTAssertEqual(context.repository.pendingReviews[id], pending)
                XCTAssertEqual(context.repository.reviewMutations[id], mutation)
                XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
            }

            context.details.subjectsByID[pending.subjectID] = subject
            let restored = context.makeViewModel(now: { now })
            await restored.load()
            switch (phase, restored.state) {
            case (.accepted, .pendingSubmission), (.reconciliationRequired, .reconciliationRequired):
                XCTAssertEqual(restored.currentSubject?.id, pending.subjectID)
            default:
                XCTFail("A temporary subject outage must not break recovery")
            }
            XCTAssertEqual(context.repository.pendingReviews[id], pending)
            XCTAssertEqual(context.repository.reviewMutations[id], mutation)
            XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
            XCTAssertEqual(context.repository.acceptedMutationFinalizationAttemptCount, 0)
        }
    }

    func test_savedRecoveryRejectsMissingOrUnrelatedReplacementWithoutOverwritingTheSession() async throws {
        for phase in [ReviewMutationPhase.accepted, .reconciliationRequired] {
            let context = try await journalOnlyContext(phase: phase)
            let id = context.first.id
            let mutation = try XCTUnwrap(context.repository.reviewMutations[id])
            let pending = try XCTUnwrap(context.repository.pendingReviews[id])
            let now = answeredAt.addingTimeInterval(31)
            let postCount = context.repository.submitReviewCalls.count
            let recovered = context.makeViewModel(now: { now })
            await recovered.load()
            let original = try XCTUnwrap(context.repository.reviewSessionSnapshot)
            let other = try XCTUnwrap(context.relations.subjectsByID[context.second.subjectID])
            let subject = try XCTUnwrap(context.relations.subjectsByID.removeValue(forKey: pending.subjectID))

            for unavailable in [other, nil] {
                context.details.subjectsByID[pending.subjectID] = unavailable
                let interrupted = context.makeViewModel(now: { now })
                await interrupted.load()
                await interrupted.persistVisibleSessionFromView()
                guard case .failed = interrupted.state else {
                    return XCTFail("Wait for the matching subject")
                }
                XCTAssertNil(interrupted.currentSubject)
                XCTAssertEqual(context.repository.reviewSessionSnapshot, original)
                XCTAssertEqual(context.repository.pendingReviews[id], pending)
                XCTAssertEqual(context.repository.reviewMutations[id], mutation)
            }

            context.details.subjectsByID[pending.subjectID] = subject
            let retry = context.makeViewModel(now: { now })
            await retry.load()
            XCTAssertEqual(retry.currentSubject?.id, subject.id)
            XCTAssertEqual(retry.pendingSubmissionActionTitle, phase == .accepted ? "Finish on Device" : "Check Status")
            XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
            XCTAssertEqual(context.repository.acceptedMutationFinalizationAttemptCount, 0)
        }
    }

    func test_finishingJournalOnlyRecoveryCountsOnlyTheRemainingWorkEvenIfInterrupted() async throws {
        for interrupted in [false, true] {
            for stillDue in [false, true] {
                let context = try await journalOnlyContext()
                let id = context.first.id
                if stillDue { context.repository.mockAssignments = [context.first, context.second] }
                let now = answeredAt.addingTimeInterval(31)
                let postCount = context.repository.submitReviewCalls.count
                let recovered = context.makeViewModel(now: { now })
                await recovered.load()
                XCTAssertEqual(recovered.pendingSubmissionActionTitle, "Finish on Device")
                context.repository.terminateAfterAcceptedFinalization = interrupted

                await recovered.retrySubmission()

                let saved = try XCTUnwrap(context.repository.reviewSessionSnapshot)
                XCTAssertNil(saved.pendingCommitAssignmentID)
                XCTAssertEqual(saved.sessionItems.map(\.assignmentID), [context.second.id])
                XCTAssertNoThrow(try saved.validatedLocalSubjects())
                XCTAssertNil(context.repository.pendingReviews[id])
                XCTAssertNil(context.repository.reviewMutations[id])
                context.repository.mockAssignments = [context.second]
                let resumed = interrupted ? context.makeViewModel(now: { now }) : recovered
                if interrupted { await resumed.load() }
                XCTAssertEqual(resumed.state, .ready)
                XCTAssertEqual(resumed.currentSubject?.id, context.second.subjectID)
                XCTAssertNotNil(resumed.prompt)
                await resumed.setWrapUpEnabled(true)
                XCTAssertEqual(resumed.wrapUpRemainingCount, 1)
                XCTAssertEqual(context.repository.reviewSessionSnapshot?.wrapUpAssignmentIDs, [context.second.id])
                let reopened = context.makeViewModel(now: { now })
                await reopened.load()
                XCTAssertEqual(reopened.currentSubject?.id, context.second.subjectID)
                XCTAssertEqual(reopened.wrapUpRemainingCount, 1)
                XCTAssertEqual(context.repository.acceptedMutationFinalizationAttemptCount, 1)
                XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
            }
        }
    }

    func test_interruptedFinishWaitsForTheQueuedSubjectBeforeShowingOrSavingTheNextPrompt() async throws {
        let context = try await journalOnlyContext()
        let now = answeredAt.addingTimeInterval(31)
        let postCount = context.repository.submitReviewCalls.count
        let recovered = context.makeViewModel(now: { now })
        await recovered.load()
        context.repository.terminateAfterAcceptedFinalization = true
        await recovered.retrySubmission()
        let saved = try XCTUnwrap(context.repository.reviewSessionSnapshot)
        let id = context.second.subjectID
        let expected = try XCTUnwrap(context.relations.subjectsByID.removeValue(forKey: id))

        // Reject either an unrelated kanji or the right ID with the wrong type.
        for (otherID, type) in [(id + 1, "kanji"), (id, "radical")] {
            context.details.subjectsByID[id] = SubjectSnapshot(
                id: otherID, object: type, characters: "山", slug: "mountain", level: 1,
                meanings: [MeaningSnapshot(meaning: "Mountain", primary: true, acceptedAnswer: true)],
                readings: type == "kanji" ? expected.readings : []
            )
            let unavailable = context.makeViewModel(now: { now })
            await unavailable.load()
            await unavailable.persistVisibleSessionFromView()
            XCTAssertNil(unavailable.prompt)
            XCTAssertNil(unavailable.currentSubject)
            XCTAssertEqual(context.repository.reviewSessionSnapshot, saved)
        }

        context.details.subjectsByID[id] = expected
        let retry = context.makeViewModel(now: { now })
        await retry.load()
        XCTAssertEqual(retry.state, .ready)
        XCTAssertEqual(retry.currentSubject?.id, id)
        XCTAssertNotNil(retry.prompt)
        XCTAssertEqual(context.repository.acceptedMutationFinalizationAttemptCount, 1)
        XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
    }

    func test_interruptingTheLastJournalOnlyFinishCannotLeaveAnEmptyPrompt() async throws {
        let context = try await journalOnlyContext()
        let now = answeredAt.addingTimeInterval(31)
        let postCount = context.repository.submitReviewCalls.count
        context.repository.mockAssignments = []
        let recovered = context.makeViewModel(now: { now })
        await recovered.load()
        XCTAssertEqual(recovered.pendingSubmissionActionTitle, "Finish on Device")
        context.repository.terminateAfterAcceptedFinalization = true
        await recovered.retrySubmission()

        let resumed = context.makeViewModel(now: { now })
        await resumed.load()
        XCTAssertEqual(resumed.state, .complete)
        XCTAssertNil(resumed.prompt)
        XCTAssertNil(resumed.currentSubject)
        XCTAssertTrue(context.repository.pendingReviews.isEmpty)
        XCTAssertTrue(context.repository.reviewMutations.isEmpty)
        XCTAssertEqual(context.repository.acceptedMutationFinalizationAttemptCount, 1)
        XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
    }

    func test_retryAfterCooldownRevalidatesOtherHalfIntervalBeforeAnyPost() async throws {
        var clock = answeredAt
        let context = makeContext(now: { clock })
        context.repository.pendingReviews[context.second.id] = halfComplete(context.second)
        context.repository.submitReviewError = NetworkError.rateLimited(retryAfter: 30)
        await context.viewModel.load()
        context.viewModel.userAnswer = "Speech"
        await context.viewModel.submitCurrentAnswer()
        await context.viewModel.next()
        let frozen = try XCTUnwrap(context.repository.reviewSessionSnapshot)
        let pendingBefore = context.repository.pendingReviews
        let mutationsBefore = context.repository.reviewMutations
        let postCount = context.repository.submitReviewCalls.count
        let queueCount = context.repository.startReviewSessionAttemptCount
        XCTAssertEqual(context.repository.reviewMutations[context.first.id]?.phase, .retryable)
        context.repository.mockAssignments = [context.first, moved(context.second)]
        let relaunched = context.makeViewModel(now: { clock })

        await relaunched.load()

        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, queueCount)
        XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
        clock = answeredAt.addingTimeInterval(31)
        context.repository.submitReviewError = nil
        context.repository.mockReview = review(context.first)
        await relaunched.retrySubmission()

        assertIntervalFailure(relaunched)
        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, queueCount + 1)
        XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
        XCTAssertEqual(context.repository.pendingReviews, pendingBefore)
        XCTAssertEqual(context.repository.reviewMutations, mutationsBefore)
        await relaunched.persistVisibleSessionFromView()
        XCTAssertEqual(context.repository.reviewSessionSnapshot, frozen)
    }

    func test_directNextAfterCooldownCannotBypassIntervalReload() async throws {
        var clock = answeredAt
        let context = makeContext(now: { clock })
        context.repository.pendingReviews[context.second.id] = halfComplete(context.second)
        context.repository.submitReviewError = NetworkError.rateLimited(retryAfter: 30)
        await context.viewModel.load()
        context.viewModel.userAnswer = "Speech"
        await context.viewModel.submitCurrentAnswer()
        await context.viewModel.next()
        let postCount = context.repository.submitReviewCalls.count
        let relaunched = context.makeViewModel(now: { clock })
        await relaunched.load()
        context.repository.mockAssignments = [context.first, moved(context.second)]
        clock = answeredAt.addingTimeInterval(31)

        await relaunched.next()

        assertIntervalFailure(relaunched)
        XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
    }

    func test_acceptedLocalFinishDuringCooldownCannotGradeRemainingHalfBeforeIntervalValidation() async throws {
        var clock = answeredAt
        let context = makeContext(now: { clock })
        let half = halfComplete(context.second)
        context.repository.pendingReviews[context.second.id] = half
        context.repository.submitReviewError = NetworkError.rateLimited(retryAfter: 30)
        await context.viewModel.load()
        context.viewModel.userAnswer = "Speech"
        await context.viewModel.submitCurrentAnswer()
        await context.viewModel.next()
        let retryable = try XCTUnwrap(context.repository.reviewMutations[context.first.id])
        context.repository.reviewMutations[context.first.id] = retryable.transitioning(
            to: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(review: review(context.first), updatedAssignment: nil),
            updatedAt: answeredAt
        )
        let postCount = context.repository.submitReviewCalls.count
        let queueCount = context.repository.startReviewSessionAttemptCount
        let relaunched = context.makeViewModel(now: { clock })
        var confirmedChanges = 0
        relaunched.onConfirmedStudyChange = { confirmedChanges += 1 }
        await relaunched.load()
        XCTAssertEqual(confirmedChanges, 0)

        await relaunched.retrySubmission()
        XCTAssertEqual(confirmedChanges, 1)

        XCTAssertNil(context.repository.pendingReviews[context.first.id])
        XCTAssertNil(context.repository.reviewMutations[context.first.id])
        XCTAssertEqual(relaunched.currentSubject?.id, context.second.subjectID)
        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, queueCount)
        XCTAssertEqual(context.repository.reviewSessionSnapshot?.retryAvailableAt, answeredAt.addingTimeInterval(30))
        let attemptCount = relaunched.attemptHistory.count
        relaunched.userAnswer = "がく"
        await relaunched.submitCurrentAnswer()
        XCTAssertEqual(relaunched.attemptHistory.count, attemptCount)
        XCTAssertEqual(context.repository.pendingReviews[context.second.id], half)
        clock = answeredAt.addingTimeInterval(31)
        context.repository.mockAssignments = [context.first, moved(context.second)]

        await relaunched.submitCurrentAnswer()

        assertIntervalFailure(relaunched)
        XCTAssertEqual(context.repository.startReviewSessionAttemptCount, queueCount + 1)
        XCTAssertEqual(context.repository.pendingReviews[context.second.id], half)
        XCTAssertEqual(context.repository.submitReviewCalls.count, postCount)
        XCTAssertEqual(confirmedChanges, 1)
    }

    func test_finalizedFeedbackHistoryMayKeepOriginalIntervalWhenAssignmentIsDueAgain() async throws {
        try await assertFinalizedFeedbackRecovery(hasAcceptedHistory: true)
    }

    func test_missingPendingAndMutationAloneCannotTreatUnprovenFeedbackAsFinalizedHistory() async throws {
        try await assertFinalizedFeedbackRecovery(hasAcceptedHistory: false)
    }

    func assertFinalizedFeedbackRecovery(hasAcceptedHistory: Bool) async throws {
        let context = makeContext(now: { self.answeredAt })
        context.repository.mockReview = review(context.first)
        context.repository.terminateAfterAcceptedFinalization = true
        await context.viewModel.load()
        context.viewModel.userAnswer = "Speech"
        await context.viewModel.submitCurrentAnswer()
        await context.viewModel.next()
        XCTAssertNil(context.repository.pendingReviews[context.first.id])
        XCTAssertNil(context.repository.reviewMutations[context.first.id])
        var frozen = try XCTUnwrap(context.repository.reviewSessionSnapshot)
        XCTAssertNil(frozen.undo)
        XCTAssertFalse(frozen.canUndo)
        XCTAssertEqual(frozen.attemptHistory.last?.startingSRSStage, context.first.srsStage)
        if !hasAcceptedHistory {
            let encoded = try JSONEncoder().encode(frozen)
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
            var history = try XCTUnwrap(object["attemptHistory"] as? [[String: Any]])
            history[history.count - 1].removeValue(forKey: "startingSRSStage")
            object["attemptHistory"] = history
            frozen = try JSONDecoder().decode(
                ReviewSessionSnapshot.self,
                from: JSONSerialization.data(withJSONObject: object)
            )
            context.repository.reviewSessionSnapshot = frozen
        }
        context.repository.mockAssignments = [moved(context.first), context.second]
        let relaunched = context.makeViewModel(now: { self.answeredAt.addingTimeInterval(7200) })

        await relaunched.load()

        if hasAcceptedHistory {
            XCTAssertEqual(relaunched.state, .ready)
            XCTAssertEqual(relaunched.phase, .feedback)
            XCTAssertFalse(relaunched.canUndo)
            XCTAssertEqual(relaunched.currentSubject?.id, context.first.subjectID)
            XCTAssertEqual(
                context.repository.reviewSessionSnapshot?.currentItem?.availableAt,
                context.first.availableAt
            )
            await relaunched.next()
            XCTAssertEqual(relaunched.state, .ready)
            XCTAssertEqual(relaunched.currentSubject?.id, context.second.subjectID)
        } else {
            assertIntervalFailure(relaunched)
            await relaunched.persistVisibleSessionFromView()
            XCTAssertEqual(context.repository.reviewSessionSnapshot, frozen)
        }
        XCTAssertEqual(context.repository.submitReviewCalls.count, 1)
    }

    func assertIntervalFailure(_ viewModel: ReviewSessionViewModel) {
        guard case .failed(let message) = viewModel.state else {
            return XCTFail("Changed unfinished intervals must block recovery; got \(viewModel.state)")
        }
        XCTAssertTrue(message.contains("interval"))
        XCTAssertNil(viewModel.prompt)
    }

    func moved(_ assignment: AssignmentSnapshot) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: assignment.id, subjectID: assignment.subjectID, subjectType: assignment.subjectType,
            srsStage: assignment.srsStage, availableAt: answeredAt.addingTimeInterval(3600),
            unlockedAt: assignment.unlockedAt, startedAt: assignment.startedAt,
            passedAt: nil, burnedAt: nil, hidden: false
        )
    }

    func halfComplete(_ assignment: AssignmentSnapshot) -> PendingReviewSnapshot {
        PendingReviewSnapshot(
            assignmentID: assignment.id, subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue, hasReadings: true,
            meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0, updatedAt: answeredAt,
            originalAvailableAt: assignment.availableAt, originalSRSStage: assignment.srsStage
        )
    }

    func review(_ assignment: AssignmentSnapshot) -> Review {
        Review(
            id: 900, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: answeredAt, assignmentID: assignment.id, subjectID: assignment.subjectID,
                spacedRepetitionSystemID: 1, startingSRSStage: assignment.srsStage,
                endingSRSStage: assignment.srsStage + 1, incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )
    }

    func makeContext(now: @escaping () -> Date) -> Context {
        let first = assignment(id: 41, type: .radical)
        let second = assignment(id: 42, type: .kanji)
        let subjects = [
            SubjectSnapshot(
                id: first.subjectID, object: "radical", characters: "言", slug: "speech", level: 1,
                meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)], readings: []
            ),
            SubjectSnapshot(
                id: second.subjectID, object: "kanji", characters: "学", slug: "study", level: 1,
                meanings: [MeaningSnapshot(meaning: "Study", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "がく", primary: true, acceptedAnswer: true, type: "onyomi")]
            )
        ]
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = [first, second]
        let details = MockSubjectDetailRepository()
        details.subjectsByID = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
        let relations = MockSubjectRelationsRepository()
        relations.subjectsByID = details.subjectsByID
        let context = Context(
            repository: repository, details: details, relations: relations, first: first, second: second
        )
        context.viewModel = context.makeViewModel(now: now)
        return context
    }

    func assignment(id: Int, type: SubjectType) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id, subjectID: id * 10, subjectType: type, srsStage: 4,
            availableAt: answeredAt.addingTimeInterval(-3600),
            unlockedAt: answeredAt.addingTimeInterval(-7200), startedAt: answeredAt.addingTimeInterval(-7200),
            passedAt: nil, burnedAt: nil, hidden: false
        )
    }

    @MainActor
    final class Context {
        let repository: MockReviewSessionRepository
        let details: MockSubjectDetailRepository
        let relations: MockSubjectRelationsRepository
        let first: AssignmentSnapshot
        let second: AssignmentSnapshot
        var viewModel: ReviewSessionViewModel!

        init(
            repository: MockReviewSessionRepository, details: MockSubjectDetailRepository,
            relations: MockSubjectRelationsRepository, first: AssignmentSnapshot, second: AssignmentSnapshot
        ) {
            self.repository = repository
            self.details = details
            self.relations = relations
            self.first = first
            self.second = second
        }

        func makeViewModel(
            now: @escaping () -> Date,
            repository: (any ReviewSessionRepositoryProtocol)? = nil
        ) -> ReviewSessionViewModel {
            ReviewSessionViewModel(
                reviewSessionRepository: repository ?? self.repository, subjectDetailRepository: details,
                subjectRelationsRepository: relations, studyMaterialRepository: MockStudyMaterialRepository(),
                reviewTTL: 0, shufflesInitialQueue: false, now: now
            )
        }
    }
}

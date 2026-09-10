import XCTest
import WaniKaniCore
@testable import WaniKani

// Tests covering TTL re-queue, active queue persistence, Wrap Up, and legacy fast-forward mode.
// These complement ReviewSessionViewModelTests which covers the broader session lifecycle.
@MainActor
final class ReviewSessionQueueTests: XCTestCase {

    private var reviewRepository: MockReviewSessionRepository!
    private var subjectRepository: MockSubjectDetailRepository!
    private var subjectRelationsRepository: MockSubjectRelationsRepository!
    private var studyMaterialRepository: MockStudyMaterialRepository!

    override func setUp() {
        super.setUp()
        reviewRepository = MockReviewSessionRepository()
        subjectRepository = MockSubjectDetailRepository()
        subjectRelationsRepository = MockSubjectRelationsRepository()
        studyMaterialRepository = MockStudyMaterialRepository()
    }

    override func tearDown() {
        reviewRepository = nil
        subjectRepository = nil
        subjectRelationsRepository = nil
        studyMaterialRepository = nil
        super.tearDown()
    }

    // MARK: - Factory helpers

    private func makeSUT(
        reviewTTL: Int = 5,
        repository: ReviewSessionRepositoryProtocol? = nil,
        now: @escaping () -> Date = Date.init
    ) -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: repository ?? reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: reviewTTL,
            now: now
        )
    }

    private func makeAssignment(
        id: Int,
        subjectID: Int,
        type: SubjectType = .kanji
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id, subjectID: subjectID, subjectType: type, srsStage: 1,
            availableAt: Date(), unlockedAt: Date(), startedAt: Date(),
            passedAt: nil, burnedAt: nil, hidden: false
        )
    }

    private func makeKanji(
        id: Int, characters: String, meaning: String, reading: String
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: "kanji", characters: characters,
            slug: meaning.lowercased(), level: 1,
            meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: reading, primary: true, acceptedAnswer: true, type: "onyomi")]
        )
    }

    private func makeRadical(
        id: Int, characters: String, meaning: String
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: "radical", characters: characters,
            slug: meaning.lowercased(), level: 1,
            meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)],
            readings: []
        )
    }

    private func makeReview(
        id: Int,
        assignmentID: Int,
        subjectID: Int,
        createdAt: Date = Date()
    ) -> Review {
        Review(
            id: id, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: createdAt, assignmentID: assignmentID, subjectID: subjectID,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
            )
        )
    }

    private func registerSubject(_ subject: SubjectSnapshot) {
        subjectRepository.subjectsByID[subject.id] = subject
        subjectRelationsRepository.subjectsByID[subject.id] = subject
    }

    // MARK: - TTL Re-queue

    func test_next_afterWrongAnswerInShortQueue_servesDelayedRetryInsteadOfCompleting() async {
        let sut = makeSUT(reviewTTL: 5)
        let assignment = makeAssignment(id: 49, subjectID: 499)
        let subject = makeKanji(id: 499, characters: "学", meaning: "Study", reading: "こう")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        sut.userAnswer = "definitely-wrong"
        await sut.submitCurrentAnswer()
        await sut.next()

        XCTAssertEqual(sut.state, .ready)
        XCTAssertNotNil(sut.prompt)
        XCTAssertEqual(sut.remainingCount, 2)
        XCTAssertEqual(sut.completionSummary.incorrect, 1)
    }

    func test_ttl_wrongAnswer_requeuedItemsIncreaseRemainingCount() async {
        // Wrong answer should re-queue BOTH sides (meaning + reading) into active.
        // A kanji starts with 2 questions. After a wrong answer, count becomes 3:
        //   current (held) + both sides re-queued (meaning + reading) - other side removed from unseen.
        // Net: 0 unseen + 2 active + 1 current = 3.
        let sut = makeSUT(reviewTTL: 0)
        let assignment = makeAssignment(id: 50, subjectID: 500)
        let subject = makeKanji(id: 500, characters: "水", meaning: "Water", reading: "すい")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        XCTAssertEqual(sut.remainingCount, 2)

        sut.userAnswer = "not-water"
        await sut.submitCurrentAnswer()

        // 2 active (both sides) + 1 current (held in feedback) = 3
        XCTAssertEqual(sut.remainingCount, 3)
        XCTAssertEqual(sut.lastAnswerCorrect, false)
    }

    func test_ttl_wrongAnswer_tracksIncorrectCount_inPendingReview() async {
        // A wrong answer should record the incorrect count in the pending review.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 51, subjectID: 501)
        let subject = makeKanji(id: 501, characters: "火", meaning: "Fire", reading: "か")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        guard let prompt = sut.prompt else { XCTFail("Expected prompt"); return }

        sut.userAnswer = "ice"
        await sut.submitCurrentAnswer()

        guard let pending = reviewRepository.pendingReviews[assignment.id] else {
            XCTFail("Pending review should be saved after wrong answer")
            return
        }
        XCTAssertEqual(
            pending.incorrectMeaningAnswers + pending.incorrectReadingAnswers, 1
        )
        if prompt.questionType == .meaning {
            XCTAssertEqual(pending.incorrectMeaningAnswers, 1)
            XCTAssertEqual(pending.incorrectReadingAnswers, 0)
        } else {
            XCTAssertEqual(pending.incorrectMeaningAnswers, 0)
            XCTAssertEqual(pending.incorrectReadingAnswers, 1)
        }
    }

    func test_ttl_withTTL1_wrongAnswerBothSidesReturnAfterOneMoreStep() async {
        // TTL=1: wrong answer enqueues both sides with readyAtStep=1.
        // After 1 more step (next()), both sides are drained from wake buckets into readyPool.
        // The session has no more unseen items, so both remaining prompts come from readyPool.
        let sut = makeSUT(reviewTTL: 1)
        let assignment = makeAssignment(id: 52, subjectID: 502)
        let subject = makeKanji(id: 502, characters: "山", meaning: "Mountain", reading: "さん")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)
        reviewRepository.mockReview = makeReview(id: 100, assignmentID: 52, subjectID: 502)

        await sut.load()
        XCTAssertEqual(sut.remainingCount, 2)

        // Answer the first prompt wrong — both sides go to active (readyAtStep=1).
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.remainingCount, 3)  // 2 active + 1 current
        await sut.next()

        // After 1 step, both sides are ready. remainingCount = 2 (active) + 1 (current).
        // The session must still be running since there are items left.
        XCTAssertEqual(sut.state, .ready,
                       "After TTL=1 step, re-queued items become ready; session continues")
        XCTAssertEqual(sut.remainingCount, 2,
                       "Both sides in active (1 being served + 1 waiting)")
    }

    func test_ttl_withTTL2_whenNoFillerWork_fastForwardsToDelayedRetry() async {
        // TTL=2: after a wrong answer, BOTH sides are delayed for 2 steps.
        // With no unseen filler work, the session must fast-forward instead of ending.
        let sut = makeSUT(reviewTTL: 2)
        let assignment = makeAssignment(id: 53, subjectID: 503)
        let subject = makeKanji(id: 503, characters: "木", meaning: "Tree", reading: "き")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        XCTAssertEqual(sut.state, .ready)

        sut.userAnswer = "definitely-wrong"
        await sut.submitCurrentAnswer()
        await sut.next()

        XCTAssertEqual(sut.state, .ready,
                       "A delayed retry must remain available when no filler reviews exist")
        XCTAssertNotNil(sut.prompt)
        XCTAssertEqual(sut.remainingCount, 2)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty,
                      "Review should not be submitted since neither side was completed")
    }

    func test_ttl_multipleWrongAnswers_accumulateIncorrectCounts() async {
        // Answering the same question wrong multiple times should accumulate the
        // incorrect count. Use a radical (meaning-only) so there is only one question
        // type — no randomness between queue choices.
        let sut = makeSUT(reviewTTL: 0)
        let assignment = makeAssignment(id: 54, subjectID: 504, type: .radical)
        let subject = makeRadical(id: 504, characters: "土", meaning: "Earth")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)
        reviewRepository.mockReview = makeReview(id: 101, assignmentID: 54, subjectID: 504)

        await sut.load()
        XCTAssertEqual(sut.remainingCount, 1)  // radical: meaning only

        // Wrong, wrong, then correct
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        await sut.next()

        sut.userAnswer = "also-wrong"
        await sut.submitCurrentAnswer()
        await sut.next()

        sut.userAnswer = "Earth"
        await sut.submitCurrentAnswer()
        await sut.next()

        XCTAssertEqual(sut.state, .complete)
        guard let call = reviewRepository.submitReviewCalls.first else {
            XCTFail("Review should be submitted after correct answer on radical")
            return
        }
        XCTAssertEqual(call.incorrectMeaningAnswers, 2,
                       "Both wrong attempts should be recorded in the final submit")
        XCTAssertEqual(call.incorrectReadingAnswers, 0)
    }

    // MARK: - Active Queue — Wrong Answer Persistence

    func test_wrongAnswer_persistsBothSides_inActiveQueue() async {
        // After a wrong answer on a kanji, BOTH sides (meaning + reading) are
        // stored in the active queue for the next session.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 55, subjectID: 505)
        let subject = makeKanji(id: 505, characters: "人", meaning: "Person", reading: "ひと")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        let firstType = sut.prompt?.questionType

        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()

        // Allow async persistence tasks to complete
        try? await Task.sleep(nanoseconds: 10_000_000)

        XCTAssertNotNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            "Meaning side should be persisted in active queue after wrong answer"
        )
        XCTAssertNotNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Reading"],
            "Reading side should be persisted in active queue after wrong answer"
        )
        _ = firstType  // suppress warning
    }

    func test_wrongAnswer_radical_persistsOnlyMeaningSide() async {
        // Radicals only have a meaning question. Wrong answer should persist only
        // the meaning side (no reading side to enqueue).
        let sut = makeSUT()
        let assignment = makeAssignment(id: 56, subjectID: 506, type: .radical)
        let subject = makeRadical(id: 506, characters: "口", meaning: "Mouth")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()

        try? await Task.sleep(nanoseconds: 10_000_000)

        XCTAssertNotNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            "Meaning side should be persisted after wrong answer on radical"
        )
        XCTAssertNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Reading"],
            "No reading side should be persisted for a radical"
        )
    }

    func test_correctAnswer_deletesActiveQueueEntry() async {
        // When a side is answered correctly, its active queue persistence entry
        // (if any, from a previous wrong answer) is deleted.
        //
        // Uses a radical (meaning-only) with TTL=0 so the pre-seeded active item
        // lands directly in readyPool and is served deterministically as the first prompt.
        let sut = makeSUT(reviewTTL: 0)
        let assignment = makeAssignment(id: 57, subjectID: 507, type: .radical)
        let subject = makeRadical(id: 507, characters: "月", meaning: "Moon")
        reviewRepository.activeQueueItems["\(assignment.id)-Meaning"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id, subjectID: subject.id,
            subjectType: "radical", questionType: "Meaning"
        )
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()

        // With TTL=0 the active item is immediately in readyPool; unseenQueue is
        // empty (meaning was removed when the active entry was loaded). First prompt = meaning.
        XCTAssertEqual(sut.state, .ready)
        XCTAssertEqual(sut.prompt?.questionType, .meaning)

        sut.userAnswer = "Moon"
        await sut.submitCurrentAnswer()
        try? await Task.sleep(nanoseconds: 10_000_000)

        XCTAssertNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            "Active queue entry for correctly-answered meaning should be deleted"
        )
    }

    func test_wrongAnswer_deduped_refreshesTTL() async {
        // Answering the same side wrong twice should not create duplicate entries;
        // the readyAtStep is refreshed (deduped in activeMap).
        // With TTL=0, a deduped wrong answer stays in readyPool, not doubled.
        let sut = makeSUT(reviewTTL: 0)
        let assignment = makeAssignment(id: 58, subjectID: 508, type: .radical)
        let subject = makeRadical(id: 508, characters: "日", meaning: "Sun")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)
        reviewRepository.mockReview = makeReview(id: 102, assignmentID: 58, subjectID: 508)

        await sut.load()
        XCTAssertEqual(sut.remainingCount, 1)

        // First wrong answer
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.remainingCount, 2)  // 1 active + 1 current
        await sut.next()

        XCTAssertEqual(sut.remainingCount, 1,
                       "After next(), de-queued item is now current; only 1 total (deduped)")
        XCTAssertEqual(sut.state, .ready)

        // Second wrong answer (same side again)
        sut.userAnswer = "wrong-again"
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.remainingCount, 2)  // still 1 active (deduped) + 1 current
        await sut.next()

        // Correct answer
        sut.userAnswer = "Sun"
        await sut.submitCurrentAnswer()
        await sut.next()

        XCTAssertEqual(sut.state, .complete)
        guard let call = reviewRepository.submitReviewCalls.first else {
            XCTFail("Review should be submitted"); return
        }
        XCTAssertEqual(call.incorrectMeaningAnswers, 2)
    }

    func test_wrongAnswer_removesOtherSideFromUnseen() async {
        // Wrong answer moves the OTHER side out of unseenQueue into active.
        // After wrong answer + next(), the session is deterministically from active only.
        let sut = makeSUT(reviewTTL: 0)
        let assignment = makeAssignment(id: 59, subjectID: 509)
        let subject = makeKanji(id: 509, characters: "年", meaning: "Year", reading: "ねん")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        // Both sides start in unseen; one is served as current item.
        XCTAssertEqual(sut.remainingCount, 2)

        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        await sut.next()

        // After wrong answer, other side should be in active (not unseen).
        // remainingCount = 2: 1 active (other side) + 1 current (both sides re-queued)
        // Actually both sides are in active (current was re-queued too). With TTL=0 they're
        // immediately in readyPool. One gets served as current, leaving 1 active + 1 current.
        XCTAssertEqual(sut.remainingCount, 2)
    }

    // MARK: - Active Queue — Undo

    func test_undo_afterWrongAnswer_removesActiveEntriesAndRestoresUnseen() async {
        // Undo after a wrong answer should:
        // 1. Remove both sides from the active map
        // 2. Restore the other side back to unseenQueue
        // 3. Restore stepCount to pre-answer value
        let sut = makeSUT()
        let assignment = makeAssignment(id: 60, subjectID: 510)
        let subject = makeKanji(id: 510, characters: "川", meaning: "River", reading: "かわ")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        let beforePrompt = sut.prompt
        let beforeRemaining = sut.remainingCount  // 2

        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        // After wrong: 3 items (both active + current held)
        XCTAssertEqual(sut.remainingCount, 3)

        await sut.undo()

        XCTAssertEqual(sut.prompt, beforePrompt)
        XCTAssertEqual(sut.remainingCount, beforeRemaining)
        XCTAssertFalse(sut.canUndo)
        XCTAssertEqual(sut.phase, .answering)
    }

    func test_undo_afterWrongAnswer_restoresPreexistingActiveEntry() async {
        // If a key existed in active before submit (TTL-refresh path), undo should
        // restore that prior entry instead of deleting it.
        let sut = makeSUT(reviewTTL: 0)
        let assignment = makeAssignment(id: 601, subjectID: 1601, type: .radical)
        let subject = makeRadical(id: 1601, characters: "木", meaning: "Tree")
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.activeQueueItems["\(assignment.id)-Meaning"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: "radical",
            questionType: "Meaning"
        )
        registerSubject(subject)

        await sut.load()
        XCTAssertEqual(sut.prompt?.questionType, .meaning)

        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"])

        await sut.undo()

        XCTAssertNotNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            "Undo must restore pre-existing active entry; it should not be deleted."
        )
        XCTAssertEqual(sut.prompt?.questionType, .meaning)
    }

    func test_undo_afterWrongAnswer_deletesPendingReviewRecord() async {
        // Undoing a wrong answer should delete the persisted incorrect-count record.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 61, subjectID: 511)
        let subject = makeKanji(id: 511, characters: "海", meaning: "Sea", reading: "うみ")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()

        XCTAssertNotNil(reviewRepository.pendingReviews[assignment.id],
                        "Wrong answer should persist incorrect count record")
        XCTAssertEqual(sut.pendingHalfCompletionCount, 0)

        await sut.undo()

        XCTAssertNil(reviewRepository.pendingReviews[assignment.id],
                     "Undo should delete the pending review record when no prior progress existed")
        XCTAssertEqual(sut.pendingHalfCompletionCount, 0)
    }

    func test_undo_afterCorrectRadical_whenRollbackFails_preservesUndoAndRetriesWithoutRelaunchSubmission() async {
        let assignment = makeAssignment(id: 611, subjectID: 5_111, type: .radical)
        let subject = makeRadical(id: 5_111, characters: "上", meaning: "Above")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        let sut = makeSUT()
        await sut.load()
        sut.userAnswer = "Above"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id]?.meaningCompleted, true)

        let answeredPrompt = sut.prompt
        reviewRepository.error = NSError(
            domain: "ReviewUndoPersistence",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Pending review rollback failed"]
        )
        await sut.undo()

        XCTAssertEqual(sut.phase, .feedback)
        XCTAssertTrue(sut.canUndo)
        XCTAssertEqual(sut.prompt, answeredPrompt)
        XCTAssertEqual(sut.attemptHistory.count, 1)
        XCTAssertNotNil(sut.submissionError)
        XCTAssertNotNil(
            reviewRepository.pendingReviews[assignment.id],
            "A failed rollback must not pretend the completed pending row was deleted."
        )
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)

        reviewRepository.error = nil
        await sut.next()
        XCTAssertEqual(
            reviewRepository.submitReviewCalls.count,
            0,
            "Next must not bypass a pending Undo rollback and submit the reverted answer."
        )

        await sut.retrySubmission()

        XCTAssertNil(
            reviewRepository.pendingReviews[assignment.id],
            "Undo must remove a Radical's completed pending row when no progress existed before the answer."
        )
        XCTAssertEqual(sut.phase, .answering)
        XCTAssertFalse(sut.canUndo)
        XCTAssertNil(sut.submissionError)

        let relaunchedSUT = makeSUT()
        await relaunchedSUT.load()

        XCTAssertEqual(
            reviewRepository.submitReviewCalls.count,
            0,
            "Relaunch after Undo must not auto-submit the reverted Radical review."
        )
        XCTAssertEqual(relaunchedSUT.state, .ready)
        XCTAssertEqual(relaunchedSUT.prompt?.subjectCharacters, subject.characters)
    }

    func test_undo_whenActiveDeleteFails_retriesWholeDurableRollbackBeforeFinalizing() async {
        let repository = FailOnceActiveUndoRepository(
            backing: reviewRepository,
            operation: .delete
        )
        let assignment = makeAssignment(id: 612, subjectID: 5_112, type: .radical)
        let subject = makeRadical(id: 5_112, characters: "下", meaning: "Below")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        let sut = makeSUT(reviewTTL: 0, repository: repository)
        await sut.load()
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"])

        repository.arm()
        await sut.undo()

        XCTAssertEqual(repository.targetAttemptCount, 1)
        XCTAssertTrue(sut.canUndo)
        XCTAssertEqual(sut.phase, .feedback)
        XCTAssertNotNil(sut.submissionError)
        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"])

        await sut.retrySubmission()

        XCTAssertEqual(repository.targetAttemptCount, 2)
        XCTAssertFalse(sut.canUndo)
        XCTAssertEqual(sut.phase, .answering)
        XCTAssertNil(sut.submissionError)
        XCTAssertNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"])
    }

    func test_undo_whenActiveUpsertFails_retriesWholeDurableRollbackAndRestoresPriorActiveEntry() async {
        let repository = FailOnceActiveUndoRepository(
            backing: reviewRepository,
            operation: .upsert
        )
        let assignment = makeAssignment(id: 613, subjectID: 5_113, type: .radical)
        let subject = makeRadical(id: 5_113, characters: "中", meaning: "Middle")
        reviewRepository.mockAssignments = [assignment]
        let priorActive = ActiveQueueItemSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: "radical",
            questionType: "Meaning"
        )
        reviewRepository.activeQueueItems["\(assignment.id)-Meaning"] = priorActive
        registerSubject(subject)

        let sut = makeSUT(reviewTTL: 0, repository: repository)
        await sut.load()
        sut.userAnswer = "Middle"
        await sut.submitCurrentAnswer()
        XCTAssertNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            "Correct submission should consume the served active entry before Undo."
        )

        repository.arm()
        await sut.undo()

        XCTAssertEqual(repository.targetAttemptCount, 1)
        XCTAssertTrue(sut.canUndo)
        XCTAssertEqual(sut.phase, .feedback)
        XCTAssertNotNil(sut.submissionError)
        XCTAssertNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            "The armed Undo failure must leave the consumed entry absent."
        )

        await sut.retrySubmission()

        XCTAssertEqual(repository.targetAttemptCount, 2)
        XCTAssertFalse(sut.canUndo)
        XCTAssertEqual(sut.phase, .answering)
        XCTAssertNil(sut.submissionError)
        XCTAssertEqual(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            priorActive,
            "Retry must reconstruct the exact active entry that existed before the answer."
        )

        let relaunchedSUT = makeSUT(reviewTTL: 0, repository: repository)
        await relaunchedSUT.load()
        XCTAssertEqual(relaunchedSUT.state, .ready)
        XCTAssertEqual(relaunchedSUT.prompt?.questionType, .meaning)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)
    }

    func test_undo_afterCompletingReading_restoresExactPriorHalfCompletionAndRelaunchDoesNotSubmit() async {
        let assignment = makeAssignment(id: 614, subjectID: 5_114)
        let subject = makeKanji(
            id: 5_114,
            characters: "半",
            meaning: "Half",
            reading: "はん"
        )
        let priorPending = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: "kanji",
            hasReadings: true,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 2,
            incorrectReadingAnswers: 1,
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = priorPending
        registerSubject(subject)

        let sut = makeSUT()
        await sut.load()
        XCTAssertEqual(sut.prompt?.questionType, .reading)

        sut.userAnswer = "はん"
        await sut.submitCurrentAnswer()
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id]?.readingCompleted, true)

        await sut.undo()

        guard let restoredPending = reviewRepository.pendingReviews[assignment.id] else {
            XCTFail("Undo should restore the prior half-completion")
            return
        }
        XCTAssertEqual(restoredPending.meaningCompleted, priorPending.meaningCompleted)
        XCTAssertEqual(restoredPending.readingCompleted, priorPending.readingCompleted)
        XCTAssertEqual(restoredPending.incorrectMeaningAnswers, priorPending.incorrectMeaningAnswers)
        XCTAssertEqual(restoredPending.incorrectReadingAnswers, priorPending.incorrectReadingAnswers)
        XCTAssertEqual(restoredPending.hasReadings, priorPending.hasReadings)

        let relaunchedSUT = makeSUT()
        await relaunchedSUT.load()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)
        XCTAssertEqual(relaunchedSUT.state, .ready)
        XCTAssertEqual(relaunchedSUT.prompt?.questionType, .reading)
        XCTAssertEqual(
            reviewRepository.pendingReviews[assignment.id]?.incorrectMeaningAnswers,
            priorPending.incorrectMeaningAnswers
        )
        XCTAssertEqual(
            reviewRepository.pendingReviews[assignment.id]?.incorrectReadingAnswers,
            priorPending.incorrectReadingAnswers
        )
    }

    func test_undo_afterCorrectAnswer_restoresPromptAndRemainingCount() async {
        // After undoing a correct answer, the prompt and remaining count should
        // both be identical to what they were before the answer.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 62, subjectID: 512)
        let subject = makeKanji(id: 512, characters: "雨", meaning: "Rain", reading: "あめ")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        let beforePrompt = sut.prompt
        let beforeRemaining = sut.remainingCount

        guard let prompt = sut.prompt else { XCTFail(); return }
        sut.userAnswer = prompt.questionType == .meaning ? "Rain" : "あめ"
        await sut.submitCurrentAnswer()

        await sut.undo()

        XCTAssertEqual(sut.prompt, beforePrompt)
        XCTAssertEqual(sut.remainingCount, beforeRemaining)
        XCTAssertFalse(sut.canUndo)
        XCTAssertEqual(sut.phase, .answering)
    }

    func test_undo_afterCorrectAnswer_restoresPreexistingActiveEntry() async {
        // If the served prompt came from persisted active queue and was consumed on
        // correct submit, undo should restore that persisted entry.
        let sut = makeSUT(reviewTTL: 0)
        let assignment = makeAssignment(id: 602, subjectID: 1602, type: .radical)
        let subject = makeRadical(id: 1602, characters: "口", meaning: "Mouth")
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.activeQueueItems["\(assignment.id)-Meaning"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: "radical",
            questionType: "Meaning"
        )
        registerSubject(subject)

        await sut.load()
        XCTAssertEqual(sut.prompt?.questionType, .meaning)

        sut.userAnswer = "Mouth"
        await sut.submitCurrentAnswer()
        XCTAssertNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            "Correct submit should consume the served active entry."
        )

        await sut.undo()

        XCTAssertNotNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            "Undo should restore the consumed active entry for the served prompt."
        )
        XCTAssertEqual(sut.prompt?.questionType, .meaning)
    }

    func test_undo_afterWrongAnswer_thenReAnswerWrong_persistsBothSides() async {
        // After undoing a wrong answer and re-answering wrong, both sides
        // should again be in the active queue (dedup logic applied).
        let sut = makeSUT()
        let assignment = makeAssignment(id: 63, subjectID: 513)
        let subject = makeKanji(id: 513, characters: "花", meaning: "Flower", reading: "はな")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        let originalPrompt = sut.prompt

        // Wrong answer → both sides to active
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()

        try? await Task.sleep(nanoseconds: 10_000_000)
        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"])
        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Reading"])

        // Undo → both sides removed from active
        await sut.undo()

        try? await Task.sleep(nanoseconds: 10_000_000)
        XCTAssertNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"])
        XCTAssertNil(reviewRepository.activeQueueItems["\(assignment.id)-Reading"])
        XCTAssertEqual(sut.prompt, originalPrompt)

        // Re-answer wrong → both sides re-added
        sut.userAnswer = "wrong-again"
        await sut.submitCurrentAnswer()

        try? await Task.sleep(nanoseconds: 10_000_000)
        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
                        "Meaning should be re-added after second wrong answer")
        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Reading"],
                        "Reading should be re-added after second wrong answer")
    }

    // MARK: - Wrap Up

    func test_wrapUp_whenEnabled_capsAtTenWithoutReloadingOrReplacingQueue() async {
        let sut = makeSUT()
        let assignments = (1...12).map { makeAssignment(id: $0, subjectID: 1_000 + $0, type: .radical) }
        reviewRepository.mockAssignments = assignments
        for assignment in assignments {
            registerSubject(makeRadical(
                id: assignment.subjectID,
                characters: "R\(assignment.id)",
                meaning: "Radical \(assignment.id)"
            ))
        }

        await sut.load()
        let originalPrompt = sut.prompt

        await sut.setWrapUpEnabled(true)

        XCTAssertTrue(sut.isWrapUpEnabled)
        XCTAssertEqual(sut.wrapUpRemainingCount, 10)
        XCTAssertEqual(sut.remainingCount, 12)
        XCTAssertEqual(sut.prompt, originalPrompt)
        XCTAssertEqual(reviewRepository.startReviewSessionCallCount, 1)
    }

    func test_wrapUp_whenAnswerIsWrong_preservesNormalRetryQueue() async {
        let sut = makeSUT(reviewTTL: 0)
        let assignment = makeAssignment(id: 20, subjectID: 1_020)
        let subject = makeKanji(id: 1_020, characters: "石", meaning: "Stone", reading: "いし")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        await sut.setWrapUpEnabled(true)
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()

        XCTAssertTrue(sut.isWrapUpEnabled)
        XCTAssertEqual(sut.wrapUpRemainingCount, 1)
        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"])
        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Reading"])
    }

    func test_wrapUp_cancelAndCompletedReviews_updateCountdownWithoutLosingProgress() async {
        let frozenTimestamp = Date(timeIntervalSince1970: 1_800_000_300)
        let sut = makeSUT(now: { frozenTimestamp })
        let first = makeAssignment(id: 30, subjectID: 1_030, type: .radical)
        let second = makeAssignment(id: 31, subjectID: 1_031, type: .radical)
        let assignments = [first, second]
        reviewRepository.mockAssignments = [first, second]
        registerSubject(makeRadical(id: first.subjectID, characters: "一", meaning: "One"))
        registerSubject(makeRadical(id: second.subjectID, characters: "二", meaning: "Two"))

        await sut.load()
        await sut.setWrapUpEnabled(true)
        let promptBeforeCancel = sut.prompt
        await sut.setWrapUpEnabled(false)

        XCTAssertFalse(sut.isWrapUpEnabled)
        XCTAssertEqual(sut.wrapUpRemainingCount, 0)
        XCTAssertEqual(sut.prompt, promptBeforeCancel)
        XCTAssertEqual(sut.remainingCount, 2)

        await sut.setWrapUpEnabled(true)
        sut.userAnswer = sut.prompt?.subjectMeaning ?? ""
        await sut.submitCurrentAnswer()
        guard let firstCompletedSubjectID = sut.currentSubject?.id,
              let firstCompletedAssignment = assignments.first(where: {
                  $0.subjectID == firstCompletedSubjectID
              }) else {
            XCTFail("The completed prompt must match an assignment in the frozen queue")
            return
        }
        reviewRepository.mockReview = makeReview(
            id: 99,
            assignmentID: firstCompletedAssignment.id,
            subjectID: firstCompletedSubjectID,
            createdAt: frozenTimestamp
        )
        await sut.next()

        XCTAssertTrue(sut.isWrapUpEnabled)
        XCTAssertEqual(sut.wrapUpRemainingCount, 1)
        XCTAssertNil(sut.navigateToTab)

        sut.userAnswer = sut.prompt?.subjectMeaning ?? ""
        await sut.submitCurrentAnswer()
        guard let secondCompletedSubjectID = sut.currentSubject?.id,
              let secondCompletedAssignment = assignments.first(where: {
                  $0.subjectID == secondCompletedSubjectID
              }) else {
            XCTFail("The completed prompt must match an assignment in the frozen queue")
            return
        }
        reviewRepository.mockReview = makeReview(
            id: 100,
            assignmentID: secondCompletedAssignment.id,
            subjectID: secondCompletedSubjectID,
            createdAt: frozenTimestamp
        )
        await sut.next()

        XCTAssertFalse(sut.isWrapUpEnabled)
        XCTAssertEqual(sut.wrapUpRemainingCount, 0)
        XCTAssertEqual(sut.navigateToTab, .dashboard)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 2)
    }

    // MARK: - Legacy Fast-Forward Mode

    func test_fastForward_wrongAnswer_doesNotRequeueItem() async {
        // In fast-forward mode a wrong answer permanently discards the item —
        // it must NOT be appended back to the active queue.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 64, subjectID: 514)
        let subject = makeKanji(id: 514, characters: "石", meaning: "Stone", reading: "いし")
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.activeQueueItems["\(assignment.id)-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id, subjectID: subject.id,
            subjectType: "kanji", questionType: "Reading"
        )
        registerSubject(subject)

        await sut.setTimerModeEnabled(true)
        XCTAssertEqual(sut.state, .ready)
        XCTAssertEqual(sut.remainingCount, 1)

        // Wrong answer in fast-forward must NOT increase remaining count and the
        // served active entry should be deleted from persistence.
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.remainingCount, 1,
                       "Fast-forward wrong answer must not re-queue; remaining stays at 1 (current held)")
        XCTAssertNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Reading"],
            "Served active item should be removed from persistence in fast-forward regardless of correctness."
        )
    }

    func test_fastForward_wrongAnswer_undoRestoresServedActiveEntry() async {
        // Fast-forward consumes the served active entry on submit; undo should
        // restore that consumed persistence entry.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 651, subjectID: 5151, type: .radical)
        let subject = makeRadical(id: 5151, characters: "火", meaning: "Fire")
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.activeQueueItems["\(assignment.id)-Meaning"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: "radical",
            questionType: "Meaning"
        )
        registerSubject(subject)

        await sut.setTimerModeEnabled(true)
        XCTAssertEqual(sut.prompt?.questionType, .meaning)

        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()
        XCTAssertNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"])

        await sut.undo()

        XCTAssertNotNil(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            "Undo should restore consumed active persistence for fast-forward prompts."
        )
        XCTAssertEqual(sut.prompt?.questionType, .meaning)
    }

    func test_fastForward_correctAnswer_deletesActiveQueueEntry() async {
        // In fast-forward mode, answering correctly should delete the active queue
        // persistence entry and not add any new entries.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 65, subjectID: 515)
        let subject = makeKanji(id: 515, characters: "金", meaning: "Gold", reading: "きん")
        reviewRepository.mockAssignments = [assignment]
        // Meaning was already done; only reading active entry is pending
        reviewRepository.activeQueueItems["\(assignment.id)-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id, subjectID: subject.id,
            subjectType: "kanji", questionType: "Reading"
        )
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id, subjectID: subject.id, subjectType: "kanji",
            hasReadings: true, meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: Date()
        )
        registerSubject(subject)
        reviewRepository.mockReview = makeReview(id: 103, assignmentID: 65, subjectID: 515)

        await sut.setTimerModeEnabled(true)
        XCTAssertEqual(sut.prompt?.questionType, .reading)

        // Answer reading correctly
        sut.userAnswer = "きん"
        await sut.submitCurrentAnswer()

        try? await Task.sleep(nanoseconds: 10_000_000)

        XCTAssertNil(reviewRepository.activeQueueItems["\(assignment.id)-Reading"],
                     "Answered active entry should be deleted from persistence")
        XCTAssertNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
                     "No new active entry should be added in fast-forward mode")
    }

    func test_fastForward_servesActiveItems_ignoringReadyAtStep() async {
        // Fast-forward ignores TTL delays — active items are served immediately
        // even though they would normally require TTL steps before becoming ready.
        let sut = makeSUT(reviewTTL: 5)  // high TTL that would block normal mode
        let assignment = makeAssignment(id: 66, subjectID: 516)
        let subject = makeKanji(id: 516, characters: "銀", meaning: "Silver", reading: "ぎん")
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.activeQueueItems["\(assignment.id)-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id, subjectID: subject.id,
            subjectType: "kanji", questionType: "Reading"
        )
        registerSubject(subject)

        await sut.setTimerModeEnabled(true)

        // Despite high TTL, fast-forward should immediately serve the active item
        XCTAssertEqual(sut.state, .ready)
        XCTAssertEqual(sut.prompt?.questionType, .reading,
                       "Fast-forward serves active item immediately regardless of TTL")
    }

    func test_fastForward_halfCompletion_correctAnswer_submitsReviewAndNavigatesToDashboard() async {
        // End-to-end: ff mode with one half-completion (meaning done, reading pending).
        // Answering the reading correctly must submit the full review and navigate to dashboard.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 800, subjectID: 8001)
        let subject = makeKanji(id: 8001, characters: "月", meaning: "Moon", reading: "つき")
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id, subjectID: subject.id, subjectType: "kanji",
            hasReadings: true, meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: Date()
        )
        registerSubject(subject)
        reviewRepository.mockReview = makeReview(id: 200, assignmentID: assignment.id, subjectID: subject.id)

        await sut.setTimerModeEnabled(true)

        XCTAssertEqual(sut.state, .ready, "ff mode must be ready when a half-completion exists")
        XCTAssertEqual(sut.prompt?.questionType, .reading, "Only the uncompleted reading side should be served")
        XCTAssertEqual(sut.pendingHalfCompletionCount, 1)

        sut.userAnswer = "つき"
        await sut.submitCurrentAnswer()

        XCTAssertTrue(sut.lastAnswerCorrect == true)
        // After correct answer the pending review is upserted as both-done (isHalfComplete = false)
        XCTAssertEqual(sut.pendingHalfCompletionCount, 0,
                       "Half-completion count must drop to 0 once both sides are marked done")

        await sut.next()

        XCTAssertEqual(sut.navigateToTab, .dashboard,
                       "Completing the last half-completion in ff mode must navigate to dashboard")
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1,
                       "Review must be submitted via next()")
        XCTAssertEqual(reviewRepository.submitReviewCalls.first?.incorrectMeaningAnswers, 0)
        XCTAssertEqual(reviewRepository.submitReviewCalls.first?.incorrectReadingAnswers, 0)
        XCTAssertNil(reviewRepository.pendingReviews[assignment.id],
                     "Pending review must be deleted after successful submission")
    }

    func test_fastForward_halfCompletion_correctAnswer_preservesPriorIncorrectCounts() async {
        // When a half-completion's meaning side had prior wrong answers, those incorrect
        // counts must be preserved and submitted along with the newly-completed reading.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 805, subjectID: 8006)
        let subject = makeKanji(id: 8006, characters: "木", meaning: "Tree", reading: "き")
        reviewRepository.mockAssignments = [assignment]
        // Meaning was answered wrong 3 times before getting it right; reading still pending
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id, subjectID: subject.id, subjectType: "kanji",
            hasReadings: true, meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 3, incorrectReadingAnswers: 0, updatedAt: Date()
        )
        registerSubject(subject)
        reviewRepository.mockReview = makeReview(id: 205, assignmentID: assignment.id, subjectID: subject.id)

        await sut.setTimerModeEnabled(true)
        XCTAssertEqual(sut.prompt?.questionType, .reading)

        sut.userAnswer = "き"
        await sut.submitCurrentAnswer()
        await sut.next()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)
        XCTAssertEqual(reviewRepository.submitReviewCalls.first?.incorrectMeaningAnswers, 3,
                       "Prior incorrect meaning count from pendingReview must be preserved on submit")
        XCTAssertEqual(reviewRepository.submitReviewCalls.first?.incorrectReadingAnswers, 0)
    }

    func test_fastForward_halfCompletion_wrongAnswer_discardsItemAndEndsSession() async {
        // Wrong answer in ff mode discards the item. Session ends as .complete (not .dashboard)
        // because the item was not finished. The pending review persists for the next normal session.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 801, subjectID: 8002)
        let subject = makeKanji(id: 8002, characters: "日", meaning: "Sun", reading: "ひ")
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id, subjectID: subject.id, subjectType: "kanji",
            hasReadings: true, meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: Date()
        )
        registerSubject(subject)

        await sut.setTimerModeEnabled(true)
        XCTAssertEqual(sut.state, .ready)
        XCTAssertEqual(sut.prompt?.questionType, .reading)

        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()

        XCTAssertFalse(sut.lastAnswerCorrect == true)

        await sut.next()

        // Item was discarded; ff session has no more items. State is .complete, not .dashboard,
        // because the review was not submitted (half-completion still unfinished).
        XCTAssertEqual(sut.state, .complete,
                       "Session must end as complete when all ff items are exhausted by wrong answers")
        XCTAssertNil(sut.navigateToTab,
                     "Must not navigate to dashboard — the review was not completed")
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0,
                       "Incomplete review must not be submitted")
        XCTAssertNotNil(reviewRepository.pendingReviews[assignment.id],
                        "Pending review must persist so the item can be re-attempted in normal mode")
    }

    func test_fastForward_mixedActiveQueueAndHalfCompletion_bothServed() async {
        // ff mode must serve both active-queue items (wrong-answer re-queues) and half-completion
        // items (one side already done). Both should appear in the ff queue simultaneously.
        let sut = makeSUT()
        let a1 = makeAssignment(id: 802, subjectID: 8003)
        let s1 = makeKanji(id: 8003, characters: "火", meaning: "Fire", reading: "ひ")
        let a2 = makeAssignment(id: 803, subjectID: 8004)
        let s2 = makeKanji(id: 8004, characters: "水", meaning: "Water", reading: "みず")
        reviewRepository.mockAssignments = [a1, a2]
        // a1: wrong-answer re-queued into active queue
        reviewRepository.activeQueueItems["\(a1.id)-Meaning"] = ActiveQueueItemSnapshot(
            assignmentID: a1.id, subjectID: s1.id, subjectType: "kanji", questionType: "Meaning"
        )
        // a2: half-completion — reading done, meaning still pending
        reviewRepository.pendingReviews[a2.id] = PendingReviewSnapshot(
            assignmentID: a2.id, subjectID: s2.id, subjectType: "kanji",
            hasReadings: true, meaningCompleted: false, readingCompleted: true,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: Date()
        )
        registerSubject(s1)
        registerSubject(s2)

        await sut.setTimerModeEnabled(true)

        XCTAssertEqual(sut.state, .ready)
        XCTAssertEqual(sut.remainingCount, 2,
                       "Both the active-queue item (a1) and the half-completion (a2) must be queued")
        XCTAssertEqual(sut.pendingHalfCompletionCount, 1,
                       "Only a2 is a half-completion; a1 is an active-queue item without a pendingReview")
    }

    func test_fastForward_onlyServesActiveAndHalfCompletions_notUnseenQueue() async {
        // Fast-forward mode serves active queue items and half-completion items,
        // but NOT items that are purely unseen (no active entry, no pending progress).
        let sut = makeSUT()
        let a1 = makeAssignment(id: 67, subjectID: 517)
        let s1 = makeKanji(id: 517, characters: "鉄", meaning: "Iron", reading: "てつ")
        let a2 = makeAssignment(id: 68, subjectID: 518)
        let s2 = makeKanji(id: 518, characters: "銅", meaning: "Copper", reading: "どう")
        reviewRepository.mockAssignments = [a1, a2]
        // Only a1 has an active item; a2 has no active entry and no pending progress
        reviewRepository.activeQueueItems["\(a1.id)-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: a1.id, subjectID: s1.id, subjectType: "kanji", questionType: "Reading"
        )
        registerSubject(s1)
        registerSubject(s2)

        await sut.setTimerModeEnabled(true)

        // Only 1 item should be in the queue (a1's reading active entry)
        // a2 has no active entry and no half-completion so it should not appear
        XCTAssertEqual(sut.remainingCount, 1,
                       "Fast-forward must not pull purely unseen items into the queue")
    }

    func test_fastForward_servesHalfCompletions_whenNoActiveQueueItems() async {
        // Regression: pressing fast-forward with 0 active queue entries but N
        // half-completed reviews (one side done, other pending) must NOT show empty.
        // Each half-completion contributes exactly one remaining question.
        let sut = makeSUT()
        let a1 = makeAssignment(id: 700, subjectID: 7001)
        let s1 = makeKanji(id: 7001, characters: "山", meaning: "Mountain", reading: "やま")
        let a2 = makeAssignment(id: 701, subjectID: 7002)
        let s2 = makeKanji(id: 7002, characters: "川", meaning: "River", reading: "かわ")
        reviewRepository.mockAssignments = [a1, a2]
        // a1: meaning done, reading still pending — half-completion, no active queue entry
        reviewRepository.pendingReviews[a1.id] = PendingReviewSnapshot(
            assignmentID: a1.id, subjectID: s1.id, subjectType: "kanji",
            hasReadings: true, meaningCompleted: true, readingCompleted: false,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: Date()
        )
        // a2: reading done, meaning still pending — half-completion, no active queue entry
        reviewRepository.pendingReviews[a2.id] = PendingReviewSnapshot(
            assignmentID: a2.id, subjectID: s2.id, subjectType: "kanji",
            hasReadings: true, meaningCompleted: false, readingCompleted: true,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: Date()
        )
        registerSubject(s1)
        registerSubject(s2)

        await sut.setTimerModeEnabled(true)

        XCTAssertEqual(sut.state, .ready,
                       "Fast-forward must be ready when half-completions exist")
        // 2 half-completions: 1 current + 1 in queue
        XCTAssertEqual(sut.remainingCount, 2,
                       "Each half-completion contributes one remaining question")
        // The served prompt must be the uncompleted side
        if let prompt = sut.prompt {
            if prompt.questionType == .reading {
                XCTAssertEqual(prompt.subjectCharacters, s1.characters,
                               "Reading prompt must be for a1 (meaning was already done)")
            } else {
                XCTAssertEqual(prompt.questionType, .meaning,
                               "Meaning prompt must be for a2 (reading was already done)")
            }
        } else {
            XCTFail("Expected a prompt after fast-forward with half-completions")
        }
    }

    // MARK: - Active Queue — Loading from Persistence

    func test_load_persistedActive_addedToActiveQueue_withTTLDelay() async {
        // An active item from a previous session (in persistence) should be loaded
        // into the active map with a TTL delay (readyAtStep = reviewTTL = 1).
        // With TTL=1, the active item has readyAtStep=1 > stepCount=0 at load time,
        // meaning the first item served always comes from the unseen queue.
        let sut = makeSUT(reviewTTL: 1)
        let assignment = makeAssignment(id: 69, subjectID: 519)
        let subject = makeKanji(id: 519, characters: "東", meaning: "East", reading: "ひがし")
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.activeQueueItems["\(assignment.id)-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id, subjectID: subject.id,
            subjectType: "kanji", questionType: "Reading"
        )
        registerSubject(subject)

        await sut.load()

        XCTAssertEqual(sut.state, .ready)
        // The meaning item (in unseen) + the reading active (in wake bucket) = 2 total
        XCTAssertEqual(sut.remainingCount, 2)
        // Because of TTL=1 delay, the first item must come from the unseen queue (meaning)
        XCTAssertEqual(sut.prompt?.questionType, .meaning,
                       "Persisted active item has TTL delay; unseen item served first")
    }

    func test_load_persistedActive_removedFromUnseenIfPresent() async {
        // When an active item from persistence matches a side that is still in
        // unseenQueue, it should be moved to activeMap (not duplicated).
        // Total remaining count stays the same.
        let sut = makeSUT(reviewTTL: 0)
        let assignment = makeAssignment(id: 70, subjectID: 520)
        let subject = makeKanji(id: 520, characters: "西", meaning: "West", reading: "にし")
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.activeQueueItems["\(assignment.id)-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id, subjectID: subject.id,
            subjectType: "kanji", questionType: "Reading"
        )
        registerSubject(subject)

        await sut.load()

        // 2 questions total (meaning unseen + reading moved to active) = 2
        XCTAssertEqual(sut.remainingCount, 2,
                       "Active item moved from unseen to active must not duplicate the item")
    }

    func test_load_persistedActive_skippedIfAssignmentNotInSession() async {
        // An active item for an assignment that no longer appears in the session
        // (e.g. already burned) should be silently ignored.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 71, subjectID: 521)
        let subject = makeKanji(id: 521, characters: "南", meaning: "South", reading: "みなみ")
        reviewRepository.mockAssignments = [assignment]
        // Active entry for a DIFFERENT assignment (9999) that is not in the session
        reviewRepository.activeQueueItems["9999-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: 9999, subjectID: 9999, subjectType: "kanji", questionType: "Reading"
        )
        registerSubject(subject)

        await sut.load()

        XCTAssertEqual(sut.state, .ready)
        XCTAssertEqual(sut.remainingCount, 2,
                       "Stale active entry for unknown assignment should be ignored at load")
    }

    func test_load_persistedActive_skippedIfSideAlreadyCompleted() async {
        // An active persistence entry for a side that is already marked as completed
        // in the pending review should not be re-served.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 72, subjectID: 522)
        let subject = makeKanji(id: 522, characters: "北", meaning: "North", reading: "きた")
        reviewRepository.mockAssignments = [assignment]
        // Reading active is persisted but reading is already done
        reviewRepository.activeQueueItems["\(assignment.id)-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id, subjectID: subject.id,
            subjectType: "kanji", questionType: "Reading"
        )
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id, subjectID: subject.id, subjectType: "kanji",
            hasReadings: true, meaningCompleted: false, readingCompleted: true,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: Date()
        )
        registerSubject(subject)

        await sut.load()

        // Only meaning (not done) should remain
        XCTAssertEqual(sut.remainingCount, 1)
        XCTAssertEqual(sut.prompt?.questionType, .meaning,
                       "Completed active side must not be re-served")
    }

    // MARK: - Session Load — Error Handling

    func test_load_whenRepositoryThrows_setsFailedState() async {
        let sut = makeSUT()
        reviewRepository.error = NSError(domain: "TestError", code: -1,
                                          userInfo: [NSLocalizedDescriptionKey: "Network error"])

        await sut.load()

        if case .failed = sut.state {
            // Expected
        } else {
            XCTFail("Expected .failed state but got \(sut.state)")
        }
    }

    // MARK: - Session Load — Completed Review Safety

    func test_load_legacyCompletedPendingReview_remainsNonPostableWithoutAuthority() async {
        // A pre-journal completed Review cannot reveal whether an old response
        // was lost, so neither launch nor an ordinary Next action may POST it.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 73, subjectID: 523)
        let subject = makeKanji(id: 523, characters: "左", meaning: "Left", reading: "ひだり")
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id, subjectID: subject.id, subjectType: "kanji",
            hasReadings: true, meaningCompleted: true, readingCompleted: true,
            incorrectMeaningAnswers: 2, incorrectReadingAnswers: 1, updatedAt: Date()
        )
        registerSubject(subject)
        reviewRepository.mockReview = makeReview(id: 104, assignmentID: assignment.id, subjectID: subject.id)

        await sut.load()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0,
                       "Launch must never submit a completed Review")
        guard case .reconciliationRequired = sut.state else {
            XCTFail("A legacy completed row must remain non-POSTable")
            return
        }
        XCTAssertNotNil(reviewRepository.pendingReviews[assignment.id])

        await sut.next()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)
        XCTAssertNotNil(reviewRepository.pendingReviews[assignment.id])
    }

    // MARK: - Remaining Count Consistency

    func test_remainingCount_decreasesAfterCorrectAnswerAndNext() async {
        // Each call to next() after a correct answer (no re-queue) should reduce
        // remainingCount by exactly 1.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 74, subjectID: 524)
        let subject = makeKanji(id: 524, characters: "上", meaning: "Above", reading: "うえ")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)
        reviewRepository.mockReview = makeReview(id: 105, assignmentID: 74, subjectID: 524)

        await sut.load()
        XCTAssertEqual(sut.remainingCount, 2)

        guard let firstPrompt = sut.prompt else { XCTFail(); return }
        sut.userAnswer = firstPrompt.questionType == .meaning ? "Above" : "うえ"
        await sut.submitCurrentAnswer()
        await sut.next()

        XCTAssertEqual(sut.remainingCount, 1)

        guard let secondPrompt = sut.prompt else { XCTFail(); return }
        sut.userAnswer = secondPrompt.questionType == .meaning ? "Above" : "うえ"
        await sut.submitCurrentAnswer()
        await sut.next()

        XCTAssertEqual(sut.remainingCount, 0)
        XCTAssertEqual(sut.state, .complete)
    }

    func test_remainingCount_correctAfterWrongAnswerThenRequeue() async {
        // After a wrong answer (both sides re-queued) the remaining count must
        // reflect that no item was lost:
        //   0 unseen + 2 active + 1 current = 3
        let sut = makeSUT()
        let assignment = makeAssignment(id: 75, subjectID: 525)
        let subject = makeKanji(id: 525, characters: "下", meaning: "Below", reading: "した")
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)
        reviewRepository.mockReview = makeReview(id: 106, assignmentID: 75, subjectID: 525)

        await sut.load()
        XCTAssertEqual(sut.remainingCount, 2)

        // Wrong answer → both sides re-queued, other side removed from unseen
        sut.userAnswer = "up"
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.remainingCount, 3)  // 2 active + 1 current

        // After next(), one active item is served → 1 active + 1 current
        await sut.next()
        XCTAssertEqual(sut.remainingCount, 2)
    }

    // MARK: - Vocabulary (with readings)

    func test_vocabulary_wrongAnswer_enqueueBothSides() async {
        // Vocabulary items have readings; wrong answer should enqueue both sides.
        let sut = makeSUT()
        let assignment = makeAssignment(id: 76, subjectID: 526, type: .vocabulary)
        let subject = SubjectSnapshot(
            id: 526, object: "vocabulary", characters: "大人",
            slug: "adult", level: 5,
            meanings: [MeaningSnapshot(meaning: "Adult", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "おとな", primary: true, acceptedAnswer: true, type: "kunyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        registerSubject(subject)

        await sut.load()
        sut.userAnswer = "wrong"
        await sut.submitCurrentAnswer()

        try? await Task.sleep(nanoseconds: 10_000_000)

        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
                        "Meaning side should be in active queue after wrong answer on vocabulary")
        XCTAssertNotNil(reviewRepository.activeQueueItems["\(assignment.id)-Reading"],
                        "Reading side should be in active queue after wrong answer on vocabulary")
    }
}

private final class FailOnceActiveUndoRepository: ReviewSessionRepositoryProtocol, @unchecked Sendable {
    enum Operation: Equatable {
        case delete
        case upsert
    }

    private let backing: MockReviewSessionRepository
    private let operation: Operation
    private var isArmed = false
    private var hasFailed = false
    private(set) var targetAttemptCount = 0

    init(backing: MockReviewSessionRepository, operation: Operation) {
        self.backing = backing
        self.operation = operation
    }

    func arm() {
        isArmed = true
        hasFailed = false
        targetAttemptCount = 0
    }

    func startReviewSession() async throws -> [AssignmentSnapshot] {
        try await backing.startReviewSession()
    }

    func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int
    ) async throws -> Review {
        try await backing.submitReview(
            assignmentId: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers
        )
    }

    func fetchPendingReviews() async throws -> [PendingReviewSnapshot] {
        try await backing.fetchPendingReviews()
    }

    func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws {
        try await backing.upsertPendingReview(pending)
    }

    func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot]
    ) async throws {
        try await backing.persistReviewAnswer(
            pendingReview: pendingReview,
            activeQueueUpserts: activeQueueUpserts,
            activeQueueDeletes: activeQueueDeletes
        )
    }

    func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        sessionSnapshot: ReviewSessionSnapshot?
    ) async throws {
        try await backing.persistReviewAnswer(
            pendingReview: pendingReview,
            activeQueueUpserts: activeQueueUpserts,
            activeQueueDeletes: activeQueueDeletes,
            sessionSnapshot: sessionSnapshot
        )
    }

    func deletePendingReview(assignmentId: Int) async throws {
        try await backing.deletePendingReview(assignmentId: assignmentId)
    }

    func countHalfCompletions() async throws -> Int {
        try await backing.countHalfCompletions()
    }

    func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws {
        try await backing.prunePendingReviews(validAssignmentIDs: validAssignmentIDs)
    }

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        try await backing.fetchStudyMaterial(subjectID: subjectID)
    }

    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] {
        try await backing.fetchActiveQueueItems()
    }

    func upsertActiveQueueItem(_ item: ActiveQueueItemSnapshot) async throws {
        try failOnceIfArmed(for: .upsert)
        try await backing.upsertActiveQueueItem(item)
    }

    func deleteActiveQueueItem(assignmentID: Int, questionType: String) async throws {
        try failOnceIfArmed(for: .delete)
        try await backing.deleteActiveQueueItem(
            assignmentID: assignmentID,
            questionType: questionType
        )
    }

    func clearActiveQueue() async throws {
        try await backing.clearActiveQueue()
    }

    func pruneActiveQueue(validAssignmentIDs: Set<Int>) async throws {
        try await backing.pruneActiveQueue(validAssignmentIDs: validAssignmentIDs)
    }

    private func failOnceIfArmed(for candidate: Operation) throws {
        guard isArmed, candidate == operation else { return }
        targetAttemptCount += 1
        guard !hasFailed else { return }
        hasFailed = true
        throw NSError(
            domain: "FailOnceActiveUndoRepository",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Active queue rollback failed once"]
        )
    }
}

import XCTest
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
final class ReviewSessionViewModelTests: XCTestCase {
    private var reviewRepository: MockReviewSessionRepository!
    private var subjectRepository: MockSubjectDetailRepository!
    private var subjectRelationsRepository: MockSubjectRelationsRepository!
    private var studyMaterialRepository: MockStudyMaterialRepository!
    private var sut: ReviewSessionViewModel!

    override func setUp() {
        super.setUp()
        reviewRepository = MockReviewSessionRepository()
        subjectRepository = MockSubjectDetailRepository()
        subjectRelationsRepository = MockSubjectRelationsRepository()
        studyMaterialRepository = MockStudyMaterialRepository()
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0
        )
    }

    override func tearDown() {
        sut = nil
        reviewRepository = nil
        subjectRepository = nil
        subjectRelationsRepository = nil
        studyMaterialRepository = nil
        super.tearDown()
    }

    func test_answerSubmissionWaitsForStudyMaterialEditorSave() async throws {
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_200, completionTime: Date()
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        await sut.load()
        XCTAssertEqual(sut.state, .ready)
        XCTAssertEqual(sut.phase, .answering)

        let started = expectation(description: "study material save began")
        let gate = AsyncStream<Void>.makeStream()
        let save = Task {
            await sut.performStudyMaterialEditorSave {
                started.fulfill()
                for await _ in gate.stream { break }
                return true
            }
        }
        await fulfillment(of: [started], timeout: 5)

        sut.userAnswer = "A draft answer"
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.phase, .answering)
        XCTAssertEqual(sut.userAnswer, "A draft answer")
        gate.continuation.finish()
        let saved = await save.value
        XCTAssertTrue(saved)
        XCTAssertFalse(sut.isStudyMaterialEditorSaving)
    }

    func test_load_whenNoAssignments_setsEmptyState() async {
        reviewRepository.mockAssignments = []

        await sut.load()

        XCTAssertEqual(sut.state, .empty)
        XCTAssertNil(sut.prompt)
    }

    func test_load_whenActiveQueuePruneFails_surfacesFailureWithoutPresentingFreshQueue() async {
        let (assignment, _) = makeRecoveryAssignmentAndSubject(
            id: 41_201,
            completionTime: Date()
        )
        let repository = FailingActiveQueueRecoveryRepository(
            assignments: [assignment],
            failurePoint: .prune
        )
        sut = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )

        await sut.load()

        XCTAssertEqual(sut.state, .failed("Saved Review queue is unavailable."))
        XCTAssertNil(sut.prompt)
        XCTAssertEqual(repository.fetchActiveQueueAttemptCount, 0)
    }

    func test_load_whenActiveQueueFetchFails_surfacesFailureWithoutPresentingUnseenPrompt() async {
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_202,
            completionTime: Date()
        )
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        let repository = FailingActiveQueueRecoveryRepository(
            assignments: [assignment],
            failurePoint: .fetch
        )
        sut = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )

        await sut.load()

        XCTAssertEqual(sut.state, .failed("Saved Review queue is unavailable."))
        XCTAssertNil(sut.prompt)
        XCTAssertEqual(repository.fetchActiveQueueAttemptCount, 1)
    }

    func test_load_whenHalfCompletionCountFails_surfacesFailureInsteadOfAssumingZero() async {
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_203,
            completionTime: Date()
        )
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        let repository = FailingActiveQueueRecoveryRepository(
            assignments: [assignment],
            failurePoint: .halfCompletionCount
        )
        sut = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )

        await sut.load()

        XCTAssertEqual(sut.state, .failed("Saved Review queue is unavailable."))
        XCTAssertNil(sut.prompt)
        XCTAssertEqual(sut.pendingHalfCompletionCount, 0)
    }

    func test_load_appliesPersistedReviewOrderingAndSRSIndicatorPreference() async {
        let settingsRepository = MockStudySettingsRepository(
            settings: StudySettingsSnapshot(
                autoplayAudio: false,
                lessonBatchSize: 5,
                maximumDailyLessons: 15,
                interleaveAdvancedLessons: true,
                reviewSRSUpdateIndicator: false,
                reviewPresentationOrder: .lowerLevelsFirst,
                undoButtonEnabled: true,
                lastSyncDate: nil
            )
        )
        let lowerLevel = AssignmentSnapshot(
            id: 101,
            subjectID: 901,
            subjectType: .radical,
            srsStage: 8,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let higherLevel = AssignmentSnapshot(
            id: 102,
            subjectID: 902,
            subjectType: .radical,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        reviewRepository.mockAssignments = [higherLevel, lowerLevel]
        subjectRelationsRepository.subjectsByID = [
            901: SubjectSnapshot(
                id: 901,
                object: "radical",
                characters: "一",
                slug: "one",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "One", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            902: SubjectSnapshot(
                id: 902,
                object: "radical",
                characters: "二",
                slug: "two",
                level: 5,
                meanings: [MeaningSnapshot(meaning: "Two", primary: true, acceptedAnswer: true)],
                readings: []
            )
        ]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            settingsRepository: settingsRepository,
            reviewTTL: 0
        )

        await sut.load()

        XCTAssertEqual(sut.currentSubject?.id, 901)
        XCTAssertFalse(sut.shouldDisplaySRSIndicator)
        XCTAssertEqual(sut.reviewPresentationOrder, .lowerLevelsFirst)
    }

    func test_retryLoad_whenRateLimited_blocksUntilServerWindowExpires() async {
        var now = Date(timeIntervalSince1970: 1_000)
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { now }
        )
        reviewRepository.startReviewSessionError = NetworkError.rateLimited(retryAfter: 3)

        await sut.load()
        reviewRepository.startReviewSessionError = nil

        XCTAssertEqual(sut.state, .failed("Rate limited. Try again in 3 seconds."))
        XCTAssertEqual(sut.retrySecondsRemaining(at: now), 3)
        XCTAssertEqual(
            sut.retryStatusMessage(fallback: "Rate limited. Try again in 3 seconds.", at: now),
            "Rate limited. Retry available in 3 seconds."
        )
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 1)

        await sut.retryLoad()

        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 1)
        XCTAssertEqual(sut.state, .failed("Rate limited. Try again in 3 seconds."))

        now.addTimeInterval(3)
        XCTAssertEqual(
            sut.retryStatusMessage(fallback: "Rate limited. Try again in 3 seconds.", at: now),
            "Rate limit window cleared. Retry now."
        )
        reviewRepository.mockAssignments = []

        await sut.retryLoad()

        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 2)
        XCTAssertEqual(sut.state, .empty)
        XCTAssertEqual(sut.retrySecondsRemaining(at: now), 0)
    }

    func test_load_whenRateLimited_relaunchRestoresDeadlineBeforeQueueAccess() async throws {
        var now = Date(timeIntervalSince1970: 1_000)
        func makeViewModel() -> ReviewSessionViewModel {
            ReviewSessionViewModel(
                reviewSessionRepository: reviewRepository,
                subjectDetailRepository: subjectRepository,
                subjectRelationsRepository: subjectRelationsRepository,
                studyMaterialRepository: studyMaterialRepository,
                reviewTTL: 0,
                now: { now }
            )
        }
        sut = makeViewModel()
        // Local journal reads must succeed before the queue request receives its 429.
        reviewRepository.startReviewSessionError = NetworkError.rateLimited(retryAfter: 3)

        await sut.load()
        reviewRepository.startReviewSessionError = nil

        let marker = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        XCTAssertEqual(marker.retryAvailableAt, Date(timeIntervalSince1970: 1_003))
        XCTAssertNil(marker.currentItem)
        XCTAssertTrue(marker.sessionItems.isEmpty)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 1)
        XCTAssertEqual(reviewRepository.startReviewSessionCallCount, 0)

        let relaunched = makeViewModel()
        await relaunched.load()

        XCTAssertEqual(relaunched.state, .failed("Rate limited. Try again in 3 seconds."))
        XCTAssertEqual(relaunched.retrySecondsRemaining(at: now), 3)
        XCTAssertNil(relaunched.reviewSessionSetup)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 1)

        now.addTimeInterval(2)
        XCTAssertFalse(relaunched.canRetryLoad(at: now))
        await relaunched.retryLoad()

        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 1)
        XCTAssertEqual(reviewRepository.startReviewSessionCallCount, 0)
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, marker)

        now.addTimeInterval(1)
        XCTAssertTrue(relaunched.canRetryLoad(at: now))
        reviewRepository.mockAssignments = []
        await relaunched.retryLoad()

        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 2)
        XCTAssertEqual(reviewRepository.startReviewSessionCallCount, 1)
        XCTAssertEqual(relaunched.state, .empty)
        XCTAssertNil(reviewRepository.reviewSessionSnapshot)

        // A cold launch at the same deadline can also find newly due subjects.
        reviewRepository.reviewSessionSnapshot = marker
        for id in [41_202, 41_203] {
            let (assignment, subject) = makeRecoveryAssignmentAndSubject(id: id, completionTime: now)
            reviewRepository.mockAssignments.append(assignment)
            subjectRelationsRepository.subjectsByID[subject.id] = subject
        }
        let withDueReviews = makeViewModel()
        await withDueReviews.load()
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 3)
        XCTAssertEqual(reviewRepository.startReviewSessionCallCount, 2)
        XCTAssertEqual(withDueReviews.state, .ready)
        let fresh = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        XCTAssertNil(fresh.retryAvailableAt)
        XCTAssertEqual(Set(fresh.sessionItems.map(\.assignmentID)), [41_202, 41_203])
        let setup = try XCTUnwrap(withDueReviews.reviewSessionSetup)
        XCTAssertEqual(setup.available, 2)
        XCTAssertEqual(withDueReviews.remainingQuestionCount, 2)

        let resized = await withDueReviews.applySessionSize(1, to: setup)
        XCTAssertTrue(resized)
        XCTAssertEqual(withDueReviews.remainingQuestionCount, 1)
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot?.sessionSize?.selected, 1)
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot?.sessionSize?.available, 2)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 3)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
    }

    func test_load_whenRateLimited_preservesPriorQueueUntilRelaunchBoundary() async {
        var now = Date(timeIntervalSince1970: 2_000)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_205,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        func makeViewModel() -> ReviewSessionViewModel {
            ReviewSessionViewModel(
                reviewSessionRepository: reviewRepository,
                subjectDetailRepository: subjectRepository,
                subjectRelationsRepository: subjectRelationsRepository,
                studyMaterialRepository: studyMaterialRepository,
                reviewTTL: 0,
                now: { now }
            )
        }
        sut = makeViewModel()
        await sut.load()
        sut.userAnswer = "partially typed"
        await sut.persistVisibleSession()
        let promptBeforeRateLimit = sut.prompt

        reviewRepository.startReviewSessionError = NetworkError.rateLimited(retryAfter: 3)
        await sut.load()
        reviewRepository.startReviewSessionError = nil
        await sut.persistVisibleSessionFromView()

        XCTAssertEqual(reviewRepository.reviewSessionSnapshot?.state, "ready")
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot?.userAnswer, "partially typed")
        XCTAssertEqual(
            reviewRepository.reviewSessionSnapshot?.retryAvailableAt,
            Date(timeIntervalSince1970: 2_003)
        )
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 2)

        let relaunched = makeViewModel()
        await relaunched.load()

        XCTAssertEqual(relaunched.state, .failed("Rate limited. Try again in 3 seconds."))
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 2)

        now.addTimeInterval(3)
        await relaunched.retryLoad()

        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 3)
        XCTAssertEqual(relaunched.state, .ready)
        XCTAssertEqual(relaunched.prompt, promptBeforeRateLimit)
        XCTAssertEqual(relaunched.userAnswer, "partially typed")
    }

    func test_load_whenCancelled_doesNotPublishRetryOrEraseDurableSession() async {
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_204,
            completionTime: Date(timeIntervalSince1970: 1_000)
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()

        let durableSession = reviewRepository.reviewSessionSnapshot
        XCTAssertNotNil(durableSession)

        reviewRepository.startReviewSessionError = CancellationError()
        let cancelled = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0
        )

        await cancelled.load()

        XCTAssertEqual(cancelled.state, .idle)
        XCTAssertNil(cancelled.prompt)
        XCTAssertNil(cancelled.retryAvailableAt)
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, durableSession)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 2)
        XCTAssertEqual(reviewRepository.startReviewSessionCallCount, 1)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
    }

    func test_load_whenCallerTaskIsCancelled_propagatesCancellationWithoutFailureUI() async {
        let repository = CancellableQueueLoadRepository()
        sut = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0
        )
        let loadTask = Task { @MainActor in
            await sut.load()
        }
        await repository.waitUntilQueueLoadStarts()

        loadTask.cancel()
        await repository.releaseQueueLoad()
        await loadTask.value

        let didObserveCancellation = await repository.didObserveCancellation()
        let queueAttemptCount = await repository.startReviewSessionAttemptCount()
        let submissionAttemptCount = await repository.reviewSubmissionAttemptCount()
        XCTAssertTrue(didObserveCancellation)
        XCTAssertEqual(sut.state, .idle)
        XCTAssertNil(sut.prompt)
        XCTAssertEqual(queueAttemptCount, 1)
        XCTAssertEqual(submissionAttemptCount, 0)
    }

    func test_load_whenPendingSubmissionRateLimitRelaunches_blocksAllRequestsUntilDeadline() async {
        var now = Date(timeIntervalSince1970: 3_000)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_206,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.submitReviewError = NetworkError.rateLimited(retryAfter: 3)
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        func makeViewModel() -> ReviewSessionViewModel {
            ReviewSessionViewModel(
                reviewSessionRepository: reviewRepository,
                subjectDetailRepository: subjectRepository,
                subjectRelationsRepository: subjectRelationsRepository,
                studyMaterialRepository: studyMaterialRepository,
                reviewTTL: 0,
                now: { now }
            )
        }
        sut = makeViewModel()
        await sut.load()
        await sut.setWrapUpEnabled(true)
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        let promptBeforeCooldown = sut.prompt
        let attemptBeforeCooldown = sut.attemptHistory.first
        let remainingCountBeforeCooldown = sut.remainingCount
        await sut.next()

        let queueAttemptsBeforeRelaunch = reviewRepository.startReviewSessionAttemptCount
        let submissionAttemptsBeforeRelaunch = reviewRepository.submitReviewCalls.count
        let subjectBatchCallsBeforeRelaunch = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCallsBeforeRelaunch = subjectRepository.fetchSubjectDetailCalls
        let frozenPending = reviewRepository.pendingReviews[assignment.id]
        let frozenMutation = reviewRepository.reviewMutations[assignment.id]
        XCTAssertNotNil(reviewRepository.reviewSessionSnapshot?.pendingCommitAssignmentID)
        XCTAssertEqual(
            reviewRepository.reviewSessionSnapshot?.retryAvailableAt,
            Date(timeIntervalSince1970: 3_003)
        )

        let relaunched = makeViewModel()
        await relaunched.load()

        XCTAssertEqual(
            reviewRepository.startReviewSessionAttemptCount,
            queueAttemptsBeforeRelaunch
        )
        XCTAssertEqual(
            reviewRepository.submitReviewCalls.count,
            submissionAttemptsBeforeRelaunch
        )
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCallsBeforeRelaunch)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCallsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], frozenPending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], frozenMutation)
        guard case .pendingSubmission = relaunched.state else {
            XCTFail("A retryable Review must restore its specific recovery card")
            return
        }
        XCTAssertEqual(relaunched.pendingSubmissionActionTitle, "Retry Submission")
        XCTAssertEqual(relaunched.retryAvailableAt, Date(timeIntervalSince1970: 3_003))
        XCTAssertEqual(relaunched.retrySecondsRemaining(at: now), 3)
        XCTAssertEqual(relaunched.prompt, promptBeforeCooldown)
        XCTAssertEqual(
            relaunched.cooldownAnswerContext,
            ReviewSessionViewModel.CooldownAnswerContext(
                userAnswer: "Speech",
                wasCorrect: true,
                feedbackHint: nil,
                queuedPromptCount: remainingCountBeforeCooldown,
                isWrapUpEnabled: true,
                wrapUpRemainingCount: 1
            )
        )
        XCTAssertEqual(relaunched.cooldownLastAnswers.count, 1)
        let cooldownAnswer = relaunched.cooldownLastAnswers.first
        XCTAssertEqual(cooldownAnswer?.id, attemptBeforeCooldown?.id)
        XCTAssertEqual(cooldownAnswer?.assignmentID, attemptBeforeCooldown?.assignmentID)
        XCTAssertEqual(cooldownAnswer?.subjectID, attemptBeforeCooldown?.subject.id)
        XCTAssertEqual(cooldownAnswer?.characters, attemptBeforeCooldown?.characters)
        XCTAssertEqual(cooldownAnswer?.subjectMeaning, attemptBeforeCooldown?.subjectMeaning)
        XCTAssertEqual(cooldownAnswer?.questionType, attemptBeforeCooldown?.questionType)
        XCTAssertEqual(cooldownAnswer?.userAnswer, attemptBeforeCooldown?.userAnswer)
        XCTAssertEqual(cooldownAnswer?.wasCorrect, attemptBeforeCooldown?.wasCorrect)
        XCTAssertEqual(cooldownAnswer?.timestamp, attemptBeforeCooldown?.timestamp)
        XCTAssertEqual(cooldownAnswer?.startingSRSStage, attemptBeforeCooldown?.startingSRSStage)
        XCTAssertEqual(cooldownAnswer?.endingSRSStage, attemptBeforeCooldown?.endingSRSStage)
        XCTAssertEqual(
            reviewRepository.reviewSessionSnapshot?.pendingCommitAssignmentID,
            assignment.id
        )

        await relaunched.retrySubmission()

        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], frozenPending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], frozenMutation)
    }

    func test_load_whenAmbiguousSubmissionHasFutureCooldown_restoresCheckOnlyCardWithoutRequests() async throws {
        let now = Date(timeIntervalSince1970: 3_100)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_208,
            completionTime: now
        )
        let pending = makeCompletedPending(
            assignment: assignment,
            subject: subject,
            completedAt: now
        )
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
            incorrectReadingAnswers: pending.incorrectReadingAnswers,
            createdAt: pending.updatedAt
        )
        let ambiguous = ReviewMutationSnapshot(
            payload: payload,
            phase: .reconciliationRequired,
            statusMessage: "The Review response was lost.",
            updatedAt: now
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = pending
        reviewRepository.reviewMutations[assignment.id] = ambiguous
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        sut = makeRecoveryViewModel(at: now)
        await sut.load()

        guard case .reconciliationRequired = sut.state else {
            XCTFail("The seeded ambiguous Review must load before the cooldown is added")
            return
        }
        reviewRepository.startReviewSessionError = NetworkError.rateLimited(retryAfter: 7)
        await sut.load()
        reviewRepository.startReviewSessionError = nil

        let frozenSession = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        let retryDeadline = try XCTUnwrap(frozenSession.retryAvailableAt)
        XCTAssertEqual(retryDeadline, Date(timeIntervalSince1970: 3_107))
        XCTAssertEqual(frozenSession.pendingCommitAssignmentID, assignment.id)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 2)
        XCTAssertEqual(reviewRepository.startReviewSessionCallCount, 1)
        // A journal-only launch must save enough subject identity for local recovery.
        XCTAssertNoThrow(try frozenSession.validatePendingRecoveryIdentity(
            assignmentID: assignment.id, subjectID: subject.id, subjectType: assignment.subjectType.rawValue
        ))
        let queueAttemptsBeforeRelaunch = reviewRepository.startReviewSessionAttemptCount
        let submissionAttemptsBeforeRelaunch = reviewRepository.submitReviewCalls.count
        let subjectBatchCallsBeforeRelaunch = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCallsBeforeRelaunch = subjectRepository.fetchSubjectDetailCalls
        let unknown = ambiguous.transitioning(
            to: .reconciliationRequired,
            statusMessage: "Still unknown.",
            updatedAt: now
        )
        reviewRepository.mutationReconciliationResults = [.unknown(unknown)]

        let relaunched = makeRecoveryViewModel(at: now)
        await relaunched.load()

        XCTAssertEqual(relaunched.state, .reconciliationRequired("The Review response was lost."))
        XCTAssertFalse(relaunched.presentationEffectsAllowed)
        XCTAssertEqual(relaunched.pendingSubmissionActionTitle, "Check Status")
        XCTAssertEqual(relaunched.retryAvailableAt, retryDeadline)
        XCTAssertFalse(relaunched.canRetryLoad(at: now))
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttemptsBeforeRelaunch)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCallsBeforeRelaunch)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCallsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], pending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], ambiguous)
        XCTAssertNil(relaunched.prompt)
        XCTAssertTrue(relaunched.cooldownLastAnswers.isEmpty)

        await relaunched.retrySubmission()
        await relaunched.retryLoad()

        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, frozenSession)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 0)

        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.mutationReconciliationResults, [.unknown(unknown)])
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], pending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], ambiguous)
    }

    func test_retrySubmission_whenAcceptedMutationRelaunchesDuringFutureCooldown_finishesLocallyWithoutRequests() async throws {
        let now = Date(timeIntervalSince1970: 3_025)
        let retryDeadline = now.addingTimeInterval(30)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_212,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        sut = makeRecoveryViewModel(at: now)

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()

        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let payload = ReviewMutationPayload(
            assignmentID: pending.assignmentID,
            subjectID: pending.subjectID,
            subjectType: pending.subjectType,
            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
            incorrectReadingAnswers: pending.incorrectReadingAnswers,
            createdAt: pending.updatedAt
        )
        let accepted = ReviewMutationSnapshot(
            payload: payload,
            phase: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: makeReview(
                    assignmentID: assignment.id,
                    subjectID: subject.id,
                    createdAt: now,
                    incorrectMeaningAnswers: pending.incorrectMeaningAnswers
                ),
                updatedAssignment: nil
            ),
            statusMessage: "WaniKani accepted this review. Finish saving it on this device.",
            updatedAt: now
        )
        reviewRepository.reviewMutations[assignment.id] = accepted
        let savedSession = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        reviewRepository.reviewSessionSnapshot = replacingCooldownDisplay(
            in: savedSession,
            retryAvailableAt: retryDeadline,
            pendingCommitAssignmentID: assignment.id
        )
        let queueAttemptsBeforeRelaunch = reviewRepository.startReviewSessionAttemptCount
        let submissionAttemptsBeforeRelaunch = reviewRepository.submitReviewCalls.count
        let subjectBatchCallsBeforeRelaunch = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCallsBeforeRelaunch = subjectRepository.fetchSubjectDetailCalls

        let relaunched = makeRecoveryViewModel(at: now)
        await relaunched.load()

        XCTAssertEqual(relaunched.pendingSubmissionActionTitle, "Finish on Device")
        XCTAssertEqual(relaunched.retryAvailableAt, retryDeadline)
        await relaunched.retrySubmission()

        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttemptsBeforeRelaunch)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCallsBeforeRelaunch)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCallsBeforeRelaunch)
        XCTAssertNil(reviewRepository.pendingReviews[assignment.id])
        XCTAssertNil(reviewRepository.reviewMutations[assignment.id])
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 1)
        XCTAssertEqual(relaunched.state, .complete)
        // Local finalization can finish during a server cooldown without lifting it.
        XCTAssertEqual(relaunched.retryAvailableAt, retryDeadline)
        let completed = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        XCTAssertEqual(completed.retryAvailableAt, retryDeadline)
        XCTAssertNil(completed.pendingCommitAssignmentID)
        await relaunched.retryLoad()
        let beforeExpiry = makeRecoveryViewModel(at: retryDeadline.addingTimeInterval(-1))
        await beforeExpiry.load()
        await beforeExpiry.retryLoad()
        XCTAssertEqual(beforeExpiry.retryAvailableAt, retryDeadline)
        XCTAssertFalse(beforeExpiry.presentationEffectsAllowed)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 1)
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, completed)
    }

    func test_load_whenAcceptedMutationRelaunchesDuringFutureCooldown_restoresFullMultiSubjectSessionLocally() async throws {
        let now = Date(timeIntervalSince1970: 3_026)
        let retryDeadline = now.addingTimeInterval(30)
        let (firstAssignment, firstSubject) = makeRecoveryAssignmentAndSubject(
            id: 41_220,
            completionTime: now
        )
        let (secondAssignment, secondSubject) = makeRecoveryAssignmentAndSubject(
            id: 41_221,
            completionTime: now
        )
        reviewRepository.mockAssignments = [firstAssignment, secondAssignment]
        subjectRepository.subjectsByID = [
            firstSubject.id: firstSubject,
            secondSubject.id: secondSubject
        ]
        subjectRelationsRepository.subjectsByID = subjectRepository.subjectsByID
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            now: { now }
        )

        await sut.load()
        XCTAssertEqual(sut.currentSubject?.id, firstSubject.id)
        await sut.setWrapUpEnabled(true)
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()

        let pending = try XCTUnwrap(reviewRepository.pendingReviews[firstAssignment.id])
        let accepted = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: pending.assignmentID,
                subjectID: pending.subjectID,
                subjectType: pending.subjectType,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers,
                createdAt: pending.updatedAt
            ),
            phase: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: makeReview(
                    assignmentID: firstAssignment.id,
                    subjectID: firstSubject.id,
                    createdAt: pending.updatedAt,
                    incorrectMeaningAnswers: pending.incorrectMeaningAnswers
                ),
                updatedAssignment: nil
            ),
            statusMessage: "WaniKani accepted this review. Finish saving it on this device.",
            updatedAt: now
        )
        reviewRepository.reviewMutations[firstAssignment.id] = accepted
        let savedSession = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        XCTAssertEqual(savedSession.version, ReviewSessionSnapshot.currentVersion)
        XCTAssertEqual(
            Set(try XCTUnwrap(savedSession.localResourceBundle).subjects.map(\.id)),
            Set([firstSubject.id, secondSubject.id])
        )
        reviewRepository.reviewSessionSnapshot = replacingCooldownDisplay(
            in: savedSession,
            retryAvailableAt: retryDeadline,
            pendingCommitAssignmentID: firstAssignment.id
        )

        reviewRepository.mockAssignments = []
        subjectRepository.subjectsByID = [:]
        subjectRelationsRepository.subjectsByID = [:]
        let queueAttempts = reviewRepository.startReviewSessionAttemptCount
        let submissionAttempts = reviewRepository.submitReviewCalls.count
        let subjectBatchCalls = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCalls = subjectRepository.fetchSubjectDetailCalls
        let studyMaterialSyncCalls = studyMaterialRepository.syncCallCount
        let studyMaterialFetches = studyMaterialRepository.fetchedSubjectIDs

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            now: { now }
        )
        await relaunched.load()

        XCTAssertEqual(relaunched.currentSubject, firstSubject)
        XCTAssertEqual(relaunched.phase, .feedback)
        XCTAssertEqual(relaunched.userAnswer, "Speech")
        XCTAssertEqual(relaunched.attemptHistory.map(\.subject.id), [firstSubject.id])
        XCTAssertEqual(relaunched.remainingCount, 2)
        XCTAssertTrue(relaunched.isWrapUpEnabled)
        XCTAssertEqual(relaunched.wrapUpRemainingCount, 2)
        XCTAssertEqual(relaunched.pendingSubmissionActionTitle, "Finish on Device")
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttempts)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttempts)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCalls)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCalls)
        XCTAssertEqual(studyMaterialRepository.syncCallCount, studyMaterialSyncCalls)
        XCTAssertEqual(studyMaterialRepository.fetchedSubjectIDs, studyMaterialFetches)
        XCTAssertFalse(relaunched.presentationEffectsAllowed)

        await relaunched.retrySubmission()

        XCTAssertEqual(relaunched.state, .ready)
        XCTAssertEqual(relaunched.currentSubject, secondSubject)
        XCTAssertEqual(relaunched.prompt?.subjectMeaning, "Speech")
        XCTAssertEqual(relaunched.remainingCount, 1)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttempts)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttempts)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCalls)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCalls)
        XCTAssertEqual(studyMaterialRepository.syncCallCount, studyMaterialSyncCalls)
        XCTAssertEqual(studyMaterialRepository.fetchedSubjectIDs, studyMaterialFetches)
        let advancedSnapshot = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        XCTAssertEqual(
            Set(try advancedSnapshot.validatedLocalSubjects().keys),
            Set([firstSubject.id, secondSubject.id])
        )
    }

    func test_load_whenFutureCooldownBundleIsPartial_keepsSafeProjectionWithoutExternalReads() async throws {
        let now = Date(timeIntervalSince1970: 3_027)
        let retryDeadline = now.addingTimeInterval(30)
        let (firstAssignment, firstSubject) = makeRecoveryAssignmentAndSubject(
            id: 41_222,
            completionTime: now
        )
        let (secondAssignment, secondSubject) = makeRecoveryAssignmentAndSubject(
            id: 41_223,
            completionTime: now
        )
        reviewRepository.mockAssignments = [firstAssignment, secondAssignment]
        subjectRepository.subjectsByID = [
            firstSubject.id: firstSubject,
            secondSubject.id: secondSubject
        ]
        subjectRelationsRepository.subjectsByID = subjectRepository.subjectsByID
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            now: { now }
        )

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        let pending = try XCTUnwrap(reviewRepository.pendingReviews[firstAssignment.id])
        reviewRepository.reviewMutations[firstAssignment.id] = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: pending.assignmentID,
                subjectID: pending.subjectID,
                subjectType: pending.subjectType,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers,
                createdAt: pending.updatedAt
            ),
            phase: .retryable,
            statusMessage: "Retry after the cooldown.",
            retryAvailableAt: retryDeadline,
            updatedAt: now
        )
        let saved = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        let partialBundle = ReviewSessionLocalResourceBundle(subjects: [firstSubject])
        let corrupted = replacingCooldownDisplay(
            in: saved,
            retryAvailableAt: retryDeadline,
            pendingCommitAssignmentID: firstAssignment.id,
            localResourceBundle: partialBundle
        )
        reviewRepository.reviewSessionSnapshot = corrupted
        reviewRepository.mockAssignments = []
        subjectRepository.subjectsByID = [:]
        subjectRelationsRepository.subjectsByID = [:]
        let queueAttempts = reviewRepository.startReviewSessionAttemptCount
        let submissionAttempts = reviewRepository.submitReviewCalls.count
        let subjectBatchCalls = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCalls = subjectRepository.fetchSubjectDetailCalls

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { now }
        )
        await relaunched.load()

        guard case .pendingSubmission = relaunched.state else {
            XCTFail("A rejected full bundle must retain the safe mutation card")
            return
        }
        XCTAssertNil(relaunched.currentSubject)
        XCTAssertEqual(relaunched.cooldownLastAnswers.count, 1)
        XCTAssertTrue(
            relaunched.sessionPersistenceNotice?.contains("local subject bundle") == true
        )
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, corrupted)
        XCTAssertEqual(reviewRepository.pendingReviews[firstAssignment.id], pending)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttempts)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttempts)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCalls)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCalls)
    }

    func test_historyDetails_whenCooldownPolicyIsClosed_callsNoRepositoryEnrichmentAudioOrWriteSpy() async throws {
        let enrichment = ReviewPresentationEnrichmentSpy()
        let audio = ReviewPresentationAudioSpy()
        let effects = ReviewPresentationEffects(
            audioService: audio,
            enrichmentProvider: enrichment,
            isAllowed: { false }
        )
        let detailsPolicy = ReviewSubjectDetailsEffectPolicy(
            presentationEffects: effects
        )
        let (_, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_224,
            completionTime: Date(timeIntervalSince1970: 3_028)
        )
        let detailsViewModel = SubjectDetailsViewModel(
            subject: subject,
            reviewViewModel: sut
        )

        let didLoad = await detailsPolicy.load {
            await detailsViewModel.load()
        }
        let didWrite = await detailsPolicy.write {
            await detailsViewModel.saveStudyMaterial(
                meaningNote: "must not write",
                readingNote: nil,
                meaningSynonyms: []
            )
        }
        _ = await detailsPolicy.enrich(subject: subject)
        effects.autoplayIfAllowed(
            url: URL(string: "https://audio.example.test/review.mp3"),
            enabled: true
        )
        detailsPolicy.toggleAudio(
            url: try XCTUnwrap(URL(string: "https://audio.example.test/manual-review.mp3"))
        )

        XCTAssertFalse(didLoad)
        XCTAssertFalse(didWrite)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, [])
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, [])
        XCTAssertEqual(studyMaterialRepository.syncCallCount, 0)
        XCTAssertEqual(studyMaterialRepository.fetchedSubjectIDs, [])
        XCTAssertEqual(studyMaterialRepository.upsertedSubjectIDs, [])
        XCTAssertEqual(enrichment.subjectIDs, [])
        XCTAssertEqual(audio.playedURLs, [])
    }

    func test_subjectDetailsPolicy_whenPermissionClosesDuringFirstFetch_stopsLaterRepositoryAndWriteEffects() async throws {
        let now = Date(timeIntervalSince1970: 3_028.5)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_229,
            completionTime: now
        )
        let refreshedSubject = SubjectSnapshot(
            id: subject.id,
            object: "radical",
            characters: "改",
            slug: "changed-during-load",
            level: subject.level,
            meanings: [
                MeaningSnapshot(
                    meaning: "Changed During Load",
                    primary: true,
                    acceptedAnswer: true
                )
            ],
            readings: []
        )
        let controlledSubjectRepository = ControlledReviewSubjectDetailRepository()
        reviewRepository.mockAssignments = [assignment]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        let reviewViewModel = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: controlledSubjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            now: { now }
        )
        await reviewViewModel.load()
        XCTAssertEqual(reviewViewModel.state, .ready)

        var isAllowed = true
        let effects = ReviewPresentationEffects(
            audioService: ReviewPresentationAudioSpy(),
            enrichmentProvider: ReviewPresentationEnrichmentSpy(),
            isAllowed: { isAllowed }
        )
        let detailsPolicy = ReviewSubjectDetailsEffectPolicy(
            presentationEffects: effects
        )
        let detailsViewModel = SubjectDetailsViewModel(
            subject: subject,
            reviewViewModel: reviewViewModel
        )
        let relationCalls = subjectRelationsRepository.fetchSubjectDetailsCalls
        let studySyncCalls = studyMaterialRepository.syncCallCount
        let studyFetches = studyMaterialRepository.fetchedSubjectIDs
        let studyWrites = studyMaterialRepository.upsertedSubjectIDs

        let loadTask = Task { @MainActor in
            await detailsPolicy.load {
                await detailsViewModel.load(isAllowed: { isAllowed })
            }
        }
        await controlledSubjectRepository.waitUntilFetchStarts()
        isAllowed = false
        await controlledSubjectRepository.complete(with: refreshedSubject)
        let didLoad = await loadTask.value
        let didWrite = await detailsPolicy.write {
            await detailsViewModel.saveStudyMaterial(
                meaningNote: "must remain local",
                readingNote: nil,
                meaningSynonyms: [],
                isAllowed: { isAllowed }
            )
        }

        let fetchedSubjectIDs = await controlledSubjectRepository.fetchedSubjectIDs()
        XCTAssertFalse(didLoad)
        XCTAssertFalse(didWrite)
        XCTAssertEqual(detailsViewModel.subject, subject)
        XCTAssertEqual(fetchedSubjectIDs, [subject.id])
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, relationCalls)
        XCTAssertEqual(studyMaterialRepository.syncCallCount, studySyncCalls)
        XCTAssertEqual(studyMaterialRepository.fetchedSubjectIDs, studyFetches)
        XCTAssertEqual(studyMaterialRepository.upsertedSubjectIDs, studyWrites)
    }

    func test_load_whenKnownVersionOneCooldownIsLive_preservesReadOnlyProjectionWithoutExternalWork() async throws {
        let now = Date(timeIntervalSince1970: 3_029)
        let retryDeadline = now.addingTimeInterval(30)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_225,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()

        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let accepted = makeAcceptedRecoveryMutation(
            pending: pending,
            assignment: assignment,
            subject: subject,
            now: now
        )
        reviewRepository.reviewMutations[assignment.id] = accepted
        let legacy = replacingCooldownDisplay(
            in: try XCTUnwrap(reviewRepository.reviewSessionSnapshot),
            version: 1,
            retryAvailableAt: retryDeadline,
            pendingCommitAssignmentID: assignment.id,
            preservesLocalResourceBundle: false
        )
        reviewRepository.reviewSessionSnapshot = legacy
        reviewRepository.mockAssignments = []
        subjectRepository.subjectsByID = [:]
        subjectRelationsRepository.subjectsByID = [:]
        let frozenPending = reviewRepository.pendingReviews
        let frozenMutations = reviewRepository.reviewMutations
        let queueAttempts = reviewRepository.startReviewSessionAttemptCount
        let finalizationAttempts = reviewRepository.acceptedMutationFinalizationAttemptCount
        let subjectBatchCalls = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCalls = subjectRepository.fetchSubjectDetailCalls
        let studySyncCalls = studyMaterialRepository.syncCallCount
        let studyFetches = studyMaterialRepository.fetchedSubjectIDs

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { now }
        )
        await relaunched.load()

        guard case .pendingSubmission = relaunched.state else {
            return XCTFail("A known v1 cooldown should retain its read-only recovery projection")
        }
        XCTAssertNil(relaunched.currentSubject)
        XCTAssertEqual(relaunched.cooldownLastAnswers.count, 1)
        XCTAssertEqual(relaunched.pendingSubmissionActionTitle, "Restore Session")
        XCTAssertFalse(relaunched.presentationEffectsAllowed)
        await relaunched.retrySubmission()
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, legacy)
        XCTAssertEqual(reviewRepository.pendingReviews, frozenPending)
        XCTAssertEqual(reviewRepository.reviewMutations, frozenMutations)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttempts)
        XCTAssertEqual(
            reviewRepository.acceptedMutationFinalizationAttemptCount,
            finalizationAttempts
        )
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCalls)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCalls)
        XCTAssertEqual(studyMaterialRepository.syncCallCount, studySyncCalls)
        XCTAssertEqual(studyMaterialRepository.fetchedSubjectIDs, studyFetches)
    }

    func test_load_whenKnownVersionOneDeadlineHasPassed_restoresThenPersistsVersionTwoWithoutChangingJournals() async throws {
        let now = Date(timeIntervalSince1970: 3_030)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_226,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        await sut.load()
        let current = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        let legacy = replacingCooldownDisplay(
            in: current,
            version: 1,
            preservesLocalResourceBundle: false
        )
        reviewRepository.reviewSessionSnapshot = legacy
        let frozenPending = reviewRepository.pendingReviews
        let frozenMutations = reviewRepository.reviewMutations

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            now: { now }
        )
        await relaunched.load()

        XCTAssertEqual(relaunched.state, .ready)
        XCTAssertEqual(relaunched.currentSubject, subject)
        let migrated = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        XCTAssertEqual(migrated.version, ReviewSessionSnapshot.currentVersion)
        XCTAssertNotNil(migrated.localResourceBundle)
        XCTAssertEqual(reviewRepository.pendingReviews, frozenPending)
        XCTAssertEqual(reviewRepository.reviewMutations, frozenMutations)
    }

    func test_checkSubmissionStatus_whenKnownVersionOneReconciliationDeadlineClears_reloadsAndMigratesBeforeReconciliation() async throws {
        var clock = Date(timeIntervalSince1970: 3_030.5)
        let retryDeadline = clock.addingTimeInterval(30)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_228,
            completionTime: clock
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            now: { clock }
        )
        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()

        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let uncertain = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: pending.assignmentID,
                subjectID: pending.subjectID,
                subjectType: pending.subjectType,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers,
                createdAt: pending.updatedAt
            ),
            phase: .reconciliationRequired,
            statusMessage: "Review status needs confirmation.",
            retryAvailableAt: retryDeadline,
            updatedAt: clock
        )
        reviewRepository.reviewMutations[assignment.id] = uncertain
        reviewRepository.mutationReconciliationResults = [.unknown(uncertain)]
        reviewRepository.reviewSessionSnapshot = replacingCooldownDisplay(
            in: try XCTUnwrap(reviewRepository.reviewSessionSnapshot),
            version: 1,
            retryAvailableAt: retryDeadline,
            pendingCommitAssignmentID: assignment.id,
            preservesLocalResourceBundle: false
        )

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            now: { clock }
        )
        await relaunched.load()
        XCTAssertEqual(relaunched.pendingSubmissionActionTitle, "Restore Session")

        clock = retryDeadline
        await relaunched.checkSubmissionStatus()

        XCTAssertEqual(
            reviewRepository.mutationReconciliationResults,
            [.unknown(uncertain)]
        )
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], uncertain)
        XCTAssertEqual(
            reviewRepository.reviewSessionSnapshot?.version,
            ReviewSessionSnapshot.currentVersion
        )
        XCTAssertNotNil(reviewRepository.reviewSessionSnapshot?.localResourceBundle)
        guard case .reconciliationRequired = relaunched.state else {
            return XCTFail("Reload should preserve the uncertain card without reconciling it")
        }
    }

    func test_load_whenJournalIdentityDisagreesWithSavedSession_failsBeforeLocalFinalizationOrExternalWork() async throws {
        let now = Date(timeIntervalSince1970: 3_031)
        let retryDeadline = now.addingTimeInterval(30)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_227,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()

        let originalPending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let mismatchedPending = PendingReviewSnapshot(
            assignmentID: originalPending.assignmentID,
            subjectID: originalPending.subjectID + 1,
            subjectType: "vocabulary",
            hasReadings: true,
            meaningCompleted: originalPending.meaningCompleted,
            readingCompleted: originalPending.readingCompleted,
            incorrectMeaningAnswers: originalPending.incorrectMeaningAnswers,
            incorrectReadingAnswers: originalPending.incorrectReadingAnswers,
            updatedAt: originalPending.updatedAt
        )
        let mismatchedMutation = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: mismatchedPending.assignmentID,
                subjectID: mismatchedPending.subjectID,
                subjectType: mismatchedPending.subjectType,
                incorrectMeaningAnswers: mismatchedPending.incorrectMeaningAnswers,
                incorrectReadingAnswers: mismatchedPending.incorrectReadingAnswers,
                createdAt: mismatchedPending.updatedAt
            ),
            phase: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: makeReview(
                    assignmentID: assignment.id,
                    subjectID: mismatchedPending.subjectID,
                    createdAt: mismatchedPending.updatedAt,
                    incorrectMeaningAnswers: mismatchedPending.incorrectMeaningAnswers
                ),
                updatedAssignment: nil
            ),
            updatedAt: now
        )
        reviewRepository.pendingReviews[assignment.id] = mismatchedPending
        reviewRepository.reviewMutations[assignment.id] = mismatchedMutation
        let savedSession = replacingCooldownDisplay(
            in: try XCTUnwrap(reviewRepository.reviewSessionSnapshot),
            retryAvailableAt: retryDeadline,
            pendingCommitAssignmentID: assignment.id
        )
        reviewRepository.reviewSessionSnapshot = savedSession
        let frozenPending = reviewRepository.pendingReviews
        let frozenMutations = reviewRepository.reviewMutations
        let queueAttempts = reviewRepository.startReviewSessionAttemptCount
        let submissions = reviewRepository.submitReviewCalls.count
        let finalizations = reviewRepository.acceptedMutationFinalizationAttemptCount
        let subjectBatchCalls = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCalls = subjectRepository.fetchSubjectDetailCalls
        let studySyncCalls = studyMaterialRepository.syncCallCount
        let studyFetches = studyMaterialRepository.fetchedSubjectIDs

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { now }
        )
        await relaunched.load()
        await relaunched.retrySubmission()

        guard case .failed = relaunched.state else {
            return XCTFail("Cross-wired journal/session identity must fail closed")
        }
        XCTAssertNotEqual(relaunched.pendingSubmissionActionTitle, "Finish on Device")
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, savedSession)
        XCTAssertEqual(reviewRepository.pendingReviews, frozenPending)
        XCTAssertEqual(reviewRepository.reviewMutations, frozenMutations)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttempts)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissions)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, finalizations)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCalls)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCalls)
        XCTAssertEqual(studyMaterialRepository.syncCallCount, studySyncCalls)
        XCTAssertEqual(studyMaterialRepository.fetchedSubjectIDs, studyFetches)
    }

    func test_load_whenCooldownRecoveryHasValidAcceptedPairAndSecondOrphan_failsClosedWithoutWorkOrMutation() async throws {
        let now = Date(timeIntervalSince1970: 3_035)
        let retryDeadline = now.addingTimeInterval(30)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_214,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()

        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let accepted = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: pending.assignmentID,
                subjectID: pending.subjectID,
                subjectType: pending.subjectType,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers,
                createdAt: pending.updatedAt
            ),
            phase: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: makeReview(
                    assignmentID: assignment.id,
                    subjectID: subject.id,
                    createdAt: now,
                    incorrectMeaningAnswers: pending.incorrectMeaningAnswers
                ),
                updatedAssignment: nil
            ),
            updatedAt: now
        )
        let orphanAssignmentID = assignment.id + 1
        let orphan = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: orphanAssignmentID,
                subjectID: subject.id,
                subjectType: pending.subjectType,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0,
                createdAt: now.addingTimeInterval(1)
            ),
            phase: .reconciliationRequired,
            statusMessage: "The response was lost.",
            updatedAt: now.addingTimeInterval(1)
        )
        reviewRepository.reviewMutations = [assignment.id: accepted, orphanAssignmentID: orphan]
        reviewRepository.reviewSessionSnapshot = replacingCooldownDisplay(
            in: try XCTUnwrap(reviewRepository.reviewSessionSnapshot),
            retryAvailableAt: retryDeadline,
            pendingCommitAssignmentID: assignment.id
        )

        let frozenPending = reviewRepository.pendingReviews
        let frozenMutations = reviewRepository.reviewMutations
        let frozenSession = reviewRepository.reviewSessionSnapshot
        let queueAttempts = reviewRepository.startReviewSessionAttemptCount
        let submissionAttempts = reviewRepository.submitReviewCalls.count
        let finalizationAttempts = reviewRepository.acceptedMutationFinalizationAttemptCount
        let reconciliationResults = reviewRepository.mutationReconciliationResults
        let subjectBatchCalls = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCalls = subjectRepository.fetchSubjectDetailCalls

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { now }
        )
        await relaunched.load()

        guard case .failed(let message) = relaunched.state else {
            XCTFail("An orphan beside a valid cooldown pair must fail closed")
            return
        }
        XCTAssertTrue(message.contains("assignment \(orphanAssignmentID)"))
        XCTAssertNotEqual(relaunched.pendingSubmissionActionTitle, "Finish on Device")
        XCTAssertNil(relaunched.retryAvailableAt)
        await relaunched.retrySubmission()

        XCTAssertEqual(reviewRepository.pendingReviews, frozenPending)
        XCTAssertEqual(reviewRepository.reviewMutations, frozenMutations)
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, frozenSession)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttempts)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttempts)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, finalizationAttempts)
        XCTAssertEqual(reviewRepository.mutationReconciliationResults, reconciliationResults)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCalls)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCalls)
    }

    func test_load_whenAcceptedResultTargetsDifferentAssignment_doesNotExposeLocalFinalization() async throws {
        let now = Date(timeIntervalSince1970: 3_040)
        let retryDeadline = now.addingTimeInterval(30)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_213,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        sut = makeRecoveryViewModel(at: now)
        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()

        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let corruptAccepted = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: pending.assignmentID,
                subjectID: pending.subjectID,
                subjectType: pending.subjectType,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers,
                createdAt: pending.updatedAt
            ),
            phase: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: makeReview(
                    assignmentID: assignment.id + 1,
                    subjectID: subject.id,
                    createdAt: pending.updatedAt,
                    incorrectMeaningAnswers: pending.incorrectMeaningAnswers
                ),
                updatedAssignment: nil
            ),
            updatedAt: now
        )
        reviewRepository.reviewMutations[assignment.id] = corruptAccepted
        reviewRepository.reviewSessionSnapshot = replacingCooldownDisplay(
            in: try XCTUnwrap(reviewRepository.reviewSessionSnapshot),
            retryAvailableAt: retryDeadline,
            pendingCommitAssignmentID: assignment.id
        )
        let frozenSession = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        let queueAttemptsBeforeRelaunch = reviewRepository.startReviewSessionAttemptCount
        let submissionAttemptsBeforeRelaunch = reviewRepository.submitReviewCalls.count
        let subjectBatchCallsBeforeRelaunch = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCallsBeforeRelaunch = subjectRepository.fetchSubjectDetailCalls
        let studySyncCalls = studyMaterialRepository.syncCallCount
        let studyFetches = studyMaterialRepository.fetchedSubjectIDs

        let relaunched = makeRecoveryViewModel(at: now)
        await relaunched.load()

        // Journal validation rejects the receipt before any cooldown projection.
        XCTAssertEqual(
            relaunched.state,
            .failed(
                "Review recovery for assignment \(assignment.id) could not be validated. No new review was sent; the existing journal was preserved."
            )
        )
        XCTAssertNotEqual(relaunched.pendingSubmissionActionTitle, "Finish on Device")
        XCTAssertFalse(relaunched.presentationEffectsAllowed)
        XCTAssertNil(relaunched.currentSubject)
        XCTAssertNil(relaunched.prompt)
        XCTAssertNil(relaunched.cooldownAnswerContext)
        XCTAssertTrue(relaunched.cooldownLastAnswers.isEmpty)
        await relaunched.retrySubmission()
        await relaunched.persistVisibleSessionFromView()
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 0)
        XCTAssertEqual(studyMaterialRepository.syncCallCount, studySyncCalls)
        XCTAssertEqual(studyMaterialRepository.fetchedSubjectIDs, studyFetches)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttemptsBeforeRelaunch)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCallsBeforeRelaunch)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCallsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], pending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], corruptAccepted)
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, frozenSession)
    }

    func test_load_withoutSavedSession_whenAcceptedMutationTimestampMismatchesPending_failsClosed() async throws {
        let now = Date(timeIntervalSince1970: 3_044)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_216,
            completionTime: now
        )
        let pending = makeCompletedPending(
            assignment: assignment,
            subject: subject,
            completedAt: now
        )
        let mismatchedTimestamp = now.addingTimeInterval(1)
        let mutation = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: pending.assignmentID,
                subjectID: pending.subjectID,
                subjectType: pending.subjectType,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers,
                createdAt: mismatchedTimestamp
            ),
            phase: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: makeReview(
                    assignmentID: assignment.id,
                    subjectID: subject.id,
                    createdAt: mismatchedTimestamp,
                    incorrectMeaningAnswers: pending.incorrectMeaningAnswers
                ),
                updatedAssignment: nil
            ),
            updatedAt: mismatchedTimestamp
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = pending
        reviewRepository.reviewMutations[assignment.id] = mutation
        reviewRepository.mutationReconciliationResults = [.accepted(mutation)]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        XCTAssertNil(reviewRepository.reviewSessionSnapshot)

        await sut.load()

        XCTAssertEqual(
            sut.state,
            .failed(
                "Review recovery for assignment \(assignment.id) could not be validated. No new review was sent; the existing journal was preserved."
            )
        )
        XCTAssertNotEqual(sut.pendingSubmissionActionTitle, "Finish on Device")
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)
        XCTAssertEqual(reviewRepository.mutationReconciliationResults, [.accepted(mutation)])
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 0)
        XCTAssertTrue(subjectRelationsRepository.fetchSubjectDetailsCalls.isEmpty)
        XCTAssertTrue(subjectRepository.fetchSubjectDetailCalls.isEmpty)
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], pending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], mutation)
        XCTAssertNil(reviewRepository.reviewSessionSnapshot)
    }

    func test_load_whenAbsentAssignmentHasOrphanMutation_preservesActiveQueueBeforeFailingClosed() async {
        let now = Date(timeIntervalSince1970: 3_046)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_217,
            completionTime: now
        )
        let orphanMutation = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: assignment.id,
                subjectID: subject.id,
                subjectType: assignment.subjectType.rawValue,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0,
                createdAt: now
            ),
            phase: .reconciliationRequired,
            statusMessage: "The Review response was lost.",
            updatedAt: now
        )
        let activeQueueItem = ActiveQueueItemSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            questionType: "Meaning"
        )
        reviewRepository.mockAssignments = []
        reviewRepository.activeQueueItems["\(assignment.id)-Meaning"] = activeQueueItem
        reviewRepository.reviewMutations[assignment.id] = orphanMutation
        XCTAssertNil(reviewRepository.reviewSessionSnapshot)

        await sut.load()

        XCTAssertEqual(
            sut.state,
            .failed(
                "Review recovery for assignment \(assignment.id) could not be validated. No new review was sent; the existing journal was preserved."
            )
        )
        XCTAssertNil(sut.prompt)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, 0)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)
        XCTAssertTrue(reviewRepository.mutationReconciliationResults.isEmpty)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 0)
        XCTAssertTrue(subjectRelationsRepository.fetchSubjectDetailsCalls.isEmpty)
        XCTAssertTrue(subjectRepository.fetchSubjectDetailCalls.isEmpty)
        XCTAssertTrue(reviewRepository.pendingReviews.isEmpty)
        XCTAssertEqual(
            reviewRepository.activeQueueItems["\(assignment.id)-Meaning"],
            activeQueueItem
        )
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], orphanMutation)
        XCTAssertNil(reviewRepository.reviewSessionSnapshot)
    }

    func test_next_whenDirectSubmissionReturnsMismatchedAcceptedResult_retainsUncertainMutation() async throws {
        let now = Date(timeIntervalSince1970: 3_045)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_214,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        var confirmedChanges = 0
        sut.onConfirmedStudyChange = { confirmedChanges += 1 }
        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()

        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let payload = ReviewMutationPayload(
            assignmentID: pending.assignmentID,
            subjectID: pending.subjectID,
            subjectType: pending.subjectType,
            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
            incorrectReadingAnswers: pending.incorrectReadingAnswers,
            createdAt: pending.updatedAt
        )
        let corruptAccepted = ReviewMutationSnapshot(
            payload: payload,
            phase: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: makeReview(
                    assignmentID: assignment.id,
                    subjectID: subject.id,
                    createdAt: pending.updatedAt.addingTimeInterval(1),
                    incorrectMeaningAnswers: pending.incorrectMeaningAnswers
                ),
                updatedAssignment: nil
            ),
            updatedAt: now
        )
        reviewRepository.mutationSubmissionResults = [.accepted(corruptAccepted)]
        let queueAttemptsBeforeSubmission = reviewRepository.startReviewSessionAttemptCount
        let subjectBatchCallsBeforeSubmission = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCallsBeforeSubmission = subjectRepository.fetchSubjectDetailCalls

        await sut.next()

        guard case .reconciliationRequired = sut.state else {
            XCTFail("A mismatched direct success must remain non-POSTable and uncertain")
            return
        }
        XCTAssertEqual(sut.pendingSubmissionActionTitle, "Check Status")
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 0)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeSubmission)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCallsBeforeSubmission)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCallsBeforeSubmission)
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], pending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id]?.phase, .reconciliationRequired)
        XCTAssertNil(reviewRepository.reviewMutations[assignment.id]?.acceptedResult)

        await sut.retrySubmission()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 0)
        XCTAssertEqual(confirmedChanges, 0)
    }

    func test_load_whenCooldownCurrentItemTypeMismatchesRecovery_doesNotPublishPromptOrRequest() async throws {
        let now = Date(timeIntervalSince1970: 3_050)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_207,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.submitReviewError = NetworkError.rateLimited(retryAfter: 5)
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        sut = makeRecoveryViewModel(at: now)
        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        await sut.next()

        let savedSession = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        let currentItem = try XCTUnwrap(savedSession.currentItem)
        let mismatchedItem = ReviewSessionQueueEntrySnapshot(
            assignmentID: currentItem.assignmentID,
            subjectID: currentItem.subjectID,
            subjectType: "vocabulary",
            questionType: currentItem.questionType,
            readyAtStep: currentItem.readyAtStep,
            srsStage: currentItem.srsStage,
            availableAt: currentItem.availableAt,
            unlockedAt: currentItem.unlockedAt,
            startedAt: currentItem.startedAt,
            passedAt: currentItem.passedAt,
            burnedAt: currentItem.burnedAt,
            hidden: currentItem.hidden
        )
        reviewRepository.reviewSessionSnapshot = replacingCurrentItem(
            in: savedSession,
            with: mismatchedItem
        )
        let frozenSession = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        let frozenPending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let frozenMutation = try XCTUnwrap(reviewRepository.reviewMutations[assignment.id])
        reviewRepository.mutationReconciliationResults = [.unknown(frozenMutation)]
        let queueAttemptsBeforeRelaunch = reviewRepository.startReviewSessionAttemptCount
        let submissionAttemptsBeforeRelaunch = reviewRepository.submitReviewCalls.count
        let subjectBatchCallsBeforeRelaunch = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCallsBeforeRelaunch = subjectRepository.fetchSubjectDetailCalls
        let studySyncCalls = studyMaterialRepository.syncCallCount
        let studyFetches = studyMaterialRepository.fetchedSubjectIDs

        let relaunched = makeRecoveryViewModel(at: now)
        await relaunched.load()

        // A conflicting subject type invalidates the link to the saved journal.
        XCTAssertEqual(relaunched.state, .failed("Rate limited. Try again in 5 seconds."))
        XCTAssertEqual(
            relaunched.sessionPersistenceNotice,
            ReviewSessionLocalResourceError.journalSessionMismatch(
                "assignment \(assignment.id) subject identity"
            ).localizedDescription
        )
        XCTAssertFalse(relaunched.canRetryLoad(at: now))
        XCTAssertEqual(relaunched.retryAvailableAt, Date(timeIntervalSince1970: 3_055))
        XCTAssertFalse(relaunched.presentationEffectsAllowed)
        XCTAssertNil(relaunched.currentSubject)
        XCTAssertNil(relaunched.prompt)
        XCTAssertNil(relaunched.cooldownAnswerContext)
        XCTAssertTrue(relaunched.cooldownLastAnswers.isEmpty)
        await relaunched.retrySubmission()
        await relaunched.persistVisibleSessionFromView()
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 0)
        XCTAssertEqual(studyMaterialRepository.syncCallCount, studySyncCalls)
        XCTAssertEqual(studyMaterialRepository.fetchedSubjectIDs, studyFetches)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.mutationReconciliationResults, [.unknown(frozenMutation)])
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, frozenSession)
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], frozenPending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], frozenMutation)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCallsBeforeRelaunch)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCallsBeforeRelaunch)
    }

    func test_load_whenCooldownAnswerDisagreesWithHistory_hidesAnswerContextWithoutRequests() async throws {
        let now = Date(timeIntervalSince1970: 3_075)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_209,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.submitReviewError = NetworkError.rateLimited(retryAfter: 5)
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        sut = makeRecoveryViewModel(at: now)
        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        await sut.next()

        let savedSession = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        reviewRepository.reviewSessionSnapshot = replacingCooldownDisplay(
            in: savedSession,
            userAnswer: "corrupt answer"
        )
        let frozenMutation = try XCTUnwrap(reviewRepository.reviewMutations[assignment.id])
        let queueAttemptsBeforeRelaunch = reviewRepository.startReviewSessionAttemptCount
        let submissionAttemptsBeforeRelaunch = reviewRepository.submitReviewCalls.count
        let subjectBatchCallsBeforeRelaunch = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCallsBeforeRelaunch = subjectRepository.fetchSubjectDetailCalls

        let relaunched = makeRecoveryViewModel(at: now)
        await relaunched.load()

        guard case .pendingSubmission = relaunched.state else {
            XCTFail("The validated mutation card must survive corrupt answer context")
            return
        }
        XCTAssertNotNil(relaunched.prompt)
        XCTAssertNil(relaunched.cooldownAnswerContext)
        XCTAssertEqual(relaunched.cooldownLastAnswers.count, 1)
        XCTAssertEqual(relaunched.retryAvailableAt, Date(timeIntervalSince1970: 3_080))
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], frozenMutation)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCallsBeforeRelaunch)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCallsBeforeRelaunch)
    }

    func test_load_whenCooldownAttemptTimestampIsStale_hidesSupplementaryContextWithoutRequests() async throws {
        try await assertInvalidCooldownSupplementaryContext(.staleAttemptTimestamp)
    }

    func test_load_whenCooldownFeedbackHintIsPresent_hidesAnswerContextWithoutRequests() async throws {
        try await assertInvalidCooldownSupplementaryContext(.unexpectedFeedbackHint)
    }

    func test_load_whenCooldownHintIsNonGraded_hidesAnswerContextWithoutRequests() async throws {
        try await assertInvalidCooldownSupplementaryContext(.nonGradedFeedbackHint)
    }

    func test_load_whenCooldownGradedHintDoesNotMatchQuestionType_hidesAnswerContextWithoutRequests() async throws {
        try await assertInvalidCooldownSupplementaryContext(.wrongQuestionTypeFeedbackHint)
    }

    func test_load_whenCooldownEnabledWrapUpBoundaryIsInvalid_hidesAnswerContextWithoutRequests() async throws {
        try await assertInvalidCooldownSupplementaryContext(.enabledWrapUpBoundary)
    }

    func test_load_whenCooldownDisabledWrapUpBoundaryIsNonzero_hidesAnswerContextWithoutRequests() async throws {
        try await assertInvalidCooldownSupplementaryContext(.disabledWrapUpBoundary)
    }

    func test_load_whenCooldownContainsRealBlacklistedAttempt_restoresRecognizedHintWithoutRequests() async throws {
        let now = Date(timeIntervalSince1970: 3_150)
        let assignment = AssignmentSnapshot(
            id: 41_211,
            subjectID: 51_211,
            subjectType: .vocabulary,
            srsStage: 3,
            availableAt: now,
            unlockedAt: now,
            startedAt: now,
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 3,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [AuxiliaryMeaning(meaning: "Space", type: "blacklist")]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            now: { now }
        )
        await sut.load()
        XCTAssertEqual(sut.prompt?.questionType, .meaning)

        sut.userAnswer = "Space"
        await sut.submitCurrentAnswer()

        let expectedHint = "That meaning is not accepted. Try another meaning."
        XCTAssertEqual(sut.phase, .feedback)
        XCTAssertEqual(sut.lastAnswerCorrect, false)
        XCTAssertEqual(sut.answerFeedbackHint, expectedHint)
        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let retryDeadline = now.addingTimeInterval(5)
        let mutation = ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: assignment.id,
                subjectID: subject.id,
                subjectType: assignment.subjectType.rawValue,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers,
                createdAt: pending.updatedAt
            ),
            phase: .retryable,
            statusMessage: "Retry after the cooldown.",
            retryAvailableAt: retryDeadline,
            updatedAt: now
        )
        reviewRepository.reviewMutations[assignment.id] = mutation
        let gradedSnapshot = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        let cooldownSnapshot = replacingCooldownDisplay(
            in: gradedSnapshot,
            retryAvailableAt: retryDeadline,
            pendingCommitAssignmentID: assignment.id
        )
        reviewRepository.reviewSessionSnapshot = cooldownSnapshot
        let expectedRemainingCount = sut.remainingCount
        let queueAttemptsBeforeRelaunch = reviewRepository.startReviewSessionAttemptCount
        let submissionAttemptsBeforeRelaunch = reviewRepository.submitReviewCalls.count
        let subjectBatchCallsBeforeRelaunch = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCallsBeforeRelaunch = subjectRepository.fetchSubjectDetailCalls

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            now: { now }
        )
        await relaunched.load()

        guard case .pendingSubmission = relaunched.state else {
            XCTFail("A recognized graded hint must retain the safe recovery card")
            return
        }
        XCTAssertEqual(
            relaunched.cooldownAnswerContext,
            ReviewSessionViewModel.CooldownAnswerContext(
                userAnswer: "Space",
                wasCorrect: false,
                feedbackHint: expectedHint,
                queuedPromptCount: expectedRemainingCount,
                isWrapUpEnabled: false,
                wrapUpRemainingCount: 0
            )
        )
        XCTAssertEqual(relaunched.cooldownLastAnswers.count, 1)
        XCTAssertEqual(relaunched.retryAvailableAt, retryDeadline)
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, cooldownSnapshot)
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], pending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], mutation)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCallsBeforeRelaunch)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCallsBeforeRelaunch)
    }

    func test_load_whenDraftSaveOverlapsRateLimit_preservesNewestDraftAndCooldown() async {
        var now = Date(timeIntervalSince1970: 4_000)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_207,
            completionTime: now
        )
        let repository = ControlledDraftPersistenceRepository(assignments: [assignment])
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { now }
        )
        await sut.load()

        sut.userAnswer = "older draft"
        await repository.blockNextSessionSave()
        let olderSave = Task { @MainActor in
            await sut.persistVisibleSessionFromView()
        }
        await repository.waitUntilSessionSaveIsBlocked()

        sut.userAnswer = "newest draft"
        let newestSave = Task { @MainActor in
            await sut.persistVisibleSessionFromView()
        }
        await Task.yield()
        repository.startReviewSessionError = NetworkError.rateLimited(retryAfter: 3)
        let reload = Task { @MainActor in
            await sut.load()
        }
        await Task.yield()

        await repository.releaseBlockedSessionSave()
        await olderSave.value
        await newestSave.value
        await reload.value

        let persisted = await repository.persistedSession()
        XCTAssertEqual(persisted?.userAnswer, "newest draft")
        XCTAssertEqual(
            persisted?.retryAvailableAt,
            Date(timeIntervalSince1970: 4_003)
        )
        XCTAssertEqual(repository.startReviewSessionAttemptCount, 2)
    }

    func test_completionSummary_afterCorrectAnswer_reportsSessionTotalsAndDestinations() async {
        let assignment = AssignmentSnapshot(
            id: 96,
            subjectID: 906,
            subjectType: .radical,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 906,
            object: "radical",
            characters: "言",
            slug: "speech",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        await sut.next()

        XCTAssertEqual(sut.completionSummary.answers, 1)
        XCTAssertEqual(sut.completionSummary.correct, 1)
        XCTAssertEqual(sut.completionSummary.incorrect, 0)
        XCTAssertEqual(sut.completionSummary.subjectsReviewed, 1)
        XCTAssertNotNil(reviewRepository.reviewSessionSnapshot)

        reviewRepository.clearReviewSessionError = NSError(
            domain: "ReviewSessionViewModelTests",
            code: 42,
            userInfo: [NSLocalizedDescriptionKey: "Storage unavailable."]
        )
        await sut.showExtraStudy()
        XCTAssertNil(sut.navigateToTab)
        XCTAssertNotNil(reviewRepository.reviewSessionSnapshot)
        XCTAssertTrue(sut.sessionPersistenceNotice?.contains("couldn’t be cleared") == true)

        reviewRepository.clearReviewSessionError = nil
        await sut.showExtraStudy()
        XCTAssertEqual(sut.navigateToTab, .extraStudy)
        XCTAssertNil(reviewRepository.reviewSessionSnapshot)
        await sut.persistVisibleSession()
        XCTAssertNil(reviewRepository.reviewSessionSnapshot,
                     "A background callback must not recreate a session after durable exit")
        await sut.returnToToday()
        XCTAssertEqual(sut.navigateToTab, .dashboard)
    }

    func test_submitCurrentAnswer_whenReadingUsesLargeKana_exposesSmallKanaHint() async {
        let assignment = AssignmentSnapshot(
            id: 91,
            subjectID: 901,
            subjectType: .vocabulary,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 901,
            object: "vocabulary",
            characters: "自由",
            slug: "freedom",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Freedom", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "じゅう", primary: true, acceptedAnswer: true, type: "kunyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        if sut.prompt?.questionType == .meaning {
            sut.userAnswer = "Freedom"
            await sut.submitCurrentAnswer()
            await sut.next()
        }

        sut.userAnswer = "じゆう"
        await sut.submitCurrentAnswer()

        XCTAssertNil(sut.lastAnswerCorrect)
        XCTAssertEqual(sut.phase, .answering)
        XCTAssertEqual(sut.answerCorrection, .retryGuidance)
        XCTAssertEqual(sut.answerFeedbackHint, "Check the small and full-size kana in this reading, then try again.")
    }

    func test_appendKana_whenReadingAnswering_appendsSelectedKanaAndEnablesAudioOnlyAfterCorrectReading() async {
        let assignment = AssignmentSnapshot(
            id: 93,
            subjectID: 903,
            subjectType: .vocabulary,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 903,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
            pronunciationAudios: [
                PronunciationAudio(
                    url: "file:///tmp/review-room-kenichi.wav",
                    contentType: "audio/wav",
                    metadata: AudioMetadata(
                        gender: "male",
                        sourceID: 1,
                        pronunciation: "へや",
                        voiceActorID: 1,
                        voiceActorName: "Kenichi",
                        voiceDescription: "Fixture voice"
                    )
                ),
                PronunciationAudio(
                    url: "file:///tmp/review-room-kyoko.wav",
                    contentType: "audio/wav",
                    metadata: AudioMetadata(
                        gender: "female",
                        sourceID: 2,
                        pronunciation: "へや",
                        voiceActorID: 2,
                        voiceActorName: "Kyoko",
                        voiceDescription: "Fixture voice"
                    )
                )
            ]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        let settingsRepository = MockStudySettingsRepository(
            settings: StudySettingsSnapshot(
                pronunciationVoicePreference: .feminineOnly,
                lessonAudioAutoplay: false,
                reviewAudioAutoplay: true,
                extraStudyAudioAutoplay: false,
                lessonBatchSize: 5,
                undoButtonEnabled: true,
                lastSyncDate: nil
            )
        )
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            settingsRepository: settingsRepository,
            reviewTTL: 0
        )

        await sut.load()
        if sut.prompt?.questionType == .meaning {
            sut.userAnswer = "Room"
            await sut.submitCurrentAnswer()
            XCTAssertFalse(sut.isPronunciationAudioAvailable)
            await sut.next()
        }

        XCTAssertEqual(sut.prompt?.questionType, .reading)
        sut.appendKana("へ")
        sut.appendKana("や")
        XCTAssertEqual(sut.userAnswer, "へや")
        XCTAssertFalse(sut.isPronunciationAudioAvailable)

        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.lastAnswerCorrect, true)
        XCTAssertTrue(sut.isPronunciationAudioAvailable)
        XCTAssertTrue(sut.shouldAutoplayAudio)
        XCTAssertEqual(sut.pronunciationAudioURL?.absoluteString, "file:///tmp/review-room-kyoko.wav")
    }

    func test_appendKana_whenPromptIsMeaning_doesNotChangeAnswer() async {
        let assignment = AssignmentSnapshot(
            id: 94,
            subjectID: 904,
            subjectType: .radical,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 904,
            object: "radical",
            characters: "言",
            slug: "speech",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        sut.appendKana("あ")

        XCTAssertEqual(sut.prompt?.questionType, .meaning)
        XCTAssertEqual(sut.userAnswer, "")
    }

    func test_submitCurrentAnswer_whenVocabularyReadingIsIncorrect_keepsAudioUnavailable() async {
        let assignment = AssignmentSnapshot(
            id: 95,
            subjectID: 905,
            subjectType: .vocabulary,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 905,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
            pronunciationAudios: [
                PronunciationAudio(url: "file:///tmp/review-room.wav", contentType: "audio/wav")
            ]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        if sut.prompt?.questionType == .meaning {
            sut.userAnswer = "Room"
            await sut.submitCurrentAnswer()
            await sut.next()
        }
        sut.userAnswer = "ほか"

        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.prompt?.questionType, .reading)
        XCTAssertEqual(sut.lastAnswerCorrect, false)
        XCTAssertFalse(sut.isPronunciationAudioAvailable)
    }

    func test_submitCurrentAnswer_whenVerbMeaningOmitsTo_exposesVerbHint() async {
        let assignment = AssignmentSnapshot(
            id: 92,
            subjectID: 902,
            subjectType: .vocabulary,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 902,
            object: "vocabulary",
            characters: "入る",
            slug: "to-enter",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "To Enter", primary: true, acceptedAnswer: true)],
            readings: [],
            partsOfSpeech: ["godan verb", "intransitive verb"]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        sut.userAnswer = "enter"
        await sut.submitCurrentAnswer()

        XCTAssertNil(sut.lastAnswerCorrect)
        XCTAssertEqual(sut.phase, .answering)
        XCTAssertEqual(sut.answerCorrection, .retryGuidance)
        XCTAssertEqual(sut.answerFeedbackHint, "This is a verb. Begin the meaning with “to.”")
    }

    func test_load_andSubmitCorrectAnswers_completesSession() async {
        let now = Date(timeIntervalSince1970: 1_777_000_000)
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { now }
        )
        let assignment = AssignmentSnapshot(
            id: 1,
            subjectID: 100,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: now,
            unlockedAt: now,
            startedAt: now,
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )

        let subject = SubjectSnapshot(
            id: 100,
            object: "kanji",
            characters: "部",
            slug: "part",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Part", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "ぶ", primary: true, acceptedAnswer: true)]
        )

        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [100: subject]
        reviewRepository.mockReview = Review(
            id: 1,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: now,
                assignmentID: 1,
                subjectID: 100,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )

        await sut.load()

        XCTAssertEqual(sut.state, .ready)
        XCTAssertEqual(sut.remainingCount, 2)

        var iterations = 0
        while sut.state == .ready && iterations < 6 {
            iterations += 1

            guard let prompt = sut.prompt else {
                XCTFail("Expected active prompt")
                return
            }

            if prompt.questionType == .meaning {
                sut.userAnswer = "Part"
            } else {
                sut.userAnswer = "ぶ"
            }

            await sut.submitCurrentAnswer()
            XCTAssertEqual(sut.phase, .feedback)
            await sut.next()
        }

        XCTAssertLessThanOrEqual(iterations, 6)
        XCTAssertEqual(sut.state, .complete)
        XCTAssertEqual(sut.remainingCount, 0)
        XCTAssertNil(sut.prompt)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)
        XCTAssertEqual(reviewRepository.submitReviewCalls.first?.createdAt, now)
    }

    func test_submitFirstSide_persistsHalfCompletion() async {
        let assignment = AssignmentSnapshot(
            id: 10,
            subjectID: 200,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 200,
            object: "kanji",
            characters: "言",
            slug: "say",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Say", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "げん", primary: true, acceptedAnswer: true, type: "onyomi")]
        )

        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [200: subject]

        await sut.load()
        guard let prompt = sut.prompt else {
            XCTFail("Expected prompt")
            return
        }

        sut.userAnswer = prompt.questionType == .meaning ? "Say" : "げん"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.pendingHalfCompletionCount, 1)
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id]?.isHalfComplete, true)
    }

    func test_load_fetchesSubjectsInSingleBatch() async {
        let assignmentOne = AssignmentSnapshot(
            id: 21,
            subjectID: 401,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let assignmentTwo = AssignmentSnapshot(
            id: 22,
            subjectID: 402,
            subjectType: .vocabulary,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subjectOne = SubjectSnapshot(
            id: 401,
            object: "kanji",
            characters: "林",
            slug: "woods",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Woods", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "りん", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        let subjectTwo = SubjectSnapshot(
            id: 402,
            object: "vocabulary",
            characters: "木",
            slug: "tree",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Tree", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "き", primary: true, acceptedAnswer: true, type: "kunyomi")]
        )

        reviewRepository.mockAssignments = [assignmentOne, assignmentTwo]
        subjectRepository.subjectsByID = [401: subjectOne, 402: subjectTwo]
        subjectRelationsRepository.subjectsByID = [401: subjectOne, 402: subjectTwo]

        await sut.load()

        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls.count, 1)
        XCTAssertEqual(Set(subjectRelationsRepository.fetchSubjectDetailsCalls[0]), Set([401, 402]))
        XCTAssertTrue(subjectRepository.fetchSubjectDetailCalls.isEmpty)
        XCTAssertEqual(sut.state, .ready)
    }

    func test_load_whenCalledConcurrently_onlyStartsSessionOnce() async {
        let assignment = AssignmentSnapshot(
            id: 23,
            subjectID: 403,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 403,
            object: "kanji",
            characters: "森",
            slug: "forest",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Forest", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "もり", primary: true, acceptedAnswer: true, type: "kunyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.startReviewSessionDelayNanoseconds = 50_000_000
        subjectRepository.subjectsByID = [403: subject]
        subjectRelationsRepository.subjectsByID = [403: subject]

        async let firstLoad: Void = sut.load()
        async let secondLoad: Void = sut.load()
        _ = await (firstLoad, secondLoad)

        XCTAssertEqual(reviewRepository.startReviewSessionCallCount, 1)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls.count, 1)
        XCTAssertEqual(sut.state, .ready)
    }

    func test_load_finishPendingOnly_queuesOnlyMissingSide() async {
        let assignment = AssignmentSnapshot(
            id: 11,
            subjectID: 201,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 201,
            object: "kanji",
            characters: "学",
            slug: "study",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Study", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "がく", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        // Meaning is done, reading is missing — companion queue tracks the pending side
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: Date()
        )
        reviewRepository.activeQueueItems["\(assignment.id)-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            questionType: "Reading"
        )
        subjectRepository.subjectsByID = [201: subject]
        subjectRelationsRepository.subjectsByID = [201: subject]

        await sut.load(policy: .finishPendingOnly)

        XCTAssertEqual(sut.state, .ready)
        XCTAssertEqual(sut.prompt?.questionType, .reading)
        XCTAssertEqual(sut.remainingCount, 1)
    }

    func test_finishPendingMode_whenQueueDrains_navigatesDashboard() async throws {
        let assignment = AssignmentSnapshot(
            id: 12,
            subjectID: 202,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 202,
            object: "kanji",
            characters: "校",
            slug: "school",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: Date()
        )
        reviewRepository.activeQueueItems["\(assignment.id)-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            questionType: "Reading"
        )
        subjectRepository.subjectsByID = [202: subject]
        subjectRelationsRepository.subjectsByID = [202: subject]

        await sut.setTimerModeEnabled(true)
        XCTAssertEqual(sut.prompt?.questionType, .reading)

        sut.userAnswer = "こう"
        await sut.submitCurrentAnswer()
        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        XCTAssertTrue(pending.isComplete)
        reviewRepository.mockReview = Review(
            id: 2,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: pending.updatedAt,
                assignmentID: assignment.id,
                subjectID: assignment.subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )
        await sut.next()

        XCTAssertEqual(reviewRepository.submitReviewCalls.map(\.assignmentId), [assignment.id])
        XCTAssertEqual(reviewRepository.submitReviewCalls.first?.createdAt, pending.updatedAt)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 1)
        XCTAssertNil(reviewRepository.reviewMutations[assignment.id])

        XCTAssertEqual(sut.navigateToTab, .dashboard)
        XCTAssertEqual(sut.pendingHalfCompletionCount, 0)
    }

    func test_finishPendingMode_whenFinalRecountFails_doesNotNavigateUsingStaleCount() async throws {
        let assignment = AssignmentSnapshot(
            id: 12_001,
            subjectID: 12_001,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "kanji",
            characters: "校",
            slug: "school",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: Date()
        )
        reviewRepository.activeQueueItems["\(assignment.id)-Reading"] = ActiveQueueItemSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            questionType: "Reading"
        )
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.setTimerModeEnabled(true)
        sut.userAnswer = "こう"
        await sut.submitCurrentAnswer()
        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        XCTAssertTrue(pending.isComplete)
        reviewRepository.mockReview = Review(
            id: 12_001,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: pending.updatedAt,
                assignmentID: assignment.id,
                subjectID: assignment.subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )
        reviewRepository.countHalfCompletionsError = FailingActiveQueueRecoveryError.unavailable

        await sut.next()

        XCTAssertEqual(reviewRepository.submitReviewCalls.map(\.assignmentId), [assignment.id])
        XCTAssertEqual(reviewRepository.submitReviewCalls.first?.createdAt, pending.updatedAt)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 1)
        XCTAssertNil(reviewRepository.reviewMutations[assignment.id])

        XCTAssertNil(sut.navigateToTab)
        XCTAssertEqual(sut.state, .complete)
        XCTAssertTrue(sut.sessionPersistenceNotice?.contains("could not be recounted") == true)
    }

    func test_radicalCompletion_persistsPendingReviewUntilSubmissionSucceeds() async throws {
        let assignment = AssignmentSnapshot(
            id: 13,
            subjectID: 203,
            subjectType: .radical,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 203,
            object: "radical",
            characters: "言",
            slug: "speech",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [203: subject]

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        XCTAssertTrue(pending.isComplete)
        reviewRepository.mockReview = Review(
            id: 3,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: pending.updatedAt,
                assignmentID: assignment.id,
                subjectID: assignment.subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )

        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id]?.meaningCompleted, true)

        await sut.next()

        XCTAssertEqual(reviewRepository.submitReviewCalls.map(\.assignmentId), [assignment.id])
        XCTAssertEqual(reviewRepository.submitReviewCalls.first?.createdAt, pending.updatedAt)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 1)
        XCTAssertNil(reviewRepository.reviewMutations[assignment.id])

        XCTAssertTrue(reviewRepository.pendingReviews.isEmpty)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)
    }

    func test_load_whenLegacyCompletedPendingExists_neverPostsAndRequiresStatusCheck() async {
        let assignment = AssignmentSnapshot(
            id: 130,
            subjectID: 230,
            subjectType: .radical,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 230,
            object: "radical",
            characters: "言",
            slug: "speech",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: false,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: Date()
        )
        reviewRepository.submitReviewError = NetworkError.noConnection
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()

        guard case .reconciliationRequired(let message) = sut.state else {
            XCTFail("Legacy completed rows have ambiguous prior transport history")
            return
        }
        XCTAssertTrue(message.contains("predates safe submission tracking"))
        XCTAssertEqual(sut.currentSubject?.id, subject.id)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)
        XCTAssertNotNil(reviewRepository.pendingReviews[assignment.id])

        reviewRepository.mockReview = Review(
            id: 30,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: Date(),
                assignmentID: assignment.id,
                subjectID: subject.id,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0
            )
        )

        await sut.checkSubmissionStatus()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0,
                       "An unresolved legacy row must never be posted")
    }

    func test_next_whenOfflineRetry_occurs_usesOriginalCompletionTimeForEveryAttempt() async {
        let completionTime = Date(timeIntervalSince1970: 1_777_000_000.123)
        var currentTime = completionTime
        let assignment = AssignmentSnapshot(
            id: 132,
            subjectID: 232,
            subjectType: .radical,
            srsStage: 1,
            availableAt: completionTime,
            unlockedAt: completionTime,
            startedAt: completionTime,
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 232,
            object: "radical",
            characters: "言",
            slug: "speech",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.submitReviewError = NetworkError.noConnection
        reviewRepository.mockReview = Review(
            id: 32,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: completionTime,
                assignmentID: assignment.id,
                subjectID: subject.id,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        let frozenPayload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            createdAt: completionTime
        )
        reviewRepository.mutationSubmissionResults = [
            .retryable(
                ReviewMutationSnapshot(
                    payload: frozenPayload,
                    phase: .retryable,
                    statusMessage: "The request was not sent.",
                    updatedAt: completionTime
                )
            )
        ]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { currentTime }
        )

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()

        currentTime = completionTime.addingTimeInterval(3_600)
        await sut.next()
        reviewRepository.submitReviewError = nil
        currentTime = completionTime.addingTimeInterval(7_200)
        await sut.next()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 2)
        XCTAssertEqual(reviewRepository.submitReviewCalls[0].createdAt, completionTime)
        XCTAssertEqual(reviewRepository.submitReviewCalls[1].createdAt, completionTime)
    }

    func test_load_whenLegacyCompletionIsMigrated_preservesTimestampWithoutPosting() async {
        let completionTime = Date(timeIntervalSince1970: 1_777_000_000.123)
        let launchTime = completionTime.addingTimeInterval(86_400)
        let assignment = AssignmentSnapshot(
            id: 133,
            subjectID: 233,
            subjectType: .radical,
            srsStage: 1,
            availableAt: completionTime,
            unlockedAt: completionTime,
            startedAt: completionTime,
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 233,
            object: "radical",
            characters: "言",
            slug: "speech",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: false,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: completionTime
        )
        reviewRepository.mockReview = Review(
            id: 33,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: completionTime,
                assignmentID: assignment.id,
                subjectID: subject.id,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0
            )
        )
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { launchTime }
        )

        await sut.load()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)
        guard case .reconciliationRequired = sut.state else {
            XCTFail("Legacy completion must not become a fresh POST")
            return
        }
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id]?.payload.createdAt, completionTime)
    }

    func test_relaunch_whileAnswering_restoresExactPromptDraftAndQueuePosition() async {
        let assignment = AssignmentSnapshot(
            id: 501,
            subjectID: 5_001,
            subjectType: .kanji,
            srsStage: 3,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "kanji",
            characters: "火",
            slug: "fire",
            level: 2,
            meanings: [MeaningSnapshot(meaning: "Fire", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "か", primary: true, acceptedAnswer: true)]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        let originalPrompt = try? XCTUnwrap(sut.prompt)
        let originalRemaining = sut.remainingCount
        sut.userAnswer = "partially typed"
        await sut.persistVisibleSession()

        let restored = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await restored.load()

        XCTAssertEqual(restored.state, .ready)
        XCTAssertEqual(restored.phase, .answering)
        XCTAssertEqual(restored.prompt, originalPrompt)
        XCTAssertEqual(restored.userAnswer, "partially typed")
        XCTAssertEqual(restored.remainingCount, originalRemaining)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
    }

    func test_setTimerModeEnabled_whenReloadFails_preservesPriorSessionForRelaunch() async {
        let assignment = AssignmentSnapshot(
            id: 5_010,
            subjectID: 50_010,
            subjectType: .kanji,
            srsStage: 3,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "kanji",
            characters: "火",
            slug: "fire",
            level: 2,
            meanings: [MeaningSnapshot(meaning: "Fire", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "か", primary: true, acceptedAnswer: true)]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        let originalPrompt = sut.prompt
        sut.userAnswer = "partially typed"
        await sut.persistVisibleSession()

        reviewRepository.error = NetworkError.noConnection
        await sut.setTimerModeEnabled(true)

        guard case .failed = sut.state else {
            XCTFail("The failed replacement load must remain visible")
            return
        }
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot?.userAnswer, "partially typed")

        reviewRepository.error = nil
        let restored = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await restored.load()

        XCTAssertEqual(restored.state, .ready)
        XCTAssertEqual(restored.phase, .answering)
        XCTAssertEqual(restored.prompt, originalPrompt)
        XCTAssertEqual(restored.userAnswer, "partially typed")
        XCTAssertFalse(restored.timerModeEnabled)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
    }

    func test_persistVisibleSession_whenDraftSavesOverlap_restoresNewestDraft() async throws {
        let assignment = AssignmentSnapshot(
            id: 5_011,
            subjectID: 50_011,
            subjectType: .kanji,
            srsStage: 3,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "kanji",
            characters: "火",
            slug: "fire",
            level: 2,
            meanings: [MeaningSnapshot(meaning: "Fire", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "か", primary: true, acceptedAnswer: true)]
        )
        let controlledRepository = ControlledDraftPersistenceRepository(
            assignments: [assignment]
        )
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: controlledRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await sut.load()
        await controlledRepository.blockNextSessionSave()

        sut.userAnswer = "fir"
        let olderSave = Task { await sut.persistVisibleSession() }
        await controlledRepository.waitUntilSessionSaveIsBlocked()

        sut.userAnswer = "fire"
        let newerSaveStarted = expectation(description: "newer draft save started")
        let newerSave = Task {
            newerSaveStarted.fulfill()
            await sut.persistVisibleSession()
        }
        await fulfillment(of: [newerSaveStarted], timeout: 1)

        // If visible saves are serialized, the newer call is waiting behind the
        // blocked older call. If they are not, it races ahead and releases the
        // older write, which then overwrites the durable draft with "fir".
        let releaseFallback = Task {
            for _ in 0..<100 { await Task.yield() }
            await controlledRepository.releaseBlockedSessionSave()
        }
        await olderSave.value
        await newerSave.value
        await releaseFallback.value

        let persistedSession = await controlledRepository.persistedSession()
        let persistedDraft = try XCTUnwrap(persistedSession?.userAnswer)
        XCTAssertEqual(persistedDraft, "fire")

        let restored = ReviewSessionViewModel(
            reviewSessionRepository: controlledRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await restored.load()

        XCTAssertEqual(restored.userAnswer, "fire")
    }

    func test_submitCurrentAnswer_whenDraftSaveIsInFlight_waitsBeforeAtomicGrading() async throws {
        let assignment = AssignmentSnapshot(
            id: 5_012,
            subjectID: 50_012,
            subjectType: .radical,
            srsStage: 3,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "radical",
            characters: "入",
            slug: "enter",
            level: 2,
            meanings: [MeaningSnapshot(meaning: "Enter", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let controlledRepository = ControlledDraftPersistenceRepository(
            assignments: [assignment]
        )
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: controlledRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await sut.load()
        await controlledRepository.blockNextSessionSave()

        sut.userAnswer = "Enter"
        let draftSave = Task { await sut.persistVisibleSession() }
        await controlledRepository.waitUntilSessionSaveIsBlocked()

        let submit = Task {
            await sut.submitCurrentAnswer()
        }
        for _ in 0..<100 where !sut.isSubmitting { await Task.yield() }

        let attemptsWhileDraftBlocked = await controlledRepository.answerPersistenceAttemptCount()
        XCTAssertTrue(sut.isSubmitting)
        XCTAssertEqual(
            attemptsWhileDraftBlocked,
            0,
            "Atomic grading must wait for the older visible-session save."
        )

        await controlledRepository.releaseBlockedSessionSave()
        await draftSave.value
        await submit.value

        let finalAttemptCount = await controlledRepository.answerPersistenceAttemptCount()
        let finalPersistedSession = await controlledRepository.persistedSession()
        XCTAssertEqual(finalAttemptCount, 1)
        let persistedSession = try XCTUnwrap(finalPersistedSession)
        XCTAssertEqual(persistedSession.phase, ReviewSessionViewModel.ReviewPhase.feedback.rawValue)
        XCTAssertEqual(persistedSession.attemptHistory.count, 1)
    }

    func test_submitCurrentAnswer_whenViewSaveStartsAfterSubmission_persistsCurrentDraftBeforeGrading() async throws {
        let assignment = AssignmentSnapshot(
            id: 5_013,
            subjectID: 50_013,
            subjectType: .radical,
            srsStage: 3,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "radical",
            characters: "入",
            slug: "enter",
            level: 2,
            meanings: [MeaningSnapshot(meaning: "Enter", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let controlledRepository = ControlledDraftPersistenceRepository(
            assignments: [assignment]
        )
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: controlledRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await sut.load()
        await controlledRepository.blockNextAnswerPersistence()

        sut.userAnswer = "Enter"
        let submit = Task { await sut.submitCurrentAnswer() }
        await controlledRepository.waitUntilAnswerPersistenceIsBlocked()

        // Model the final SwiftUI onChange task starting only after submission
        // has set its transition guard. Submission itself must already have
        // persisted the exact current draft before atomic grading can suspend.
        await sut.persistVisibleSessionFromView()

        let persistedPreGradingSession = await controlledRepository.persistedSession()
        let preGradingSession = try XCTUnwrap(persistedPreGradingSession)
        XCTAssertTrue(sut.isSubmitting)
        XCTAssertEqual(preGradingSession.phase, ReviewSessionViewModel.ReviewPhase.answering.rawValue)
        XCTAssertEqual(preGradingSession.userAnswer, "Enter")
        XCTAssertTrue(preGradingSession.attemptHistory.isEmpty)

        await controlledRepository.releaseBlockedAnswerPersistence()
        await submit.value

        let persistedFinalSession = await controlledRepository.persistedSession()
        let finalSession = try XCTUnwrap(persistedFinalSession)
        XCTAssertEqual(finalSession.phase, ReviewSessionViewModel.ReviewPhase.feedback.rawValue)
        XCTAssertEqual(finalSession.userAnswer, "Enter")
        XCTAssertEqual(finalSession.attemptHistory.count, 1)
    }

    func test_submitCurrentAnswer_whenDraftChangesDuringEncoding_requiresAnotherSubmit() async throws {
        let context = makeControlledPersistenceContext(assignmentID: 5_019, subjectID: 50_019)
        await context.viewModel.load()
        context.viewModel.userAnswer = "Enter"
        await context.repository.blockNextSessionSave()
        let submit = Task { await context.viewModel.submitCurrentAnswer() }
        await context.repository.waitUntilSessionSaveIsBlocked()
        XCTAssertTrue(context.viewModel.isSubmitting)
        // A late input/composition update must not grade text different from the saved draft.
        context.viewModel.userAnswer = "changed draft"
        await context.repository.releaseBlockedSessionSave()
        await submit.value

        let attempts = await context.repository.answerPersistenceAttemptCount()
        XCTAssertEqual(attempts, 0)
        XCTAssertEqual(context.viewModel.phase, .answering)
        XCTAssertEqual(context.viewModel.userAnswer, "changed draft")
        XCTAssertNotNil(context.viewModel.submissionError)
        let retained = await context.repository.persistedSession()
        XCTAssertEqual(retained?.userAnswer, "changed draft")
        context.viewModel.userAnswer = "Enter"
        await context.viewModel.submitCurrentAnswer()
        XCTAssertEqual(context.viewModel.phase, .feedback)
        XCTAssertEqual(context.viewModel.attemptHistory.last?.userAnswer, "Enter")
    }

    func test_undo_whenScenePhaseSaveIsInFlight_waitsBeforeAtomicRollback() async throws {
        let context = makeControlledPersistenceContext(
            assignmentID: 5_014,
            subjectID: 50_014
        )
        await context.viewModel.load()
        context.viewModel.userAnswer = "wrong"
        await context.viewModel.submitCurrentAnswer()
        XCTAssertEqual(context.viewModel.phase, .feedback)
        XCTAssertTrue(context.viewModel.canUndo)

        await context.repository.blockNextSessionSave()
        let scenePhaseSave = Task { await context.viewModel.persistVisibleSessionFromView() }
        await context.repository.waitUntilSessionSaveIsBlocked()

        let undo = Task { await context.viewModel.undo() }
        for _ in 0..<100 where !context.viewModel.isSubmitting { await Task.yield() }

        let attemptsWhileSceneSaveBlocked = await context.repository.undoPersistenceAttemptCount()
        XCTAssertTrue(context.viewModel.isSubmitting)
        XCTAssertEqual(
            attemptsWhileSceneSaveBlocked,
            0,
            "Atomic Undo must wait for the older scene-phase save."
        )

        await context.repository.releaseBlockedSessionSave()
        await scenePhaseSave.value
        await undo.value

        let finalPersistedSession = await context.repository.persistedSession()
        let persistedSession = try XCTUnwrap(finalPersistedSession)
        XCTAssertEqual(persistedSession.phase, ReviewSessionViewModel.ReviewPhase.answering.rawValue)
        XCTAssertTrue(persistedSession.attemptHistory.isEmpty)
        XCTAssertNil(persistedSession.undo)
        XCTAssertFalse(persistedSession.canUndo)
        let finalUndoAttemptCount = await context.repository.undoPersistenceAttemptCount()
        XCTAssertEqual(finalUndoAttemptCount, 1)
    }

    func test_setWrapUpEnabled_whenScenePhaseSaveIsInFlight_preservesNewerBoundary() async throws {
        let context = makeControlledPersistenceContext(
            assignmentID: 5_015,
            subjectID: 50_015
        )
        await context.viewModel.load()
        await context.repository.blockNextSessionSave()

        let scenePhaseSave = Task { await context.viewModel.persistVisibleSessionFromView() }
        await context.repository.waitUntilSessionSaveIsBlocked()
        let wrapUpStarted = expectation(description: "Wrap Up transition started")
        let wrapUp = Task {
            wrapUpStarted.fulfill()
            await context.viewModel.setWrapUpEnabled(true)
        }
        await fulfillment(of: [wrapUpStarted], timeout: 1)

        await context.repository.releaseBlockedSessionSave()
        await scenePhaseSave.value
        await wrapUp.value

        let finalPersistedSession = await context.repository.persistedSession()
        let persistedSession = try XCTUnwrap(finalPersistedSession)
        XCTAssertTrue(persistedSession.isWrapUpEnabled)
        XCTAssertEqual(persistedSession.wrapUpRemainingCount, 1)
    }

    func test_next_whenScenePhaseSaveStartsDuringRecount_keepsDurableFeedbackCheckpoint() async throws {
        let context = makeControlledPersistenceContext(
            assignmentID: 5_016,
            subjectID: 50_016
        )
        await context.viewModel.load()
        context.viewModel.userAnswer = "wrong"
        await context.viewModel.submitCurrentAnswer()
        await context.repository.blockNextHalfCompletionCount()

        let next = Task { await context.viewModel.next() }
        await context.repository.waitUntilHalfCompletionCountIsBlocked()
        await context.viewModel.persistVisibleSessionFromView()

        let interruptedSession = await context.repository.persistedSession()
        let durableFeedback = try XCTUnwrap(interruptedSession)
        XCTAssertEqual(durableFeedback.phase, ReviewSessionViewModel.ReviewPhase.feedback.rawValue)
        XCTAssertTrue(durableFeedback.canUndo)
        XCTAssertNotNil(durableFeedback.undo)

        await context.repository.releaseBlockedHalfCompletionCount()
        await next.value
    }

    func test_returnToToday_whenScenePhaseSaveIsInFlight_clearsAfterOlderSave() async {
        let context = makeControlledPersistenceContext(
            assignmentID: 5_017,
            subjectID: 50_017
        )
        await context.viewModel.load()
        await context.repository.blockNextSessionSave()

        let scenePhaseSave = Task { await context.viewModel.persistVisibleSessionFromView() }
        await context.repository.waitUntilSessionSaveIsBlocked()
        let navigation = Task { await context.viewModel.returnToToday() }
        for _ in 0..<100 where !context.viewModel.isClearingSessionForNavigation {
            await Task.yield()
        }

        XCTAssertTrue(context.viewModel.isClearingSessionForNavigation)
        let clearAttemptsWhileSaveBlocked = await context.repository.clearSessionAttemptCount()
        XCTAssertEqual(clearAttemptsWhileSaveBlocked, 0)

        await context.repository.releaseBlockedSessionSave()
        await scenePhaseSave.value
        await navigation.value

        let persistedSession = await context.repository.persistedSession()
        let finalClearAttemptCount = await context.repository.clearSessionAttemptCount()
        XCTAssertNil(persistedSession)
        XCTAssertEqual(finalClearAttemptCount, 1)
        XCTAssertEqual(context.viewModel.navigateToTab, .dashboard)
    }

    private func makeControlledPersistenceContext(
        assignmentID: Int,
        subjectID: Int
    ) -> (
        repository: ControlledDraftPersistenceRepository,
        viewModel: ReviewSessionViewModel
    ) {
        let assignment = AssignmentSnapshot(
            id: assignmentID,
            subjectID: subjectID,
            subjectType: .radical,
            srsStage: 3,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: subjectID,
            object: "radical",
            characters: "入",
            slug: "enter",
            level: 2,
            meanings: [MeaningSnapshot(meaning: "Enter", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let repository = ControlledDraftPersistenceRepository(assignments: [assignment])
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        let viewModel = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        return (repository, viewModel)
    }

    func test_relaunch_fromFeedback_restoresStableLastAnswerAndUndo() async throws {
        let assignment = AssignmentSnapshot(
            id: 502,
            subjectID: 5_002,
            subjectType: .radical,
            srsStage: 3,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "radical",
            characters: "口",
            slug: "mouth",
            level: 2,
            meanings: [MeaningSnapshot(meaning: "Mouth", primary: true, acceptedAnswer: true)],
            readings: []
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        sut.userAnswer = "Mouth"
        await sut.submitCurrentAnswer()
        let originalRecord = try XCTUnwrap(sut.attemptHistory.first)

        let restored = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await restored.load()

        XCTAssertEqual(restored.state, .ready)
        XCTAssertEqual(restored.phase, .feedback)
        XCTAssertEqual(restored.lastAnswerCorrect, true)
        XCTAssertEqual(restored.userAnswer, "Mouth")
        XCTAssertEqual(restored.attemptHistory.map(\.id), [originalRecord.id])
        XCTAssertTrue(restored.canUndo)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
    }

    func test_relaunch_whenMutationJournalAdvancedBeyondSession_restoresAuthoritativeReconciliation() async throws {
        let completionTime = Date(timeIntervalSince1970: 1_777_050_000.25)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(id: 5_020, completionTime: completionTime)
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5,
            now: { completionTime }
        )

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let prepared = try await reviewRepository.prepareReviewMutation(
            ReviewMutationPayload(
                assignmentID: pending.assignmentID,
                subjectID: pending.subjectID,
                subjectType: pending.subjectType,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers,
                createdAt: pending.updatedAt
            )
        )
        let originalRecordID = try XCTUnwrap(sut.attemptHistory.first?.id)

        reviewRepository.reviewMutations[assignment.id] = prepared.transitioning(
            to: .reconciliationRequired,
            statusMessage: "Fixture stopped after the outbound boundary.",
            updatedAt: completionTime.addingTimeInterval(1)
        )

        let restored = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5,
            now: { completionTime.addingTimeInterval(2) }
        )
        await restored.load()

        guard case .reconciliationRequired(let message) = restored.state else {
            XCTFail("The mutation journal must override an older feedback snapshot")
            return
        }
        XCTAssertEqual(message, "Fixture stopped after the outbound boundary.")
        XCTAssertEqual(restored.attemptHistory.first?.id, originalRecordID)
        XCTAssertEqual(restored.phase, .feedback)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
    }

    func test_checkStatus_whenFixtureProvesAcceptance_finalizesLocallyWithoutPost() async throws {
        let completionTime = Date(timeIntervalSince1970: 1_777_100_000.25)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(id: 503, completionTime: completionTime)
        let pending = makeCompletedPending(assignment: assignment, subject: subject, completedAt: completionTime)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            createdAt: completionTime
        )
        let ambiguous = ReviewMutationSnapshot(
            payload: payload,
            phase: .reconciliationRequired,
            statusMessage: "Response lost",
            updatedAt: completionTime
        )
        let remoteReview = Review(
            id: 0,
            object: "review",
            url: "",
            dataUpdatedAt: completionTime,
            data: ReviewData(
                createdAt: completionTime,
                assignmentID: assignment.id,
                subjectID: subject.id,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 3,
                endingSRSStage: 4,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0
            )
        )
        let accepted = ambiguous.transitioning(
            to: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(review: remoteReview, updatedAssignment: nil),
            updatedAt: completionTime
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = pending
        reviewRepository.reviewMutations[assignment.id] = ambiguous
        reviewRepository.mutationReconciliationResults = [.accepted(accepted)]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        await sut.checkSubmissionStatus()
        await sut.next()

        XCTAssertEqual(sut.state, .complete)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
        XCTAssertNil(reviewRepository.pendingReviews[assignment.id])
        XCTAssertNil(reviewRepository.reviewMutations[assignment.id])
    }

    func test_checkStatus_whenAcceptedResultDoesNotMatchPayload_retainsUncertainMutation() async throws {
        let completionTime = Date(timeIntervalSince1970: 1_777_150_000.25)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 513,
            completionTime: completionTime
        )
        let pending = makeCompletedPending(
            assignment: assignment,
            subject: subject,
            completedAt: completionTime
        )
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
            incorrectReadingAnswers: pending.incorrectReadingAnswers,
            createdAt: completionTime
        )
        let ambiguous = ReviewMutationSnapshot(
            payload: payload,
            phase: .reconciliationRequired,
            statusMessage: "Response lost",
            updatedAt: completionTime
        )
        let corruptAccepted = ambiguous.transitioning(
            to: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: makeReview(
                    assignmentID: assignment.id,
                    subjectID: subject.id + 1,
                    createdAt: completionTime,
                    incorrectMeaningAnswers: pending.incorrectMeaningAnswers
                ),
                updatedAssignment: nil
            ),
            updatedAt: completionTime
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = pending
        reviewRepository.reviewMutations[assignment.id] = ambiguous
        reviewRepository.mutationReconciliationResults = [.accepted(corruptAccepted)]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        await sut.checkSubmissionStatus()

        guard case .reconciliationRequired(let message) = sut.state else {
            XCTFail("A mismatched accepted result must remain reconciliation-only")
            return
        }
        XCTAssertEqual(message, "Response lost")
        XCTAssertEqual(sut.pendingSubmissionActionTitle, "Check Status")
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], pending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], ambiguous)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
    }

    func test_checkStatus_whenFixtureProvesNotAccepted_enablesOneFrozenExplicitRetry() async throws {
        let completionTime = Date(timeIntervalSince1970: 1_777_200_000.375)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(id: 504, completionTime: completionTime)
        let pending = makeCompletedPending(assignment: assignment, subject: subject, completedAt: completionTime)
        let payload = ReviewMutationPayload(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            createdAt: completionTime
        )
        let ambiguous = ReviewMutationSnapshot(
            payload: payload,
            phase: .reconciliationRequired,
            statusMessage: "Response lost",
            updatedAt: completionTime
        )
        let retryable = ambiguous.transitioning(
            to: .retryable,
            statusMessage: "Fixture read proved this payload was not accepted.",
            updatedAt: completionTime
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = pending
        reviewRepository.reviewMutations[assignment.id] = ambiguous
        reviewRepository.mutationReconciliationResults = [.notAccepted(retryable)]
        reviewRepository.mockReview = Review(
            id: 0,
            object: "review",
            url: "",
            dataUpdatedAt: completionTime,
            data: ReviewData(
                createdAt: completionTime,
                assignmentID: assignment.id,
                subjectID: subject.id,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 3,
                endingSRSStage: 4,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0
            )
        )
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        await sut.checkSubmissionStatus()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)
        guard case .pendingSubmission = sut.state else {
            XCTFail("Authoritative non-acceptance should enable an explicit retry")
            return
        }

        await sut.next()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)
        XCTAssertEqual(reviewRepository.submitReviewCalls[0].createdAt, completionTime)
        XCTAssertEqual(sut.state, .complete)
    }

    func test_relaunch_fromLocalSaveFailure_restoresDraftAndFailureWithoutInventingAttempt() async {
        let completionTime = Date(timeIntervalSince1970: 1_777_300_000)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(id: 505, completionTime: completionTime)
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.persistReviewAnswerError = NSError(
            domain: "ReviewSessionViewModelTests",
            code: 44,
            userInfo: [NSLocalizedDescriptionKey: "Storage unavailable."]
        )
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()

        let restored = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await restored.load()

        XCTAssertEqual(restored.state, .ready)
        XCTAssertEqual(restored.phase, .answering)
        XCTAssertEqual(restored.userAnswer, "Speech")
        XCTAssertEqual(restored.submissionError, "Answer couldn’t be saved. Storage unavailable. Try again.")
        XCTAssertTrue(restored.attemptHistory.isEmpty)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
    }

    func test_relaunch_restoresWrapUpBoundaryAndCancellation() async {
        let now = Date(timeIntervalSince1970: 1_777_350_000)
        let (first, firstSubject) = makeRecoveryAssignmentAndSubject(id: 507, completionTime: now)
        let (second, secondSubject) = makeRecoveryAssignmentAndSubject(id: 508, completionTime: now)
        reviewRepository.mockAssignments = [first, second]
        subjectRepository.subjectsByID = [firstSubject.id: firstSubject, secondSubject.id: secondSubject]
        subjectRelationsRepository.subjectsByID = subjectRepository.subjectsByID

        await sut.load()
        reviewRepository.saveReviewSessionError = NSError(
            domain: "ReviewSessionViewModelTests",
            code: 43,
            userInfo: [NSLocalizedDescriptionKey: "Storage unavailable."]
        )
        await sut.setWrapUpEnabled(true)
        XCTAssertFalse(sut.isWrapUpEnabled)
        XCTAssertTrue(sut.sessionPersistenceNotice?.contains("Wrap Up couldn’t be saved") == true)

        reviewRepository.saveReviewSessionError = nil
        await sut.setWrapUpEnabled(true)

        var restored = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await restored.load()

        XCTAssertTrue(restored.isWrapUpEnabled)
        XCTAssertEqual(restored.wrapUpRemainingCount, 2)

        await restored.setWrapUpEnabled(false)
        restored = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await restored.load()

        XCTAssertFalse(restored.isWrapUpEnabled)
        XCTAssertEqual(restored.wrapUpRemainingCount, 0)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
    }

    func test_load_whenSessionVersionIsUnsupported_failsVisiblyWithoutPostingMutation() async {
        let completionTime = Date(timeIntervalSince1970: 1_777_400_000)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(id: 506, completionTime: completionTime)
        let pending = makeCompletedPending(assignment: assignment, subject: subject, completedAt: completionTime)
        let mutation = ReviewMutationSnapshot.prepared(
            ReviewMutationPayload(
                assignmentID: assignment.id,
                subjectID: subject.id,
                subjectType: assignment.subjectType.rawValue,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0,
                createdAt: completionTime
            ),
            updatedAt: completionTime
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = pending
        reviewRepository.reviewMutations[assignment.id] = mutation
        reviewRepository.reviewSessionSnapshot = .empty(version: 99)
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()

        guard case .failed(let message) = sut.state else {
            XCTFail("Unsupported restoration data must be visible")
            return
        }
        XCTAssertTrue(message.contains("version 99"))
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], mutation)
        XCTAssertTrue(reviewRepository.submitReviewCalls.isEmpty)
    }

    private func makeRecoveryViewModel(at now: Date) -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { now }
        )
    }

    private func makeRecoveryAssignmentAndSubject(
        id: Int,
        completionTime: Date
    ) -> (AssignmentSnapshot, SubjectSnapshot) {
        let assignment = AssignmentSnapshot(
            id: id,
            subjectID: id + 10_000,
            subjectType: .radical,
            srsStage: 3,
            availableAt: completionTime,
            unlockedAt: completionTime,
            startedAt: completionTime,
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "radical",
            characters: "言",
            slug: "speech",
            level: 3,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        return (assignment, subject)
    }

    private func replacingCurrentItem(
        in snapshot: ReviewSessionSnapshot,
        with currentItem: ReviewSessionQueueEntrySnapshot
    ) -> ReviewSessionSnapshot {
        ReviewSessionSnapshot(
            version: snapshot.version,
            state: snapshot.state,
            stateMessage: snapshot.stateMessage,
            phase: snapshot.phase,
            queuePolicy: snapshot.queuePolicy,
            currentItem: currentItem,
            currentPromptSource: snapshot.currentPromptSource,
            unseenQueue: snapshot.unseenQueue,
            activeQueue: snapshot.activeQueue,
            readyOrder: snapshot.readyOrder,
            delayedOrder: snapshot.delayedOrder,
            sessionItems: snapshot.sessionItems,
            stepCount: snapshot.stepCount,
            userAnswer: snapshot.userAnswer,
            lastAnswerCorrect: snapshot.lastAnswerCorrect,
            answerFeedbackHint: snapshot.answerFeedbackHint,
            submissionError: snapshot.submissionError,
            retryAvailableAt: snapshot.retryAvailableAt,
            pendingCommitAssignmentID: snapshot.pendingCommitAssignmentID,
            attemptHistory: snapshot.attemptHistory,
            undo: snapshot.undo,
            canUndo: snapshot.canUndo,
            isRetryingUndoPersistence: snapshot.isRetryingUndoPersistence,
            isWrapUpEnabled: snapshot.isWrapUpEnabled,
            wrapUpRemainingCount: snapshot.wrapUpRemainingCount,
            timerModeEnabled: snapshot.timerModeEnabled,
            pendingHalfCompletionCount: snapshot.pendingHalfCompletionCount,
            pronunciationRandomOffset: snapshot.pronunciationRandomOffset,
            queueRandomState: snapshot.queueRandomState,
            localResourceBundle: snapshot.localResourceBundle,
            savedAt: snapshot.savedAt
        )
    }

    private enum CooldownContextCorruption {
        case staleAttemptTimestamp
        case unexpectedFeedbackHint
        case nonGradedFeedbackHint
        case wrongQuestionTypeFeedbackHint
        case enabledWrapUpBoundary
        case disabledWrapUpBoundary
    }

    private func assertInvalidCooldownSupplementaryContext(
        _ corruption: CooldownContextCorruption
    ) async throws {
        let now = Date(timeIntervalSince1970: 3_125)
        let (assignment, subject) = makeRecoveryAssignmentAndSubject(
            id: 41_210,
            completionTime: now
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.submitReviewError = NetworkError.rateLimited(retryAfter: 5)
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        sut = makeRecoveryViewModel(at: now)
        await sut.load()
        await sut.setWrapUpEnabled(true)
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        await sut.next()

        let savedSession = try XCTUnwrap(reviewRepository.reviewSessionSnapshot)
        let corruptedSession: ReviewSessionSnapshot
        switch corruption {
        case .staleAttemptTimestamp:
            let staleAttempts = savedSession.attemptHistory.map { attempt in
                ReviewAttemptSnapshot(
                    id: attempt.id,
                    assignmentID: attempt.assignmentID,
                    subjectID: attempt.subjectID,
                    characters: attempt.characters,
                    subjectMeaning: attempt.subjectMeaning,
                    questionType: attempt.questionType,
                    userAnswer: attempt.userAnswer,
                    wasCorrect: attempt.wasCorrect,
                    timestamp: attempt.timestamp.addingTimeInterval(-1),
                    startingSRSStage: attempt.startingSRSStage,
                    endingSRSStage: attempt.endingSRSStage
                )
            }
            corruptedSession = replacingCooldownDisplay(
                in: savedSession,
                attemptHistory: staleAttempts
            )
        case .unexpectedFeedbackHint:
            corruptedSession = replacingCooldownDisplay(
                in: savedSession,
                answerFeedbackHint: "Unexpected graded-answer hint"
            )
        case .nonGradedFeedbackHint:
            corruptedSession = replacingCooldownDisplay(
                in: savedSession,
                answerFeedbackHint: "WaniKani is looking for the meaning, not the reading. Try the meaning again."
            )
        case .wrongQuestionTypeFeedbackHint:
            corruptedSession = replacingCooldownDisplay(
                in: savedSession,
                answerFeedbackHint: "Use the small kana (ゃ, ゅ, or ょ) in this reading."
            )
        case .enabledWrapUpBoundary:
            corruptedSession = replacingCooldownDisplay(
                in: savedSession,
                isWrapUpEnabled: true,
                wrapUpRemainingCount: 11
            )
        case .disabledWrapUpBoundary:
            corruptedSession = replacingCooldownDisplay(
                in: savedSession,
                isWrapUpEnabled: false,
                wrapUpRemainingCount: 1
            )
        }
        reviewRepository.reviewSessionSnapshot = corruptedSession

        let frozenPending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        let frozenMutation = try XCTUnwrap(reviewRepository.reviewMutations[assignment.id])
        let queueAttemptsBeforeRelaunch = reviewRepository.startReviewSessionAttemptCount
        let submissionAttemptsBeforeRelaunch = reviewRepository.submitReviewCalls.count
        let subjectBatchCallsBeforeRelaunch = subjectRelationsRepository.fetchSubjectDetailsCalls
        let subjectFallbackCallsBeforeRelaunch = subjectRepository.fetchSubjectDetailCalls

        let relaunched = makeRecoveryViewModel(at: now)
        await relaunched.load()

        guard case .pendingSubmission = relaunched.state else {
            XCTFail("The validated mutation card must survive corrupt supplementary context")
            return
        }
        if case .staleAttemptTimestamp = corruption {
            XCTAssertNil(relaunched.prompt)
        } else {
            XCTAssertNotNil(relaunched.prompt)
        }
        XCTAssertNil(relaunched.cooldownAnswerContext)
        XCTAssertEqual(relaunched.cooldownLastAnswers.count, 1)
        XCTAssertEqual(relaunched.retryAvailableAt, Date(timeIntervalSince1970: 3_130))
        XCTAssertEqual(reviewRepository.startReviewSessionAttemptCount, queueAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, submissionAttemptsBeforeRelaunch)
        XCTAssertEqual(reviewRepository.reviewSessionSnapshot, corruptedSession)
        XCTAssertEqual(reviewRepository.pendingReviews[assignment.id], frozenPending)
        XCTAssertEqual(reviewRepository.reviewMutations[assignment.id], frozenMutation)
        XCTAssertEqual(subjectRelationsRepository.fetchSubjectDetailsCalls, subjectBatchCallsBeforeRelaunch)
        XCTAssertEqual(subjectRepository.fetchSubjectDetailCalls, subjectFallbackCallsBeforeRelaunch)
    }

    private func replacingCooldownDisplay(
        in snapshot: ReviewSessionSnapshot,
        version: Int? = nil,
        userAnswer: String? = nil,
        attemptHistory: [ReviewAttemptSnapshot]? = nil,
        answerFeedbackHint: String? = nil,
        isWrapUpEnabled: Bool? = nil,
        wrapUpRemainingCount: Int? = nil,
        retryAvailableAt: Date? = nil,
        pendingCommitAssignmentID: Int? = nil,
        localResourceBundle: ReviewSessionLocalResourceBundle? = nil,
        preservesLocalResourceBundle: Bool = true
    ) -> ReviewSessionSnapshot {
        ReviewSessionSnapshot(
            version: version ?? snapshot.version,
            state: snapshot.state,
            stateMessage: snapshot.stateMessage,
            phase: snapshot.phase,
            queuePolicy: snapshot.queuePolicy,
            currentItem: snapshot.currentItem,
            currentPromptSource: snapshot.currentPromptSource,
            unseenQueue: snapshot.unseenQueue,
            activeQueue: snapshot.activeQueue,
            readyOrder: snapshot.readyOrder,
            delayedOrder: snapshot.delayedOrder,
            sessionItems: snapshot.sessionItems,
            stepCount: snapshot.stepCount,
            userAnswer: userAnswer ?? snapshot.userAnswer,
            lastAnswerCorrect: snapshot.lastAnswerCorrect,
            answerFeedbackHint: answerFeedbackHint ?? snapshot.answerFeedbackHint,
            submissionError: snapshot.submissionError,
            retryAvailableAt: retryAvailableAt ?? snapshot.retryAvailableAt,
            pendingCommitAssignmentID: pendingCommitAssignmentID ?? snapshot.pendingCommitAssignmentID,
            attemptHistory: attemptHistory ?? snapshot.attemptHistory,
            undo: snapshot.undo,
            canUndo: snapshot.canUndo,
            isRetryingUndoPersistence: snapshot.isRetryingUndoPersistence,
            isWrapUpEnabled: isWrapUpEnabled ?? snapshot.isWrapUpEnabled,
            wrapUpRemainingCount: wrapUpRemainingCount ?? snapshot.wrapUpRemainingCount,
            timerModeEnabled: snapshot.timerModeEnabled,
            pendingHalfCompletionCount: snapshot.pendingHalfCompletionCount,
            pronunciationRandomOffset: snapshot.pronunciationRandomOffset,
            localResourceBundle: preservesLocalResourceBundle
                ? (localResourceBundle ?? snapshot.localResourceBundle)
                : nil,
            savedAt: snapshot.savedAt
        )
    }

    private func makeAcceptedRecoveryMutation(
        pending: PendingReviewSnapshot,
        assignment: AssignmentSnapshot,
        subject: SubjectSnapshot,
        now: Date
    ) -> ReviewMutationSnapshot {
        ReviewMutationSnapshot(
            payload: ReviewMutationPayload(
                assignmentID: pending.assignmentID,
                subjectID: pending.subjectID,
                subjectType: pending.subjectType,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers,
                createdAt: pending.updatedAt
            ),
            phase: .accepted,
            acceptedResult: ReviewMutationAcceptedResult(
                review: makeReview(
                    assignmentID: assignment.id,
                    subjectID: subject.id,
                    createdAt: pending.updatedAt,
                    incorrectMeaningAnswers: pending.incorrectMeaningAnswers
                ),
                updatedAssignment: nil
            ),
            updatedAt: now
        )
    }

    private func makeCompletedPending(
        assignment: AssignmentSnapshot,
        subject: SubjectSnapshot,
        completedAt: Date
    ) -> PendingReviewSnapshot {
        PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: subject.id,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: false,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: completedAt
        )
    }

    func test_next_whenFinalSubmissionIsAmbiguous_requiresReconciliationWithoutRepost() async {
        let assignment = AssignmentSnapshot(
            id: 131,
            subjectID: 231,
            subjectType: .radical,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 231,
            object: "radical",
            characters: "言",
            slug: "speech",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        reviewRepository.submitReviewError = NSError(
            domain: "ReviewSessionViewModelTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Connection interrupted"]
        )

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        await sut.next()

        guard case .reconciliationRequired = sut.state else {
            XCTFail("Ambiguous transport must require reconciliation")
            return
        }
        XCTAssertEqual(sut.phase, .feedback)
        XCTAssertEqual(sut.submissionError, "Connection interrupted")
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)

        reviewRepository.submitReviewError = nil
        reviewRepository.mockReview = Review(
            id: 31,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: Date(),
                assignmentID: assignment.id,
                subjectID: subject.id,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )

        await sut.next()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)

        await sut.checkSubmissionStatus()

        guard case .reconciliationRequired = sut.state else {
            XCTFail("An unavailable official status must remain unresolved")
            return
        }
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)
    }

    func test_retrySubmission_whenRateLimited_preservesProgressAndBlocksDuplicateMutationUntilWindowExpires() async {
        var now = Date(timeIntervalSince1970: 2_000)
        let assignment = AssignmentSnapshot(
            id: 133,
            subjectID: 233,
            subjectType: .radical,
            srsStage: 1,
            availableAt: now,
            unlockedAt: now,
            startedAt: now,
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 233,
            object: "radical",
            characters: "言",
            slug: "speech",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.submitReviewError = NetworkError.rateLimited(retryAfter: 3)
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]
        sut = ReviewSessionViewModel(
            reviewSessionRepository: reviewRepository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0,
            now: { now }
        )

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        await sut.next()

        guard case .pendingSubmission = sut.state else {
            XCTFail("A 429 authoritatively rejects the request until retry is eligible")
            return
        }
        XCTAssertEqual(sut.phase, .feedback)
        XCTAssertEqual(sut.attemptHistory.count, 1)
        XCTAssertEqual(sut.retrySecondsRemaining(at: now), 3)
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)

        await sut.retrySubmission()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)
        XCTAssertEqual(sut.attemptHistory.count, 1)

        reviewRepository.submitReviewError = nil
        reviewRepository.mockReview = Review(
            id: 33,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: now,
                assignmentID: assignment.id,
                subjectID: subject.id,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )
        now.addTimeInterval(3)
        await sut.retrySubmission()

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 2)
        XCTAssertEqual(reviewRepository.submitReviewCalls.last?.createdAt, Date(timeIntervalSince1970: 2_000))
        XCTAssertEqual(sut.state, .complete)
        XCTAssertEqual(sut.attemptHistory.count, 1)
        XCTAssertEqual(sut.retrySecondsRemaining(at: now), 0)
    }

    func test_next_afterSuccessfulReviewCommit_enrichesLastAnswersWithSRSChange() async throws {
        let assignment = AssignmentSnapshot(
            id: 132,
            subjectID: 232,
            subjectType: .radical,
            srsStage: 3,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 232,
            object: "radical",
            characters: "言",
            slug: "speech",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Speech", primary: true, acceptedAnswer: true)],
            readings: []
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        subjectRelationsRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        sut.userAnswer = "Speech"
        await sut.submitCurrentAnswer()
        let pending = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        XCTAssertTrue(pending.isComplete)
        reviewRepository.mockReview = Review(
            id: 32,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: pending.updatedAt,
                assignmentID: assignment.id,
                subjectID: subject.id,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 3,
                endingSRSStage: 4,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )

        XCTAssertNil(sut.attemptHistory.first?.srsTransitionText)

        await sut.next()

        XCTAssertEqual(reviewRepository.submitReviewCalls.map(\.assignmentId), [assignment.id])
        XCTAssertEqual(reviewRepository.submitReviewCalls.first?.createdAt, pending.updatedAt)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 1)
        XCTAssertNil(reviewRepository.reviewMutations[assignment.id])

        XCTAssertEqual(sut.attemptHistory.first?.subject.id, subject.id)
        XCTAssertEqual(sut.attemptHistory.first?.srsTransitionText, "Apprentice III → Apprentice IV")
    }

    func test_load_withPersistedHalfCompletion_restoresMissingSideOnly() async {
        let assignment = AssignmentSnapshot(
            id: 14,
            subjectID: 204,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 204,
            object: "kanji",
            characters: "行",
            slug: "go",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Go", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: false,
            readingCompleted: true,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 1,
            updatedAt: Date()
        )
        subjectRepository.subjectsByID = [204: subject]

        await sut.load()

        XCTAssertEqual(sut.state, .ready)
        XCTAssertEqual(sut.prompt?.questionType, .meaning)
        XCTAssertEqual(sut.remainingCount, 1)
    }

    func test_submit_whenHalfCompletionRecountFails_preservesKnownCountAndSurfacesNotice() async {
        let assignment = AssignmentSnapshot(
            id: 14_204,
            subjectID: 14_204,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "kanji",
            characters: "行",
            slug: "go",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Go", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "こう", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        reviewRepository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: false,
            readingCompleted: true,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: Date()
        )
        subjectRepository.subjectsByID = [subject.id: subject]

        await sut.load()
        XCTAssertEqual(sut.pendingHalfCompletionCount, 1)

        reviewRepository.countHalfCompletionsError = FailingActiveQueueRecoveryError.unavailable
        sut.userAnswer = "Go"
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.pendingHalfCompletionCount, 1)
        XCTAssertTrue(sut.sessionPersistenceNotice?.contains("could not be recounted") == true)
        XCTAssertEqual(sut.lastAnswerCorrect, true)

        await sut.persistVisibleSession()
        XCTAssertTrue(sut.sessionPersistenceNotice?.contains("could not be recounted") == true)
    }

    func test_submitUndoNext_pendingHalfCompletionCountUpdatesLive() async {
        let assignment = AssignmentSnapshot(
            id: 15,
            subjectID: 205,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 205,
            object: "kanji",
            characters: "山",
            slug: "mountain",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Mountain", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "さん", primary: true, acceptedAnswer: true, type: "onyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [205: subject]
        reviewRepository.mockReview = Review(
            id: 4,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: Date(),
                assignmentID: assignment.id,
                subjectID: assignment.subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )

        await sut.load()

        // First side completion should create one half-completion.
        if sut.prompt?.questionType == .meaning {
            sut.userAnswer = "Mountain"
        } else {
            sut.userAnswer = "さん"
        }
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.pendingHalfCompletionCount, 1)

        // Undo should remove persisted progress for this untouched item.
        await sut.undo()
        XCTAssertEqual(sut.pendingHalfCompletionCount, 0)

        // Submit again and move to second side.
        if sut.prompt?.questionType == .meaning {
            sut.userAnswer = "Mountain"
        } else {
            sut.userAnswer = "さん"
        }
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.pendingHalfCompletionCount, 1)
        await sut.next()
        XCTAssertEqual(sut.pendingHalfCompletionCount, 1)

        // Finishing second side should make half-completion count drop to 0.
        if sut.prompt?.questionType == .meaning {
            sut.userAnswer = "Mountain"
        } else {
            sut.userAnswer = "さん"
        }
        await sut.submitCurrentAnswer()
        XCTAssertEqual(sut.pendingHalfCompletionCount, 0)
    }

    func test_submit_completeItem_defersCommitUntilNext() async {
        let assignment = AssignmentSnapshot(
            id: 16,
            subjectID: 206,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 206,
            object: "kanji",
            characters: "川",
            slug: "river",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "River", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "かわ", primary: true, acceptedAnswer: true, type: "kunyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [206: subject]
        reviewRepository.mockReview = Review(
            id: 5,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: Date(),
                assignmentID: assignment.id,
                subjectID: assignment.subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )

        await sut.load()
        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)

        for _ in 0..<2 {
            guard sut.state == .ready else {
                XCTFail("Expected ready state while answering both sides")
                return
            }
            if sut.prompt?.questionType == .meaning {
                sut.userAnswer = "River"
            } else {
                sut.userAnswer = "かわ"
            }
            await sut.submitCurrentAnswer()
            XCTAssertEqual(reviewRepository.submitReviewCalls.count, 0)
            await sut.next()
        }

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)
        XCTAssertEqual(reviewRepository.submitReviewCalls.first?.assignmentId, assignment.id)
    }

    func test_restart_afterIncorrectAnswer_preservesIncorrectCountsForFinalSubmit() async throws {
        let answeredAt = Date(timeIntervalSince1970: 4_200)
        sut = makeRecoveryViewModel(at: answeredAt)
        let assignment = AssignmentSnapshot(
            id: 17,
            subjectID: 207,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: answeredAt.addingTimeInterval(-60),
            unlockedAt: answeredAt.addingTimeInterval(-120),
            startedAt: answeredAt.addingTimeInterval(-120),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 207,
            object: "kanji",
            characters: "海",
            slug: "sea",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Sea", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "うみ", primary: true, acceptedAnswer: true, type: "kunyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [207: subject]
        subjectRelationsRepository.subjectsByID = [207: subject]

        await sut.load()
        let first = try XCTUnwrap(sut.prompt)
        sut.userAnswer = first.questionType == .reading ? "ばなな" : "definitely-wrong"
        await sut.submitCurrentAnswer()

        let persisted = try XCTUnwrap(reviewRepository.pendingReviews[assignment.id])
        XCTAssertEqual(persisted.incorrectMeaningAnswers, first.questionType == .meaning ? 1 : 0)
        XCTAssertEqual(persisted.incorrectReadingAnswers, first.questionType == .reading ? 1 : 0)

        // Simulate a process restart with the same saved work.
        sut = makeRecoveryViewModel(at: answeredAt)
        reviewRepository.mockReview = Review(
            id: 6,
            object: "review",
            url: "",
            dataUpdatedAt: nil,
            data: ReviewData(
                createdAt: answeredAt,
                assignmentID: assignment.id,
                subjectID: assignment.subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: persisted.incorrectMeaningAnswers,
                incorrectReadingAnswers: persisted.incorrectReadingAnswers
            )
        )

        await sut.load()

        XCTAssertEqual(sut.phase, .feedback)
        XCTAssertEqual(sut.lastAnswerCorrect, false)
        await sut.next()

        var safety = 0
        while sut.state == .ready && safety < 6 {
            safety += 1
            if sut.prompt?.questionType == .meaning {
                sut.userAnswer = "Sea"
            } else {
                sut.userAnswer = "うみ"
            }
            await sut.submitCurrentAnswer()
            await sut.next()
        }

        XCTAssertEqual(reviewRepository.submitReviewCalls.count, 1)
        let submission = try XCTUnwrap(reviewRepository.submitReviewCalls.first)
        XCTAssertEqual(submission.incorrectMeaningAnswers, persisted.incorrectMeaningAnswers)
        XCTAssertEqual(submission.incorrectReadingAnswers, persisted.incorrectReadingAnswers)
        XCTAssertEqual(submission.createdAt, answeredAt)
        XCTAssertEqual(reviewRepository.acceptedMutationFinalizationAttemptCount, 1)
        XCTAssertNil(reviewRepository.pendingReviews[assignment.id])
        XCTAssertNil(reviewRepository.reviewMutations[assignment.id])
    }

    func test_undo_restoresPromptAndClearsLatestAttempt() async {
        let assignment = AssignmentSnapshot(
            id: 18,
            subjectID: 208,
            subjectType: .kanji,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: 208,
            object: "kanji",
            characters: "火",
            slug: "fire",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Fire", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "ひ", primary: true, acceptedAnswer: true, type: "kunyomi")]
        )
        reviewRepository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [208: subject]

        await sut.load()
        let originalPrompt = sut.prompt
        if sut.prompt?.questionType == .meaning {
            sut.userAnswer = "Fire"
        } else {
            sut.userAnswer = "ひ"
        }
        await sut.submitCurrentAnswer()

        XCTAssertEqual(sut.phase, .feedback)
        XCTAssertEqual(sut.attemptHistory.count, 1)
        XCTAssertTrue(sut.canUndo)

        await sut.undo()

        XCTAssertEqual(sut.phase, .answering)
        XCTAssertEqual(sut.attemptHistory.count, 0)
        XCTAssertFalse(sut.canUndo)
        XCTAssertEqual(sut.prompt, originalPrompt)
    }

    private func makeReview(
        assignmentID: Int,
        subjectID: Int,
        createdAt: Date,
        incorrectMeaningAnswers: Int
    ) -> Review {
        Review(
            id: 610,
            object: "review",
            url: "",
            dataUpdatedAt: createdAt,
            data: ReviewData(
                createdAt: createdAt,
                assignmentID: assignmentID,
                subjectID: subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: incorrectMeaningAnswers,
                incorrectReadingAnswers: 0
            )
        )
    }
}

@MainActor
final class ReviewSessionComplementaryQuestionKindTests: XCTestCase {
    func test_submitCurrentAnswer_whenReadingReceivesMeaning_keepsEditablePromptAndDoesNotGrade() async {
        let context = await makeContext(missingQuestion: .reading)
        let originalPrompt = context.viewModel.prompt
        let originalPending = context.repository.pendingReviews[context.assignment.id]
        let displayedConvertedMeaning = RomajiKanaConverter.convert("room", targetScript: .hiragana)
        context.viewModel.userAnswer = displayedConvertedMeaning

        await context.viewModel.submitCurrentAnswer()

        XCTAssertEqual(context.viewModel.phase, .answering)
        XCTAssertEqual(context.viewModel.prompt, originalPrompt)
        XCTAssertEqual(context.viewModel.userAnswer, displayedConvertedMeaning)
        XCTAssertNil(context.viewModel.lastAnswerCorrect)
        XCTAssertEqual(
            context.viewModel.answerFeedbackHint,
            "WaniKani is looking for the reading, not the meaning. Try the reading again."
        )
        XCTAssertEqual(context.viewModel.answerFeedbackText, "That’s the meaning. Try the Japanese reading.")
        XCTAssertTrue(context.viewModel.attemptHistory.isEmpty)
        XCTAssertFalse(context.viewModel.canUndo)
        XCTAssertEqual(context.repository.persistReviewAnswerAttemptCount, 0)
        XCTAssertEqual(context.repository.pendingReviews[context.assignment.id], originalPending)
        XCTAssertTrue(context.repository.activeQueueItems.isEmpty)
        XCTAssertTrue(context.repository.submitReviewCalls.isEmpty)

        context.viewModel.userAnswer = "へや"
        await context.viewModel.submitCurrentAnswer()

        XCTAssertEqual(context.viewModel.phase, .feedback)
        XCTAssertEqual(context.viewModel.lastAnswerCorrect, true)
        XCTAssertNil(context.viewModel.answerFeedbackHint)
        XCTAssertEqual(context.viewModel.attemptHistory.count, 1)
        XCTAssertEqual(context.repository.persistReviewAnswerAttemptCount, 1)
        XCTAssertEqual(context.repository.pendingReviews[context.assignment.id]?.incorrectReadingAnswers, 0)
    }

    func test_submitCurrentAnswer_whenMeaningReceivesReading_keepsEditablePromptAndDoesNotGrade() async {
        let context = await makeContext(missingQuestion: .meaning)
        let originalPrompt = context.viewModel.prompt
        let originalPending = context.repository.pendingReviews[context.assignment.id]
        context.viewModel.userAnswer = "heya"

        await context.viewModel.submitCurrentAnswer()

        XCTAssertEqual(context.viewModel.phase, .answering)
        XCTAssertEqual(context.viewModel.prompt, originalPrompt)
        XCTAssertEqual(context.viewModel.userAnswer, "heya")
        XCTAssertNil(context.viewModel.lastAnswerCorrect)
        XCTAssertEqual(
            context.viewModel.answerFeedbackHint,
            "WaniKani is looking for the meaning, not the reading. Try the meaning again."
        )
        XCTAssertEqual(context.viewModel.answerFeedbackText, "That’s the reading. Try the English meaning.")
        XCTAssertTrue(context.viewModel.attemptHistory.isEmpty)
        XCTAssertFalse(context.viewModel.canUndo)
        XCTAssertEqual(context.repository.persistReviewAnswerAttemptCount, 0)
        XCTAssertEqual(context.repository.pendingReviews[context.assignment.id], originalPending)
        XCTAssertTrue(context.repository.activeQueueItems.isEmpty)
        XCTAssertTrue(context.repository.submitReviewCalls.isEmpty)

        context.viewModel.userAnswer = "Room"
        await context.viewModel.submitCurrentAnswer()

        XCTAssertEqual(context.viewModel.phase, .feedback)
        XCTAssertEqual(context.viewModel.lastAnswerCorrect, true)
        XCTAssertNil(context.viewModel.answerFeedbackHint)
        XCTAssertEqual(context.viewModel.attemptHistory.count, 1)
        XCTAssertEqual(context.repository.persistReviewAnswerAttemptCount, 1)
        XCTAssertEqual(context.repository.pendingReviews[context.assignment.id]?.incorrectMeaningAnswers, 0)
    }

    func test_submitCurrentAnswer_whenReadingFieldPreservesAmbiguousNMeaning_doesNotPersistOrRequeue() async {
        let context = await makeContext(missingQuestion: .reading, meaning: "Name")
        let originalPrompt = context.viewModel.prompt
        let originalPending = context.repository.pendingReviews[context.assignment.id]
        let displayedAnswer = simulateReadingFieldEntry("name", targetScript: .hiragana)
        context.viewModel.userAnswer = displayedAnswer

        await context.viewModel.submitCurrentAnswer()

        XCTAssertEqual(displayedAnswer, "なめ")
        XCTAssertEqual(context.viewModel.phase, .answering)
        XCTAssertEqual(context.viewModel.prompt, originalPrompt)
        XCTAssertEqual(context.viewModel.userAnswer, displayedAnswer)
        XCTAssertNil(context.viewModel.lastAnswerCorrect)
        XCTAssertEqual(
            context.viewModel.answerFeedbackHint,
            "WaniKani is looking for the reading, not the meaning. Try the reading again."
        )
        XCTAssertEqual(context.viewModel.answerFeedbackText, "That’s the meaning. Try the Japanese reading.")
        XCTAssertTrue(context.viewModel.attemptHistory.isEmpty)
        XCTAssertFalse(context.viewModel.canUndo)
        XCTAssertEqual(context.repository.persistReviewAnswerAttemptCount, 0)
        XCTAssertEqual(context.repository.pendingReviews[context.assignment.id], originalPending)
        XCTAssertTrue(context.repository.activeQueueItems.isEmpty)
        XCTAssertTrue(context.repository.submitReviewCalls.isEmpty)
    }

    private func makeContext(
        missingQuestion: ReviewSessionViewModel.QuestionType,
        meaning: String = "Room"
    ) async -> (
        viewModel: ReviewSessionViewModel,
        repository: MockReviewSessionRepository,
        assignment: AssignmentSnapshot
    ) {
        let repository = MockReviewSessionRepository()
        let subjectRepository = MockSubjectDetailRepository()
        let subjectRelationsRepository = MockSubjectRelationsRepository()
        let studyMaterialRepository = MockStudyMaterialRepository()
        // The saved first answer belongs to this assignment's current interval.
        let answeredAt = Date(timeIntervalSince1970: 1_777_000_000)
        let availableAt = answeredAt.addingTimeInterval(-3_600)
        let assignment = AssignmentSnapshot(
            id: 437,
            subjectID: 4_037,
            subjectType: .vocabulary,
            srsStage: 4,
            availableAt: availableAt,
            unlockedAt: availableAt,
            startedAt: availableAt,
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 9,
            meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        repository.mockAssignments = [assignment]
        repository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: missingQuestion == .reading,
            readingCompleted: missingQuestion == .meaning,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: answeredAt
        )
        subjectRepository.subjectsByID[subject.id] = subject
        subjectRelationsRepository.subjectsByID[subject.id] = subject
        let viewModel = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5,
            now: { answeredAt }
        )

        await viewModel.load()
        XCTAssertEqual(viewModel.state, .ready)
        XCTAssertEqual(viewModel.prompt?.questionType, missingQuestion)

        return (viewModel, repository, assignment)
    }

    private func simulateReadingFieldEntry(
        _ rawInput: String,
        targetScript: RomajiKanaConverter.KanaScript
    ) -> String {
        rawInput.reduce(into: "") { displayedText, character in
            displayedText = RomajiKanaConverter.convert(
                displayedText + String(character),
                targetScript: targetScript,
                finalizeTrailingN: false
            )
        }
    }
}

@MainActor
struct ReviewKanaChartTests {
    @Test("Backspace removes one grapheme and restores the edited draft without grading")
    func backspacePersistsUnicodeDraftWithoutGrading() async throws {
        let context = Context()
        let viewModel = context.makeViewModel()
        await viewModel.load()
        try #require(viewModel.prompt?.questionType == .reading)
        let prompt = viewModel.prompt
        viewModel.appendKana("へやか\u{3099}")

        viewModel.deleteLastKana()
        #expect(viewModel.userAnswer == "へや")
        // Enter through the same guarded boundary as the View's draft onChange.
        await viewModel.persistVisibleSessionFromView()

        let restored = context.makeViewModel()
        await restored.load()
        #expect(restored.userAnswer == "へや")
        #expect(restored.prompt == prompt)
        #expect(restored.prompt?.questionType == .reading)
        #expect(restored.phase == .answering)
        #expect(restored.attemptHistory.isEmpty)
        #expect(context.repository.persistReviewAnswerAttemptCount == 0)
        #expect(context.repository.submitReviewCalls.isEmpty)
    }

    @Test("Backspace is empty-safe and cannot change meaning or feedback answers")
    func backspaceIgnoresEmptyAndNoneditablePrompts() async throws {
        let context = Context()
        let viewModel = context.makeViewModel()
        await viewModel.load()
        try #require(viewModel.prompt?.questionType == .reading)
        viewModel.deleteLastKana()
        #expect(viewModel.userAnswer.isEmpty)
        #expect(context.repository.persistReviewAnswerAttemptCount == 0)

        viewModel.userAnswer = "へや"
        await viewModel.submitCurrentAnswer()
        try #require(viewModel.phase == .feedback)
        let attempts = context.repository.persistReviewAnswerAttemptCount
        viewModel.deleteLastKana()
        #expect(viewModel.userAnswer == "へや")
        #expect(context.repository.persistReviewAnswerAttemptCount == attempts)

        let meaningContext = Context(questionType: .meaning)
        let meaningViewModel = meaningContext.makeViewModel()
        await meaningViewModel.load()
        try #require(meaningViewModel.prompt?.questionType == .meaning)
        meaningViewModel.userAnswer = "Room"
        meaningViewModel.deleteLastKana()
        #expect(meaningViewModel.userAnswer == "Room")
        #expect(meaningContext.repository.persistReviewAnswerAttemptCount == 0)
    }

    @Test("Chart hints use converter spellings for basic, combined, and small kana")
    func chartHintsMatchConverterSpellings() throws {
        let entries = ReviewKanaChartView.groups.flatMap(\.entries)
        for (romaji, kana) in [("ra", "ら"), ("rya", "りゃ"), ("shi", "し"), ("xtsu", "っ"), ("nn", "ん")] {
            let entry = try #require(entries.first { $0.romaji == romaji })
            #expect(entry.kana == kana)
            #expect(RomajiKanaConverter.convert(entry.romaji, targetScript: .hiragana) == kana)
        }
        #expect(Set(entries.map(\.kana)).count == entries.count)
    }

    @Test("Incremental n-family input must retain the prefix until its kana is determined")
    func incrementalNFamilyInputMatchesChartHints() {
        // Regression for premature n conversion. Mirrors the real bridge's
        // per-edit mode rather than converting the finished word in one call.
        for (romaji, expected) in [("na", "な"), ("nya", "にゃ")] {
            let typed = romaji.reduce(into: "") { text, character in
                text = RomajiKanaConverter.convert(
                    text + String(character), targetScript: .hiragana, finalizeTrailingN: false
                )
            }
            #expect(typed == expected, "Typing \(romaji) must insert \(expected)")
        }
    }

    @Test("Explicit chart insertion commits a pending n without grading")
    func chartInsertionCommitsPendingN() async throws {
        let context = Context()
        let viewModel = context.makeViewModel()
        await viewModel.load()
        try #require(viewModel.prompt?.questionType == .reading)
        viewModel.userAnswer = "ほn"
        viewModel.appendKana("や")
        #expect(viewModel.userAnswer == "ほんや")
        #expect(viewModel.phase == .answering)
        #expect(viewModel.attemptHistory.isEmpty)
        #expect(context.repository.persistReviewAnswerAttemptCount == 0)
        #expect(context.repository.submitReviewCalls.isEmpty)
    }

    @MainActor
    private struct Context {
        let repository = MockReviewSessionRepository()
        let subjects = MockSubjectDetailRepository()
        let relations = MockSubjectRelationsRepository()
        let materials = MockStudyMaterialRepository()

        init(questionType: ReviewSessionViewModel.QuestionType = .reading) {
            let assignment = AssignmentSnapshot(
                id: 445, subjectID: 4_045, subjectType: .vocabulary, srsStage: 4,
                availableAt: Date(), unlockedAt: Date(), startedAt: Date(),
                passedAt: nil, burnedAt: nil, hidden: false
            )
            let subject = SubjectSnapshot(
                id: assignment.subjectID, object: "vocabulary", characters: "部屋",
                slug: "room", level: 9,
                meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
            )
            repository.mockAssignments = [assignment]
            repository.pendingReviews[assignment.id] = PendingReviewSnapshot(
                assignmentID: assignment.id, subjectID: subject.id, subjectType: "vocabulary",
                hasReadings: true, meaningCompleted: questionType == .reading,
                readingCompleted: questionType == .meaning,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: Date()
            )
            subjects.subjectsByID[subject.id] = subject
            relations.subjectsByID[subject.id] = subject
        }

        func makeViewModel() -> ReviewSessionViewModel {
            ReviewSessionViewModel(
                reviewSessionRepository: repository, subjectDetailRepository: subjects,
                subjectRelationsRepository: relations, studyMaterialRepository: materials, reviewTTL: 5
            )
        }
    }
}

@MainActor
struct ReviewSessionAuxiliaryMeaningTests {
    @Test("Whitelist and user-synonym meanings grade correct through distinct sources")
    func acceptedAuxiliarySourcesGradeCorrect() async throws {
        let whitelistContext = await makeContext()
        whitelistContext.viewModel.userAnswer = " chamber,. "

        await whitelistContext.viewModel.submitCurrentAnswer()

        #expect(whitelistContext.viewModel.phase == .feedback)
        #expect(whitelistContext.viewModel.lastAnswerCorrect == true)
        #expect(whitelistContext.viewModel.prompt?.subjectMeaning == "Room")
        #expect(whitelistContext.viewModel.attemptHistory.count == 1)
        #expect(whitelistContext.repository.persistReviewAnswerAttemptCount == 1)
        #expect(whitelistContext.repository.pendingReviews[whitelistContext.assignment.id]?.meaningCompleted == true)

        let synonymContext = await makeContext()
        synonymContext.studyMaterialRepository.materialsBySubjectID[synonymContext.subject.id] = StudyMaterialSnapshot(
            subjectID: synonymContext.subject.id,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Den"],
            updatedAt: Date(timeIntervalSince1970: 4_038)
        )
        synonymContext.viewModel.userAnswer = " den,. "

        await synonymContext.viewModel.submitCurrentAnswer()

        #expect(synonymContext.viewModel.phase == .feedback)
        #expect(synonymContext.viewModel.lastAnswerCorrect == true)
        #expect(synonymContext.viewModel.prompt?.subjectMeaning == "Room")
        #expect(synonymContext.viewModel.attemptHistory.count == 1)
        #expect(synonymContext.repository.persistReviewAnswerAttemptCount == 1)
        #expect(synonymContext.repository.pendingReviews[synonymContext.assignment.id]?.meaningCompleted == true)
    }

    @Test("Blacklisted meaning grades incorrect, pairs its requeue, and remains undoable")
    func blacklistedMeaningGradesIncorrectRequeuesPairAndUndoes() async throws {
        let context = await makeContext()
        let originalPrompt = context.viewModel.prompt
        let originalPending = context.repository.pendingReviews[context.assignment.id]
        let originalRemainingCount = context.viewModel.remainingCount
        context.viewModel.userAnswer = " space,. "

        await context.viewModel.submitCurrentAnswer()

        #expect(context.viewModel.phase == .feedback)
        #expect(context.viewModel.prompt == originalPrompt)
        #expect(context.viewModel.userAnswer == " space,. ")
        #expect(context.viewModel.lastAnswerCorrect == false)
        #expect(context.viewModel.answerCorrection == nil)
        #expect(
            context.viewModel.answerFeedbackHint ==
                "That meaning is not accepted. Try another meaning."
        )
        #expect(context.viewModel.attemptHistory.count == 1)
        #expect(context.viewModel.attemptHistory.last?.wasCorrect == false)
        #expect(context.viewModel.canUndo)
        #expect(context.viewModel.remainingCount > originalRemainingCount)
        #expect(context.repository.persistReviewAnswerAttemptCount == 1)
        #expect(context.repository.pendingReviews[context.assignment.id]?.meaningCompleted == false)
        #expect(context.repository.pendingReviews[context.assignment.id]?.readingCompleted == true)
        #expect(context.repository.pendingReviews[context.assignment.id]?.incorrectMeaningAnswers == 1)
        #expect(
            Set(context.repository.activeQueueItems.keys) == [
                "\(context.assignment.id)-Meaning",
                "\(context.assignment.id)-Reading"
            ]
        )
        #expect(context.repository.reviewMutations.isEmpty)
        #expect(context.repository.submitReviewCalls.isEmpty)

        await context.viewModel.undo()

        #expect(context.viewModel.phase == .answering)
        #expect(context.viewModel.prompt == originalPrompt)
        #expect(context.viewModel.userAnswer.isEmpty)
        #expect(context.viewModel.lastAnswerCorrect == nil)
        #expect(context.viewModel.answerCorrection == nil)
        #expect(context.viewModel.answerFeedbackHint == nil)
        #expect(context.viewModel.attemptHistory.isEmpty)
        #expect(context.viewModel.canUndo == false)
        #expect(context.viewModel.remainingCount == originalRemainingCount)
        #expect(context.repository.persistReviewAnswerAttemptCount == 1)
        #expect(context.repository.persistReviewUndoAttemptCount == 1)
        #expect(context.repository.pendingReviews[context.assignment.id] == originalPending)
        #expect(context.repository.activeQueueItems.isEmpty)
        #expect(context.repository.reviewMutations.isEmpty)
        #expect(context.repository.submitReviewCalls.isEmpty)
    }

    @Test("Restored blacklist attempt preserves its graded payload without duplicate submission")
    func blacklistedMeaningRestoresIncorrectAttemptAndPreparedPayloadIdempotently() async throws {
        let context = await makeContext()
        context.viewModel.userAnswer = "Space"
        await context.viewModel.submitCurrentAnswer()
        let persisted = try #require(context.repository.reviewSessionSnapshot)
        #expect(persisted.phase == ReviewSessionViewModel.ReviewPhase.feedback.rawValue)
        #expect(persisted.userAnswer == "Space")
        #expect(persisted.lastAnswerCorrect == false)
        #expect(persisted.answerFeedbackHint == "That meaning is not accepted. Try another meaning.")
        #expect(persisted.attemptHistory.count == 1)
        #expect(persisted.undo != nil)
        #expect(persisted.canUndo)

        let restored = ReviewSessionViewModel(
            reviewSessionRepository: context.repository,
            subjectDetailRepository: context.subjectRepository,
            subjectRelationsRepository: context.subjectRelationsRepository,
            studyMaterialRepository: context.studyMaterialRepository,
            reviewTTL: 5
        )
        await restored.load()

        #expect(restored.phase == .feedback)
        #expect(restored.prompt == context.viewModel.prompt)
        #expect(restored.userAnswer == "Space")
        #expect(restored.lastAnswerCorrect == false)
        #expect(restored.answerCorrection == nil)
        #expect(restored.answerFeedbackHint == "That meaning is not accepted. Try another meaning.")
        #expect(restored.attemptHistory.count == 1)
        #expect(restored.attemptHistory.last?.wasCorrect == false)
        #expect(restored.canUndo)
        #expect(context.repository.persistReviewAnswerAttemptCount == 1)
        #expect(context.repository.pendingReviews[context.assignment.id]?.incorrectMeaningAnswers == 1)
        #expect(context.repository.activeQueueItems.count == 2)
        #expect(context.repository.reviewMutations.isEmpty)
        #expect(context.repository.submitReviewCalls.isEmpty)

        await restored.next()
        // An incorrect answer requeues both sides. The first retry can be
        // the reading even though the original half completion is retained.
        let repeatsReading = restored.prompt?.questionType == .reading
        if repeatsReading {
            restored.userAnswer = "へや"
            await restored.submitCurrentAnswer()
            #expect(restored.lastAnswerCorrect == true)
            #expect(context.repository.pendingReviews[context.assignment.id]?.meaningCompleted == false)
            #expect(context.repository.reviewMutations.isEmpty)
            #expect(context.repository.submitReviewCalls.isEmpty)
            await restored.next()
        }
        try #require(restored.prompt?.questionType == .meaning)
        restored.userAnswer = "Room"
        await restored.submitCurrentAnswer()

        #expect(restored.phase == .feedback)
        #expect(restored.lastAnswerCorrect == true)
        #expect(restored.answerCorrection == nil)
        #expect(restored.answerFeedbackHint == nil)
        let expectedAttempts = repeatsReading ? 3 : 2
        #expect(restored.attemptHistory.count == expectedAttempts)
        #expect(context.repository.persistReviewAnswerAttemptCount == expectedAttempts)
        #expect(context.repository.pendingReviews[context.assignment.id]?.meaningCompleted == true)
        #expect(context.repository.pendingReviews[context.assignment.id]?.incorrectMeaningAnswers == 1)

        context.repository.terminateBeforeReviewTransport = true
        await restored.next()

        let prepared = try #require(context.repository.reviewMutations[context.assignment.id])
        #expect(prepared.phase == .prepared)
        #expect(prepared.payload.incorrectMeaningAnswers == 1)
        #expect(prepared.payload.incorrectReadingAnswers == 0)
        #expect(context.repository.submitReviewCalls.isEmpty)

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: context.repository,
            subjectDetailRepository: context.subjectRepository,
            subjectRelationsRepository: context.subjectRelationsRepository,
            studyMaterialRepository: context.studyMaterialRepository,
            reviewTTL: 5
        )
        await relaunched.load()
        context.repository.terminateBeforeReviewTransport = true
        await relaunched.next()

        #expect(context.repository.reviewMutations[context.assignment.id] == prepared)
        #expect(context.repository.submitReviewCalls.isEmpty)
    }

    @Test("Relaunched blacklist Undo restores the original durable pending timestamp")
    func relaunchedBlacklistUndoRestoresOriginalPendingTimestamp() async throws {
        let context = await makeContext()
        let originalPending = try #require(context.repository.pendingReviews[context.assignment.id])
        context.viewModel.userAnswer = "Space"
        await context.viewModel.submitCurrentAnswer()

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: context.repository,
            subjectDetailRepository: context.subjectRepository,
            subjectRelationsRepository: context.subjectRelationsRepository,
            studyMaterialRepository: context.studyMaterialRepository,
            reviewTTL: 5
        )
        await relaunched.load()
        await relaunched.undo()

        #expect(context.repository.pendingReviews[context.assignment.id] == originalPending)
        #expect(context.repository.persistReviewUndoAttemptCount == 1)
        #expect(relaunched.phase == .answering)
        #expect(relaunched.canUndo == false)
    }

    @Test("Version-one progress without pending timestamp remains decodable")
    func legacyProgressWithoutPendingTimestampDecodes() throws {
        let legacyJSON = """
        {
          "assignmentID": 438,
          "subjectID": 4038,
          "subjectType": "vocabulary",
          "incorrectMeaningAnswers": 0,
          "incorrectReadingAnswers": 0,
          "meaningCorrect": false,
          "readingCorrect": true,
          "hasReadings": true
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(
            ReviewSessionProgressSnapshot.self,
            from: legacyJSON
        )

        #expect(decoded.assignmentID == 438)
        #expect(decoded.pendingUpdatedAt == nil)
    }

    @Test("Unknown auxiliary types remain ordinary graded incorrect answers")
    func unknownAuxiliaryTypeFailsClosed() async throws {
        let context = await makeContext()
        context.viewModel.userAnswer = "Area"

        await context.viewModel.submitCurrentAnswer()

        #expect(context.viewModel.phase == .feedback)
        #expect(context.viewModel.lastAnswerCorrect == false)
        #expect(context.viewModel.answerCorrection == nil)
        #expect(context.viewModel.attemptHistory.count == 1)
        #expect(context.repository.persistReviewAnswerAttemptCount == 1)
        #expect(context.repository.pendingReviews[context.assignment.id]?.incorrectMeaningAnswers == 1)
        #expect(context.repository.activeQueueItems.isEmpty == false)
        #expect(context.repository.reviewMutations.isEmpty)
        #expect(context.repository.submitReviewCalls.isEmpty)
    }

    @Test("A synonym lookup failure preserves the answer and never grades it")
    func synonymLookupFailurePreservesUngradedAnswerForRetry() async throws {
        let context = await makeContext()
        let originalPending = context.repository.pendingReviews[context.assignment.id]
        context.studyMaterialRepository.materialsBySubjectID[context.subject.id] = StudyMaterialSnapshot(
            subjectID: context.subject.id,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Den"],
            updatedAt: Date(timeIntervalSince1970: 4_038)
        )
        context.studyMaterialRepository.error = NSError(
            domain: "ReviewSessionAuxiliaryMeaningTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Synonyms unavailable."]
        )
        context.viewModel.userAnswer = "Den"

        await context.viewModel.submitCurrentAnswer()

        #expect(context.viewModel.phase == .answering)
        #expect(context.viewModel.userAnswer == "Den")
        #expect(context.viewModel.lastAnswerCorrect == nil)
        #expect(context.viewModel.submissionError?.contains("saved synonyms are unavailable") == true)
        #expect(context.viewModel.answerSubmissionActionTitle == "Retry Check")
        #expect(context.viewModel.attemptHistory.isEmpty)
        #expect(context.viewModel.canUndo == false)
        #expect(context.repository.persistReviewAnswerAttemptCount == 0)
        #expect(context.repository.pendingReviews[context.assignment.id] == originalPending)
        #expect(context.repository.activeQueueItems.isEmpty)
        #expect(context.repository.reviewMutations.isEmpty)
        #expect(context.repository.submitReviewCalls.isEmpty)

        context.studyMaterialRepository.error = nil
        await context.viewModel.submitCurrentAnswer()

        #expect(context.viewModel.phase == .feedback)
        #expect(context.viewModel.lastAnswerCorrect == true)
        #expect(context.viewModel.submissionError == nil)
        #expect(context.viewModel.attemptHistory.count == 1)
        #expect(context.repository.persistReviewAnswerAttemptCount == 1)
        #expect(context.repository.pendingReviews[context.assignment.id]?.meaningCompleted == true)
        #expect(context.repository.submitReviewCalls.isEmpty)
    }

    @Test("A correct reading does not depend on user-synonym storage")
    func correctReadingGradesWhenSynonymStorageIsUnavailable() async throws {
        let context = await makeContext(questionType: .reading)
        context.studyMaterialRepository.error = NSError(
            domain: "ReviewSessionAuxiliaryMeaningTests",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey: "Synonyms unavailable."]
        )
        context.viewModel.userAnswer = "へや"

        await context.viewModel.submitCurrentAnswer()

        #expect(context.viewModel.phase == .feedback)
        #expect(context.viewModel.lastAnswerCorrect == true)
        #expect(context.viewModel.submissionError == nil)
        #expect(context.viewModel.attemptHistory.count == 1)
        #expect(context.repository.persistReviewAnswerAttemptCount == 1)
        #expect(context.repository.pendingReviews[context.assignment.id]?.readingCompleted == true)
        #expect(context.repository.submitReviewCalls.isEmpty)
    }

    @Test(
        "Authoritative server meanings do not depend on user-synonym storage",
        arguments: ["Room", "Chamber"]
    )
    func authoritativeServerMeaningGradesWhenSynonymStorageIsUnavailable(
        answer: String
    ) async throws {
        let context = await makeContext(
            studyMaterialError: NSError(
                domain: "ReviewSessionAuxiliaryMeaningTests",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Synonyms unavailable."]
            )
        )
        context.viewModel.userAnswer = answer

        await context.viewModel.submitCurrentAnswer()

        #expect(context.viewModel.phase == .feedback)
        #expect(context.viewModel.lastAnswerCorrect == true)
        #expect(context.viewModel.submissionError == nil)
        #expect(context.viewModel.attemptHistory.count == 1)
        #expect(context.repository.persistReviewAnswerAttemptCount == 1)
        #expect(context.repository.pendingReviews[context.assignment.id]?.meaningCompleted == true)
        #expect(context.repository.submitReviewCalls.isEmpty)
    }

    @Test("A nil cache row after failed startup sync must resync before grading")
    func nilCacheAfterFailedStartupSyncBlocksThenRetriesAndGradesExactlyOnce() async throws {
        let repository = MockReviewSessionRepository()
        let subjectRepository = MockSubjectDetailRepository()
        let subjectRelationsRepository = MockSubjectRelationsRepository()
        let studyMaterialRepository = RecoveringStudyMaterialRepository()
        let assignment = makeDueVocabulary(id: 439, subjectID: 4_039)
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 9,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let originalPending = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: false,
            readingCompleted: true,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: Date(timeIntervalSince1970: 4_039),
            originalAvailableAt: assignment.availableAt,
            originalSRSStage: assignment.srsStage
        )
        repository.mockAssignments = [assignment]
        repository.pendingReviews[assignment.id] = originalPending
        subjectRepository.subjectsByID[subject.id] = subject
        subjectRelationsRepository.subjectsByID[subject.id] = subject
        let viewModel = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )

        await viewModel.load()
        #expect(viewModel.prompt?.questionType == .meaning)
        viewModel.userAnswer = "Den"

        await viewModel.submitCurrentAnswer()

        #expect(viewModel.phase == .answering)
        #expect(viewModel.userAnswer == "Den")
        #expect(viewModel.lastAnswerCorrect == nil)
        #expect(viewModel.submissionError?.contains("saved synonyms are unavailable") == true)
        #expect(viewModel.attemptHistory.isEmpty)
        #expect(viewModel.canUndo == false)
        #expect(repository.persistReviewAnswerAttemptCount == 0)
        #expect(repository.pendingReviews[assignment.id] == originalPending)
        #expect(repository.activeQueueItems.isEmpty)
        #expect(repository.reviewMutations.isEmpty)
        #expect(repository.submitReviewCalls.isEmpty)
        let syncAttemptsAfterBlockedCheck = await studyMaterialRepository.syncAttemptCount()
        #expect(syncAttemptsAfterBlockedCheck == 2)

        await viewModel.submitCurrentAnswer()

        #expect(viewModel.phase == .feedback)
        #expect(viewModel.userAnswer == "Den")
        #expect(viewModel.lastAnswerCorrect == true)
        #expect(viewModel.submissionError == nil)
        #expect(viewModel.attemptHistory.count == 1)
        #expect(repository.persistReviewAnswerAttemptCount == 1)
        #expect(repository.pendingReviews[assignment.id]?.meaningCompleted == true)
        #expect(repository.pendingReviews[assignment.id]?.incorrectMeaningAnswers == 0)
        #expect(repository.reviewMutations.isEmpty)
        #expect(repository.submitReviewCalls.isEmpty)
        let syncAttemptsAfterSuccessfulRetry = await studyMaterialRepository.syncAttemptCount()
        #expect(syncAttemptsAfterSuccessfulRetry == 3)
    }

    @Test("A stale cache row after failed startup sync cannot grade before relaunched retry")
    func staleCacheAfterFailedStartupSyncBlocksThenRelaunchesWithAuthoritativeSynonym() async throws {
        let repository = MockReviewSessionRepository()
        let subjectRepository = MockSubjectDetailRepository()
        let subjectRelationsRepository = MockSubjectRelationsRepository()
        let assignment = makeDueVocabulary(id: 440, subjectID: 4_040)
        let staleMaterial = StudyMaterialSnapshot(
            subjectID: assignment.subjectID,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Nook"],
            updatedAt: Date(timeIntervalSince1970: 4_039)
        )
        let studyMaterialRepository = RecoveringStudyMaterialRepository(
            initialMaterial: staleMaterial
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 9,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let originalPending = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: false,
            readingCompleted: true,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: Date(timeIntervalSince1970: 4_040),
            originalAvailableAt: assignment.availableAt,
            originalSRSStage: assignment.srsStage
        )
        repository.mockAssignments = [assignment]
        repository.pendingReviews[assignment.id] = originalPending
        subjectRepository.subjectsByID[subject.id] = subject
        subjectRelationsRepository.subjectsByID[subject.id] = subject
        let viewModel = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )

        await viewModel.load()
        #expect(viewModel.prompt?.questionType == .meaning)
        viewModel.userAnswer = "Den"

        await viewModel.submitCurrentAnswer()

        #expect(viewModel.phase == .answering)
        #expect(viewModel.userAnswer == "Den")
        #expect(viewModel.lastAnswerCorrect == nil)
        #expect(viewModel.answerSubmissionActionTitle == "Retry Check")
        #expect(viewModel.attemptHistory.isEmpty)
        #expect(repository.persistReviewAnswerAttemptCount == 0)
        #expect(repository.pendingReviews[assignment.id] == originalPending)
        #expect(repository.activeQueueItems.isEmpty)
        let syncAttemptsAfterBlockedCheck = await studyMaterialRepository.syncAttemptCount()
        #expect(syncAttemptsAfterBlockedCheck == 2)

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )
        await relaunched.load()

        #expect(relaunched.phase == .answering)
        #expect(relaunched.userAnswer == "Den")
        #expect(relaunched.lastAnswerCorrect == nil)
        #expect(relaunched.answerSubmissionActionTitle == "Retry Check")
        #expect(relaunched.attemptHistory.isEmpty)
        #expect(repository.persistReviewAnswerAttemptCount == 0)

        await relaunched.submitCurrentAnswer()

        #expect(relaunched.phase == .feedback)
        #expect(relaunched.userAnswer == "Den")
        #expect(relaunched.lastAnswerCorrect == true)
        #expect(relaunched.submissionError == nil)
        #expect(relaunched.attemptHistory.count == 1)
        #expect(repository.persistReviewAnswerAttemptCount == 1)
        #expect(repository.pendingReviews[assignment.id]?.meaningCompleted == true)
        #expect(repository.pendingReviews[assignment.id]?.incorrectMeaningAnswers == 0)
        #expect(repository.reviewMutations.isEmpty)
        #expect(repository.submitReviewCalls.isEmpty)
        let syncAttemptsAfterSuccessfulRetry = await studyMaterialRepository.syncAttemptCount()
        #expect(syncAttemptsAfterSuccessfulRetry == 3)
    }

    // The pending answers below were recorded just after second 4,000.
    // All three assignments must already have been available in that interval.
    private func makeDueVocabulary(id: Int, subjectID: Int) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id,
            subjectID: subjectID,
            subjectType: .vocabulary,
            srsStage: 4,
            availableAt: Date(timeIntervalSince1970: 4_000),
            unlockedAt: Date(timeIntervalSince1970: 3_000),
            startedAt: Date(timeIntervalSince1970: 3_100),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
    }

    private func makeContext(
        questionType: ReviewSessionViewModel.QuestionType = .meaning,
        studyMaterialError: Error? = nil
    ) async -> (
        viewModel: ReviewSessionViewModel,
        repository: MockReviewSessionRepository,
        subjectRepository: MockSubjectDetailRepository,
        subjectRelationsRepository: MockSubjectRelationsRepository,
        studyMaterialRepository: MockStudyMaterialRepository,
        assignment: AssignmentSnapshot,
        subject: SubjectSnapshot
    ) {
        let repository = MockReviewSessionRepository()
        let subjectRepository = MockSubjectDetailRepository()
        let subjectRelationsRepository = MockSubjectRelationsRepository()
        let studyMaterialRepository = MockStudyMaterialRepository()
        studyMaterialRepository.error = studyMaterialError
        let assignment = makeDueVocabulary(id: 438, subjectID: 4_038)
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 9,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [
                AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
                AuxiliaryMeaning(meaning: "Space", type: "blacklist"),
                AuxiliaryMeaning(meaning: "Area", type: "unrecognized")
            ]
        )
        repository.mockAssignments = [assignment]
        repository.pendingReviews[assignment.id] = PendingReviewSnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: questionType == .reading,
            readingCompleted: questionType == .meaning,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            updatedAt: Date(timeIntervalSince1970: 4_038),
            originalAvailableAt: assignment.availableAt,
            originalSRSStage: assignment.srsStage
        )
        subjectRepository.subjectsByID[subject.id] = subject
        subjectRelationsRepository.subjectsByID[subject.id] = subject
        let viewModel = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 5
        )

        await viewModel.load()
        #expect(viewModel.prompt?.questionType == questionType)

        return (
            viewModel,
            repository,
            subjectRepository,
            subjectRelationsRepository,
            studyMaterialRepository,
            assignment,
            subject
        )
    }
}

private actor RecoveringStudyMaterialRepository: StudyMaterialRepositoryProtocol {
    private var syncAttempts = 0
    private var recoveredMaterial: StudyMaterialSnapshot?

    init(initialMaterial: StudyMaterialSnapshot? = nil) {
        recoveredMaterial = initialMaterial
    }

    func syncStudyMaterials(subjectIDs: [Int]?) async throws {
        syncAttempts += 1
        guard syncAttempts > 2 else {
            throw NSError(
                domain: "RecoveringStudyMaterialRepository",
                code: syncAttempts,
                userInfo: [NSLocalizedDescriptionKey: "Study material sync unavailable."]
            )
        }
        guard let subjectID = subjectIDs?.first else { return }
        recoveredMaterial = StudyMaterialSnapshot(
            subjectID: subjectID,
            meaningNote: nil,
            readingNote: nil,
            meaningSynonyms: ["Den"],
            updatedAt: Date(timeIntervalSince1970: 4_039)
        )
    }

    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        guard recoveredMaterial?.subjectID == subjectID else { return nil }
        return recoveredMaterial
    }

    func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        let snapshot = StudyMaterialSnapshot(
            subjectID: subjectID,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms,
            updatedAt: Date(timeIntervalSince1970: 4_039)
        )
        recoveredMaterial = snapshot
        return snapshot
    }

    func syncAttemptCount() -> Int {
        syncAttempts
    }
}

@MainActor
struct ReviewSessionAnswerPersistenceTests {
    @Test("A local pending-save failure keeps the answer retryable without advancing")
    func pendingSaveFailureDoesNotAdvance() async throws {
        let repository = MockReviewSessionRepository()
        let subjectRepository = MockSubjectDetailRepository()
        let subjectRelationsRepository = MockSubjectRelationsRepository()
        let studyMaterialRepository = MockStudyMaterialRepository()
        let assignment = AssignmentSnapshot(
            id: 410,
            subjectID: 4_010,
            subjectType: .radical,
            srsStage: 1,
            availableAt: Date(),
            unlockedAt: Date(),
            startedAt: Date(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "radical",
            characters: "入",
            slug: "enter",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Enter", primary: true, acceptedAnswer: true)],
            readings: []
        )
        repository.mockAssignments = [assignment]
        subjectRepository.subjectsByID = [subject.id: subject]
        let sut = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            reviewTTL: 0
        )

        await sut.load()
        sut.userAnswer = "Enter"
        repository.persistReviewAnswerError = PersistenceFailure.unavailable

        await sut.submitCurrentAnswer()

        #expect(sut.phase == .answering)
        #expect(sut.lastAnswerCorrect == nil)
        #expect(sut.attemptHistory.isEmpty)
        #expect(sut.submissionError == "Answer couldn’t be saved. Storage unavailable. Try again.")
        #expect(repository.pendingReviews[assignment.id] == nil)
        #expect(repository.reviewMutations[assignment.id] == nil)
        #expect(repository.submitReviewCalls.isEmpty)
        #expect(repository.persistReviewAnswerAttemptCount == 1)

        let promptBeforeBlockedAdvance = sut.prompt
        await sut.next()
        #expect(sut.prompt == promptBeforeBlockedAdvance)
        #expect(sut.phase == .answering)
        #expect(repository.submitReviewCalls.isEmpty)

        repository.persistReviewAnswerError = nil
        await sut.submitCurrentAnswer()

        #expect(sut.phase == .feedback)
        #expect(sut.lastAnswerCorrect == true)
        #expect(sut.attemptHistory.count == 1)
        #expect(repository.pendingReviews[assignment.id]?.meaningCompleted == true)
        #expect(repository.reviewMutations[assignment.id] == nil)
        #expect(repository.submitReviewCalls.isEmpty)
        #expect(repository.persistReviewAnswerAttemptCount == 2)
    }

    private enum PersistenceFailure: LocalizedError {
        case unavailable

        var errorDescription: String? { "Storage unavailable." }
    }
}

@MainActor
struct ReviewSessionCrashSafetyTests {
    @Test("Undo preserves exact active-ready order after relaunch")
    func undoRestoresExactReadyPositionAcrossRelaunch() async throws {
        let savedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let unseenA = makeQueueAssignment(id: 701, subjectType: .radical, at: savedAt)
        let current = makeQueueAssignment(id: 702, subjectType: .kanji, at: savedAt)
        let unseenC = makeQueueAssignment(id: 703, subjectType: .radical, at: savedAt)
        let readyA = makeQueueAssignment(id: 704, subjectType: .radical, at: savedAt)
        let readyC = makeQueueAssignment(id: 705, subjectType: .radical, at: savedAt)
        let assignments = [unseenA, current, unseenC, readyA, readyC]
        let subjects = Dictionary(uniqueKeysWithValues: assignments.map { assignment in
            (
                assignment.subjectID,
                makeQueueSubject(
                    assignment: assignment,
                    hasReadings: assignment.id == current.id
                )
            )
        })
        let unseenAEntry = makeQueueEntry(unseenA, questionType: .meaning)
        let currentMeaning = makeQueueEntry(current, questionType: .meaning)
        let currentReading = makeQueueEntry(current, questionType: .reading)
        let unseenCEntry = makeQueueEntry(unseenC, questionType: .meaning)
        let readyAEntry = makeQueueEntry(readyA, questionType: .meaning, readyAtStep: 0)
        let readyCEntry = makeQueueEntry(readyC, questionType: .meaning, readyAtStep: 0)
        let delayedMeaning = makeQueueEntry(current, questionType: .meaning, readyAtStep: 5)
        let delayedReading = makeQueueEntry(current, questionType: .reading, readyAtStep: 5)
        let expectedUnseenOrder = [unseenAEntry, unseenCEntry]
        let expectedReadyOrder = [readyAEntry.key, currentReading.key, readyCEntry.key]
        let previousProgress = ReviewSessionProgressSnapshot(
            assignmentID: current.id,
            subjectID: current.subjectID,
            subjectType: current.subjectType.rawValue,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            meaningCorrect: false,
            readingCorrect: false,
            hasReadings: true
        )
        let postAnswerProgress = ReviewSessionProgressSnapshot(
            assignmentID: current.id,
            subjectID: current.subjectID,
            subjectType: current.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            meaningCorrect: false,
            readingCorrect: false,
            hasReadings: true
        )
        let undo = ReviewSessionUndoSnapshot(
            previousPrompt: currentMeaning,
            previousSessionItem: previousProgress,
            restoredQueueItem: currentMeaning,
            previousAttemptCount: 0,
            wasComplete: false,
            previousStepCount: 0,
            previousPromptSource: "active",
            restoreServedActivePersistence: false,
            activeMutations: [
                ReviewSessionActiveMutationSnapshot(
                    key: currentMeaning.key,
                    previousItem: nil,
                    hadPersistedEntry: true
                ),
                ReviewSessionActiveMutationSnapshot(
                    key: currentReading.key,
                    previousItem: currentReading,
                    hadPersistedEntry: true
                )
            ],
            removedUnseenItems: [],
            removedUnseenPositions: [],
            previousReadyOrder: expectedReadyOrder
        )
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = assignments
        repository.pendingReviews[current.id] = PendingReviewSnapshot(
            assignmentID: current.id,
            subjectID: current.subjectID,
            subjectType: current.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: false,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: savedAt
        )
        let postAnswerSnapshot = ReviewSessionSnapshot(
            state: "ready",
            phase: ReviewSessionViewModel.ReviewPhase.feedback.rawValue,
            queuePolicy: "normal",
            currentItem: currentMeaning,
            currentPromptSource: "active",
            unseenQueue: [unseenAEntry, unseenCEntry],
            activeQueue: [readyAEntry, readyCEntry, delayedMeaning, delayedReading],
            readyOrder: [readyAEntry.key, readyCEntry.key],
            sessionItems: [postAnswerProgress],
            stepCount: 0,
            userAnswer: "wrong",
            lastAnswerCorrect: false,
            answerFeedbackHint: nil,
            submissionError: nil,
            retryAvailableAt: nil,
            pendingCommitAssignmentID: nil,
            attemptHistory: [],
            undo: undo,
            canUndo: true,
            isRetryingUndoPersistence: false,
            isWrapUpEnabled: false,
            wrapUpRemainingCount: 0,
            timerModeEnabled: false,
            pendingHalfCompletionCount: 0,
            pronunciationRandomOffset: 0,
            savedAt: savedAt
        )
        repository.reviewSessionSnapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self,
            from: JSONEncoder().encode(postAnswerSnapshot)
        )
        repository.activeQueueItems = Dictionary(uniqueKeysWithValues: [
            readyAEntry,
            readyCEntry,
            delayedMeaning,
            delayedReading
        ].map { entry in
            (
                "\(entry.assignmentID)-\(entry.questionType)",
                ActiveQueueItemSnapshot(
                    assignmentID: entry.assignmentID,
                    subjectID: entry.subjectID,
                    subjectType: entry.subjectType,
                    questionType: entry.questionType
                )
            )
        })
        let subjectDetail = MockSubjectDetailRepository()
        let subjectRelations = MockSubjectRelationsRepository()
        let studyMaterials = MockStudyMaterialRepository()
        subjectDetail.subjectsByID = subjects
        subjectRelations.subjectsByID = subjects
        let viewModel = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectDetail,
            subjectRelationsRepository: subjectRelations,
            studyMaterialRepository: studyMaterials,
            reviewTTL: 5,
            now: { savedAt }
        )

        await viewModel.load()
        await viewModel.undo()

        #expect(repository.reviewSessionSnapshot?.unseenQueue == expectedUnseenOrder)
        #expect(repository.reviewSessionSnapshot?.readyOrder == expectedReadyOrder)

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectDetail,
            subjectRelationsRepository: subjectRelations,
            studyMaterialRepository: studyMaterials,
            reviewTTL: 5,
            now: { savedAt }
        )
        await relaunched.load()
        await relaunched.persistVisibleSession()

        #expect(repository.reviewSessionSnapshot?.unseenQueue == expectedUnseenOrder)
        #expect(repository.reviewSessionSnapshot?.readyOrder == expectedReadyOrder)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test("Delayed peers preserve queue order and seeded random selection through Undo and relaunch")
    func delayedPeersPreserveWakeSequenceAcrossUndoAndRelaunch() async throws {
        let uninterrupted = try await delayedWakeSequence(relaunchAfterUndo: false)
        let relaunched = try await delayedWakeSequence(relaunchAfterUndo: true)

        #expect(uninterrupted.delayedOrder == uninterrupted.expectedDelayedOrder)
        #expect(relaunched.delayedOrder == relaunched.expectedDelayedOrder)
        #expect(uninterrupted.promptSequence.count == uninterrupted.expectedPromptKeys.count)
        #expect(Set(uninterrupted.promptSequence) == Set(uninterrupted.expectedPromptKeys))
        #expect(relaunched.promptSequence == uninterrupted.promptSequence)
        #expect(uninterrupted.submitReviewCallCount == 0)
        #expect(relaunched.submitReviewCallCount == 0)
    }

    @Test("Undo reinserts an unseen companion at its exact position after relaunch")
    func undoRestoresExactUnseenPositionAcrossRelaunch() async throws {
        let savedAt = Date(timeIntervalSince1970: 1_800_000_100)
        let unseenA = makeQueueAssignment(id: 711, subjectType: .radical, at: savedAt)
        let current = makeQueueAssignment(id: 712, subjectType: .kanji, at: savedAt)
        let unseenC = makeQueueAssignment(id: 713, subjectType: .radical, at: savedAt)
        let assignments = [unseenA, current, unseenC]
        let subjects = [
            unseenA.subjectID: makeQueueSubject(assignment: unseenA, hasReadings: false, level: 1),
            current.subjectID: makeQueueSubject(assignment: current, hasReadings: true, level: 2),
            unseenC.subjectID: makeQueueSubject(assignment: unseenC, hasReadings: false, level: 3)
        ]
        let repository = MockReviewSessionRepository()
        repository.mockAssignments = assignments
        let currentMeaning = makeQueueEntry(current, questionType: .meaning)
        repository.activeQueueItems[
            "\(current.id)-\(ReviewSessionViewModel.QuestionType.meaning.rawValue)"
        ] =
            ActiveQueueItemSnapshot(
                assignmentID: current.id,
                subjectID: current.subjectID,
                subjectType: current.subjectType.rawValue,
                questionType: ReviewSessionViewModel.QuestionType.meaning.rawValue
            )
        let subjectDetail = MockSubjectDetailRepository()
        let subjectRelations = MockSubjectRelationsRepository()
        let studyMaterials = MockStudyMaterialRepository()
        subjectDetail.subjectsByID = subjects
        subjectRelations.subjectsByID = subjects
        let settings = MockStudySettingsRepository(
            settings: StudySettingsSnapshot(
                autoplayAudio: false,
                lessonBatchSize: 5,
                maximumDailyLessons: 15,
                interleaveAdvancedLessons: true,
                reviewSRSUpdateIndicator: true,
                reviewPresentationOrder: .lowerLevelsFirst,
                undoButtonEnabled: true,
                lastSyncDate: nil
            )
        )
        let viewModel = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectDetail,
            subjectRelationsRepository: subjectRelations,
            studyMaterialRepository: studyMaterials,
            settingsRepository: settings,
            reviewTTL: 0,
            shufflesInitialQueue: false,
            queueRandomSeed: 2,
            now: { savedAt }
        )

        await viewModel.load()
        let originalUnseenOrder = try #require(repository.reviewSessionSnapshot?.unseenQueue)
        #expect(originalUnseenOrder.map(\.key) == [
            makeQueueEntry(unseenA, questionType: .meaning).key,
            makeQueueEntry(current, questionType: .reading).key,
            makeQueueEntry(unseenC, questionType: .meaning).key
        ])
        #expect(repository.reviewSessionSnapshot?.currentItem?.key == currentMeaning.key)
        viewModel.userAnswer = "wrong"
        await viewModel.submitCurrentAnswer()
        let persistedPostAnswer = try #require(repository.reviewSessionSnapshot)
        repository.reviewSessionSnapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self,
            from: JSONEncoder().encode(persistedPostAnswer)
        )
        let interrupted = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectDetail,
            subjectRelationsRepository: subjectRelations,
            studyMaterialRepository: studyMaterials,
            settingsRepository: settings,
            reviewTTL: 0,
            now: { savedAt }
        )
        await interrupted.load()
        await interrupted.undo()

        #expect(repository.reviewSessionSnapshot?.unseenQueue == originalUnseenOrder)

        let relaunched = ReviewSessionViewModel(
            reviewSessionRepository: repository,
            subjectDetailRepository: subjectDetail,
            subjectRelationsRepository: subjectRelations,
            studyMaterialRepository: studyMaterials,
            settingsRepository: settings,
            reviewTTL: 0,
            now: { savedAt }
        )
        await relaunched.load()
        await relaunched.persistVisibleSession()

        #expect(repository.reviewSessionSnapshot?.unseenQueue == originalUnseenOrder)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test("Failed Undo remains wholly post-answer and relaunch retries one atomic rollback")
    func failedUndoRestoresFeedbackThenRelaunchRetriesAtomically() async throws {
        let context = makeContext()
        await context.viewModel.load()
        context.viewModel.userAnswer = "wrong"
        await context.viewModel.submitCurrentAnswer()
        let pendingAfterAnswer = try #require(context.repository.pendingReviews[context.assignment.id])
        let activeAfterAnswer = context.repository.activeQueueItems
        context.repository.persistReviewUndoError = StorageFailure.unavailable

        await context.viewModel.undo()

        #expect(context.viewModel.phase == .feedback)
        #expect(context.viewModel.canUndo)
        #expect(context.viewModel.attemptHistory.count == 1)
        #expect(context.repository.pendingReviews[context.assignment.id] == pendingAfterAnswer)
        #expect(context.repository.activeQueueItems == activeAfterAnswer)
        #expect(context.repository.persistReviewUndoAttemptCount == 1)

        context.repository.persistReviewUndoError = nil
        let relaunched = context.makeViewModel()
        await relaunched.load()
        #expect(relaunched.phase == .feedback)
        #expect(relaunched.canUndo)

        await relaunched.retrySubmission()

        #expect(relaunched.phase == .answering)
        #expect(!relaunched.canUndo)
        #expect(relaunched.attemptHistory.isEmpty)
        #expect(context.repository.pendingReviews[context.assignment.id] == nil)
        #expect(context.repository.activeQueueItems.isEmpty)
        #expect(
            context.repository.reviewSessionSnapshot?.phase ==
                ReviewSessionViewModel.ReviewPhase.answering.rawValue
        )
        #expect(context.repository.reviewSessionSnapshot?.undo == nil)
        #expect(context.repository.persistReviewUndoAttemptCount == 2)
    }

    @Test("Undo after prepared preflight deletes the exact payload before changed re-answer")
    func preparedInterruptionUndoDeletesFrozenMutationBeforeReanswer() async throws {
        var currentDate = Date(timeIntervalSince1970: 1_800_000_000)
        let context = makeContext(now: { currentDate })
        await context.viewModel.load()
        context.viewModel.userAnswer = "Enter"
        await context.viewModel.submitCurrentAnswer()
        context.repository.terminateBeforeReviewTransport = true

        await context.viewModel.next()

        let originalPrepared = try #require(context.repository.reviewMutations[context.assignment.id])
        #expect(originalPrepared.phase == .prepared)
        #expect(context.repository.submitReviewCalls.isEmpty)

        let relaunched = context.makeViewModel(now: { currentDate })
        await relaunched.load()
        #expect(relaunched.canUndo)
        await relaunched.undo()

        #expect(context.repository.reviewMutations[context.assignment.id] == nil)
        #expect(context.repository.pendingReviews[context.assignment.id] == nil)
        currentDate.addTimeInterval(60)
        relaunched.userAnswer = "wrong"
        await relaunched.submitCurrentAnswer()
        await relaunched.next()
        relaunched.userAnswer = "Enter"
        await relaunched.submitCurrentAnswer()
        context.repository.mockReview = makeReview(
            assignmentID: context.assignment.id,
            subjectID: context.assignment.subjectID,
            createdAt: currentDate,
            incorrectMeaningAnswers: 1
        )
        await relaunched.next()

        #expect(context.repository.submitReviewCalls.count == 1)
        #expect(context.repository.submitReviewCalls[0].incorrectMeaningAnswers == 1)
        #expect(context.repository.submitReviewCalls[0].createdAt == currentDate)
        #expect(context.repository.submitReviewCalls[0].createdAt != originalPrepared.payload.createdAt)
    }

    @Test("Accepted marker failure retries local persistence without another POST")
    func acceptedMarkerFailureRetriesOnlyLocalCompletion() async throws {
        let frozenTimestamp = Date(timeIntervalSince1970: 1_800_000_400)
        let context = makeContext(now: { frozenTimestamp })
        context.repository.acceptedMutationPersistenceFailuresBeforeSuccess = 2
        context.repository.mockReview = makeReview(
            assignmentID: context.assignment.id,
            subjectID: context.assignment.subjectID,
            createdAt: frozenTimestamp,
            incorrectMeaningAnswers: 0
        )
        await context.viewModel.load()
        context.viewModel.userAnswer = "Enter"
        await context.viewModel.submitCurrentAnswer()

        await context.viewModel.next()

        #expect(context.repository.submitReviewCalls.count == 1)
        #expect(context.repository.reviewMutations[context.assignment.id]?.phase == .reconciliationRequired)
        guard case .pendingSubmission = context.viewModel.state else {
            Issue.record("Accepted response must expose a local-only retry")
            return
        }

        await context.viewModel.next()

        #expect(context.repository.submitReviewCalls.count == 1)
        #expect(context.repository.reviewMutations[context.assignment.id] == nil)
        #expect(context.repository.pendingReviews[context.assignment.id] == nil)
        #expect(context.viewModel.state == .complete)
    }

    @Test("Interruption after atomic accepted finalization restores no Undo and cannot repost")
    func acceptedFinalizationInterruptionRestoresSafeSessionWithoutRepost() async throws {
        let frozenTimestamp = Date(timeIntervalSince1970: 1_800_000_500)
        let context = makeContext(now: { frozenTimestamp })
        context.repository.mockReview = makeReview(
            assignmentID: context.assignment.id,
            subjectID: context.assignment.subjectID,
            createdAt: frozenTimestamp,
            incorrectMeaningAnswers: 0
        )
        context.repository.terminateAfterAcceptedFinalization = true
        await context.viewModel.load()
        await context.viewModel.setWrapUpEnabled(true)
        context.viewModel.userAnswer = "Enter"
        await context.viewModel.submitCurrentAnswer()

        await context.viewModel.next()

        #expect(context.repository.submitReviewCalls.count == 1)
        #expect(context.repository.pendingReviews[context.assignment.id] == nil)
        #expect(context.repository.reviewMutations[context.assignment.id] == nil)
        #expect(context.repository.reviewSessionSnapshot?.undo == nil)
        #expect(context.repository.reviewSessionSnapshot?.canUndo == false)
        #expect(context.repository.reviewSessionSnapshot?.isWrapUpEnabled == true)
        #expect(context.repository.reviewSessionSnapshot?.wrapUpRemainingCount == 0)

        let relaunched = context.makeViewModel()
        await relaunched.load()
        #expect(!relaunched.canUndo)
        await relaunched.undo()
        await relaunched.next()

        #expect(context.repository.submitReviewCalls.count == 1)
        #expect(relaunched.navigateToTab == .dashboard)
        #expect(!relaunched.isWrapUpEnabled)
    }

    private func makeContext(
        now: @escaping () -> Date = Date.init
    ) -> Context {
        let repository = MockReviewSessionRepository()
        let subjectRepository = MockSubjectDetailRepository()
        let subjectRelationsRepository = MockSubjectRelationsRepository()
        let studyMaterialRepository = MockStudyMaterialRepository()
        let assignment = AssignmentSnapshot(
            id: 610,
            subjectID: 6_100,
            subjectType: .radical,
            srsStage: 1,
            availableAt: now(),
            unlockedAt: now(),
            startedAt: now(),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let subject = SubjectSnapshot(
            id: assignment.subjectID,
            object: "radical",
            characters: "入",
            slug: "enter",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Enter", primary: true, acceptedAnswer: true)],
            readings: []
        )
        repository.mockAssignments = [assignment]
        subjectRepository.subjectsByID[subject.id] = subject
        subjectRelationsRepository.subjectsByID[subject.id] = subject
        return Context(
            repository: repository,
            subjectRepository: subjectRepository,
            subjectRelationsRepository: subjectRelationsRepository,
            studyMaterialRepository: studyMaterialRepository,
            assignment: assignment,
            now: now
        )
    }

    private func delayedWakeSequence(
        relaunchAfterUndo: Bool
    ) async throws -> (
        delayedOrder: [ReviewSessionPromptKeySnapshot],
        expectedDelayedOrder: [ReviewSessionPromptKeySnapshot],
        promptSequence: [ReviewSessionPromptKeySnapshot],
        expectedPromptKeys: [ReviewSessionPromptKeySnapshot],
        submitReviewCallCount: Int
    ) {
        let savedAt = Date(timeIntervalSince1970: 1_800_000_200)
        let queueRandomSeed: UInt64 = 0x72_21_22
        let driver = makeQueueAssignment(id: 720, subjectType: .kanji, at: savedAt)
        // IDs deliberately oppose the intended insertion order. Sorting by ID
        // would incorrectly wake peerA before peerB.
        let peerA = makeQueueAssignment(id: 721, subjectType: .kanji, at: savedAt)
        let peerB = makeQueueAssignment(id: 722, subjectType: .kanji, at: savedAt)
        let assignments = [driver, peerA, peerB]
        let subjects = Dictionary(uniqueKeysWithValues: assignments.map { assignment in
            (assignment.subjectID, makeQueueSubject(assignment: assignment, hasReadings: true))
        })

        let driverMeaning = makeQueueEntry(driver, questionType: .meaning)
        let driverReadingAtFive = makeQueueEntry(driver, questionType: .reading, readyAtStep: 5)
        let driverMeaningAtNine = makeQueueEntry(driver, questionType: .meaning, readyAtStep: 9)
        let driverReadingAtNine = makeQueueEntry(driver, questionType: .reading, readyAtStep: 9)
        let peerAMeaning = makeQueueEntry(peerA, questionType: .meaning, readyAtStep: 5)
        let peerBMeaning = makeQueueEntry(peerB, questionType: .meaning, readyAtStep: 5)
        let expectedDelayedOrder = [peerBMeaning.key, peerAMeaning.key, driverReadingAtFive.key]

        let previousDriverProgress = ReviewSessionProgressSnapshot(
            assignmentID: driver.id,
            subjectID: driver.subjectID,
            subjectType: driver.subjectType.rawValue,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0,
            meaningCorrect: false,
            readingCorrect: false,
            hasReadings: true
        )
        let postAnswerDriverProgress = ReviewSessionProgressSnapshot(
            assignmentID: driver.id,
            subjectID: driver.subjectID,
            subjectType: driver.subjectType.rawValue,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            meaningCorrect: false,
            readingCorrect: false,
            hasReadings: true
        )
        let peerProgress = [peerA, peerB].map { assignment in
            ReviewSessionProgressSnapshot(
                assignmentID: assignment.id,
                subjectID: assignment.subjectID,
                subjectType: assignment.subjectType.rawValue,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0,
                meaningCorrect: false,
                readingCorrect: false,
                hasReadings: true
            )
        }
        let undo = ReviewSessionUndoSnapshot(
            previousPrompt: driverMeaning,
            previousSessionItem: previousDriverProgress,
            restoredQueueItem: driverMeaning,
            previousAttemptCount: 0,
            wasComplete: false,
            previousStepCount: 4,
            previousPromptSource: "active",
            restoreServedActivePersistence: false,
            activeMutations: [
                ReviewSessionActiveMutationSnapshot(
                    key: driverMeaning.key,
                    previousItem: nil,
                    hadPersistedEntry: true
                ),
                ReviewSessionActiveMutationSnapshot(
                    key: driverReadingAtFive.key,
                    previousItem: driverReadingAtFive,
                    hadPersistedEntry: true
                )
            ],
            removedUnseenItems: [],
            removedUnseenPositions: [],
            previousReadyOrder: [],
            previousDelayedOrder: expectedDelayedOrder
        )
        let postAnswerActive = [
            peerBMeaning,
            peerAMeaning,
            driverMeaningAtNine,
            driverReadingAtNine
        ]
        let postAnswerSnapshot = ReviewSessionSnapshot(
            state: "ready",
            phase: ReviewSessionViewModel.ReviewPhase.feedback.rawValue,
            queuePolicy: "normal",
            currentItem: driverMeaning,
            currentPromptSource: "active",
            unseenQueue: [],
            activeQueue: postAnswerActive,
            readyOrder: [],
            // This is the post-answer order. Undo must replace it with the exact
            // pre-answer order stored in the checkpoint above.
            delayedOrder: [
                driverMeaningAtNine.key,
                driverReadingAtNine.key,
                peerAMeaning.key,
                peerBMeaning.key
            ],
            sessionItems: [postAnswerDriverProgress] + peerProgress,
            stepCount: 4,
            userAnswer: "wrong",
            lastAnswerCorrect: false,
            answerFeedbackHint: nil,
            submissionError: nil,
            retryAvailableAt: nil,
            pendingCommitAssignmentID: nil,
            attemptHistory: [],
            undo: undo,
            canUndo: true,
            isRetryingUndoPersistence: false,
            isWrapUpEnabled: false,
            wrapUpRemainingCount: 0,
            timerModeEnabled: false,
            pendingHalfCompletionCount: 0,
            pronunciationRandomOffset: 0,
            queueRandomState: queueRandomSeed,
            savedAt: savedAt
        )

        let repository = MockReviewSessionRepository()
        repository.mockAssignments = assignments
        repository.pendingReviews[driver.id] = PendingReviewSnapshot(
            assignmentID: driver.id,
            subjectID: driver.subjectID,
            subjectType: driver.subjectType.rawValue,
            hasReadings: true,
            meaningCompleted: false,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: savedAt
        )
        repository.reviewSessionSnapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self,
            from: JSONEncoder().encode(postAnswerSnapshot)
        )
        repository.activeQueueItems = Dictionary(uniqueKeysWithValues: postAnswerActive.map { entry in
            (
                "\(entry.assignmentID)-\(entry.questionType)",
                ActiveQueueItemSnapshot(
                    assignmentID: entry.assignmentID,
                    subjectID: entry.subjectID,
                    subjectType: entry.subjectType,
                    questionType: entry.questionType
                )
            )
        })
        let subjectDetail = MockSubjectDetailRepository()
        let subjectRelations = MockSubjectRelationsRepository()
        let studyMaterials = MockStudyMaterialRepository()
        subjectDetail.subjectsByID = subjects
        subjectRelations.subjectsByID = subjects

        func makeViewModel(seed: UInt64) -> ReviewSessionViewModel {
            ReviewSessionViewModel(
                reviewSessionRepository: repository,
                subjectDetailRepository: subjectDetail,
                subjectRelationsRepository: subjectRelations,
                studyMaterialRepository: studyMaterials,
                reviewTTL: 5,
                queueRandomSeed: seed,
                now: { savedAt }
            )
        }

        var viewModel = makeViewModel(seed: queueRandomSeed)
        await viewModel.load()
        await viewModel.undo()
        let persistedDelayedOrder = try #require(repository.reviewSessionSnapshot?.delayedOrder)

        if relaunchAfterUndo {
            repository.reviewSessionSnapshot = try JSONDecoder().decode(
                ReviewSessionSnapshot.self,
                from: JSONEncoder().encode(try #require(repository.reviewSessionSnapshot))
            )
            viewModel = makeViewModel(seed: queueRandomSeed ^ UInt64.max)
            await viewModel.load()
        }

        var promptSequence: [ReviewSessionPromptKeySnapshot] = []
        viewModel.userAnswer = "Item \(driver.id)"
        await viewModel.submitCurrentAnswer()
        await viewModel.next()

        // Relaunch once after a random choice too, so continuation must restore
        // the advanced persisted state rather than restart the injected seed.
        if relaunchAfterUndo {
            repository.reviewSessionSnapshot = try JSONDecoder().decode(
                ReviewSessionSnapshot.self,
                from: JSONEncoder().encode(try #require(repository.reviewSessionSnapshot))
            )
            viewModel = makeViewModel(seed: queueRandomSeed ^ UInt64.max)
            await viewModel.load()
        }

        for index in 0..<3 {
            let current = try #require(repository.reviewSessionSnapshot?.currentItem)
            promptSequence.append(current.key)
            guard index < 2 else { break }
            // Wrong answers delay selected peers without completing/submitting
            // a review or assuming which eligible prompt was chosen next.
            viewModel.userAnswer = "wrong"
            await viewModel.submitCurrentAnswer()
            await viewModel.next()
        }

        return (
            delayedOrder: persistedDelayedOrder,
            expectedDelayedOrder: expectedDelayedOrder,
            promptSequence: promptSequence,
            expectedPromptKeys: [peerBMeaning.key, peerAMeaning.key, driverReadingAtFive.key],
            submitReviewCallCount: repository.submitReviewCalls.count
        )
    }

    private func makeReview(
        assignmentID: Int,
        subjectID: Int,
        createdAt: Date,
        incorrectMeaningAnswers: Int
    ) -> Review {
        Review(
            id: 610,
            object: "review",
            url: "",
            dataUpdatedAt: createdAt,
            data: ReviewData(
                createdAt: createdAt,
                assignmentID: assignmentID,
                subjectID: subjectID,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: incorrectMeaningAnswers,
                incorrectReadingAnswers: 0
            )
        )
    }

    private func makeQueueAssignment(
        id: Int,
        subjectType: SubjectType,
        at date: Date
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id,
            subjectID: id * 10,
            subjectType: subjectType,
            srsStage: 1,
            availableAt: date,
            unlockedAt: date,
            startedAt: date,
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
    }

    private func makeQueueSubject(
        assignment: AssignmentSnapshot,
        hasReadings: Bool,
        level: Int = 1
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: assignment.subjectID,
            object: assignment.subjectType.rawValue,
            characters: "字\(assignment.id)",
            slug: "item-\(assignment.id)",
            level: level,
            meanings: [MeaningSnapshot(meaning: "Item \(assignment.id)", primary: true, acceptedAnswer: true)],
            readings: hasReadings
                ? [ReadingSnapshot(reading: "じ", primary: true, acceptedAnswer: true)]
                : []
        )
    }

    private func makeQueueEntry(
        _ assignment: AssignmentSnapshot,
        questionType: ReviewSessionViewModel.QuestionType,
        readyAtStep: Int = .min
    ) -> ReviewSessionQueueEntrySnapshot {
        ReviewSessionQueueEntrySnapshot(
            assignmentID: assignment.id,
            subjectID: assignment.subjectID,
            subjectType: assignment.subjectType.rawValue,
            questionType: questionType.rawValue,
            readyAtStep: readyAtStep,
            srsStage: assignment.srsStage,
            availableAt: assignment.availableAt,
            unlockedAt: assignment.unlockedAt,
            startedAt: assignment.startedAt,
            passedAt: assignment.passedAt,
            burnedAt: assignment.burnedAt,
            hidden: assignment.hidden
        )
    }

    @MainActor
    private struct Context {
        let repository: MockReviewSessionRepository
        let subjectRepository: MockSubjectDetailRepository
        let subjectRelationsRepository: MockSubjectRelationsRepository
        let studyMaterialRepository: MockStudyMaterialRepository
        let assignment: AssignmentSnapshot
        let now: () -> Date
        let viewModel: ReviewSessionViewModel

        init(
            repository: MockReviewSessionRepository,
            subjectRepository: MockSubjectDetailRepository,
            subjectRelationsRepository: MockSubjectRelationsRepository,
            studyMaterialRepository: MockStudyMaterialRepository,
            assignment: AssignmentSnapshot,
            now: @escaping () -> Date
        ) {
            self.repository = repository
            self.subjectRepository = subjectRepository
            self.subjectRelationsRepository = subjectRelationsRepository
            self.studyMaterialRepository = studyMaterialRepository
            self.assignment = assignment
            self.now = now
            viewModel = ReviewSessionViewModel(
                reviewSessionRepository: repository,
                subjectDetailRepository: subjectRepository,
                subjectRelationsRepository: subjectRelationsRepository,
                studyMaterialRepository: studyMaterialRepository,
                reviewTTL: 0,
                now: now
            )
        }

        func makeViewModel(now clock: (() -> Date)? = nil) -> ReviewSessionViewModel {
            ReviewSessionViewModel(
                reviewSessionRepository: repository,
                subjectDetailRepository: subjectRepository,
                subjectRelationsRepository: subjectRelationsRepository,
                studyMaterialRepository: studyMaterialRepository,
                reviewTTL: 0,
                now: clock ?? now
            )
        }
    }

    private enum StorageFailure: LocalizedError {
        case unavailable

        var errorDescription: String? { "Storage unavailable." }
    }
}

private actor ControlledDraftPersistenceStore {
    private var snapshot: ReviewSessionSnapshot?
    private var shouldBlockNextSave = false
    private var blockedSave: CheckedContinuation<Void, Never>?
    private var answerPersistenceAttempts = 0
    private var shouldBlockNextAnswerPersistence = false
    private var blockedAnswerPersistence: CheckedContinuation<Void, Never>?
    private var undoPersistenceAttempts = 0
    private var clearSessionAttempts = 0
    private var shouldBlockNextHalfCompletionCount = false
    private var blockedHalfCompletionCount: CheckedContinuation<Void, Never>?

    func blockNextSave() {
        shouldBlockNextSave = true
    }

    func save(_ snapshot: ReviewSessionSnapshot) async {
        if shouldBlockNextSave {
            shouldBlockNextSave = false
            await withCheckedContinuation { continuation in
                blockedSave = continuation
            }
            self.snapshot = snapshot
            return
        }

        self.snapshot = snapshot
        if let blockedSave {
            self.blockedSave = nil
            blockedSave.resume()
        }
    }

    func waitUntilSaveIsBlocked() async {
        while blockedSave == nil {
            await Task.yield()
        }
    }

    func releaseBlockedSave() {
        guard let blockedSave else { return }
        self.blockedSave = nil
        blockedSave.resume()
    }

    func persistedSession() -> ReviewSessionSnapshot? {
        snapshot
    }

    func blockNextAnswerPersistence() {
        shouldBlockNextAnswerPersistence = true
    }

    func persistAnswer(_ snapshot: ReviewSessionSnapshot) async {
        answerPersistenceAttempts += 1
        if shouldBlockNextAnswerPersistence {
            shouldBlockNextAnswerPersistence = false
            await withCheckedContinuation { continuation in
                blockedAnswerPersistence = continuation
            }
        }
        self.snapshot = snapshot
    }

    func waitUntilAnswerPersistenceIsBlocked() async {
        while blockedAnswerPersistence == nil {
            await Task.yield()
        }
    }

    func releaseBlockedAnswerPersistence() {
        guard let blockedAnswerPersistence else { return }
        self.blockedAnswerPersistence = nil
        blockedAnswerPersistence.resume()
    }

    func answerPersistenceAttemptCount() -> Int {
        answerPersistenceAttempts
    }

    func persistUndo(_ snapshot: ReviewSessionSnapshot) {
        undoPersistenceAttempts += 1
        self.snapshot = snapshot
    }

    func undoPersistenceAttemptCount() -> Int {
        undoPersistenceAttempts
    }

    func clearSession() {
        clearSessionAttempts += 1
        snapshot = nil
        if let blockedSave {
            self.blockedSave = nil
            blockedSave.resume()
        }
    }

    func clearSessionAttemptCount() -> Int {
        clearSessionAttempts
    }

    func blockNextHalfCompletionCount() {
        shouldBlockNextHalfCompletionCount = true
    }

    func countHalfCompletions() async -> Int {
        if shouldBlockNextHalfCompletionCount {
            shouldBlockNextHalfCompletionCount = false
            await withCheckedContinuation { continuation in
                blockedHalfCompletionCount = continuation
            }
        }
        return 0
    }

    func waitUntilHalfCompletionCountIsBlocked() async {
        while blockedHalfCompletionCount == nil {
            await Task.yield()
        }
    }

    func releaseBlockedHalfCompletionCount() {
        guard let blockedHalfCompletionCount else { return }
        self.blockedHalfCompletionCount = nil
        blockedHalfCompletionCount.resume()
    }
}

private final class ControlledDraftPersistenceRepository:
    ReviewSessionRepositoryProtocol,
    @unchecked Sendable
{
    private let assignments: [AssignmentSnapshot]
    private let store = ControlledDraftPersistenceStore()
    var startReviewSessionError: Error?
    private(set) var startReviewSessionAttemptCount = 0

    init(assignments: [AssignmentSnapshot]) {
        self.assignments = assignments
    }

    func startReviewSession() async throws -> [AssignmentSnapshot] {
        startReviewSessionAttemptCount += 1
        if let startReviewSessionError {
            throw startReviewSessionError
        }
        return assignments
    }

    func submitReview(
        assignmentId _: Int,
        incorrectMeaningAnswers _: Int,
        incorrectReadingAnswers _: Int
    ) async throws -> Review {
        throw ControlledDraftPersistenceError.unexpectedMutation
    }

    func fetchPendingReviews() async throws -> [PendingReviewSnapshot] { [] }
    func upsertPendingReview(_: PendingReviewSnapshot) async throws { }

    func persistReviewAnswer(
        pendingReview _: PendingReviewSnapshot,
        activeQueueUpserts _: [ActiveQueueItemSnapshot],
        activeQueueDeletes _: [ActiveQueueItemSnapshot]
    ) async throws {
        throw ControlledDraftPersistenceError.unexpectedMutation
    }

    func persistReviewAnswer(
        pendingReview _: PendingReviewSnapshot,
        activeQueueUpserts _: [ActiveQueueItemSnapshot],
        activeQueueDeletes _: [ActiveQueueItemSnapshot],
        sessionSnapshot: ReviewSessionSnapshot?
    ) async throws {
        guard let sessionSnapshot else {
            throw ControlledDraftPersistenceError.unexpectedMutation
        }
        await store.persistAnswer(sessionSnapshot)
    }

    func persistReviewUndo(
        pendingProgress _: ReviewPendingProgressMutation,
        activeQueueUpserts _: [ActiveQueueItemSnapshot],
        activeQueueDeletes _: [ActiveQueueItemSnapshot],
        preparedMutationToDelete _: ReviewMutationSnapshot?,
        sessionSnapshot: ReviewSessionSnapshot
    ) async throws {
        await store.persistUndo(sessionSnapshot)
    }

    func deletePendingReview(assignmentId _: Int) async throws { }
    func countHalfCompletions() async throws -> Int {
        await store.countHalfCompletions()
    }
    func prunePendingReviews(validAssignmentIDs _: Set<Int>) async throws { }
    func fetchStudyMaterial(subjectID _: Int) async throws -> StudyMaterialSnapshot? { nil }
    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] { [] }
    func upsertActiveQueueItem(_: ActiveQueueItemSnapshot) async throws { }
    func deleteActiveQueueItem(assignmentID _: Int, questionType _: String) async throws { }
    func clearActiveQueue() async throws { }
    func pruneActiveQueue(validAssignmentIDs _: Set<Int>) async throws { }

    func fetchReviewSession() async throws -> ReviewSessionSnapshot? {
        await store.persistedSession()
    }

    func saveReviewSession(_ snapshot: ReviewSessionSnapshot) async throws {
        await store.save(snapshot)
    }

    func clearReviewSession() async throws {
        await store.clearSession()
    }

    func blockNextSessionSave() async {
        await store.blockNextSave()
    }

    func waitUntilSessionSaveIsBlocked() async {
        await store.waitUntilSaveIsBlocked()
    }

    func releaseBlockedSessionSave() async {
        await store.releaseBlockedSave()
    }

    func persistedSession() async -> ReviewSessionSnapshot? {
        await store.persistedSession()
    }

    func answerPersistenceAttemptCount() async -> Int {
        await store.answerPersistenceAttemptCount()
    }

    func undoPersistenceAttemptCount() async -> Int {
        await store.undoPersistenceAttemptCount()
    }

    func clearSessionAttemptCount() async -> Int {
        await store.clearSessionAttemptCount()
    }

    func blockNextHalfCompletionCount() async {
        await store.blockNextHalfCompletionCount()
    }

    func waitUntilHalfCompletionCountIsBlocked() async {
        await store.waitUntilHalfCompletionCountIsBlocked()
    }

    func releaseBlockedHalfCompletionCount() async {
        await store.releaseBlockedHalfCompletionCount()
    }

    func blockNextAnswerPersistence() async {
        await store.blockNextAnswerPersistence()
    }

    func waitUntilAnswerPersistenceIsBlocked() async {
        await store.waitUntilAnswerPersistenceIsBlocked()
    }

    func releaseBlockedAnswerPersistence() async {
        await store.releaseBlockedAnswerPersistence()
    }

}

private enum ControlledDraftPersistenceError: Error {
    case unexpectedMutation
}

private actor CancellableQueueLoadGate {
    private var hasStarted = false
    private var isReleased = false
    private var cancellationObserved = false

    func wait() async throws {
        hasStarted = true
        do {
            while !isReleased {
                try Task.checkCancellation()
                await Task.yield()
            }
            try Task.checkCancellation()
        } catch is CancellationError {
            cancellationObserved = true
            throw CancellationError()
        }
    }

    func waitUntilStarted() async {
        while !hasStarted {
            await Task.yield()
        }
    }

    func release() {
        isReleased = true
    }

    func didObserveCancellation() -> Bool {
        cancellationObserved
    }
}

private actor CancellableQueueLoadCounters {
    private var queueAttempts = 0
    private var submissionAttempts = 0

    func recordQueueAttempt() {
        queueAttempts += 1
    }

    func recordSubmissionAttempt() {
        submissionAttempts += 1
    }

    func queueAttemptCount() -> Int {
        queueAttempts
    }

    func submissionAttemptCount() -> Int {
        submissionAttempts
    }
}

private final class CancellableQueueLoadRepository:
    ReviewSessionRepositoryProtocol,
    @unchecked Sendable
{
    private let gate = CancellableQueueLoadGate()
    private let counters = CancellableQueueLoadCounters()

    func startReviewSession() async throws -> [AssignmentSnapshot] {
        await counters.recordQueueAttempt()
        try await gate.wait()
        return []
    }

    func submitReview(
        assignmentId _: Int,
        incorrectMeaningAnswers _: Int,
        incorrectReadingAnswers _: Int
    ) async throws -> Review {
        await counters.recordSubmissionAttempt()
        throw ControlledDraftPersistenceError.unexpectedMutation
    }

    func fetchPendingReviews() async throws -> [PendingReviewSnapshot] { [] }
    func upsertPendingReview(_: PendingReviewSnapshot) async throws { }
    func deletePendingReview(assignmentId _: Int) async throws { }
    func countHalfCompletions() async throws -> Int { 0 }
    func prunePendingReviews(validAssignmentIDs _: Set<Int>) async throws { }
    func fetchStudyMaterial(subjectID _: Int) async throws -> StudyMaterialSnapshot? { nil }
    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] { [] }
    func upsertActiveQueueItem(_: ActiveQueueItemSnapshot) async throws { }
    func deleteActiveQueueItem(assignmentID _: Int, questionType _: String) async throws { }
    func clearActiveQueue() async throws { }
    func pruneActiveQueue(validAssignmentIDs _: Set<Int>) async throws { }

    func waitUntilQueueLoadStarts() async {
        await gate.waitUntilStarted()
    }

    func releaseQueueLoad() async {
        await gate.release()
    }

    func didObserveCancellation() async -> Bool {
        await gate.didObserveCancellation()
    }

    func startReviewSessionAttemptCount() async -> Int {
        await counters.queueAttemptCount()
    }

    func reviewSubmissionAttemptCount() async -> Int {
        await counters.submissionAttemptCount()
    }
}

private final class FailingActiveQueueRecoveryRepository:
    ReviewSessionRepositoryProtocol,
    @unchecked Sendable
{
    enum FailurePoint {
        case prune
        case fetch
        case halfCompletionCount
    }

    private let assignments: [AssignmentSnapshot]
    private let failurePoint: FailurePoint
    private(set) var fetchActiveQueueAttemptCount = 0

    init(assignments: [AssignmentSnapshot], failurePoint: FailurePoint) {
        self.assignments = assignments
        self.failurePoint = failurePoint
    }

    func startReviewSession() async throws -> [AssignmentSnapshot] { assignments }

    func submitReview(
        assignmentId _: Int,
        incorrectMeaningAnswers _: Int,
        incorrectReadingAnswers _: Int
    ) async throws -> Review {
        throw FailingActiveQueueRecoveryError.unexpectedMutation
    }

    func fetchPendingReviews() async throws -> [PendingReviewSnapshot] { [] }
    func upsertPendingReview(_: PendingReviewSnapshot) async throws { }
    func deletePendingReview(assignmentId _: Int) async throws { }
    func countHalfCompletions() async throws -> Int {
        if case .halfCompletionCount = failurePoint {
            throw FailingActiveQueueRecoveryError.unavailable
        }
        return 0
    }
    func prunePendingReviews(validAssignmentIDs _: Set<Int>) async throws { }
    func fetchStudyMaterial(subjectID _: Int) async throws -> StudyMaterialSnapshot? { nil }

    func fetchActiveQueueItems() async throws -> [ActiveQueueItemSnapshot] {
        fetchActiveQueueAttemptCount += 1
        if case .fetch = failurePoint {
            throw FailingActiveQueueRecoveryError.unavailable
        }
        return []
    }

    func upsertActiveQueueItem(_: ActiveQueueItemSnapshot) async throws { }
    func deleteActiveQueueItem(assignmentID _: Int, questionType _: String) async throws { }
    func clearActiveQueue() async throws { }

    func pruneActiveQueue(validAssignmentIDs _: Set<Int>) async throws {
        if case .prune = failurePoint {
            throw FailingActiveQueueRecoveryError.unavailable
        }
    }
}

private enum FailingActiveQueueRecoveryError: LocalizedError {
    case unavailable
    case unexpectedMutation

    var errorDescription: String? {
        switch self {
        case .unavailable:
            "Saved Review queue is unavailable."
        case .unexpectedMutation:
            "Unexpected Review mutation."
        }
    }
}

@MainActor
private final class ReviewPresentationEnrichmentSpy: LinguisticEnrichmentProviding {
    private(set) var subjectIDs: [Int] = []

    func enrich(subject: SubjectSnapshot) async -> EnrichedDetail {
        subjectIDs.append(subject.id)
        return .empty
    }
}

@MainActor
private final class ReviewPresentationAudioSpy: ReviewPresentationAudioPlaying {
    private(set) var playedURLs: [URL] = []
    var currentURL: URL?

    func play(url: URL, owner _: AudioPlaybackOwner) {
        playedURLs.append(url)
        currentURL = url
    }

    func toggle(url: URL, owner: AudioPlaybackOwner) {
        play(url: url, owner: owner)
    }
}

private actor ControlledReviewSubjectDetailRepository: SubjectDetailRepositoryProtocol {
    private var fetchedIDs: [Int] = []
    private var pendingFetch: CheckedContinuation<SubjectSnapshot?, Never>?
    private var startWaiters: [CheckedContinuation<Void, Never>] = []

    func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot? {
        fetchedIDs.append(id)
        let waiters = startWaiters
        startWaiters.removeAll()
        waiters.forEach { $0.resume() }
        return await withCheckedContinuation { continuation in
            pendingFetch = continuation
        }
    }

    func waitUntilFetchStarts() async {
        guard fetchedIDs.isEmpty else { return }
        await withCheckedContinuation { continuation in
            startWaiters.append(continuation)
        }
    }

    func complete(with subject: SubjectSnapshot?) {
        pendingFetch?.resume(returning: subject)
        pendingFetch = nil
    }

    func fetchedSubjectIDs() -> [Int] {
        fetchedIDs
    }
}

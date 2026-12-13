import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct LessonStudyClockTests {
    private func deniedStart() async throws -> (MockLessonSessionRepository, Date) {
        let repository = MockLessonSessionRepository()
        repository.mockQueue = [LessonQueueItemSnapshot(
            assignmentID: 43,
            subject: SubjectSnapshot(
                id: 101, object: "radical", characters: "一", slug: "ground", level: 1,
                meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                readings: []
            )
        )]
        repository.completeLessonError = WaniKaniAccessDenial.startLesson
        let first = LessonSessionViewModel(
            repository: repository, studyMaterialRepository: MockStudyMaterialRepository()
        )
        await first.load()
        try #require(await first.startQuiz() == .beganQuiz)
        first.userAnswer = "Ground"
        await first.submitCurrentAnswer()
        await first.continueAfterCorrectAnswer()
        let frozen = try #require(repository.lessonSession)
        let startedAt = try #require(frozen.pendingCompletionStartedAt)
        #expect(frozen.submissionErrorMessage?.contains("lesson") == true)
        #expect(frozen.submissionErrorMessage?.contains("Manage API Tokens") == true)
        #expect(frozen.completionIntentState == .confirmedNotStarted)
        first.retire()
        return (repository, startedAt)
    }

    @Test func deniedStartPreservesQuizUntilExplicitRetry() async throws {
        let (repository, startedAt) = try await deniedStart()
        let resumed = LessonSessionViewModel(
            repository: repository, studyMaterialRepository: MockStudyMaterialRepository()
        )
        await resumed.load()
        #expect(resumed.userAnswer == "Ground")
        #expect(resumed.primaryQuizActionTitle == "Retry Save")
        #expect(repository.attemptedLessonAssignmentIDs == [43])
        #expect(repository.completedLessonAssignmentIDs.isEmpty)
        repository.completeLessonError = NetworkError.noConnection
        await resumed.retryPendingCompletion()
        #expect(repository.attemptedLessonStartedAts == [startedAt, startedAt])
        #expect(resumed.completionIntentState == .unknown)
        #expect(resumed.primaryQuizActionTitle == "Check Status")
        repository.lessonCompletionReconciliationError = WaniKaniAccessDenial.checkLesson
        await resumed.retryPendingCompletion()
        #expect(resumed.completionIntentState == .unknown)
        #expect(resumed.primaryQuizActionTitle == "Check Status")
        #expect(repository.reconciledLessonAssignmentIDs == [43])
        #expect(repository.attemptedLessonAssignmentIDs == [43, 43])
    }

    @Test func missingDeniedLessonRequiresStatusBeforeExplicitRetry() async throws {
        let (repository, startedAt) = try await deniedStart()
        repository.mockQueue = []
        repository.completeLessonError = nil
        repository.lessonCompletionReconciliation = .confirmedNotStarted
        let resumed = LessonSessionViewModel(
            repository: repository, studyMaterialRepository: MockStudyMaterialRepository()
        )
        await resumed.load()
        guard case .failed = resumed.state else {
            Issue.record("The missing assignment must remain in recovery.")
            return
        }
        #expect(resumed.primaryQuizActionTitle == "Check Status")
        #expect(resumed.userAnswer == "Ground")
        let pending = try #require(repository.lessonSession)
        #expect(pending.pendingCompletionAssignmentID == 43)
        #expect(pending.pendingCompletionStartedAt == startedAt)
        #expect(pending.draftAnswer == "Ground")
        #expect(pending.submissionErrorMessage == WaniKaniAccessDenial.startLesson.localizedDescription)
        #expect(pending.completionIntentState == .unknown)
        #expect(repository.reconciledLessonAssignmentIDs.isEmpty)
        #expect(repository.attemptedLessonAssignmentIDs == [43])

        await resumed.retryPendingCompletion()
        #expect(repository.reconciledLessonAssignmentIDs == [43])
        #expect(repository.attemptedLessonAssignmentIDs == [43])
        #expect(repository.lessonSession?.completionIntentState == .confirmedNotStarted)
        #expect(repository.lessonSession?.draftAnswer == "Ground")
        #expect(resumed.state == .failed("WaniKani confirmed this lesson was not started."))
        #expect(resumed.primaryQuizActionTitle == "Retry Save")

        await resumed.retryPendingCompletion()
        #expect(repository.attemptedLessonStartedAts == [startedAt, startedAt])
        #expect(repository.completedLessonAssignmentIDs == [43])
        #expect(resumed.state == .complete)
        #expect(repository.lessonSession == nil)
    }

    @Test func missingDeniedLessonStaysReadOnlyAfterDeniedStatusCheck() async throws {
        let (repository, startedAt) = try await deniedStart()
        repository.mockQueue = [LessonQueueItemSnapshot(
            assignmentID: 44,
            subject: SubjectSnapshot(
                id: 102, object: "radical", characters: "山", slug: "mountain", level: 1,
                meanings: [MeaningSnapshot(meaning: "Mountain", primary: true, acceptedAnswer: true)],
                readings: []
            )
        )]
        repository.completeLessonError = nil
        repository.lessonCompletionReconciliationError = WaniKaniAccessDenial.checkLesson
        let resumed = LessonSessionViewModel(
            repository: repository, studyMaterialRepository: MockStudyMaterialRepository()
        )
        await resumed.load()
        await resumed.retryPendingCompletion()
        let denial = WaniKaniAccessDenial.checkLesson.localizedDescription
        #expect(resumed.state == .failed(denial))
        #expect(resumed.primaryQuizActionTitle == "Check Status")
        #expect(repository.reconciledLessonAssignmentIDs == [43])
        #expect(repository.attemptedLessonAssignmentIDs == [43])
        let pending = try #require(repository.lessonSession)
        #expect(pending.completionIntentState == .unknown)
        #expect(pending.pendingCompletionAssignmentID == 43)
        #expect(pending.pendingCompletionStartedAt == startedAt)
        #expect(pending.draftAnswer == "Ground")
        #expect(pending.submissionErrorMessage == denial)
        resumed.retire()

        let next = LessonSessionViewModel(
            repository: repository, studyMaterialRepository: MockStudyMaterialRepository()
        )
        await next.load()
        #expect(next.feedback == .submissionFailed(denial))
        #expect(next.userAnswer == "Ground")
        repository.lessonCompletionReconciliationError = nil
        repository.lessonCompletionReconciliation = .confirmedStarted
        await next.retryPendingCompletion()
        #expect(repository.reconciledLessonAssignmentIDs == [43, 43])
        #expect(repository.attemptedLessonAssignmentIDs == [43])
        #expect(next.state == .quizzing)
        #expect(next.currentSubject?.id == 102)
        #expect(next.userAnswer.isEmpty)
        #expect(repository.lessonSession?.pendingCompletionAssignmentID == nil)
        #expect(repository.lessonSession?.draftAnswer == nil)
    }

    @Test("Lesson retry deadlines advance independently of a frozen completion intent")
    func frozenStudyIntentSurvivesReconstructionWhileOperationalRetryAdvances() async throws {
        let studyDate = Date(timeIntervalSince1970: 1_736_956_800)
        let operationalStart = studyDate.addingTimeInterval(86_400)
        let operationalClock = LessonStudyOperationalClock(operationalStart)
        let repository = MockLessonSessionRepository()
        let materialRepository = MockStudyMaterialRepository()
        repository.mockQueue = [LessonQueueItemSnapshot(
            assignmentID: 43,
            subject: SubjectSnapshot(
                id: 101,
                object: "radical",
                characters: "一",
                slug: "ground",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                readings: []
            )
        )]
        try await freezeIntentAfterRateLimit(
            repository: repository, materialRepository: materialRepository, studyDate: studyDate,
            operationalStart: operationalStart, operationalClock: operationalClock
        )

        operationalClock.set(operationalStart.addingTimeInterval(86_400))
        let replacementStudyDate = studyDate.addingTimeInterval(604_800)
        let resumed = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: materialRepository,
            studyNow: { replacementStudyDate },
            now: { operationalClock.read() }
        )
        await resumed.load()
        try #require(resumed.pendingCompletionAssignmentID == 43)
        #expect(repository.lessonSession?.pendingCompletionStartedAt == studyDate)
        #expect(repository.attemptedLessonAssignmentIDs == [43])

        // A lost response is ambiguous until the fixture explicitly proves non-acceptance.
        repository.lessonCompletionReconciliation = .confirmedNotStarted
        await resumed.retryPendingCompletion()
        #expect(resumed.completionIntentState == .confirmedNotStarted)
        #expect(repository.reconciledLessonAssignmentIDs == [43])
        #expect(repository.attemptedLessonAssignmentIDs == [43])
        #expect(repository.lessonSession?.pendingCompletionStartedAt == studyDate)

        repository.completeLessonError = nil
        operationalClock.set(operationalStart.addingTimeInterval(172_800))
        await resumed.retryPendingCompletion()
        #expect(resumed.state == .complete)
        #expect(repository.attemptedLessonAssignmentIDs == [43, 43])
        #expect(repository.attemptedLessonStartedAts == [studyDate, studyDate])
        #expect(repository.completedLessonAssignmentIDs == [43])
        #expect(repository.lessonSession == nil)
    }

    private func freezeIntentAfterRateLimit(
        repository: MockLessonSessionRepository,
        materialRepository: MockStudyMaterialRepository,
        studyDate: Date,
        operationalStart: Date,
        operationalClock: LessonStudyOperationalClock
    ) async throws {
        repository.error = NetworkError.rateLimited(retryAfter: 3)
        let first = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: materialRepository,
            studyNow: { studyDate },
            now: { operationalClock.read() }
        )

        await first.load()
        let failure = try #require(first.queueFailure)
        #expect(failure.retryNotBefore == operationalStart.addingTimeInterval(3))
        repository.error = nil
        operationalClock.set(operationalStart.addingTimeInterval(2.999))
        await first.retryQueueLoad()
        #expect(first.queueFailure == failure)
        #expect(first.currentSubject == nil)
        #expect(repository.fetchLessonQueueCallCount == 0)

        operationalClock.set(operationalStart.addingTimeInterval(3))
        await first.retryQueueLoad()
        try #require(first.state == .studying)
        #expect(first.queueFailure == nil)
        #expect(repository.fetchLessonQueueCallCount == 1)
        #expect(first.currentSubject?.id == 101)

        repository.completeLessonFailuresRemaining = 1
        repository.completeLessonError = NetworkError.noConnection
        try #require(await first.startQuiz() == .beganQuiz)
        first.userAnswer = "Ground"
        await first.submitCurrentAnswer()
        try #require(first.feedback == .correct)
        await first.continueAfterCorrectAnswer()
        let frozen = try #require(repository.lessonSession)
        #expect(frozen.pendingCompletionAssignmentID == 43)
        #expect(frozen.pendingCompletionStartedAt == studyDate)
        #expect(frozen.completionIntentState == .unknown)
        #expect(repository.attemptedLessonStartedAts == [studyDate])
        #expect(repository.completedLessonAssignmentIDs.isEmpty)
        first.retire()
    }
}

// The Sendable clock protects every read and write of its only mutable value.
private final class LessonStudyOperationalClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(_ value: Date) {
        self.value = value
    }

    func read() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func set(_ value: Date) {
        lock.lock()
        defer { lock.unlock() }
        self.value = value
    }
}

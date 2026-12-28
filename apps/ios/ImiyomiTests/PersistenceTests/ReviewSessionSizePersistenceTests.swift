import Foundation
import SwiftData
import Testing
@testable import WaniKaniCore

@MainActor
struct ReviewSessionSizePersistenceTests {
    private enum Failure: Error { case injected }

    @Test
    func rejectedResizeCannotLeakIntoAnUnrelatedSave() async throws {
        let full = session(limited: false)
        let limited = session(limited: true)
        var observedResize = false
        let store = PersistenceManager(
            inMemory: true, recentMistakeReviewFetcher: { _ in [] },
            saveChanges: { context in
                if let row = try context.fetch(FetchDescriptor<PersistentReviewSession>()).first,
                   try JSONDecoder().decode(ReviewSessionSnapshot.self, from: row.snapshotData) == limited {
                    observedResize = true
                    throw Failure.injected
                }
                try context.save()
            }
        )
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(), reviewRepository: MockReviewRepository(),
            persistenceManager: store
        )
        try await repository.saveReviewSession(full)

        do {
            try await repository.saveReviewSession(limited)
            Issue.record("The injected save failure was ignored")
        } catch Failure.injected {}
        #expect(observedResize)
        #expect(store.context.hasChanges == false)
        #expect(try store.fetchReviewSession() == full)

        store.context.insert(PersistentCompanionQueueItem(
            assignmentID: 99, subjectID: 199, subjectType: "kanji", questionType: "Reading"
        ))
        do {
            try await repository.saveReviewSession(limited)
            Issue.record("A resize must leave a dirty context to its owner")
        } catch ReviewAnswerPersistenceError.dirtyPersistenceContext {}
        #expect(store.context.hasChanges)
        try store.save()
        let reader = ModelContext(store.container)
        let saved = try reader.fetch(FetchDescriptor<PersistentReviewSession>())
        let row = try #require(saved.first)
        #expect(try JSONDecoder().decode(ReviewSessionSnapshot.self, from: row.snapshotData) == full)
        let unrelated = try reader.fetch(FetchDescriptor<PersistentCompanionQueueItem>())
        #expect(unrelated.map(\.assignmentID) == [99])
        #expect(store.context.hasChanges == false)
    }

    private func session(limited: Bool) -> ReviewSessionSnapshot {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let items = (1...2).map { id in
            ReviewSessionQueueEntrySnapshot(
                assignmentID: id, subjectID: id + 100, subjectType: "radical", questionType: "Meaning",
                readyAtStep: .min, srsStage: 1, availableAt: now, unlockedAt: now, startedAt: now,
                passedAt: nil, burnedAt: nil, hidden: false
            )
        }
        let selected = items.prefix(limited ? 1 : 2)
        return ReviewSessionSnapshot(
            state: "ready", phase: "answering", queuePolicy: "normal",
            sessionSize: limited ? .init(selected: 1, available: 2) : nil,
            currentItem: selected.first, currentPromptSource: "unseen", unseenQueue: Array(selected.dropFirst()),
            activeQueue: [], readyOrder: [], sessionItems: selected.map {
                .init(assignmentID: $0.assignmentID, subjectID: $0.subjectID, subjectType: $0.subjectType,
                      incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, meaningCorrect: false,
                      readingCorrect: false, hasReadings: false)
            },
            stepCount: 0, userAnswer: "", lastAnswerCorrect: nil, answerFeedbackHint: nil, submissionError: nil,
            retryAvailableAt: nil, pendingCommitAssignmentID: nil, attemptHistory: [], undo: nil, canUndo: false,
            isRetryingUndoPersistence: false, isWrapUpEnabled: false, wrapUpRemainingCount: 0, timerModeEnabled: false,
            pendingHalfCompletionCount: 0, pronunciationRandomOffset: 0, savedAt: now
        )
    }
}

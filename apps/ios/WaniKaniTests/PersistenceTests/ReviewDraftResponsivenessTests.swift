import XCTest
import SwiftData
@testable import WaniKaniCore

@MainActor
final class ReviewDraftResponsivenessTests: XCTestCase {
    func testRichSessionDraftSaveLeavesMainActorAvailableAndRoundTripsExactly() async throws {
        let store = PersistenceManager(inMemory: true)
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(), reviewRepository: MockReviewRepository(),
            persistenceManager: store
        )
        let subjects = (1...1_500).map { id in
            SubjectSnapshot(
                id: id, object: "vocabulary", characters: "例", slug: "synthetic-\(id)", level: 10,
                meanings: [MeaningSnapshot(meaning: "Example", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "れい", primary: true, acceptedAnswer: true)],
                meaningMnemonic: String(repeating: "Synthetic mnemonic. ", count: 20),
                contextSentences: [ContextSentence(en: "Synthetic example.", ja: "例文。")]
            )
        }
        let snapshot = ReviewSessionSnapshot(
            state: "ready", phase: "answering", queuePolicy: "normal", currentItem: nil,
            currentPromptSource: nil, unseenQueue: [], activeQueue: [], readyOrder: [], sessionItems: [],
            stepCount: 42, userAnswer: "draft", lastAnswerCorrect: nil, answerFeedbackHint: nil,
            submissionError: nil, retryAvailableAt: nil, pendingCommitAssignmentID: nil,
            attemptHistory: [], undo: nil, canUndo: false, isRetryingUndoPersistence: false,
            isWrapUpEnabled: false, wrapUpRemainingCount: 0, timerModeEnabled: false,
            pendingHalfCompletionCount: 0, pronunciationRandomOffset: 0, queueRandomState: 123,
            localResourceBundle: ReviewSessionLocalResourceBundle(subjects: subjects),
            savedAt: Date(timeIntervalSince1970: 1_791_300_000)
        )
        var longestGap = 0.0
        var heartbeatCount = 0
        let heartbeat = Task { @MainActor in
            var previous = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(5))
                heartbeatCount += 1
                let duration = previous.duration(to: .now).components
                longestGap = max(longestGap, Double(duration.seconds) * 1_000 + Double(duration.attoseconds) / 1e15)
                previous = .now
            }
        }
        try await Task.sleep(for: .milliseconds(10))
        let countBeforeSave = heartbeatCount
        try await repository.saveReviewSession(snapshot)
        XCTAssertGreaterThan(heartbeatCount, countBeforeSave,
                             "The main actor must run while the real rich-session save is still outstanding")
        try await Task.sleep(for: .milliseconds(10))
        heartbeat.cancel()
        await heartbeat.value
        print("PERF review-draft-main-actor-max-gap-ms=\(longestGap)")
        XCTAssertEqual(try store.fetchReviewSession(), snapshot)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let row = try XCTUnwrap(store.context.fetch(FetchDescriptor<PersistentReviewSession>()).first)
        XCTAssertEqual(row.snapshotData, try encoder.encode(snapshot), "Background encoding must preserve the durable format")
        XCTAssertLessThan(longestGap, 100, "Draft serialization must not block input or tab navigation")
    }

    func testCancelledDraftCannotReplaceTheLastCommittedSession() async throws {
        let store = PersistenceManager(inMemory: true)
        let saved = ReviewSessionSnapshot.empty()
        try store.saveReviewSession(saved)
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(), reviewRepository: MockReviewRepository(),
            persistenceManager: store
        )
        let task = Task { try await repository.saveReviewSession(.empty()) }
        task.cancel()
        do {
            try await task.value
            XCTFail("Cancelled encoding must not reach the write context")
        } catch is CancellationError { }
        XCTAssertEqual(try store.fetchReviewSession(), saved)
    }

    func testUnsupportedDraftVersionLeavesTheCommittedEnvelopeUntouched() async throws {
        let store = PersistenceManager(inMemory: true)
        let saved = ReviewSessionSnapshot.empty()
        try store.saveReviewSession(saved)
        let repository = ReviewSessionRepository(
            assignmentRepository: MockAssignmentRepository(), reviewRepository: MockReviewRepository(),
            persistenceManager: store
        )
        do {
            try await repository.saveReviewSession(.empty(version: 99))
            XCTFail("An unsupported draft must not reach the write context")
        } catch let error as ReviewMutationError {
            XCTAssertEqual(error, .unsupportedVersion(99))
        }
        XCTAssertEqual(try store.fetchReviewSession(), saved)
    }
}

import Foundation
import WaniKaniCore

public final class MockLessonSessionRepository: LessonSessionRepositoryProtocol, @unchecked Sendable {
    public var mockQueue: [LessonQueueItemSnapshot] = []
    public var availableQueue: [LessonQueueItemSnapshot] = []
    public var relatedSubjects: [SubjectSnapshot] = []
    public var error: Error?
    public var completeLessonError: Error?
    public var completeLessonFailuresRemaining = 0
    public var lessonCompletionReconciliation: LessonCompletionReconciliation = .confirmedNotStarted
    public var lessonCompletionReconciliationError: Error?
    public var fetchLessonQueueCallCount = 0
    public var fetchLessonQueueDelayNanoseconds: UInt64 = 0
    public var completedLessonAssignmentIDs: [Int] = []
    public var attemptedLessonAssignmentIDs: [Int] = []
    public var attemptedLessonStartedAts: [Date] = []
    public var reconciledLessonAssignmentIDs: [Int] = []
    public var lessonSession: LessonSessionSnapshot?
    public var studySettings = StudySettingsSnapshot(
        autoplayAudio: false,
        lessonBatchSize: 5,
        undoButtonEnabled: true,
        lastSyncDate: nil
    )

    public init() {}

    public func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        if let error = error { throw error }
        fetchLessonQueueCallCount += 1
        if fetchLessonQueueDelayNanoseconds > 0 {
            try? await Task.sleep(nanoseconds: fetchLessonQueueDelayNanoseconds)
        }
        return mockQueue
    }

    public func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        if let error = error { throw error }
        return availableQueue.isEmpty ? mockQueue : availableQueue
    }

    public func fetchRelatedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        if let error = error { throw error }
        return relatedSubjects.filter { ids.contains($0.id) }
    }

    public func completeLesson(assignmentID: Int, startedAt: Date) async throws {
        attemptedLessonStartedAts.append(startedAt)
        try await recordLessonCompletion(assignmentID: assignmentID)
    }

    private func recordLessonCompletion(assignmentID: Int) async throws {
        attemptedLessonAssignmentIDs.append(assignmentID)
        if completeLessonFailuresRemaining > 0 {
            completeLessonFailuresRemaining -= 1
            throw completeLessonError ?? NSError(
                domain: "MockLessonSessionRepository",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Could not start assignment"]
            )
        }
        if let completeLessonError { throw completeLessonError }
        completedLessonAssignmentIDs.append(assignmentID)
    }

    public func reconcileLessonCompletion(
        assignmentID: Int
    ) async throws -> LessonCompletionReconciliation {
        reconciledLessonAssignmentIDs.append(assignmentID)
        if let lessonCompletionReconciliationError {
            throw lessonCompletionReconciliationError
        }
        return lessonCompletionReconciliation
    }

    public func fetchLessonSession() async -> LessonSessionSnapshot? {
        lessonSession
    }

    public func saveLessonSession(_ session: LessonSessionSnapshot) async {
        lessonSession = session
    }

    public func clearLessonSession() async {
        lessonSession = nil
    }

    public func fetchStudySettings() async -> StudySettingsSnapshot {
        studySettings
    }
}

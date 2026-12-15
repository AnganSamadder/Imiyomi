import Foundation

/// Read-only server state used to reconcile an ambiguous Lesson completion request.
public enum LessonCompletionReconciliation: Equatable, Sendable {
    case confirmedStarted
    case confirmedNotStarted
}

/// A Lesson repository without a read-only status seam must fail closed.
public enum LessonCompletionReconciliationError: LocalizedError, Equatable, Sendable {
    case unavailable
    case unconfirmedStartResponse
    case accountChanged

    public var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Lesson status cannot be checked right now."
        case .unconfirmedStartResponse:
            return "WaniKani did not confirm that the lesson started. Check status again."
        case .accountChanged:
            return "The signed-in account changed before this lesson could be saved."
        }
    }
}

public protocol LessonSessionRepositoryProtocol: Sendable {
    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot]
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot]
    /// Remaining daily recommendation, independent of batch size, Advanced selection, or a saved session.
    func fetchDailyLessonAllowance() async throws -> Int
    func fetchRelatedSubjects(ids: [Int]) async throws -> [SubjectSnapshot]
    func completeLesson(assignmentID: Int, startedAt: Date) async throws
    func reconcileLessonCompletion(
        assignmentID: Int
    ) async throws -> LessonCompletionReconciliation
    func fetchLessonSession() async -> LessonSessionSnapshot?
    func saveLessonSession(_ session: LessonSessionSnapshot) async
    func clearLessonSession() async
    func fetchStudySettings() async -> StudySettingsSnapshot

    /// Loads durable Lesson progress, surfacing persistence corruption instead of treating it as
    /// an empty session.
    func loadPersistedLessonSession() async throws -> LessonSessionSnapshot?

    /// Replaces durable Lesson progress. Implementations must retain the previous value when this
    /// operation fails.
    func persistLessonSession(_ session: LessonSessionSnapshot) async throws

    /// Removes an ordinary durable Lesson session without clearing a corruption quarantine.
    func discardPersistedLessonSession() async throws

    /// Explicitly clears active and quarantined Lesson progress after user-confirmed recovery.
    func resetLessonSessionPersistence() async throws
}

public extension LessonSessionRepositoryProtocol {
    /// Repositories without an accepted-start history retain the configured recommendation.
    func fetchDailyLessonAllowance() async throws -> Int {
        let settings = await fetchStudySettings()
        return min(max(settings.maximumDailyLessons, 0), 100)
    }

    func loadPersistedLessonSession() async throws -> LessonSessionSnapshot? {
        await fetchLessonSession()
    }

    func persistLessonSession(_ session: LessonSessionSnapshot) async throws {
        await saveLessonSession(session)
    }

    func discardPersistedLessonSession() async throws {
        await clearLessonSession()
    }

    func resetLessonSessionPersistence() async throws {
        throw LessonSessionPersistenceError.resetFailed
    }
}

public extension LessonSessionRepositoryProtocol {
    /// Fails closed so legacy fixture repositories cannot authorize a repeated Start request.
    func reconcileLessonCompletion(
        assignmentID _: Int
    ) async throws -> LessonCompletionReconciliation {
        throw LessonCompletionReconciliationError.unavailable
    }
}

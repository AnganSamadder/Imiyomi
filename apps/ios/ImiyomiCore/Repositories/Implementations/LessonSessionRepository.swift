import Foundation

@MainActor
public final class LessonSessionRepository: LessonSessionRepositoryProtocol {
    private let persistenceManager: PersistenceManager
    private let subjectRepository: SubjectRepositoryProtocol
    private let api: WaniKaniAPI
    private let preferencesManager: PreferencesManager
    private let persistAssignment: (Assignment) throws -> Void
    private let assignmentStartCoordinator: LessonAssignmentStartCoordinator
    private let assignmentStartAccountScope: String
    private let assignmentStartGeneration: UInt64
    private let now: () -> Date
    private let calendar: () -> Calendar

    public init(
        persistenceManager: PersistenceManager,
        subjectRepository: SubjectRepositoryProtocol,
        api: WaniKaniAPI,
        preferencesManager: PreferencesManager? = nil,
        persistAssignment: ((Assignment) throws -> Void)? = nil,
        assignmentStartCoordinator: LessonAssignmentStartCoordinator? = nil,
        assignmentStartAccountScope: String = "default",
        now: @escaping () -> Date = Date.init,
        calendar: @escaping () -> Calendar = { .current }
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.lessonSessionRepository)
        self.persistenceManager = persistenceManager
        self.subjectRepository = subjectRepository
        self.api = api
        self.preferencesManager = preferencesManager ?? PreferencesManager()
        self.persistAssignment = persistAssignment ?? { assignment in
            try persistenceManager.saveAssignmentsOrThrow([assignment])
        }
        self.assignmentStartCoordinator = assignmentStartCoordinator
            ?? LessonAssignmentStartCoordinator()
        self.assignmentStartAccountScope = assignmentStartAccountScope
        self.assignmentStartGeneration = self.assignmentStartCoordinator.currentGeneration()
        self.now = now
        self.calendar = calendar
    }

    public func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        try requireCurrentAccountGeneration()
        let sortedQueue = try await fetchAvailableLessonQueue()
        try requireCurrentAccountGeneration()

        if let session = try preferencesManager.loadLessonSession() {
            if session.pendingCompletionAssignmentID == nil {
                try persistenceManager.requireStudyAccess(assignmentIDs: session.remainingAssignmentIDs)
            }
            let queueByID = Dictionary(uniqueKeysWithValues: sortedQueue.map { ($0.assignmentID, $0) })
            let restored = session.remainingAssignmentIDs.compactMap { queueByID[$0] }
            if !restored.isEmpty {
                return restored
            }
            if session.pendingCompletionAssignmentID == nil {
                try preferencesManager.clearLessonSession()
            }
        }

        let settings = authoritativeStudySettings()
        let batchSize = min(max(settings.lessonBatchSize, 3), 10)
        let dailyRemaining = try await fetchDailyLessonAllowance()
        try requireCurrentAccountGeneration()
        return Array(sortedQueue.prefix(min(batchSize, dailyRemaining)))
    }

    /// Counts confirmed local assignment starts using the device's current calendar day.
    public func fetchDailyLessonAllowance() async throws -> Int {
        try requireCurrentAccountGeneration()
        let settings = authoritativeStudySettings()
        let calendar = calendar()
        let now = now()
        let lessonsStartedToday = persistenceManager.fetchAssignmentSnapshots().count { assignment in
            guard let startedAt = assignment.startedAt else { return false }
            return calendar.isDate(startedAt, inSameDayAs: now)
        }
        return max(0, min(max(settings.maximumDailyLessons, 0), 100) - lessonsStartedToday)
    }

    public func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] {
        try requireCurrentAccountGeneration()
        let assignments = persistenceManager.fetchLessonAssignmentSnapshots(now: now())
        let subjectIDs = assignments.map(\.subjectID)
        let fetchedSubjects = try await subjectRepository.fetchSubjects(ids: subjectIDs)
        try requireCurrentAccountGeneration()
        let subjectsByID = Dictionary(uniqueKeysWithValues: fetchedSubjects.map { ($0.id, $0) })
        let sortedQueue = assignments.compactMap { assignment in
            subjectsByID[assignment.subjectID].map {
                LessonQueueItemSnapshot(
                    assignmentID: assignment.id,
                    subject: $0
                )
            }
        }.sorted(by: lessonQueueSort)
        return sortedQueue
    }

    public func fetchRelatedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        try requireCurrentAccountGeneration()
        guard !ids.isEmpty else { return [] }
        let subjects = try await subjectRepository.fetchSubjects(ids: ids)
        try requireCurrentAccountGeneration()
        return subjects
    }

    public func completeLesson(assignmentID: Int, startedAt: Date) async throws {
        try requireCurrentAccountGeneration()
        try persistenceManager.requireStudyAccess(assignmentIDs: [assignmentID])
        try await completeLesson(
            assignmentID: assignmentID,
            startTask: inFlightAssignmentStart(
                assignmentID: assignmentID,
                startedAt: startedAt
            )
        )
    }

    private func completeLesson(
        assignmentID: Int,
        startTask: Task<Assignment, Error>
    ) async throws {
        do {
            let assignment = try await startTask.value
            try requireCurrentAccountGeneration()
            guard assignment.data.startedAt != nil else {
                throw LessonCompletionReconciliationError.unconfirmedStartResponse
            }
            try persistAssignment(assignment)
            assignmentStartCoordinator.clearTask(
                accountScope: assignmentStartAccountScope,
                generation: assignmentStartGeneration,
                assignmentID: assignmentID
            )
        } catch {
            assignmentStartCoordinator.clearTask(
                accountScope: assignmentStartAccountScope,
                generation: assignmentStartGeneration,
                assignmentID: assignmentID
            )
            throw error
        }
    }

    public func reconcileLessonCompletion(
        assignmentID: Int
    ) async throws -> LessonCompletionReconciliation {
        try requireCurrentAccountGeneration()
        if let startTask = assignmentStartCoordinator.existingTask(
            accountScope: assignmentStartAccountScope,
            generation: assignmentStartGeneration,
            assignmentID: assignmentID
        ) {
            do {
                let assignment = try await startTask.value
                try requireCurrentAccountGeneration()
                guard assignment.data.startedAt != nil else {
                    throw LessonCompletionReconciliationError.unconfirmedStartResponse
                }
                try persistAssignment(assignment)
                assignmentStartCoordinator.clearTask(
                    accountScope: assignmentStartAccountScope,
                    generation: assignmentStartGeneration,
                    assignmentID: assignmentID
                )
                return .confirmedStarted
            } catch {
                assignmentStartCoordinator.clearTask(
                    accountScope: assignmentStartAccountScope,
                    generation: assignmentStartGeneration,
                    assignmentID: assignmentID
                )
                if let reconciliationError = error as? LessonCompletionReconciliationError {
                    throw reconciliationError
                }
            }
        }

        try requireCurrentAccountGeneration()
        let assignment = try await api.getAssignment(id: assignmentID)
        try requireCurrentAccountGeneration()
        try persistAssignment(assignment)
        return assignment.data.startedAt == nil
            ? .confirmedNotStarted
            : .confirmedStarted
    }

    private func inFlightAssignmentStart(
        assignmentID: Int,
        startedAt: Date?
    ) -> Task<Assignment, Error> {
        assignmentStartCoordinator.startTask(
            accountScope: assignmentStartAccountScope,
            generation: assignmentStartGeneration,
            assignmentID: assignmentID
        ) { [api] in
            try await api.startAssignment(id: assignmentID, startedAt: startedAt)
        }
    }

    private func requireCurrentAccountGeneration() throws {
        guard assignmentStartCoordinator.isCurrent(
            generation: assignmentStartGeneration
        ) else {
            throw LessonCompletionReconciliationError.accountChanged
        }
    }

    public func fetchLessonSession() async -> LessonSessionSnapshot? {
        try? await loadPersistedLessonSession()
    }

    public func saveLessonSession(_ session: LessonSessionSnapshot) async {
        try? await persistLessonSession(session)
    }

    public func clearLessonSession() async {
        try? await discardPersistedLessonSession()
    }

    public func loadPersistedLessonSession() async throws -> LessonSessionSnapshot? {
        try requireCurrentAccountGeneration()
        return try preferencesManager.loadLessonSession()
    }

    public func persistLessonSession(_ session: LessonSessionSnapshot) async throws {
        try requireCurrentAccountGeneration()
        try preferencesManager.saveLessonSession(session)
    }

    public func discardPersistedLessonSession() async throws {
        try requireCurrentAccountGeneration()
        try preferencesManager.clearLessonSession()
    }

    public func resetLessonSessionPersistence() async throws {
        try requireCurrentAccountGeneration()
        try preferencesManager.resetLessonSessionPersistence()
    }

    public func fetchStudySettings() async -> StudySettingsSnapshot {
        authoritativeStudySettings()
    }

    private func authoritativeStudySettings() -> StudySettingsSnapshot {
        do {
            return try preferencesManager.loadStudySettingsSnapshot()
        } catch {
            #if DEBUG
            SmartLogger.shared.error("Authoritative Lesson settings could not be loaded")
            #endif
            return preferencesManager.safeDefaultStudySettingsSnapshot()
        }
    }

    private func lessonQueueSort(
        _ lhs: LessonQueueItemSnapshot,
        _ rhs: LessonQueueItemSnapshot
    ) -> Bool {
        if lhs.subject.level != rhs.subject.level {
            return lhs.subject.level < rhs.subject.level
        }

        let lhsType = lessonSubjectTypeOrder(lhs.subject.object)
        let rhsType = lessonSubjectTypeOrder(rhs.subject.object)
        if lhsType != rhsType {
            return lhsType < rhsType
        }

        switch (lhs.subject.lessonPosition, rhs.subject.lessonPosition) {
        case let (lhsPosition?, rhsPosition?) where lhsPosition != rhsPosition:
            return lhsPosition < rhsPosition
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        default:
            break
        }

        let slugOrder = lhs.subject.slug.localizedCaseInsensitiveCompare(rhs.subject.slug)
        if slugOrder != .orderedSame {
            return slugOrder == .orderedAscending
        }
        if lhs.subject.id != rhs.subject.id {
            return lhs.subject.id < rhs.subject.id
        }
        return lhs.assignmentID < rhs.assignmentID
    }

    private func lessonSubjectTypeOrder(_ subjectType: String) -> Int {
        switch subjectType {
        case "radical": 0
        case "kanji": 1
        case "vocabulary": 2
        case "kana_vocabulary": 3
        default: 4
        }
    }
}

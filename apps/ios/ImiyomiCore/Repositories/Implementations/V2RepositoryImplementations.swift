import Foundation

@MainActor
public final class SubjectDetailRepository: SubjectDetailRepositoryProtocol {
    private let subjectRepository: SubjectRepositoryProtocol

    public init(subjectRepository: SubjectRepositoryProtocol) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.subjectDetailRepository)
        self.subjectRepository = subjectRepository
    }

    public func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot? {
        try await subjectRepository.fetchSubject(id: id)
    }
}

@MainActor
public final class SubjectRelationsRepository: SubjectRelationsRepositoryProtocol {
    private let subjectRepository: SubjectRepositoryProtocol

    public init(subjectRepository: SubjectRepositoryProtocol) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.subjectRelationsRepository)
        self.subjectRepository = subjectRepository
    }

    public func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        try await subjectRepository.fetchSubjects(ids: ids)
    }

    public func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        try await subjectRepository.fetchCachedSubjects(ids: ids)
    }
}

@MainActor
public final class SettingsRepository: SettingsRepositoryProtocol {
    private let preferencesManager: PreferencesManager

    public init(preferencesManager: PreferencesManager) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.settingsRepository)
        self.preferencesManager = preferencesManager
    }

    public func loadStudySettings() async -> StudySettingsSnapshot {
        do {
            return try preferencesManager.loadStudySettingsSnapshot()
        } catch {
            #if DEBUG
            SmartLogger.shared.error("Authoritative study settings could not be loaded")
            #endif
            return preferencesManager.safeDefaultStudySettingsSnapshot()
        }
    }

    public func saveStudySettings(_ settings: StudySettingsSnapshot) async {
        try? preferencesManager.saveStudySettingsSnapshot(settings)
    }
}

@MainActor
public final class ReviewHistoryRepository: ReviewHistoryRepositoryProtocol {
    private let persistenceManager: PersistenceManager

    public init(persistenceManager: PersistenceManager) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.reviewHistoryRepository)
        self.persistenceManager = persistenceManager
    }

    public func fetchDailyReviewCounts(from: Date, to: Date) async throws -> [Date: Int] {
        persistenceManager.fetchDailyReviewCounts(from: from, to: to)
    }

    public func fetchSRSStageCounts() async throws -> SRSStageCounts {
        let assignments = persistenceManager.fetchAssignmentSnapshots().filter { !$0.hidden }
        return SRSStageCounts(
            apprentice: assignments.count { (1...4).contains($0.srsStage) },
            guru: assignments.count { (5...6).contains($0.srsStage) },
            master: assignments.count { $0.srsStage == 7 },
            enlightened: assignments.count { $0.srsStage == 8 },
            burned: assignments.count { $0.srsStage == 9 }
        )
    }
}

@MainActor
public final class PendingReviewRepository: PendingReviewRepositoryProtocol {
    private let persistenceManager: PersistenceManager

    public init(persistenceManager: PersistenceManager) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.pendingReviewRepository)
        self.persistenceManager = persistenceManager
    }

    public func fetchPendingReviews() async throws -> [PendingReviewSnapshot] {
        try persistenceManager.fetchPendingReviewsChecked()
    }

    public func upsertPendingReview(_ pending: PendingReviewSnapshot) async throws {
        try persistenceManager.upsertPendingReview(pending)
    }

    public func deletePendingReview(assignmentId: Int) async throws {
        try persistenceManager.deletePendingReview(assignmentID: assignmentId)
    }

    public func countHalfCompletions() async throws -> Int {
        try persistenceManager.countHalfCompletionsChecked()
    }

    public func prunePendingReviews(validAssignmentIDs: Set<Int>) async throws {
        try persistenceManager.prunePendingReviews(validAssignmentIDs: validAssignmentIDs)
    }
}

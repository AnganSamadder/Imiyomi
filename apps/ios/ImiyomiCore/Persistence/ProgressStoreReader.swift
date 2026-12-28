import Foundation
import SwiftData

/// Owns its read context on a background executor. SwiftData objects never cross actors.
/// A fresh context per request sees committed writes without retaining another account's rows.
actor ProgressStoreReader {
    private let container: ModelContainer
    private let historyFetcher: @Sendable (ModelContext) throws -> [PersistentReview]

    init(
        container: ModelContainer,
        historyFetcher: @escaping @Sendable (ModelContext) throws -> [PersistentReview]
    ) {
        self.container = container
        self.historyFetcher = historyFetcher
    }

    func fetch(
        reviewStatistics: [ReviewStatisticData], lastSyncDate: Date?, now: Date,
        catalog: LevelKanjiCatalog? = nil
    ) throws -> ProgressSnapshot {
        try Task.checkCancellation()
        // Construct here, on this actor, rather than transferring the UI write context.
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let user = try context.fetch(FetchDescriptor<PersistentUser>()).first
        let access = SubjectAccess(user?.toDomain())
        // SubjectSnapshot omits hiddenAt. Keep it for practice and the level
        // forecast without removing historical subjects from Progress totals.
        var hiddenSubjectIDs = Set<Int>()
        let subjects = try context.fetch(access.visibleSubjects).map { subject in
            try Task.checkCancellation()
            if subject.hiddenAt != nil { hiddenSubjectIDs.insert(subject.id) }
            return SubjectSnapshot(from: subject)
        }
        let assignments = try context.fetch(FetchDescriptor<PersistentAssignment>()).map {
            AssignmentSnapshot(from: $0)
        }
        let activity = try historyFetcher(context).map { try RetainedReviewActivity(persistent: $0) }
        try Task.checkCancellation()
        let snapshot = ProgressSnapshot(
            currentLevel: user?.level, accountStartedAt: user?.startedAt,
            subjects: subjects, assignments: assignments, retainedReviewActivity: activity,
            reviewStatistics: reviewStatistics, lastSyncDate: lastSyncDate, now: now,
            levelAccess: user.map {
                LevelUpForecast.Access(
                    maximumLevel: access.maximumLevel, isOnVacation: $0.currentVacationStartedAt != nil,
                    paidThrough: $0.periodEndsAt
                )
            },
            hiddenSubjectIDs: hiddenSubjectIDs,
            expectedKanjiIDs: catalog?.accountID == user?.id && catalog?.level == user?.level ? catalog?.ids : nil
        )
        try Task.checkCancellation()
        return snapshot
    }
}

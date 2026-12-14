#if DEBUG
import Foundation
import WaniKaniCore

/// Synthetic account data only. The application selects this after the existing
/// sticky fixture audit and raw transport denial are installed.
@MainActor
final class LessonFixtureController {
    let defaults: UserDefaults
    private let suiteName: String
    let repository: FixtureLessonRepository
    let material = FixtureLessonMaterialRepository()
    let usage = EmptyUsagePatternRepository()
    var bootstrapper: any RootAppBootstrapping
    var verifiedUserID = "fixture-lesson-user"
    var verifyUser: (@MainActor () async throws -> String)?
    var inspection: CachedAccountPersistenceInspection
    var readback: AccountPersistenceModelReadback
    private let seededInspection: CachedAccountPersistenceInspection
    private let seededReadback: AccountPersistenceModelReadback
    private let seededQueue: [LessonQueueItemSnapshot]

    init(scenario: AccountFixtureScenario) {
        precondition(ProductionDependencyConstructionAudit.isFixtureBoundaryActive)
        suiteName = "com.wanikani.app.tests.lessons.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else { preconditionFailure("Fixture defaults unavailable") }
        self.defaults = defaults
        let subject = SubjectSnapshot(id: 101, object: "radical", characters: "一", slug: "one", level: 1,
            meanings: [.init(meaning: "One", primary: true, acceptedAnswer: true)], readings: [])
        repository = FixtureLessonRepository(queue: scenario == .lessonsEmpty ? [] : [
            LessonQueueItemSnapshot(assignmentID: 201, subject: subject)
        ])
        inspection = CachedAccountPersistenceInspection(userIDs: ["fixture-lesson-user"], currentLevels: [1],
            subjects: [subject], assignmentCount: 1, pendingReviewCount: 0, reviewMutationCount: 0)
        readback = AccountPersistenceModelReadback(userCount: 1, subjectCount: 1, meaningCount: 1,
            assignmentCount: 1, reviewCount: 0, pendingReviewCount: 0, reviewMutationCount: 0,
            reviewSessionCount: 0, studyMaterialCount: 0, companionQueueItemCount: 0)
        seededInspection = inspection
        seededReadback = readback
        seededQueue = repository.queue
        bootstrapper = FixtureLessonBootstrapper(failure: scenario == .lessonsOfflineCache ? .noConnection : nil)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        defaults.set(date, forKey: "lastSyncDate")
        let manifest = CachedAccountManifest(
            accountScope: CachedAccountIdentityHasher.hash("fixture-initial-token"),
            userIdentityHash: CachedAccountIdentityHasher.hash(
                scenario == .lessonsWrongAccount ? "different-fixture-user" : "fixture-lesson-user"
            ), successfulSyncAt: date,
            displaySnapshot: CachedAccountManifestDisplaySnapshot(currentLevel: 1, subjectCount: 1,
                assignmentCount: 1, subjects: [CachedSubjectDisplay(subject: subject)])
        )
        defaults.set(try! JSONEncoder().encode(manifest), forKey: "cachedAccountManifest.v1")
    }

    func verifyUserID() async throws -> String {
        if let verifyUser { return try await verifyUser() }
        return verifiedUserID
    }

    func finishSync() {
        // Restore the fixed synthetic account only after successful account clear.
        // Otherwise retain the bootstrap's explicit inspection result, including
        // empty/unreadable results that the real recorder must reject.
        if readback.isEmpty {
            inspection = seededInspection
            readback = seededReadback
            repository.queue = seededQueue
        }
        defaults.set(Date(), forKey: "lastSyncDate")
    }

    func clearAccountData() {
        defaults.removePersistentDomain(forName: suiteName)
        repository.session = nil
        repository.queue = []
        material.values = [:]
        inspection = CachedAccountPersistenceInspection(userIDs: [], currentLevels: [], subjects: [],
            assignmentCount: 0, pendingReviewCount: 0, reviewMutationCount: 0)
        readback = AccountPersistenceModelReadback(userCount: 0, subjectCount: 0, meaningCount: 0,
            assignmentCount: 0, reviewCount: 0, pendingReviewCount: 0, reviewMutationCount: 0,
            reviewSessionCount: 0, studyMaterialCount: 0, companionQueueItemCount: 0)
    }

    func dispose() { defaults.removePersistentDomain(forName: suiteName) }
}

@MainActor
private struct FixtureLessonBootstrapper: RootAppBootstrapping {
    let failure: NetworkError?
    func bootstrap(apiToken: String, progress: @escaping @MainActor (String) -> Void) async throws {
        try Task.checkCancellation()
        progress("Preparing synthetic lesson data...")
        if let failure { throw failure }
    }
}

@MainActor
final class FixtureLessonRepository: LessonSessionRepositoryProtocol {
    var queue: [LessonQueueItemSnapshot]
    var session: LessonSessionSnapshot?
    init(queue: [LessonQueueItemSnapshot]) { self.queue = queue }
    func fetchLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchAvailableLessonQueue() async throws -> [LessonQueueItemSnapshot] { queue }
    func fetchRelatedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] { [] }
    func completeLesson(assignmentID: Int, startedAt: Date) async throws {
        queue.removeAll { $0.assignmentID == assignmentID }
    }
    func reconcileLessonCompletion(assignmentID: Int) async throws -> LessonCompletionReconciliation {
        queue.contains { $0.assignmentID == assignmentID } ? .confirmedNotStarted : .confirmedStarted
    }
    func fetchLessonSession() async -> LessonSessionSnapshot? { session }
    func saveLessonSession(_ session: LessonSessionSnapshot) async { self.session = session }
    func clearLessonSession() async { session = nil }
    func fetchStudySettings() async -> StudySettingsSnapshot {
        StudySettingsSnapshot(autoplayAudio: false, lessonBatchSize: 5, undoButtonEnabled: true, lastSyncDate: nil)
    }
}

@MainActor
final class FixtureLessonMaterialRepository: StudyMaterialRepositoryProtocol {
    var values: [Int: StudyMaterialSnapshot] = [:]
    func syncStudyMaterials(subjectIDs: [Int]?) async throws {}
    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? { values[subjectID] }
    func upsertStudyMaterial(subjectID: Int, meaningNote: String?, readingNote: String?, meaningSynonyms: [String]) async throws -> StudyMaterialSnapshot {
        let value = StudyMaterialSnapshot(subjectID: subjectID, meaningNote: meaningNote, readingNote: readingNote,
            meaningSynonyms: meaningSynonyms, updatedAt: Date())
        values[subjectID] = value
        return value
    }
}
#endif

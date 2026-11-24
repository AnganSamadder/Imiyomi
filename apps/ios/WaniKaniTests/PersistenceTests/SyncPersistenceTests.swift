import XCTest
import SwiftData
@testable import WaniKaniCore

@MainActor
final class SyncPersistenceTests: XCTestCase {
    func test_malformedOfflineSynonymCoverageCannotBeOverwrittenByAStudyMaterialSave() throws {
        let persistence = PersistenceManager(inMemory: true)
        let unreadable = Data("invalid cache data".utf8)
        let row = PersistentReviewSession(id: "offline-review-synonyms", version: 1,
                                          snapshotData: unreadable, updatedAt: Date())
        persistence.context.insert(row)
        try persistence.save()

        let edit = StudyMaterialSnapshot(subjectID: 42, meaningNote: "Draft", readingNote: nil,
                                         meaningSynonyms: ["New synonym"], updatedAt: Date())
        XCTAssertThrowsError(try persistence.saveStudyMaterialSnapshot(edit))
        XCTAssertThrowsError(try persistence.replaceStudyMaterials([], forRequestedSubjectIDs: [42]))
        XCTAssertNil(persistence.fetchStudyMaterial(subjectID: 42))
        XCTAssertEqual(row.snapshotData, unreadable)
        XCTAssertFalse(persistence.context.hasChanges)
    }

    func test_assignmentBatchRejectsDirtyContextIncludingEmptyInput() throws {
        for assignments in [[], [syncTestAssignment()]] {
            let persistence = PersistenceManager(inMemory: true)
            persistence.context.autosaveEnabled = false
            let pending = PersistentMeaning(meaning: "Pending", primary: false, acceptedAnswer: true)
            persistence.context.insert(pending)

            XCTAssertThrowsError(try persistence.saveAssignmentsOrThrow(assignments)) { error in
                XCTAssertEqual(error as? ReviewAnswerPersistenceError, .dirtyPersistenceContext)
            }

            XCTAssertTrue(persistence.context.hasChanges)
            XCTAssertEqual(pending.meaning, "Pending")
            let fresh = ModelContext(persistence.container)
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentMeaning>()), 0)
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentAssignment>()), 0)
            try persistence.save()
            XCTAssertEqual(try ModelContext(persistence.container).fetchCount(FetchDescriptor<PersistentMeaning>()), 1)
        }
    }

    func test_legacyWritersLeaveUnrelatedPendingInsertUncommitted() throws {
        let writers: [(String, (PersistenceManager) -> Void)] = [
            ("user", { $0.saveUser(.mock()) }),
            ("subjects", { $0.saveSubjects([syncTestSubject()]) }),
            ("insert subjects", { $0.insertSubjects([syncTestSubject()]) }),
            ("replace subjects", { $0.replaceAllSubjects(with: [syncTestSubject()]) }),
            ("assignments", { $0.saveAssignments([syncTestAssignment()]) })
        ]
        for (name, write) in writers {
            let persistence = PersistenceManager(inMemory: true)
            persistence.context.autosaveEnabled = false
            let pending = PersistentMeaning(meaning: "Pending", primary: false, acceptedAnswer: true)
            persistence.context.insert(pending)

            write(persistence)

            XCTAssertTrue(persistence.context.hasChanges, name)
            XCTAssertEqual(pending.meaning, "Pending", name)
            let fresh = ModelContext(persistence.container)
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentMeaning>()), 0, name)
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentUser>()), 0, name)
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentSubject>()), 0, name)
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentAssignment>()), 0, name)
            try persistence.save()
            XCTAssertEqual(try ModelContext(persistence.container).fetchCount(FetchDescriptor<PersistentMeaning>()), 1, name)
        }
    }

    func test_checkedWritersPreserveDirtyInsertsAndEditsWithoutSaving() throws {
        let writers: [(String, (PersistenceManager) throws -> Void)] = [
            ("user", { try $0.saveUserOrThrow(.mock()) }),
            ("subjects", { try $0.saveSubjectsOrThrow([syncTestSubject()]) }),
            ("empty subjects", { try $0.saveSubjectsOrThrow([]) }),
            ("insert", { try $0.insertSubjectsOrThrow([syncTestSubject()]) }),
            ("empty insert", { try $0.insertSubjectsOrThrow([]) }),
            ("replace", { try $0.replaceAllSubjectsOrThrow(with: [syncTestSubject()]) }),
            ("empty replace", { try $0.replaceAllSubjectsOrThrow(with: []) }),
            ("assignments", { try $0.saveAssignmentsOrThrow([syncTestAssignment()]) }),
            ("empty assignments", { try $0.saveAssignmentsOrThrow([]) })
        ]
        for (name, write) in writers {
            for isEdit in [false, true] {
                let faults = SyncStoreFaults()
                let persistence = makeSyncPersistence(faults)
                let pending = PersistentMeaning(meaning: "Original", primary: false, acceptedAnswer: true)
                persistence.context.insert(pending)
                if isEdit { try persistence.save() }
                pending.meaning = "Pending"
                let savesBefore = faults.saveCount

                XCTAssertThrowsError(try write(persistence)) { error in
                    XCTAssertEqual(error as? ReviewAnswerPersistenceError, .dirtyPersistenceContext, name)
                }

                XCTAssertEqual(faults.saveCount, savesBefore, name)
                XCTAssertEqual(faults.lookupCount, 0, name)
                XCTAssertTrue(persistence.context.hasChanges, name)
                XCTAssertEqual(pending.meaning, "Pending", name)
                let committed = try ModelContext(persistence.container).fetch(FetchDescriptor<PersistentMeaning>())
                XCTAssertEqual(committed.map(\.meaning), isEdit ? ["Original"] : [], name)
                try persistence.save()
                XCTAssertEqual(try ModelContext(persistence.container).fetch(FetchDescriptor<PersistentMeaning>()).map(\.meaning), ["Pending"], name)
            }
        }
    }

    func test_legacyWritersPreservePendingEditsIncludingEmptyCalls() throws {
        let writers: [(PersistenceManager) -> Void] = [
            { $0.saveUser(.mock()) }, { $0.saveSubjects([syncTestSubject()]) },
            { $0.saveSubjects([]) }, { $0.insertSubjects([syncTestSubject()]) },
            { $0.insertSubjects([]) }, { $0.replaceAllSubjects(with: [syncTestSubject()]) },
            { $0.replaceAllSubjects(with: []) }, { $0.saveAssignments([syncTestAssignment()]) },
            { $0.saveAssignments([]) }
        ]
        for write in writers {
            let faults = SyncStoreFaults()
            let persistence = makeSyncPersistence(faults)
            let pending = PersistentMeaning(meaning: "Original", primary: false, acceptedAnswer: true)
            persistence.context.insert(pending)
            try persistence.save()
            pending.meaning = "Pending"
            let savesBefore = faults.saveCount
            write(persistence)
            XCTAssertEqual(faults.saveCount, savesBefore)
            XCTAssertTrue(persistence.context.hasChanges)
            XCTAssertEqual(pending.meaning, "Pending")
            XCTAssertEqual(try ModelContext(persistence.container).fetch(FetchDescriptor<PersistentMeaning>()).map(\.meaning), ["Original"])
            try persistence.save()
            XCTAssertEqual(try ModelContext(persistence.container).fetch(FetchDescriptor<PersistentMeaning>()).map(\.meaning), ["Pending"])
        }
    }

    func test_failedUserReplacementRetainsCommittedUser() throws {
        let faults = SyncStoreFaults()
        let persistence = makeSyncPersistence(faults)
        try persistence.saveUserOrThrow(.mock(id: "old-user"))
        faults.failSaveAt = faults.saveCount + 1
        XCTAssertThrowsError(try persistence.saveUserOrThrow(.mock(id: "new-user"))) { error in
            XCTAssertEqual(error as? SyncTestFailure, .save)
        }
        XCTAssertEqual(try ModelContext(persistence.container).fetch(FetchDescriptor<PersistentUser>()).map(\.id), ["old-user"])
        XCTAssertFalse(persistence.context.hasChanges)
    }

    func test_failedSubjectWritesRetainCommittedCatalogAndMeanings() throws {
        let writers: [(PersistenceManager) throws -> Void] = [
            { try $0.saveSubjectsOrThrow([syncTestSubject(meaning: "Changed")]) },
            { try $0.insertSubjectsOrThrow([syncTestSubject(id: 3)]) },
            { try $0.replaceAllSubjectsOrThrow(with: [syncTestSubject(id: 3)]) },
            { try $0.replaceAllSubjectsOrThrow(with: []) }
        ]
        for write in writers {
            let faults = SyncStoreFaults()
            let persistence = makeSyncPersistence(faults)
            try persistence.saveSubjectsOrThrow([syncTestSubject()])
            faults.failSaveAt = faults.saveCount + 1
            XCTAssertThrowsError(try write(persistence)) { error in
                XCTAssertEqual(error as? SyncTestFailure, .save)
            }
            let fresh = ModelContext(persistence.container)
            XCTAssertEqual(try fresh.fetch(FetchDescriptor<PersistentSubject>()).map(\.id), [2])
            XCTAssertEqual(try fresh.fetch(FetchDescriptor<PersistentMeaning>()).map(\.meaning), ["Ground"])
            XCTAssertFalse(persistence.context.hasChanges)
        }
    }

    func test_emptyReplacementSavesExactlyOnce() throws {
        let faults = SyncStoreFaults()
        let persistence = makeSyncPersistence(faults)
        try persistence.saveSubjectsOrThrow([syncTestSubject()])
        let savesBefore = faults.saveCount
        try persistence.replaceAllSubjectsOrThrow(with: [])
        XCTAssertEqual(faults.saveCount, savesBefore + 1)
        let fresh = ModelContext(persistence.container)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentSubject>()), 0)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentMeaning>()), 0)
    }

    func test_secondAssignmentLookupFailureRollsBackEarlierUpdateWithoutSaving() throws {
        let faults = SyncStoreFaults()
        let persistence = makeSyncPersistence(faults)
        try persistence.saveAssignmentsOrThrow([syncTestAssignment()])
        let savesBefore = faults.saveCount
        faults.failLookupAt = faults.lookupCount + 2
        XCTAssertThrowsError(try persistence.saveAssignmentsOrThrow([
            syncTestAssignment(srsStage: 3), syncTestAssignment(id: 4)
        ])) { error in
            XCTAssertEqual(error as? SyncTestFailure, .lookup)
        }
        XCTAssertEqual(faults.saveCount, savesBefore)
        let rows = try ModelContext(persistence.container).fetch(FetchDescriptor<PersistentAssignment>())
        XCTAssertEqual(rows.map(\.id), [1])
        XCTAssertEqual(rows.map(\.srsStage), [0])
        XCTAssertFalse(persistence.context.hasChanges)
    }

    func test_assignmentSaveFailureRollsBackUpdateAndInsertion() throws {
        let faults = SyncStoreFaults()
        let persistence = makeSyncPersistence(faults)
        try persistence.saveAssignmentsOrThrow([syncTestAssignment()])
        faults.failSaveAt = faults.saveCount + 1
        XCTAssertThrowsError(try persistence.saveAssignmentsOrThrow([
            syncTestAssignment(srsStage: 3), syncTestAssignment(id: 4)
        ])) { error in
            XCTAssertEqual(error as? SyncTestFailure, .save)
        }
        let rows = try ModelContext(persistence.container).fetch(FetchDescriptor<PersistentAssignment>())
        XCTAssertEqual(rows.map(\.id), [1])
        XCTAssertEqual(rows.map(\.srsStage), [0])
        XCTAssertFalse(persistence.context.hasChanges)
    }

    func test_reviewFinalizationLookupFailurePreservesWholeCommittedTransaction() throws {
        let faults = SyncStoreFaults()
        let persistence = makeSyncPersistence(faults)
        let mutation = try seedAcceptedSyncReview(persistence)
        let originalSession = try XCTUnwrap(persistence.fetchReviewSession())
        let savesBefore = faults.saveCount
        faults.failLookupAt = faults.lookupCount + 1

        XCTAssertThrowsError(try persistence.finalizeAcceptedReviewMutation(
            mutation, sessionSnapshot: .empty()
        )) { error in
            XCTAssertEqual(error as? SyncTestFailure, .lookup)
        }

        XCTAssertEqual(faults.saveCount, savesBefore)
        let fresh = ModelContext(persistence.container)
        XCTAssertEqual(try fresh.fetch(FetchDescriptor<PersistentAssignment>()).map(\.srsStage), [0])
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentReview>()), 0)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentPendingReview>()), 1)
        let journal = try XCTUnwrap(fresh.fetch(FetchDescriptor<PersistentReviewMutation>()).first)
        XCTAssertEqual(journal.phase, ReviewMutationPhase.accepted.rawValue)
        XCTAssertEqual(try JSONDecoder().decode(ReviewMutationPayload.self, from: journal.payloadData), mutation.payload)
        XCTAssertEqual(try JSONDecoder().decode(ReviewMutationAcceptedResult.self, from: XCTUnwrap(journal.acceptedResultData)), mutation.acceptedResult)
        let session = try XCTUnwrap(fresh.fetch(FetchDescriptor<PersistentReviewSession>()).first)
        XCTAssertEqual(try JSONDecoder().decode(ReviewSessionSnapshot.self, from: session.snapshotData), originalSession)
        XCTAssertFalse(persistence.context.hasChanges)
    }

    func test_reviewFinalizationStillCommitsAssignmentAndJournalCleanupTogether() throws {
        let faults = SyncStoreFaults()
        let persistence = makeSyncPersistence(faults)
        let mutation = try seedAcceptedSyncReview(persistence)
        let savesBefore = faults.saveCount
        try persistence.finalizeAcceptedReviewMutation(mutation)
        XCTAssertEqual(faults.saveCount, savesBefore + 1)
        let fresh = ModelContext(persistence.container)
        XCTAssertEqual(try fresh.fetch(FetchDescriptor<PersistentAssignment>()).map(\.srsStage), [1])
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentReview>()), 1)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentPendingReview>()), 0)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentReviewMutation>()), 0)
    }

}

func syncTestAssignment(
    id: Int = 1, subjectID: Int = 2, srsStage: Int = 0,
    unlockedAt: Date? = Date(timeIntervalSince1970: 1_700_000_000),
    startedAt: Date? = nil, hidden: Bool = false
) -> Assignment {
    Assignment(
        id: id, object: "assignment", url: "https://api.wanikani.com/v2/assignments/\(id)",
        dataUpdatedAt: nil,
        data: AssignmentData(
            createdAt: Date(timeIntervalSince1970: 1_700_000_000), subjectID: subjectID,
            subjectType: .radical, srsStage: srsStage,
            unlockedAt: unlockedAt, startedAt: startedAt, availableAt: nil, hidden: hidden
        )
    )
}


enum SyncTestFailure: Error, Equatable {
    case save
    case lookup
    case transport
}

@MainActor
final class SyncStoreFaults {
    var saveCount = 0
    var lookupCount = 0
    var failSaveAt: Int?
    var failLookupAt: Int?

    func save(_ context: ModelContext) throws {
        saveCount += 1
        if saveCount == failSaveAt { throw SyncTestFailure.save }
        try context.save()
    }

    func fetch(_ context: ModelContext, _ descriptor: FetchDescriptor<PersistentAssignment>) throws -> [PersistentAssignment] {
        lookupCount += 1
        if lookupCount == failLookupAt { throw SyncTestFailure.lookup }
        return try context.fetch(descriptor)
    }
}

@MainActor
func makeSyncPersistence(_ faults: SyncStoreFaults) -> PersistenceManager {
    let persistence = PersistenceManager(
        inMemory: true,
        recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
        saveChanges: { try faults.save($0) },
        assignmentFetcher: { try faults.fetch($0, $1) }
    )
    persistence.context.autosaveEnabled = false
    return persistence
}

@MainActor
private func seedAcceptedSyncReview(_ persistence: PersistenceManager) throws -> ReviewMutationSnapshot {
    let date = Date(timeIntervalSince1970: 1_700_000_000)
    try persistence.saveAssignmentsOrThrow([syncTestAssignment()])
    try persistence.upsertPendingReview(PendingReviewSnapshot(
        assignmentID: 1, subjectID: 2, subjectType: "radical", hasReadings: false,
        meaningCompleted: true, readingCompleted: false,
        incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: date
    ))
    try persistence.saveReviewSession(.empty())
    let review = Review(id: 50, object: "review", url: "", dataUpdatedAt: nil, data: ReviewData(
        createdAt: date, assignmentID: 1, subjectID: 2, spacedRepetitionSystemID: 1,
        startingSRSStage: 0, endingSRSStage: 1,
        incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
    ))
    let mutation = ReviewMutationSnapshot(
        payload: ReviewMutationPayload(
            assignmentID: 1, subjectID: 2, subjectType: "radical",
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, createdAt: date
        ), phase: .accepted,
        acceptedResult: ReviewMutationAcceptedResult(review: review, updatedAssignment: syncTestAssignment(srsStage: 1)),
        updatedAt: date
    )
    try persistence.saveReviewMutation(mutation)
    return mutation
}

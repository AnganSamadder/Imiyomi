import XCTest
import SwiftData
@testable import WaniKaniCore

@MainActor
final class SyncPersistenceTests: XCTestCase {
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
}

func syncTestAssignment() -> Assignment {
    Assignment(
        id: 1, object: "assignment", url: "https://api.wanikani.com/v2/assignments/1",
        dataUpdatedAt: nil,
        data: AssignmentData(
            createdAt: Date(timeIntervalSince1970: 1_700_000_000), subjectID: 2,
            subjectType: .radical, srsStage: 0,
            unlockedAt: Date(timeIntervalSince1970: 1_700_000_000),
            startedAt: nil, availableAt: nil
        )
    )
}

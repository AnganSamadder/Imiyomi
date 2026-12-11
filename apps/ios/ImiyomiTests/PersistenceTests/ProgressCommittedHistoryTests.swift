import Foundation
import SwiftData
import Testing
@testable import WaniKaniCore

@MainActor
struct ProgressCommittedHistoryTests {
    @Test("A failed review save cannot add non-durable retained activity")
    func failedSaveKeepsHistoryAtLastCommit() throws {
        var shouldFailSave = false
        let persistence = PersistenceManager(
            inMemory: true,
            recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
            saveChanges: { context in
                if shouldFailSave { throw SaveFailure.synthetic }
                try context.save()
            }
        )
        try persistence.saveSubmittedReview(review(assignmentID: 42))
        let committed = try persistence.fetchRetainedReviewActivityChecked()
        try #require(committed.count == 1)
        shouldFailSave = true

        #expect(throws: SaveFailure.synthetic) {
            try persistence.saveSubmittedReview(review(assignmentID: 43))
        }
        // Prove the failed writer really left an inserted, unsaved history row.
        try #require(persistence.context.hasChanges)
        try #require(persistence.context.fetch(FetchDescriptor<PersistentReview>()).count == 2)

        #expect(try persistence.fetchRetainedReviewActivityChecked() == committed)
        // The read must not roll back or save pending writer state.
        #expect(persistence.context.hasChanges)
        #expect(try persistence.context.fetch(FetchDescriptor<PersistentReview>()).count == 2)

        shouldFailSave = false
        try persistence.save()
        #expect(try persistence.fetchRetainedReviewActivityChecked().map(\.assignmentID).sorted() == [42, 43])
    }

    @Test("An inserted row contributes to retained activity only after a successful save")
    func unsavedInsertDoesNotBecomeHistory() throws {
        let persistence = PersistenceManager(inMemory: true)
        persistence.context.insert(PersistentReview(id: -1, from: review(assignmentID: 42)))
        try #require(persistence.context.hasChanges)
        try #require(persistence.context.fetch(FetchDescriptor<PersistentReview>()).count == 1)

        #expect(try persistence.fetchRetainedReviewActivityChecked().isEmpty)
        #expect(persistence.context.hasChanges)

        try persistence.save()
        #expect(try persistence.fetchRetainedReviewActivityChecked().map(\.assignmentID) == [42])
    }

    @Test("A pending edit cannot replace committed history facts or be discarded by a read")
    func pendingEditKeepsCommittedFactsUntilSaved() throws {
        let persistence = PersistenceManager(inMemory: true)
        try persistence.saveSubmittedReview(review(assignmentID: 42))
        let committed = try persistence.fetchRetainedReviewActivityChecked()
        try #require(committed.first?.incorrectMeaningAnswers == 0)
        let stored = try #require(persistence.context.fetch(FetchDescriptor<PersistentReview>()).first)
        stored.incorrectMeaningAnswers = 7
        try #require(persistence.context.hasChanges)

        #expect(try persistence.fetchRetainedReviewActivityChecked() == committed)
        #expect(stored.incorrectMeaningAnswers == 7)
        #expect(persistence.context.hasChanges)

        try persistence.save()
        #expect(try persistence.fetchRetainedReviewActivityChecked().first?.incorrectMeaningAnswers == 7)
    }

    private func review(assignmentID: Int) -> Review {
        let completedAt = Date(timeIntervalSince1970: 1_791_300_000 + Double(assignmentID))
        return Review(
            id: 0,
            object: "review",
            url: "synthetic-review",
            dataUpdatedAt: completedAt,
            data: ReviewData(
                createdAt: completedAt,
                assignmentID: assignmentID,
                subjectID: assignmentID * 10,
                spacedRepetitionSystemID: 1,
                startingSRSStage: 1,
                endingSRSStage: 2,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )
        )
    }

    private enum SaveFailure: Error, Equatable {
        case synthetic
    }
}

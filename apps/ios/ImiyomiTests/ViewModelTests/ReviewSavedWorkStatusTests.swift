import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

struct ReviewSavedWorkStatusTests {
    private typealias Status = ReviewSavedWorkStatus
    private let completed = Date(timeIntervalSince1970: 1_790_000_000)

    @Test func olderOfflineRecordsKeepTheirEvidenceInOnlineOnlyMode() {
        func status(_ saved: OfflineReviewSyncStatus) -> Status {
            .offline(saved, availability: .onlineOnly, checkAvailable: true)
        }
        #expect(status(.waiting) == .localOnly)
        #expect(status(.unconfirmed) == .unconfirmed(canCheck: false))
        #expect(status(.unconfirmedReviewAvailable) == .returnedToReviews)
        #expect(status(.needsReview) == .needsReview)
        #expect(status(.scheduleChanged) == .scheduleChanged)
        #expect(status(.synced) == .synced)
    }

    @Test func onlyAnUnconfirmedUploadWithALiveCheckOffersStatusLookup() {
        #expect(Status.offline(.waiting, availability: .enabled, checkAvailable: true) == .waiting)
        #expect(Status.offline(.unconfirmed, availability: .enabled, checkAvailable: false) == .unconfirmed(canCheck: false))
        #expect(Status.offline(.unconfirmed, availability: .enabled, checkAvailable: true) == .unconfirmed(canCheck: true))
        #expect(Status.offline(.unconfirmedReviewAvailable, availability: .enabled, checkAvailable: true) == .returnedToReviews)
    }

    @Test func staleHalfReviewDoesNotInheritAnotherAssignmentsReceipt() throws {
        let neighbor = try evidence(.accepted, id: 43, receipt: receipt(id: 43))
        #expect(status([neighbor], pending: [progress(readingCompleted: false)]) == .incomplete)
        #expect(status([neighbor]) == .unknown)
        #expect(status([neighbor], pending: [progress()]) == .unknown)
        let prepared = try evidence(.prepared)
        #expect(status([neighbor, prepared]) == .prepared)
    }

    @Test func onlyAnExactPermissionDenialIsIdentifiedAsSuch() throws {
        let denial = WaniKaniAccessDenial.submitReview.localizedDescription
        let denied = try evidence(.retryable, message: denial)
        let paused = try evidence(.retryable, message: denial, retry: completed)
        let lost = try evidence(.reconciliationRequired, message: denial)
        let failed = try evidence(.retryable, message: "Synthetic failure")
        #expect(status([denied], pending: [progress()]) == .denied)
        #expect(status([paused]) == .notAccepted)
        #expect(status([failed]) == .notAccepted)
        #expect(status([lost]) == .unconfirmed(canCheck: false))
    }

    @Test func ambiguousOrUnsupportedEvidenceFailsClosed() throws {
        let prepared = try evidence(.prepared)
        let future = try evidence(.prepared, version: 99)
        let unknown = try evidence(.prepared, phaseName: "future")
        let malformed = try evidence(.retryable, payloadData: Data())
        #expect(status([prepared, prepared]) == .unknown)
        #expect(status([prepared], pending: [progress(), progress()]) == .unknown)
        #expect(status([future]) == .unknown)
        #expect(status([unknown]) == .unknown)
        #expect(status([malformed]) == .unknown)
    }

    @Test func confirmationRequiresAMatchingReceiptAndLocalCompletion() throws {
        let accepted = try evidence(.accepted, receipt: receipt(id: 42))
        let missing = try evidence(.accepted)
        let unrelated = try evidence(.accepted, receipt: receipt(id: 43))
        let contradictory = try evidence(.reconciliationRequired, receipt: receipt(id: 42))
        #expect(status([accepted], pending: [progress()]) == .synced)
        #expect(status([accepted], pending: [progress(readingCompleted: false)]) == .unknown)
        #expect(status([accepted], pending: [progress(at: completed.addingTimeInterval(1))]) == .unknown)
        #expect(status([missing]) == .unknown)
        #expect(status([unrelated]) == .unknown)
        #expect(status([contradictory]) == .unknown)
    }

    private func status(
        _ mutations: [ReviewRecoveryMutationEvidence], pending: [ReviewRecoveryPendingEvidence] = []
    ) -> Status {
        .archived(assignmentID: 42, mutations: mutations, pending: pending)
    }

    private func progress(readingCompleted: Bool = true, at date: Date? = nil) -> ReviewRecoveryPendingEvidence {
        ReviewRecoveryPendingEvidence(PendingReviewSnapshot(
            assignmentID: 42, subjectID: 420, subjectType: "kanji", hasReadings: true,
            meaningCompleted: true, readingCompleted: readingCompleted, incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0, updatedAt: date ?? completed
        ))
    }

    private func evidence(
        _ phase: ReviewMutationPhase, id: Int = 42, version: Int = 1, phaseName: String? = nil,
        payloadData: Data? = nil, receipt: Data? = nil, message: String? = nil, retry: Date? = nil
    ) throws -> ReviewRecoveryMutationEvidence {
        let payload = ReviewMutationPayload(
            assignmentID: id, subjectID: 420, subjectType: "kanji",
            incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0, createdAt: completed
        )
        return ReviewRecoveryMutationEvidence(
            assignmentID: id, version: version, payloadData: try payloadData ?? JSONEncoder().encode(payload),
            phase: phaseName ?? phase.rawValue, acceptedResultData: receipt, statusMessage: message,
            retryAvailableAt: retry, updatedAt: completed.addingTimeInterval(120)
        )
    }

    private func receipt(id: Int) throws -> Data {
        let review = Review(id: 0, object: "review", url: "", dataUpdatedAt: nil, data: ReviewData(
            createdAt: completed, assignmentID: id, subjectID: 420, spacedRepetitionSystemID: 1,
            startingSRSStage: 4, endingSRSStage: 3, incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0
        ))
        return try JSONEncoder().encode(ReviewMutationAcceptedResult(review: review, updatedAssignment: nil))
    }
}

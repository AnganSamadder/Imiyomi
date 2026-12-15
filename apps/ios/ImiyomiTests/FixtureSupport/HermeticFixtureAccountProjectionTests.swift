import Foundation
import Testing
@testable import WaniKaniCore

struct HermeticFixtureAccountProjectionTests {
    private let syncDate = Date(timeIntervalSince1970: 1_700_000_000)

    @Test
    func confirmedAssignmentUpdatesOneSubjectAndPreservesOtherCohorts() throws {
        var projection = try seed()
        let otherAssignment = projection.assignments[1]
        let otherSubject = projection.subjects[1]
        let browserSubject = projection.subjects[2]
        #expect(projection.subjects[0].catalogState == .inLessons)

        let started = assignment(id: 10, subjectID: 1, stage: 1)
        try projection.publishConfirmedAssignment(started)

        #expect(projection.assignments == [started, otherAssignment])
        #expect(projection.subjects[0].catalogState == .inReviews)
        #expect(projection.subjects[1] == otherSubject)
        #expect(projection.subjects[2] == browserSubject)
        #expect(projection.subjects[2].catalogState == .burned)
        #expect(projection.reviews.isEmpty)
        #expect(projection.currentLevel == 12)
        #expect(projection.lastFullSyncDate == syncDate)
    }

    @Test
    func acceptedReviewPublishesExactStageAndReplayCannotRollbackLaterState() throws {
        var projection = try seed()
        let firstReview = review(endingStage: 5)
        let firstAssignment = assignment(id: 20, subjectID: 2, stage: 5)
        try projection.publishConfirmedAssignment(firstAssignment, acceptedReview: firstReview)
        #expect(projection.assignments[1].srsStage == 5)
        #expect(projection.reviews == [firstReview])

        let laterReview = review(endingStage: 9, createdAt: syncDate.addingTimeInterval(200))
        let laterAssignment = assignment(id: 20, subjectID: 2, stage: 9)
        try projection.publishConfirmedAssignment(laterAssignment, acceptedReview: laterReview)
        let laterProjection = projection
        try projection.publishConfirmedAssignment(firstAssignment, acceptedReview: firstReview)
        #expect(projection == laterProjection)
        #expect(projection.subjects[1].catalogState == .burned)
        #expect(projection.reviews == [firstReview, laterReview])
        #expect(projection.lastFullSyncDate == syncDate)
    }

    @Test
    func conflictingOrOrphanResponsesFailWithoutPartialPublication() throws {
        var projection = try seed()
        let accepted = review(endingStage: 5)
        let updated = assignment(id: 20, subjectID: 2, stage: 5)
        try projection.publishConfirmedAssignment(updated, acceptedReview: accepted)
        let before = projection

        #expect(throws: HermeticFixtureAccountProjectionError.conflictingReview(20)) {
            try projection.publishConfirmedAssignment(
                updated, acceptedReview: review(endingStage: 5, incorrectMeaningAnswers: 1)
            )
        }
        #expect(throws: HermeticFixtureAccountProjectionError.conflictingReview(20)) {
            try projection.publishConfirmedAssignment(
                assignment(id: 20, subjectID: 2, stage: 5, availabilityOffset: 7_200),
                acceptedReview: accepted
            )
        }
        #expect(throws: HermeticFixtureAccountProjectionError.reviewEndingStageMismatch(20)) {
            try projection.publishConfirmedAssignment(
                updated, acceptedReview: review(endingStage: 6)
            )
        }
        #expect(throws: HermeticFixtureAccountProjectionError.reviewAssignmentMismatch(10)) {
            try projection.publishConfirmedAssignment(updated, acceptedReview: review(
                assignmentID: 10, subjectID: 1, endingStage: 5
            ))
        }
        #expect(throws: HermeticFixtureAccountProjectionError.unknownAssignment(99)) {
            try projection.publishConfirmedAssignment(assignment(id: 99, subjectID: 2, stage: 5))
        }
        #expect(throws: HermeticFixtureAccountProjectionError.assignmentIdentityMismatch(20)) {
            try projection.publishConfirmedAssignment(assignment(id: 20, subjectID: 1, stage: 5))
        }
        #expect(throws: HermeticFixtureAccountProjectionError.assignmentIdentityMismatch(20)) {
            try projection.publishConfirmedAssignment(
                assignment(id: 20, subjectID: 2, stage: 5, type: .kanji)
            )
        }
        #expect(projection == before)
    }

    @Test
    func seedsRejectDuplicateAndUncoveredAssignmentIdentities() throws {
        let valid = try seed()
        #expect(throws: HermeticFixtureAccountProjectionError.duplicateSubjectID(1)) {
            try HermeticFixtureAccountProjection(
                currentLevel: 12, subjects: valid.subjects + [valid.subjects[0]],
                assignments: valid.assignments, lastFullSyncDate: syncDate
            )
        }
        #expect(throws: HermeticFixtureAccountProjectionError.duplicateAssignmentID(10)) {
            try HermeticFixtureAccountProjection(
                currentLevel: 12, subjects: valid.subjects,
                assignments: valid.assignments + [valid.assignments[0]], lastFullSyncDate: syncDate
            )
        }
        #expect(throws: HermeticFixtureAccountProjectionError.duplicateAssignmentSubjectID(1)) {
            try HermeticFixtureAccountProjection(
                currentLevel: 12, subjects: valid.subjects,
                assignments: valid.assignments + [assignment(id: 99, subjectID: 1, stage: 1)],
                lastFullSyncDate: syncDate
            )
        }
        #expect(throws: HermeticFixtureAccountProjectionError.assignmentSubjectMismatch(99)) {
            try HermeticFixtureAccountProjection(
                currentLevel: 12, subjects: valid.subjects,
                assignments: [assignment(id: 99, subjectID: 99, stage: 1)],
                lastFullSyncDate: syncDate
            )
        }
        #expect(throws: HermeticFixtureAccountProjectionError.assignmentSubjectMismatch(10)) {
            try HermeticFixtureAccountProjection(
                currentLevel: 12, subjects: valid.subjects,
                assignments: [assignment(id: 10, subjectID: 1, stage: 1, type: .kanji)],
                lastFullSyncDate: syncDate
            )
        }
    }

    @Test
    func historicalEventsDeduplicateAndCodableRoundTripPreservesFreshness() throws {
        let seed = try seed()
        let historical = review(endingStage: 1)
        var projection = try HermeticFixtureAccountProjection(
            currentLevel: seed.currentLevel, subjects: seed.subjects,
            assignments: seed.assignments, reviews: [historical, historical],
            lastFullSyncDate: syncDate
        )
        #expect(projection.reviews == [historical])
        let before = projection
        #expect(throws: HermeticFixtureAccountProjectionError.missingAppliedReceipt(20)) {
            try projection.publishConfirmedAssignment(
                assignment(id: 20, subjectID: 2, stage: 1), acceptedReview: historical
            )
        }
        #expect(projection == before)
        let confirmed = assignment(id: 20, subjectID: 2, stage: 5)
        let accepted = review(endingStage: 5, createdAt: syncDate.addingTimeInterval(200))
        try projection.publishConfirmedAssignment(
            confirmed, acceptedReview: accepted
        )
        var restored = try JSONDecoder().decode(
            HermeticFixtureAccountProjection.self, from: JSONEncoder().encode(projection)
        )
        try restored.publishConfirmedAssignment(confirmed, acceptedReview: accepted)
        #expect(restored == projection)
        #expect(restored.lastFullSyncDate == syncDate)
        #expect(throws: HermeticFixtureAccountProjectionError.reviewAssignmentMismatch(99)) {
            try HermeticFixtureAccountProjection(
                currentLevel: 12, subjects: seed.subjects, assignments: seed.assignments,
                reviews: [review(assignmentID: 99, subjectID: 2, endingStage: 1)],
                lastFullSyncDate: syncDate
            )
        }
        #expect(throws: HermeticFixtureAccountProjectionError.conflictingReview(20)) {
            try HermeticFixtureAccountProjection(
                currentLevel: 12, subjects: seed.subjects, assignments: seed.assignments,
                reviews: [historical, review(endingStage: 1, incorrectMeaningAnswers: 1)],
                lastFullSyncDate: syncDate
            )
        }
    }

    private func seed() throws -> HermeticFixtureAccountProjection {
        let subjects = (1...3).map { id in
            SubjectSnapshot(
                id: id, object: "radical", characters: String(id), slug: "fixture-\(id)",
                level: 12, meanings: [MeaningSnapshot(
                    meaning: "Fixture \(id)", primary: true, acceptedAnswer: true
                )], readings: [], catalogState: .burned
            )
        }
        return try HermeticFixtureAccountProjection(
            currentLevel: 12, subjects: subjects,
            assignments: [assignment(id: 10, subjectID: 1, stage: 0),
                          assignment(id: 20, subjectID: 2, stage: 2)],
            lastFullSyncDate: syncDate
        )
    }

    private func assignment(
        id: Int, subjectID: Int, stage: Int, type: SubjectType = .radical,
        availabilityOffset: TimeInterval = 3_600
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id, subjectID: subjectID, subjectType: type, srsStage: stage,
            availableAt: syncDate.addingTimeInterval(availabilityOffset), unlockedAt: syncDate,
            startedAt: stage == 0 ? nil : syncDate,
            passedAt: nil, burnedAt: stage == 9 ? syncDate : nil, hidden: false
        )
    }

    private func review(
        assignmentID: Int = 20, subjectID: Int = 2, endingStage: Int,
        createdAt: Date? = nil, incorrectMeaningAnswers: Int = 0
    ) -> ReviewData {
        ReviewData(
            createdAt: createdAt ?? syncDate.addingTimeInterval(100),
            assignmentID: assignmentID, subjectID: subjectID,
            spacedRepetitionSystemID: 1, startingSRSStage: 2, endingSRSStage: endingStage,
            incorrectMeaningAnswers: incorrectMeaningAnswers, incorrectReadingAnswers: 0
        )
    }
}

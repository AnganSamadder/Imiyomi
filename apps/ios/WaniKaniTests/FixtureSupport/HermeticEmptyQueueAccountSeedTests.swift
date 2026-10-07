import Foundation
import Testing
@testable import WaniKaniCore

struct HermeticEmptyQueueAccountSeedTests {
    private let studyDate = Date(timeIntervalSince1970: 1_736_956_800)

    @Test
    func test_make_initialActiveAccount_preservesIdentitiesHistoryAndFutureWork() throws {
        let stages = [3, 4, 6, 5, 6, 2, 7, 8, 1, 4, 6, 7, 3, 7]
        let offsets: [TimeInterval] = [
            3_600, 3_600, 3_600, 10_800, 10_800, 21_600, 21_600,
            21_600, 172_800, 172_800, 172_800, 172_800, 345_600, 345_600
        ]
        let started = (10...35).map { id in
            assignment(
                id: id, subjectID: id,
                stage: id <= 21 ? (id <= 13 ? 2 : 5) : stages[id - 22],
                availableAt: studyDate.addingTimeInterval(id <= 21 ? 0 : offsets[id - 22])
            )
        }
        let lessons = (0..<3).map { index in
            assignment(id: 42 + index, subjectID: 100 + index, stage: 0, availableAt: nil)
        }
        let subjects = (Array(10...35) + Array(100...102) + Array(300...321)).map(subject)
        let reviews = (0..<32).map { index in
            ReviewData(
                createdAt: studyDate.addingTimeInterval(-1 - Double(index * 900)),
                assignmentID: started[index % started.count].id,
                subjectID: started[index % started.count].subjectID,
                spacedRepetitionSystemID: 1, startingSRSStage: 1, endingSRSStage: 2,
                incorrectMeaningAnswers: index % 8 == 0 ? 1 : 0,
                incorrectReadingAnswers: 0
            )
        }
        let syncDate = studyDate.addingTimeInterval(-300)
        let input = try HermeticEmptyQueueAccountSeed.InitialActiveSeed(
            declaredInitialCurrentLevel: 4, subjects: subjects,
            assignments: started + lessons, reviews: reviews, lastFullSyncDate: syncDate
        )

        let result = try HermeticEmptyQueueAccountSeed.make(fromInitial: input, studyDate: studyDate)

        #expect(result.currentLevel == 4)
        #expect(result.lastFullSyncDate == syncDate)
        #expect(result.reviews == reviews)
        #expect(result.subjects.map(\.id) == subjects.map(\.id))
        #expect(result.assignments.map(\.id) == Array(10...35))
        for original in started {
            let projected = try #require(result.assignments.first { $0.id == original.id })
            let expected = original.id <= 21
                ? assignment(
                    id: original.id, subjectID: original.subjectID, stage: original.srsStage,
                    availableAt: studyDate.addingTimeInterval(7_200)
                )
                : original
            #expect(projected == expected)
        }
        for original in subjects {
            var expected = original
            expected.catalogState = (10...35).contains(original.id) ? .inReviews : .locked
            #expect(result.subjects.first { $0.id == original.id } == expected)
        }
        #expect(result.assignments.filter(\.isAvailableForLesson).isEmpty)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let forecast = AssignmentReviewForecast(
            assignments: result.assignments, now: studyDate, calendar: calendar
        )
        #expect(forecast.availableNowCount == 0)
        #expect(forecast.dailyReviews.reduce(0) { $0 + $1.incomingCount } == 26)
    }

    @Test
    func test_make_mixedAvailability_changesOnlyEligibleDueDates() throws {
        let overdue = assignment(id: 1, subjectID: 1, stage: 2,
                                 availableAt: studyDate.addingTimeInterval(-60))
        let hidden = assignment(id: 2, subjectID: 2, stage: 2,
                                availableAt: studyDate, hidden: true)
        let burned = assignment(id: 3, subjectID: 3, stage: 9, availableAt: studyDate)
        let unknownNextReview = assignment(id: 4, subjectID: 4, stage: 3, availableAt: nil)
        let future = assignment(id: 5, subjectID: 5, stage: 4,
                                availableAt: studyDate.addingTimeInterval(1))
        let lesson = assignment(id: 6, subjectID: 6, stage: 0, availableAt: nil)
        let input = try HermeticEmptyQueueAccountSeed.InitialActiveSeed(
            declaredInitialCurrentLevel: 4, subjects: (1...7).map(subject),
            assignments: [overdue, hidden, burned, unknownNextReview, future, lesson],
            reviews: [], lastFullSyncDate: nil
        )

        let result = try HermeticEmptyQueueAccountSeed.make(fromInitial: input, studyDate: studyDate)

        #expect(result.assignments == [
            assignment(id: 1, subjectID: 1, stage: 2,
                       availableAt: studyDate.addingTimeInterval(7_200)),
            hidden, burned, unknownNextReview, future
        ])
        #expect(result.subjects.first { $0.id == 2 }?.catalogState == .locked)
        #expect(result.subjects.first { $0.id == 3 }?.catalogState == .burned)
        #expect(result.subjects.first { $0.id == 6 }?.catalogState == .locked)
        #expect(result.subjects.first { $0.id == 7 }?.catalogState == .locked)
        #expect(result.assignments.filter(\.isAvailableForLesson).isEmpty)
        #expect(AssignmentReviewForecast(assignments: result.assignments, now: studyDate)
            .availableNowCount == 0)
        #expect(result.lastFullSyncDate == nil)
    }

    private func subject(_ id: Int) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: "radical", characters: String(id), slug: "synthetic-\(id)",
            level: 4, meanings: [MeaningSnapshot(
                meaning: "Synthetic \(id)", primary: true, acceptedAnswer: true
            )], readings: [], catalogState: .burned
        )
    }

    private func assignment(
        id: Int, subjectID: Int, stage: Int, availableAt: Date?, hidden: Bool = false
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id, subjectID: subjectID, subjectType: .radical, srsStage: stage,
            availableAt: availableAt, unlockedAt: studyDate.addingTimeInterval(-172_800),
            startedAt: stage == 0 ? nil : studyDate.addingTimeInterval(-86_400),
            passedAt: stage >= 5 ? studyDate.addingTimeInterval(-3_600) : nil,
            burnedAt: stage == 9 ? studyDate.addingTimeInterval(-600) : nil, hidden: hidden
        )
    }
}

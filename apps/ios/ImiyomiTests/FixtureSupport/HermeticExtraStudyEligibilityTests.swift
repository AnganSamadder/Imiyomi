import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

struct HermeticExtraStudyEligibilityTests {
    private let studyDate = Date(timeIntervalSince1970: 1_736_956_800)
    private let callerNow = Date(timeIntervalSince1970: 1_790_000_000)

    @Test
    func assignmentEligibilityPreservesOrderWithoutInventingALessonAgeWindow() throws {
        let account = try account(
            assignments: [
                assignment(8, stage: 9, started: false),
                assignment(2, stage: 4),
                assignment(4, stage: 5),
                assignment(1, stage: 1),
                assignment(3, stage: 3, started: false),
                assignment(5, stage: 2, hidden: true),
                assignment(6, stage: 9, hidden: true),
                assignment(7, stage: 0, started: false)
            ]
        )

        let result = HermeticExtraStudyEligibility.snapshot(
            account: account, studyDate: studyDate, callerNow: callerNow
        )

        #expect(result.recentLessons.map(\.id) == [2, 1])
        #expect(result.burnedItems.map(\.id) == [8])
        #expect(result.recentMistakes.isEmpty)
        #expect(result.recentMistakesValidUntil == nil)
    }

    @Test
    func latestCorrectExcludesEarlierMistakeAndWindowBoundaryRemainsExpired() throws {
        let account = try account(
            assignments: (1...5).map { assignment($0, stage: 2, hidden: $0 == 5) },
            reviews: [
                review(1, secondsAgo: 100, incorrect: 1),
                review(3, secondsAgo: 86_400, incorrect: 1),
                review(2, secondsAgo: 300, incorrect: 1),
                review(1, secondsAgo: 50, incorrect: 0),
                review(4, secondsAgo: 86_401, incorrect: 1),
                review(5, secondsAgo: 200, incorrect: 1)
            ]
        )

        let result = HermeticExtraStudyEligibility.snapshot(
            account: account, studyDate: studyDate, callerNow: callerNow
        )

        // Production applies assignment visibility only to Lessons/Burned,
        // not Review-history membership. This does not assert official policy.
        #expect(result.recentMistakes.map(\.id) == [5, 2, 3])
        #expect(result.recentMistakesValidUntil == callerNow)
    }

    @Test(arguments: [nil, -1, 0, 300] as [TimeInterval?])
    func deadlineTranslationPreservesRemainingLifetime(_ remaining: TimeInterval?) {
        let sourceDeadline = remaining.map { studyDate.addingTimeInterval($0) }

        let translated = HermeticExtraStudyEligibility.translatedDeadline(
            sourceDeadline, studyDate: studyDate, callerNow: callerNow
        )

        #expect(translated == remaining.map { callerNow.addingTimeInterval($0) })
    }

    private func account(
        assignments: [AssignmentSnapshot],
        reviews: [ReviewData] = []
    ) throws -> HermeticFixtureAccountProjection {
        try HermeticFixtureAccountProjection(
            currentLevel: 1,
            subjects: assignments.reversed().map { assignment in
                SubjectSnapshot(
                    id: assignment.subjectID, object: "radical", characters: nil,
                    slug: "fixture-\(assignment.subjectID)", level: 1,
                    meanings: [MeaningSnapshot(
                        meaning: "Fixture \(assignment.subjectID)", primary: true, acceptedAnswer: true
                    )],
                    readings: []
                )
            },
            assignments: assignments,
            reviews: reviews,
            lastFullSyncDate: studyDate.addingTimeInterval(-300)
        )
    }

    private func assignment(
        _ subjectID: Int,
        stage: Int,
        started: Bool = true,
        hidden: Bool = false
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: subjectID, subjectID: subjectID, subjectType: .radical, srsStage: stage,
            availableAt: nil, unlockedAt: nil,
            startedAt: started ? studyDate.addingTimeInterval(-90 * 86_400) : nil,
            passedAt: nil, burnedAt: nil, hidden: hidden
        )
    }

    private func review(_ subjectID: Int, secondsAgo: TimeInterval, incorrect: Int) -> ReviewData {
        ReviewData(
            createdAt: studyDate.addingTimeInterval(-secondsAgo),
            assignmentID: subjectID, subjectID: subjectID,
            spacedRepetitionSystemID: 1, startingSRSStage: 2, endingSRSStage: 2,
            incorrectMeaningAnswers: incorrect, incorrectReadingAnswers: 0
        )
    }
}

import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewSessionPaceTests {
    @Test
    func neverPadsShortQueuesOrCountsTheSameSubjectTwice() {
        let single = (assignmentID: 1, hasReadings: false)
        let paired = (assignmentID: 2, hasReadings: true)
        #expect(ReviewSessionPace.fiveMinuteCount(in: []) == 0)
        #expect(ReviewSessionPace.fiveMinuteCount(in: [paired, paired]) == 1)
        #expect(ReviewSessionPace.fiveMinuteCount(in: [single, paired, paired]) == 2)
    }

    @Test
    func reservesLaterSidesWithoutSkippingAnExpensiveSubject() {
        let pairs = (1...9).map { (assignmentID: $0, hasReadings: true) }
        let single = (assignmentID: 10, hasReadings: false)
        // Seven pairs and a single leave one question. The next pair won't
        // fit, even though a later single would. Filtering changes that prefix.
        let prompts = Array(pairs.prefix(7)) + [single] + Array(pairs.suffix(2))
            + [(assignmentID: 11, hasReadings: false)] + pairs
        #expect(ReviewSessionPace.fiveMinuteCount(in: prompts) == 8)
        let filtered = prompts.filter { $0.assignmentID != 8 && $0.assignmentID != 9 }
        #expect(ReviewSessionPace.fiveMinuteCount(in: filtered) == 9)
        #expect(ReviewSessionPace.fiveMinuteCount(in: pairs + pairs) == 8)
    }

    @Test
    func refreshedPrefetchKeepsWholeSubjectsThroughPauseAndResize() async throws {
        let repository = MockReviewSessionRepository()
        let relations = MockSubjectRelationsRepository()
        var now = Date(timeIntervalSince1970: 1_790_000_000)
        let assignments = (1...12).map { id in
            let type: SubjectType = id == 1 ? .radical : (id == 2 ? .kanaVocabulary : .kanji)
            let subject = SubjectSnapshot(
                id: id + 100, object: type.rawValue, characters: "日", slug: "sun-\(id)", level: 1,
                meanings: [MeaningSnapshot(meaning: "Sun", primary: true, acceptedAnswer: true)],
                readings: type == .kanji
                    ? [ReadingSnapshot(reading: "にち", primary: true, acceptedAnswer: true, type: "onyomi")]
                    : []
            )
            relations.subjectsByID[subject.id] = subject
            return AssignmentSnapshot(
                id: id, subjectID: subject.id, subjectType: type, srsStage: 1,
                availableAt: now, unlockedAt: now, startedAt: now, passedAt: nil, burnedAt: nil, hidden: false
            )
        }
        let model = ReviewSessionViewModel(
            reviewSessionRepository: repository, subjectDetailRepository: MockSubjectDetailRepository(),
            subjectRelationsRepository: relations, studyMaterialRepository: MockStudyMaterialRepository(),
            shufflesInitialQueue: false, now: { now }
        )
        repository.mockAssignments = Array(assignments.dropFirst(2))
        await model.prefetchIfNeeded()
        let prefetched = try #require(model.reviewSessionSetup)
        #expect(prefetched.fiveMinuteCount == 8)
        #expect(repository.reviewSessionSnapshot == nil)

        // Two meaning-only subjects become eligible before the first answer.
        repository.mockAssignments = assignments
        await model.load()
        let stale = await model.applySessionSize(prefetched.fiveMinuteCount, to: prefetched)
        #expect(stale == false)
        let full = try #require(repository.reviewSessionSnapshot)
        #expect(full.sessionSize == nil)
        #expect(model.remainingQuestionCount == 22)
        let setup = try #require(model.reviewSessionSetup)
        #expect(setup.fiveMinuteCount == 9)
        let resized = await model.applySessionSize(1, to: setup)
        try #require(resized)
        #expect(model.remainingQuestionCount == 1)

        now.addTimeInterval(3_600)
        await model.persistVisibleSessionFromView()
        let reopened = try #require(model.reviewSessionSetup)
        #expect(reopened.fiveMinuteCount == 9)
        let applied = await model.applySessionSize(reopened.fiveMinuteCount, to: reopened)
        try #require(applied)
        let saved = try #require(repository.reviewSessionSnapshot)
        #expect(saved.currentItem == full.currentItem)
        #expect(saved.unseenQueue == full.unseenQueue.filter { $0.assignmentID <= 9 })
        let current = try #require(saved.currentItem)
        let questions = Dictionary(grouping: [current] + saved.unseenQueue, by: \.assignmentID)
        #expect(Set(questions.keys) == Set(1...9))
        for id in 1...9 {
            let expected = id <= 2 ? ["Meaning"] : ["Meaning", "Reading"]
            #expect(questions[id]?.map(\.questionType).sorted() == expected)
        }
        #expect(saved.queueRandomState == full.queueRandomState)
        #expect(saved.timerModeEnabled == false)
        #expect(saved.isWrapUpEnabled == false)
        #expect(model.remainingQuestionCount == 16)
        #expect(repository.submitReviewCalls.isEmpty)
        #expect(repository.pendingReviews.isEmpty)
    }
}

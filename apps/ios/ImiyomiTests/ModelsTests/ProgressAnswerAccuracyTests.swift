import Foundation
import Testing
@testable import WaniKaniCore

struct ProgressAnswerAccuracyTests {
    @Test func overlappingPagesCountEachSubjectOnceEvenWhenTwoSubjectsHaveEqualScores() {
        let repeated = statistic(1, .kanji, meaning: (7, 3), reading: (4, 6))
        let pageOne = [statistic(2, .vocabulary, meaning: (1, 1), reading: (0, 2)), repeated]
        let pageTwo = [repeated, statistic(3, .kanji, meaning: (7, 3), reading: (4, 6))]
        let snapshot = makeSnapshot(pageOne + pageTwo)

        let accuracy = snapshot.answerAccuracy
        #expect(accuracy.meaning.correct == 15)
        #expect(accuracy.meaning.total == 22)
        #expect(accuracy.meaning.percentage == 68)
        #expect(accuracy.reading.correct == 8)
        #expect(accuracy.reading.total == 22)
        #expect(accuracy.groups.first?.meaning.total == 20)
        #expect(accuracy.groups.first?.reading.total == 20)
        #expect(snapshot.summary(for: .today).completed == 0)
    }

    @Test func conflictingCopiesExcludeOnlyTheDisputedSubjectInEitherOrder() {
        let original = statistic(1, .kanji, meaning: (7, 3), reading: (4, 6))
        let other = statistic(2, .vocabulary, meaning: (1, 1), reading: (0, 2))
        let expected = makeSnapshot([other]).answerAccuracy
        for conflict in [
            statistic(1, .kanji, meaning: (8, 3), reading: (4, 6)),
            statistic(1, .kanji, meaning: (7, 3), reading: (4, 7)),
            statistic(1, .vocabulary, meaning: (7, 3), reading: (4, 6)),
            statistic(1, .kanji, meaning: (7, 3), reading: (4, 6), hidden: true),
            statistic(1, .kanji, meaning: (Int.max, 1))
        ] {
            #expect(makeSnapshot([original, other, conflict, original]).answerAccuracy == expected)
            #expect(makeSnapshot([conflict, original, other]).answerAccuracy == expected)
            #expect(makeSnapshot([original, conflict]).answerAccuracy.groups.isEmpty)
        }
    }

    @Test func activeCriticalItemsAndAccuracyShareOneVisibleStatisticPerSubject() {
        let visible = statistic(1, .kanji, meaning: (2, 3), reading: (3, 4))
        let hidden = statistic(1, .kanji, meaning: (2, 3), reading: (3, 4), hidden: true)
        let changed = statistic(1, .kanji, meaning: (2, 4), reading: (3, 4))
        let other = statistic(2, .kanji, meaning: (1, 2), reading: (4, 5))
        let repeated = makeSnapshot([visible, other, visible], activeKanji: [1, 2])
        #expect(repeated.criticalItems.map(\.id) == [1, 2])
        #expect(repeated.answerAccuracy.meaning.total == 8)
        #expect(repeated.answerAccuracy.reading.total == 16)

        let expected = makeSnapshot([other], activeKanji: [1, 2])
        for copies in [[visible, hidden], [hidden, visible], [visible, changed], [changed, visible], [hidden, hidden]] {
            let snapshot = makeSnapshot(copies + [other], activeKanji: [1, 2])
            #expect(snapshot.criticalItems.map(\.id) == [2])
            #expect(snapshot.answerAccuracy == expected.answerAccuracy)
            #expect(snapshot.srsStages == repeated.srsStages)
            #expect(snapshot.periodSummaries == repeated.periodSummaries)
        }
        let hiddenOnly = makeSnapshot([hidden], activeKanji: [1])
        #expect(hiddenOnly.hasReviewStatisticHistory)
        #expect(hiddenOnly.criticalItems.isEmpty)
        #expect(hiddenOnly.answerAccuracy.groups.isEmpty)
    }

    @Test func weightsAnswersAcrossSubjectsAndExcludesHiddenItems() throws {
        let accuracy = makeSnapshot([
            statistic(1, .vocabulary, meaning: (2, 1), reading: (0, 3)),
            statistic(2, .kanji, meaning: (1, 0), reading: (3, 1)),
            statistic(3, .kanji, meaning: (4, 5)),
            statistic(4, .vocabulary, meaning: (100, 0), reading: (50, 0), hidden: true)
        ]).answerAccuracy

        #expect(accuracy.groups.map(\.id) == [.kanji, .vocabulary])
        let kanji = try #require(accuracy.groups.first)
        #expect(kanji.meaning.correct == 5)
        #expect(kanji.meaning.total == 10)
        #expect(kanji.meaning.percentage == 50)
        #expect(kanji.reading.percentage == 75)
        #expect(accuracy.meaning.correct == 7)
        #expect(accuracy.meaning.total == 13)
        #expect(accuracy.meaning.percentage == 54)
        #expect(accuracy.reading.correct == 3)
        #expect(accuracy.reading.total == 7)
        #expect(accuracy.reading.percentage == 43)
        #expect(accuracy.groups.last?.reading.percentage == 0)
        #expect(accuracy.lowestPercentage == 0)
    }

    @Test func meaningOnlyTypesNeverContributeReadingAnswers() {
        let accuracy = makeSnapshot([
            statistic(1, .kanaVocabulary, meaning: (2, 0), reading: (0, 6)),
            statistic(2, .radical, meaning: (1, 1), reading: (4, 0))
        ]).answerAccuracy
        #expect(accuracy.groups.map(\.id) == [.radical, .kanaVocabulary])
        #expect(accuracy.groups.allSatisfy { !$0.hasReadingQuestions && $0.reading.total == 0 })
        #expect(accuracy.meaning.percentage == 75)
        #expect(accuracy.reading.percentage == nil)
        #expect(accuracy.lowestPercentage == 50)
    }

    @Test func emptyAndUnansweredSidesDoNotCreateScoresOrWeakSpots() throws {
        #expect(ProgressSnapshot.empty.answerAccuracy.groups.isEmpty)
        let empty = makeSnapshot([
            statistic(1, .vocabulary), statistic(2, .radical, meaning: (3, 0), hidden: true)
        ]).answerAccuracy
        #expect(empty.groups.isEmpty)
        #expect(empty.meaning.percentage == nil)
        #expect(empty.reading.percentage == nil)
        #expect(empty.lowestPercentage == nil)

        let partial = makeSnapshot([statistic(1, .kanji, reading: (0, 4))]).answerAccuracy
        let group = try #require(partial.groups.first)
        #expect(group.meaning.percentage == nil)
        #expect(group.reading.percentage == 0)
        #expect(partial.lowestPercentage == nil)
    }

    @Test func roundsHalfUpAndDoesNotRankIndistinguishableScores() {
        // 29 / 200 * 100 in binary floating point can fall just below 14.5.
        let accuracy = makeSnapshot([
            statistic(1, .kanji, meaning: (29, 171), reading: (15, 85))
        ]).answerAccuracy
        #expect(accuracy.meaning.percentage == 15)
        #expect(accuracy.reading.percentage == 15)
        #expect(accuracy.lowestPercentage == nil)
    }

    @Test func malformedCountersDoNotDiscardTheOtherQuestionOrOverflowTotals() {
        let accuracy = makeSnapshot([
            statistic(1, .kanji, meaning: (-1, 4), reading: (Int.max, 0)),
            statistic(2, .kanji, meaning: (1, 3), reading: (1, 0))
        ]).answerAccuracy
        #expect(accuracy.meaning.percentage == 25)
        #expect(accuracy.reading.total == Int.max)
        #expect(accuracy.reading.percentage == 100)
    }

    @Test func missingCatalogPreservesStatisticsWithoutFillingInPeriodAccuracy() {
        let now = Date(timeIntervalSince1970: 1_736_956_800)
        let snapshot = ProgressSnapshot(
            currentLevel: 4, accountStartedAt: nil, subjects: [], assignments: [],
            retainedReviewActivity: [RetainedReviewActivity(
                assignmentID: 11, subjectID: 1, completedAt: now,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
            )],
            reviewStatistics: [statistic(1, .kanji, meaning: (1, 2), reading: (3, 0))],
            lastSyncDate: nil, now: now
        )
        #expect(snapshot.answerAccuracy.meaning.percentage == 33)
        #expect(snapshot.answerAccuracy.reading.percentage == 100)
        #expect(snapshot.summary(for: .today).completed == 1)
        #expect(snapshot.summary(for: .today).correctPercentage == nil)
        #expect(snapshot.criticalItems.isEmpty)
        #expect(snapshot.hasReviewStatisticHistory)
    }

    private func makeSnapshot(_ statistics: [ReviewStatisticData], activeKanji: [Int] = []) -> ProgressSnapshot {
        let now = Date(timeIntervalSince1970: 1_736_956_800)
        let subjects = activeKanji.map {
            SubjectSnapshot(
                id: $0, object: "kanji", characters: "山", slug: "mountain", level: 1,
                meanings: [.init(meaning: "Mountain", primary: true, acceptedAnswer: true)],
                readings: [.init(reading: "さん", primary: true, acceptedAnswer: true)], catalogState: .inReviews
            )
        }
        let assignments = activeKanji.map {
            AssignmentSnapshot(
                id: $0, subjectID: $0, subjectType: .kanji, srsStage: 2, availableAt: now,
                unlockedAt: now, startedAt: now, passedAt: nil, burnedAt: nil, hidden: false
            )
        }
        return ProgressSnapshot(
            currentLevel: 4, accountStartedAt: nil, subjects: subjects, assignments: assignments,
            retainedReviewActivity: [], reviewStatistics: statistics, lastSyncDate: nil, now: now
        )
    }

    private func statistic(
        _ subjectID: Int, _ type: SubjectType, meaning: (Int, Int) = (0, 0),
        reading: (Int, Int) = (0, 0), hidden: Bool = false
    ) -> ReviewStatisticData {
        ReviewStatisticData(
            createdAt: .distantPast, subjectID: subjectID, subjectType: type,
            meaningCorrect: meaning.0, meaningIncorrect: meaning.1, meaningMaxStreak: 0, meaningCurrentStreak: 0,
            readingCorrect: reading.0, readingIncorrect: reading.1, readingMaxStreak: 0, readingCurrentStreak: 0,
            percentageCorrect: 42, hidden: hidden
        )
    }
}

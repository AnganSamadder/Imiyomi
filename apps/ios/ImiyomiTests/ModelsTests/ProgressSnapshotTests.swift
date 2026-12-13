import XCTest
@testable import WaniKaniCore

final class ProgressSnapshotTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    func test_reviewComparisonTheme_allCases_exposesOnlyOfficialRenderedChoicesInOrder() {
        XCTAssertEqual(
            ProgressReviewComparisonTheme.allCases,
            [.bloodAndMatcha, .pastelProphecy, .crabCandy, .vintageCult]
        )
    }

    func test_init_aggregatesLevelSRSAndActivityMetrics() {
        let now = date("2026-08-13T12:00:00Z")
        let accountStartedAt = date("2026-08-01T00:00:00Z")
        let subjects = [
            subject(id: 1, object: "radical", level: 10),
            subject(id: 2, object: "kanji", level: 10),
            subject(id: 3, object: "vocabulary", level: 10)
        ]
        let assignments = [
            assignment(id: 11, subjectID: 1, type: .radical, stage: 5, startedAt: date("2026-08-10T09:00:00Z"), passedAt: date("2026-08-11T09:00:00Z")),
            assignment(id: 12, subjectID: 2, type: .kanji, stage: 2, startedAt: date("2026-08-12T09:00:00Z")),
            assignment(id: 13, subjectID: 3, type: .vocabulary, stage: 9, startedAt: date("2026-08-12T10:00:00Z"), passedAt: date("2026-08-12T11:00:00Z"), burnedAt: date("2026-08-13T08:00:00Z"))
        ]
        let reviews = [
            review(subjectID: 1, createdAt: date("2026-08-13T08:00:00Z"), incorrectMeaning: 1, incorrectReading: 0),
            review(subjectID: 3, createdAt: date("2026-08-12T08:00:00Z"), incorrectMeaning: 0, incorrectReading: 0)
        ]

        let snapshot = ProgressSnapshot(
            currentLevel: 10,
            accountStartedAt: accountStartedAt,
            subjects: subjects,
            assignments: assignments,
            reviews: reviews,
            reviewStatistics: [],
            lastSyncDate: date("2026-08-13T11:55:00Z"),
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(snapshot.currentLevelProgress.radicals, ProgressItemCount(completed: 1, total: 1))
        XCTAssertEqual(snapshot.currentLevelProgress.kanji, ProgressItemCount(completed: 0, total: 1))
        XCTAssertEqual(snapshot.currentLevelProgress.vocabulary, ProgressItemCount(completed: 1, total: 1))
        XCTAssertEqual(snapshot.srsCategories[.apprentice], ProgressTypeCounts(radicals: 0, kanji: 1, vocabulary: 0))
        XCTAssertEqual(snapshot.srsCategories[.guru], ProgressTypeCounts(radicals: 1, kanji: 0, vocabulary: 0))
        XCTAssertEqual(snapshot.srsCategories[.burned], ProgressTypeCounts(radicals: 0, kanji: 0, vocabulary: 1))
        XCTAssertEqual(snapshot.activityByDay[calendar.startOfDay(for: now)]?.reviews, 1)
        XCTAssertEqual(snapshot.activityByDay[calendar.startOfDay(for: date("2026-08-12T12:00:00Z"))]?.lessons, 2)
        XCTAssertEqual(snapshot.daysStudied, 3)
        XCTAssertEqual(snapshot.referenceDate, now)
        XCTAssertEqual(snapshot.accountStartedAt, accountStartedAt)

        let today = snapshot.summary(for: .today)
        XCTAssertEqual(today.completed, 1)
        XCTAssertEqual(today.previousCompleted, 1)
        XCTAssertEqual(today.correctPercentage, 50)
        XCTAssertEqual(today.previousCorrectPercentage, 100)
    }

    func test_clockBeforeAccountCreationKeepsTheOriginAndLeavesAllTimeEmpty() {
        let now = date("2026-08-01T12:00:00Z")
        let origin = date("2026-08-03T09:00:00Z")
        let snapshot = ProgressSnapshot(
            currentLevel: 1,
            accountStartedAt: origin,
            subjects: [subject(id: 1, object: "kanji", level: 1)],
            assignments: [],
            reviews: [review(subjectID: 1, createdAt: origin, incorrectMeaning: 0, incorrectReading: 0)],
            reviewStatistics: [],
            lastSyncDate: nil,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(snapshot.accountStartedAt, origin)
        XCTAssertEqual(snapshot.summary(for: .allTime).completed, 0)
        XCTAssertNil(snapshot.summary(for: .allTime).correctPercentage)
        XCTAssertEqual(snapshot.summary(for: .today).completed, 0)
    }

    func test_init_whenAccountOriginIsUnavailable_retainsExplicitNilOrigin() {
        let snapshot = ProgressSnapshot(
            currentLevel: nil,
            accountStartedAt: nil,
            subjects: [],
            assignments: [],
            reviews: [],
            reviewStatistics: [],
            lastSyncDate: nil,
            now: date("2026-08-13T12:00:00Z"),
            calendar: calendar
        )

        XCTAssertNil(snapshot.accountStartedAt)
    }

    func test_summary_whenReviewCompletesAtDayStart_attributesOnlyToCurrentPeriod() {
        let now = date("2026-08-13T12:00:00Z")
        let dayStart = calendar.startOfDay(for: now)
        let snapshot = ProgressSnapshot(
            currentLevel: 1,
            accountStartedAt: date("2026-08-01T00:00:00Z"),
            subjects: [subject(id: 1, object: "radical", level: 1)],
            assignments: [],
            retainedReviewActivity: [
                RetainedReviewActivity(
                    assignmentID: 11,
                    subjectID: 1,
                    completedAt: dayStart,
                    incorrectMeaningAnswers: 1,
                    incorrectReadingAnswers: 0
                ),
                RetainedReviewActivity(
                    assignmentID: 12,
                    subjectID: 1,
                    completedAt: dayStart.addingTimeInterval(-1),
                    incorrectMeaningAnswers: 0,
                    incorrectReadingAnswers: 0
                )
            ],
            reviewStatistics: [],
            lastSyncDate: now,
            now: now,
            calendar: calendar
        )

        let today = snapshot.summary(for: .today)
        XCTAssertEqual(today.completed, 1)
        XCTAssertEqual(today.previousCompleted, 1)
        XCTAssertEqual(today.correctPercentage, 50)
        XCTAssertEqual(today.previousCorrectPercentage, 100)
        let allTime = snapshot.summary(for: .allTime)
        XCTAssertEqual(allTime.completed, 2)
        XCTAssertEqual(allTime.correctPercentage, 67)
    }

    func test_init_ordersCriticalRecentUnlockedAndRecentlyBurnedItems() {
        let now = date("2026-08-13T12:00:00Z")
        let subjects = [
            subject(id: 1, object: "radical", level: 10),
            subject(id: 2, object: "kanji", level: 10),
            subject(id: 3, object: "vocabulary", level: 10)
        ]
        let assignments = [
            assignment(id: 11, subjectID: 1, type: .radical, stage: 1, unlockedAt: date("2026-08-12T08:00:00Z")),
            assignment(id: 12, subjectID: 2, type: .kanji, stage: 5, unlockedAt: date("2026-08-13T08:00:00Z")),
            assignment(id: 13, subjectID: 3, type: .vocabulary, stage: 9, unlockedAt: date("2026-07-01T08:00:00Z"), burnedAt: date("2026-08-11T08:00:00Z"))
        ]
        let statistics = [
            statistic(subjectID: 1, type: .radical, percentage: 70),
            statistic(subjectID: 2, type: .kanji, percentage: 55),
            statistic(subjectID: 3, type: .vocabulary, percentage: 90)
        ]

        let snapshot = ProgressSnapshot(
            currentLevel: 10,
            accountStartedAt: date("2026-01-01T00:00:00Z"),
            subjects: subjects,
            assignments: assignments,
            reviews: [],
            reviewStatistics: statistics,
            lastSyncDate: now,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(snapshot.criticalItems.map(\.subject.id), [2, 1])
        XCTAssertEqual(snapshot.criticalItems.map(\.percentageCorrect), [55, 70])
        XCTAssertEqual(snapshot.recentlyUnlocked.map(\.subject.id), [2, 1])
        XCTAssertTrue(snapshot.recentlyUnlocked.allSatisfy { $0.percentageCorrect == nil })
        XCTAssertEqual(snapshot.recentlyBurned.map(\.subject.id), [3])
        XCTAssertTrue(snapshot.recentlyBurned.allSatisfy { $0.percentageCorrect == nil })
    }

    func test_levelState_distinguishesCurrentPassedAndCompleteLevels() {
        let now = date("2026-08-13T12:00:00Z")
        let subjects = [
            subject(id: 1, object: "radical", level: 1),
            subject(id: 2, object: "kanji", level: 1),
            subject(id: 3, object: "vocabulary", level: 1),
            subject(id: 4, object: "radical", level: 2),
            subject(id: 5, object: "kanji", level: 2),
            subject(id: 6, object: "vocabulary", level: 2),
            subject(id: 7, object: "kanji", level: 3)
        ]
        let assignments = [
            assignment(id: 11, subjectID: 1, type: .radical, stage: 5, passedAt: now),
            assignment(id: 12, subjectID: 2, type: .kanji, stage: 5, passedAt: now),
            assignment(id: 13, subjectID: 3, type: .vocabulary, stage: 5, passedAt: now),
            assignment(id: 14, subjectID: 4, type: .radical, stage: 5, passedAt: now),
            assignment(id: 15, subjectID: 5, type: .kanji, stage: 5, passedAt: now),
            assignment(id: 16, subjectID: 6, type: .vocabulary, stage: 2, startedAt: now),
            assignment(id: 17, subjectID: 7, type: .kanji, stage: 1, startedAt: now)
        ]
        let snapshot = ProgressSnapshot(
            currentLevel: 3,
            accountStartedAt: now,
            subjects: subjects,
            assignments: assignments,
            reviews: [],
            reviewStatistics: [],
            lastSyncDate: now,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(snapshot.levelState(for: 1), .complete)
        XCTAssertEqual(snapshot.levelState(for: 2), .passedWithItemsRemaining)
        XCTAssertEqual(snapshot.levelState(for: 3), .current)
    }

    func test_subjectLearningState_distinguishesLockedLessonsReviewsAndPassed() {
        let now = date("2026-08-13T12:00:00Z")
        let subjects = [
            subject(id: 1, object: "radical", level: 1),
            subject(id: 2, object: "kanji", level: 1),
            subject(id: 3, object: "vocabulary", level: 1),
            subject(id: 4, object: "vocabulary", level: 1)
        ]
        let assignments = [
            assignment(id: 12, subjectID: 2, type: .kanji, stage: 0, unlockedAt: now),
            assignment(id: 13, subjectID: 3, type: .vocabulary, stage: 3, unlockedAt: now, startedAt: now),
            assignment(id: 14, subjectID: 4, type: .vocabulary, stage: 5, unlockedAt: now, startedAt: now, passedAt: now)
        ]
        let snapshot = ProgressSnapshot(
            currentLevel: 1,
            accountStartedAt: now,
            subjects: subjects,
            assignments: assignments,
            reviews: [],
            reviewStatistics: [],
            lastSyncDate: now,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(snapshot.learningState(for: 1), .locked)
        XCTAssertEqual(snapshot.learningState(for: 2), .lessons)
        XCTAssertEqual(snapshot.learningState(for: 3), .inReviews(stage: 3))
        XCTAssertEqual(snapshot.learningState(for: 4), .passed)
    }

    func test_levelBreakdown_groupsTypesAndSortsByCurrentMasteryWithStableTies() {
        let now = date("2026-11-07T12:00:00Z")
        let subjects = [
            subject(id: 40, object: "vocabulary", level: 9),
            subject(id: 9, object: "radical", level: 9),
            subject(id: 3, object: "kanji", level: 9),
            subject(id: 8, object: "radical", level: 9),
            subject(id: 2, object: "kanji", level: 9),
            subject(id: 41, object: "kana_vocabulary", level: 9),
            subject(id: 7, object: "radical", level: 9),
            subject(id: 6, object: "radical", level: 9),
            subject(id: 5, object: "radical", level: 9),
            subject(id: 4, object: "radical", level: 9),
            subject(id: 1, object: "radical", level: 8)
        ]
        let assignments = [
            assignment(id: 9, subjectID: 9, type: .radical, stage: 9, burnedAt: now),
            assignment(id: 8, subjectID: 8, type: .radical, stage: 8),
            assignment(id: 7, subjectID: 7, type: .radical, stage: 4),
            // Permanent level credit must not outrank current SRS mastery.
            assignment(id: 6, subjectID: 6, type: .radical, stage: 1, passedAt: now),
            assignment(id: 5, subjectID: 5, type: .radical, stage: 0, unlockedAt: now),
            assignment(id: 3, subjectID: 3, type: .kanji, stage: 5),
            assignment(id: 2, subjectID: 2, type: .kanji, stage: 5),
            assignment(id: 40, subjectID: 40, type: .vocabulary, stage: 2),
            assignment(id: 41, subjectID: 41, type: .kanaVocabulary, stage: 7)
        ]
        func snapshot(_ subjects: [SubjectSnapshot]) -> ProgressSnapshot {
            ProgressSnapshot(
                currentLevel: 9, accountStartedAt: now, subjects: subjects,
                assignments: assignments, reviews: [], reviewStatistics: [],
                lastSyncDate: now, now: now, calendar: calendar
            )
        }
        let groups = snapshot(subjects).levelBreakdown(for: 9)
        XCTAssertEqual(groups.map(\.category), [.radicals, .kanji, .vocabulary])
        XCTAssertEqual(groups.map { $0.subjects.map(\.id) }, [[9, 8, 7, 6, 5, 4], [2, 3], [41, 40]])
        XCTAssertEqual(
            groups.map { $0.subjects.map(\.id) },
            snapshot(subjects.reversed()).levelBreakdown(for: 9).map { $0.subjects.map(\.id) }
        )
        XCTAssertEqual(snapshot(subjects).levels.first { $0.level == 9 }?.radicals.completed, 1)
    }

    func test_levelBreakdown_retainsEmptyCategoriesWithoutLeakingOtherLevels() {
        let now = date("2026-11-07T12:00:00Z")
        let snapshot = ProgressSnapshot(
            currentLevel: 9, accountStartedAt: now,
            subjects: [subject(id: 1, object: "kanji", level: 8)],
            assignments: [], reviews: [], reviewStatistics: [],
            lastSyncDate: now, now: now, calendar: calendar
        )
        let groups = snapshot.levelBreakdown(for: 9)
        XCTAssertEqual(groups.map(\.category), [.radicals, .kanji, .vocabulary])
        XCTAssertTrue(groups.allSatisfy { $0.subjects.isEmpty })
    }

    private func subject(id: Int, object: String, level: Int) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: object,
            characters: "字\(id)",
            slug: "subject-\(id)",
            level: level,
            meanings: [MeaningSnapshot(meaning: "Meaning \(id)", primary: true, acceptedAnswer: true)],
            readings: []
        )
    }

    private func assignment(
        id: Int,
        subjectID: Int,
        type: SubjectType,
        stage: Int,
        unlockedAt: Date? = nil,
        startedAt: Date? = nil,
        passedAt: Date? = nil,
        burnedAt: Date? = nil
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id,
            subjectID: subjectID,
            subjectType: type,
            srsStage: stage,
            availableAt: nil,
            unlockedAt: unlockedAt,
            startedAt: startedAt,
            passedAt: passedAt,
            burnedAt: burnedAt,
            hidden: false
        )
    }

    private func review(
        subjectID: Int,
        createdAt: Date,
        incorrectMeaning: Int,
        incorrectReading: Int
    ) -> ReviewData {
        ReviewData(
            createdAt: createdAt,
            assignmentID: subjectID + 100,
            subjectID: subjectID,
            spacedRepetitionSystemID: 1,
            startingSRSStage: 1,
            endingSRSStage: 2,
            incorrectMeaningAnswers: incorrectMeaning,
            incorrectReadingAnswers: incorrectReading
        )
    }

    private func statistic(subjectID: Int, type: SubjectType, percentage: Int) -> ReviewStatisticData {
        ReviewStatisticData(
            createdAt: date("2026-01-01T00:00:00Z"),
            subjectID: subjectID,
            subjectType: type,
            meaningCorrect: percentage,
            meaningIncorrect: 100 - percentage,
            meaningMaxStreak: 1,
            meaningCurrentStreak: 1,
            readingCorrect: 0,
            readingIncorrect: 0,
            readingMaxStreak: 0,
            readingCurrentStreak: 0,
            percentageCorrect: percentage,
            hidden: false
        )
    }

    private func date(_ value: String) -> Date {
        ISO8601DateFormatter().date(from: value)!
    }
}

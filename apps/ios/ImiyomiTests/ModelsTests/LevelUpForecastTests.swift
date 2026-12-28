import Foundation
import Testing
@testable import WaniKaniCore

struct LevelUpForecastTests {
    // 2025-01-15 12:00 UTC. The read happens partway through the hour.
    private let hour = Date(timeIntervalSince1970: 1_736_942_400)
    private var now: Date { hour.addingTimeInterval(1_800) }

    @Test func firstGuruCreditAndVisibleCurrentKanjiDetermineTheRoundedTarget() throws {
        let subjects = (1...47).map { subject($0) } + [
            subject(48, level: 4), subject(49, type: .radical), subject(50, type: .vocabulary)
        ]
        let assignments = (1...40).map { assignment($0, stage: 2, passed: true) }
            + [assignment(41, stage: 4, due: at(3)), assignment(46, stage: 5, hidden: true)]
        let snapshot = snapshot(subjects, assignments, hidden: [47], roster: Set(1...45))
        let forecast = try #require(snapshot.levelUpForecast)
        let today = DashboardProgressSnapshot(
            currentLevel: 3, currentLevelSubjects: subjects, assignments: assignments,
            dailyReviewCounts: [:], now: now, hiddenSubjectIDs: [47], expectedKanjiIDs: Set(1...45)
        )

        #expect(today.kanjiProgress == DashboardItemProgress(passed: 40, total: 45))
        #expect(today.requiredKanji == forecast.required)
        #expect(snapshot.currentLevelProgress.kanji == ProgressItemCount(completed: 40, total: 45))
        let breakdown = snapshot.levelBreakdown(for: 3).first { $0.category == .kanji }
        #expect(breakdown?.subjects.count == 45)
        #expect(snapshot.currentSRSStage(for: 1) == 2)
        #expect(snapshot.levels.first(where: { $0.level == 4 })?.kanji.total == 1)
        #expect(forecast.required == 41)
        #expect(forecast.remaining == 1)
        #expect(forecast.unknown.count == 4)
        #expect(forecast.timing == .earliest(at(3)))
    }

    @Test func forecastAndPracticeShareVisibilityButKeepTheirOwnRequirements() {
        let subjects = [subject(1), subject(2), subject(3), subject(4), subject(5, level: 2)]
        let assignments = [
            assignment(1, stage: 4, due: at(1)), assignment(2, stage: 4, due: at(2)),
            assignment(3, stage: 4, due: at(3), hidden: true), assignment(4),
            assignment(5, stage: 4, due: at(4))
        ]
        let statistics = subjects.map {
            ReviewStatisticData(
                createdAt: hour, subjectID: $0.id, subjectType: .kanji, meaningCorrect: 1,
                meaningIncorrect: 2, meaningMaxStreak: 1, meaningCurrentStreak: 0,
                readingCorrect: 0, readingIncorrect: 0, readingMaxStreak: 0,
                readingCurrentStreak: 0, percentageCorrect: 33, hidden: false
            )
        }
        for roster in [Set([1, 4]), Set([1, 4, 6])] {
            let result = ProgressSnapshot(
                currentLevel: 3, accountStartedAt: nil, subjects: subjects, assignments: assignments,
                retainedReviewActivity: [], reviewStatistics: statistics, lastSyncDate: hour, now: now,
                levelAccess: .init(maximumLevel: 60), hiddenSubjectIDs: [2], expectedKanjiIDs: roster
            )
            #expect(result.criticalItems.map(\.id) == [1, 2, 3, 4, 5])
            #expect(result.criticalItems.filter { $0.practiceMisses != nil }.map(\.id) == [1, 5])
            #expect(result.levelUpForecast?.inReviews == ["1"])
            #expect(result.levelUpForecast?.lessons == ["4"])
            #expect(result.levelUpForecast?.kanjiProgress.total == 2)
            #expect(result.levelUpForecast?.timing == (roster.contains(6) ? .incompleteCatalog : .earliest(at(82))))
        }
    }

    @Test func mixedReviewFixtureHasNoEvidenceForALevelDate() {
        let subjects = [subject(1, type: .radical, level: 1), subject(2, level: 1),
                        subject(3, type: .vocabulary, level: 1)]
        let assignments = [
            assignment(1, type: .radical, stage: 1, due: at(1)),
            assignment(2, stage: 1, due: now),
            assignment(3, type: .vocabulary, stage: 1, due: at(2))
        ]
        let forecast = snapshot(subjects, assignments, level: 1, roster: nil).levelUpForecast
        let today = DashboardProgressSnapshot(
            currentLevel: 1, currentLevelSubjects: subjects, assignments: assignments,
            dailyReviewCounts: [:], now: now
        )
        #expect(today.kanjiProgress == DashboardItemProgress(passed: 0, total: 1))
        #expect(today.requiredKanji == nil)
        #expect(forecast?.inReviews == ["2"])
        #expect(forecast?.timing == .incompleteCatalog)
        #expect(forecast?.required == nil)
        #expect(forecast?.remaining == nil)
    }

    @Test func missingOrSubstitutedSubjectsPreventBothDateAndTargetClaims() {
        for passed in [false, true] {
            let assignments = [assignment(1, stage: 4, due: now, passed: passed)]
            for ids in [Set([1, 2]), Set([2])] {
                let result = snapshot([subject(1)], assignments, roster: ids)
                let today = DashboardProgressSnapshot(
                    currentLevel: 3, currentLevelSubjects: [subject(1)], assignments: assignments,
                    dailyReviewCounts: [:], now: now, expectedKanjiIDs: ids
                )
                #expect(today.requiredKanji == nil)
                #expect(result.levelUpForecast?.timing == .incompleteCatalog)
                #expect(result.levelUpForecast?.required == nil)
                #expect(result.currentLevelProgress.kanji.completed == (passed ? 1 : 0))
            }
        }
    }

    @Test func todayRequiresDistinctKanjiAndANextLevelForTheVerifiedAccount() {
        let roster = LevelKanjiCatalog(accountID: "synthetic", level: 3, ids: [1, 2])
        #expect(roster.ids(for: "different", level: 3) == nil)
        #expect(roster.ids(for: "synthetic", level: 4) == nil)
        let verified = roster.ids(for: "synthetic", level: 3)
        #expect(verified == Set([1, 2]))
        let duplicate = DashboardProgressSnapshot(
            currentLevel: 3, currentLevelSubjects: [subject(1), subject(2), subject(2)],
            assignments: [], dailyReviewCounts: [:], now: now, expectedKanjiIDs: verified
        )
        #expect(duplicate.requiredKanji == nil)
        let final = DashboardProgressSnapshot(
            currentLevel: 60, currentLevelSubjects: [subject(1, level: 60)],
            assignments: [], dailyReviewCounts: [:], now: now, expectedKanjiIDs: [1]
        )
        #expect(final.requiredKanji == nil)
    }

    @Test func aMissingScheduleCanChangeWhetherRenewalIsNeeded() {
        let subjects = (1...10).map { subject($0) }
        let early = (1...8).map { assignment($0, stage: 4, due: at(1)) }
        let late = [assignment(9, stage: 4, due: at(3))]
        let access = LevelUpForecast.Access(maximumLevel: 60, paidThrough: at(2))
        let ambiguous = snapshot(subjects, early + late, access: access, roster: Set(1...10))
        #expect(ambiguous.levelUpForecast?.timing == .missingSchedule)
        let tooLate = early.dropLast() + late + [assignment(8, stage: 4, due: at(2))]
        let certain = snapshot(subjects, Array(tooLate), access: access, roster: Set(1...10))
        #expect(certain.levelUpForecast?.timing == .renewalNeeded)
    }

    @Test func nextReviewUsesTheServerDateAndOnlyLaterIntervalsAreRounded() {
        let due = at(5).addingTimeInterval(900)
        for (stage, expected) in [(1, at(83)), (2, at(75)), (3, at(52)), (4, due)] {
            let result = snapshot([subject(1)], [assignment(1, stage: stage, due: due)])
            #expect(result.levelUpForecast?.timing == .earliest(expected))
        }
    }

    @Test func overdueReviewsStartAtTheReadClockAndNeverBackdateAdvancement() {
        let due = at(-1)
        let last = snapshot([subject(1)], [assignment(1, stage: 4, due: due)])
        #expect(last.levelUpForecast?.timing == .earliest(now))
        let earlier = snapshot([subject(1)], [assignment(1, stage: 3, due: due)])
        #expect(earlier.levelUpForecast?.timing == .earliest(at(47)))
    }

    @Test func onlyTheFirstTwoLevelsUseAcceleratedLessonIntervals() {
        for level in [1, 2, 3, 58] {
            let result = snapshot([subject(1, level: level)], [assignment(1)], level: level)
            let expected = at(level <= 2 ? 37 : 82)
            #expect(result.levelUpForecast?.timing == .earliest(expected))
            #expect(result.levelUpForecast?.lessons == ["1"])
        }
    }

    @Test func lastRequiredRadicalControlsUnlockAndKeepsItsOwnLevelTiming() throws {
        let subjects = [
            subject(1, components: [2, 3, 4]), subject(2, type: .radical, level: 2),
            subject(3, type: .radical), subject(4, type: .radical)
        ]
        let assignments = [
            assignment(2, type: .radical), assignment(3, type: .radical, stage: 4, due: at(18)),
            assignment(4, type: .radical, stage: 1, passed: true)
        ]
        let forecast = try #require(snapshot(subjects, assignments).levelUpForecast)
        #expect(forecast.locked == ["1"])
        #expect(forecast.radicals == ["2", "3"])
        #expect(forecast.timing == .earliest(at(119)))
    }

    @Test func enoughUnlockedKanjiCanBypassTheLastRadicalAtALateLevel() throws {
        let subjects = (1...9).map { subject($0, level: 59) }
            + [subject(10, level: 59, components: [11]), subject(11, type: .radical, level: 59)]
        let assignments = (1...9).map { assignment($0, stage: 4, due: at(10 - $0)) }
            + [assignment(11, type: .radical)]
        let forecast = try #require(snapshot(subjects, assignments, level: 59, roster: Set(1...10)).levelUpForecast)
        #expect(forecast.remaining == 9)
        #expect(forecast.timing == .earliest(at(9)))
        #expect(forecast.locked == ["10"])
    }

    @Test func missingOrContradictoryInputsCannotSupplyTheDecidingDate() throws {
        let subjects = [
            subject(1), subject(2), subject(3, components: [6, 99]), subject(4),
            subject(5, components: [7]), subject(6, type: .radical), subject(7, type: .radical)
        ]
        let assignments = [
            assignment(1, stage: 4), assignment(2, stage: 5, due: at(1)),
            assignment(4, stage: 4, due: at(2)), assignment(6, type: .radical),
            assignment(7, type: .radical, stage: 5, passed: true)
        ]
        let forecast = try #require(snapshot(subjects, assignments, roster: Set(1...5)).levelUpForecast)
        #expect(forecast.timing == .missingSchedule)
        #expect(forecast.unknown == ["1", "2", "3", "5"])
        #expect(forecast.inReviews == ["4"])
    }

    @Test func noLevelNoCatalogAndAlreadyPassedNeverProduceDates() {
        #expect(ProgressSnapshot.empty.levelUpForecast == nil)
        #expect(snapshot([], []).levelUpForecast?.timing == .needsSync)
        let passed = snapshot([subject(1)], [assignment(1, stage: 3, passed: true)])
        #expect(passed.levelUpForecast?.timing == .targetReached)
        #expect(passed.levelUpForecast?.remaining == 0)
    }

    @Test func accountCeilingsVacationAndRenewalBoundTheEstimate() {
        func timing(_ level: Int, _ access: LevelUpForecast.Access?) -> LevelUpForecast.Timing? {
            snapshot([subject(1, level: level)], [assignment(1)], level: level, access: access)
                .levelUpForecast?.timing
        }
        #expect(timing(3, nil) == .needsSync)
        #expect(timing(3, .init(maximumLevel: 3)) == .accessLimit(3))
        #expect(timing(12, .init(maximumLevel: 3)) == .accessLimit(3))
        #expect(timing(60, .init(maximumLevel: 60)) == .finalLevel)
        #expect(timing(4, .init(maximumLevel: 60, isOnVacation: true)) == .vacation)
        #expect(timing(3, .init(maximumLevel: 60, paidThrough: at(82))) == .renewalNeeded)
        #expect(timing(2, .init(maximumLevel: 60, paidThrough: at(1))) == .earliest(at(37)))
    }

    @Test func unknownFutureOrStaleSyncRequiresFreshData() {
        func timing(_ sync: Date?) -> LevelUpForecast.Timing? {
            ProgressSnapshot(
                currentLevel: 3, accountStartedAt: nil, subjects: [subject(1)], assignments: [assignment(1)],
                retainedReviewActivity: [], reviewStatistics: [], lastSyncDate: sync, now: now,
                levelAccess: .init(maximumLevel: 60), expectedKanjiIDs: [1]
            ).levelUpForecast?.timing
        }
        #expect(timing(nil) == .needsSync)
        #expect(timing(at(1)) == .needsSync)
        #expect(timing(at(-24)) == .stale)
        #expect(timing(now) == .earliest(at(82)))
    }

    private func at(_ hours: Int) -> Date { hour.addingTimeInterval(TimeInterval(hours * 3_600)) }

    private func snapshot(
        _ subjects: [SubjectSnapshot], _ assignments: [AssignmentSnapshot], level: Int = 3,
        access: LevelUpForecast.Access? = .init(maximumLevel: 60), hidden: Set<Int> = [],
        roster: Set<Int>? = [1]
    ) -> ProgressSnapshot {
        ProgressSnapshot(
            currentLevel: level, accountStartedAt: nil, subjects: subjects, assignments: assignments,
            retainedReviewActivity: [], reviewStatistics: [], lastSyncDate: hour, now: now,
            levelAccess: access, hiddenSubjectIDs: hidden, expectedKanjiIDs: roster
        )
    }

    private func subject(
        _ id: Int, type: SubjectType = .kanji, level: Int = 3, components: [Int] = []
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: type.rawValue, characters: String(id), slug: String(id), level: level,
            meanings: [], readings: [], componentSubjectIDs: components
        )
    }

    private func assignment(
        _ id: Int, type: SubjectType = .kanji, stage: Int = 0, due: Date? = nil,
        passed: Bool = false, hidden: Bool = false
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: 100 + id, subjectID: id, subjectType: type, srsStage: stage, availableAt: due,
            unlockedAt: at(-96), startedAt: stage > 0 ? at(-90) : nil,
            passedAt: passed ? at(-2) : nil, burnedAt: nil, hidden: hidden
        )
    }
}

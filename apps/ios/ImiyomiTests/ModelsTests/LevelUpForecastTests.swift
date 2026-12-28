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
        let snapshot = snapshot(subjects, assignments, hidden: [47])
        let forecast = try #require(snapshot.levelUpForecast)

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

    @Test func mixedReviewFixtureUsesItsDueKanjiAndIgnoresOtherReviewTypes() {
        let subjects = [subject(1, type: .radical, level: 1), subject(2, level: 1),
                        subject(3, type: .vocabulary, level: 1)]
        let assignments = [
            assignment(1, type: .radical, stage: 1, due: at(1)),
            assignment(2, stage: 1, due: now),
            assignment(3, type: .vocabulary, stage: 1, due: at(2))
        ]
        let forecast = snapshot(subjects, assignments, level: 1).levelUpForecast
        #expect(forecast?.inReviews == ["2"])
        #expect(forecast?.timing == .earliest(at(35)))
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
        let forecast = try #require(snapshot(subjects, assignments, level: 59).levelUpForecast)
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
        let forecast = try #require(snapshot(subjects, assignments).levelUpForecast)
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
                reviews: [], reviewStatistics: [], lastSyncDate: sync, now: now, levelAccess: .init(maximumLevel: 60)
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
        access: LevelUpForecast.Access? = .init(maximumLevel: 60), hidden: Set<Int> = []
    ) -> ProgressSnapshot {
        ProgressSnapshot(
            currentLevel: level, accountStartedAt: nil, subjects: subjects, assignments: assignments,
            retainedReviewActivity: [], reviewStatistics: [], lastSyncDate: hour, now: now,
            levelAccess: access, hiddenSubjectIDs: hidden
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

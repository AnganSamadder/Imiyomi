import Foundation
import WaniKaniCore

/// Invalid diagnostic arguments never include their raw values in an error.
enum FixtureProgressRetainedActivitySelectionError: Error {
    case invalidSelection
}

/// Incomplete local-history diagnostics, not coherent ordinary account personas.
/// This value constructs no authentication, store, repository or transport.
enum HermeticProgressRetainedActivityProbe: String, Sendable {
    case missingCatalog
    case unknownCurrent
    case unknownPrevious
    case emptyLocalHistory
    case refreshReadFailsOnce
    case midnightBoundary
    case completeLevelKanji

    static func resolve(
        arguments: [String], fixtureScenario: FixtureAccountScenario,
        hasScript: Bool
    ) throws -> Self? {
        let flag = "-FixtureProgressRetainedActivity"
        let indices = arguments.indices.filter { arguments[$0] == flag }
        guard !indices.isEmpty else { return nil }
        let conflicts = [
            "-FixtureProgressLongHistory", "-FixtureProgressAccountOriginMissing",
            "-FixtureProgressItemListOverflow", "-FixtureProgressItemListsMixedEmpty"
        ]
        guard indices.count == 1, let index = indices.first,
              arguments.indices.contains(index + 1),
              let probe = Self(rawValue: arguments[index + 1]),
              fixtureScenario == .activeMidLevel, !hasScript,
              !conflicts.contains(where: arguments.contains) else {
            throw FixtureProgressRetainedActivitySelectionError.invalidSelection
        }
        return probe
    }

    var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.locale = Locale(identifier: "en_US_POSIX")
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    func snapshot(now: Date, fetchCount: Int) throws -> ProgressSnapshot {
        if self == .completeLevelKanji { return levelOneSnapshot(now: now) }
        if self == .refreshReadFailsOnce && fetchCount == 2 {
            throw RetainedReviewActivityReadError.missingCompletionDate
        }
        let hasCatalog = self != .missingCatalog && self != .emptyLocalHistory
        let subjects: [SubjectSnapshot] = hasCatalog ? [SubjectSnapshot(
            id: 420, object: "radical", characters: "土", slug: "ground", level: 1,
            meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
            readings: []
        )] : []
        let events: [RetainedReviewActivity]
        if self == .emptyLocalHistory {
            events = []
        } else if self == .midnightBoundary {
            let dayStart = calendar.startOfDay(for: now)
            events = [
                RetainedReviewActivity(
                    assignmentID: 1420, subjectID: 420, completedAt: dayStart,
                    incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0
                ),
                RetainedReviewActivity(
                    assignmentID: 1421, subjectID: 420, completedAt: dayStart.addingTimeInterval(-1),
                    incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
                )
            ]
        } else {
            events = [
                RetainedReviewActivity(
                    assignmentID: 1420, subjectID: 420, completedAt: now.addingTimeInterval(-60),
                    incorrectMeaningAnswers: 1, incorrectReadingAnswers: 0
                ),
                RetainedReviewActivity(
                    assignmentID: 1421, subjectID: self == .unknownCurrent ? 999 : 420,
                    completedAt: now.addingTimeInterval(-120),
                    incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
                ),
                RetainedReviewActivity(
                    assignmentID: 1422, subjectID: self == .unknownPrevious ? 999 : 420,
                    completedAt: now.addingTimeInterval(-86_460),
                    incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
                )
            ]
        }
        return ProgressSnapshot(
            currentLevel: self == .emptyLocalHistory ? 1 : 4,
            accountStartedAt: now.addingTimeInterval(-365 * 86_400),
            subjects: subjects, assignments: [], retainedReviewActivity: events,
            reviewStatistics: [], lastSyncDate: now.addingTimeInterval(-300),
            now: now, calendar: calendar
        )
    }

    private static let levelOneKanjiIDs = Set(970001...970018)

    func verifiedDashboardLevel(now: Date) -> DashboardProgressSnapshot? {
        guard self == .completeLevelKanji else { return nil }
        let level = levelOneSnapshot(now: now)
        return DashboardProgressSnapshot(
            currentLevel: level.currentLevel, currentLevelSubjects: level.subjects,
            assignments: level.assignments, dailyReviewCounts: [:], now: now, calendar: calendar,
            expectedKanjiIDs: Self.levelOneKanjiIDs
        )
    }

    // Isolated display probe. No changes to the shared mixed review queue or its catalog.
    private func levelOneSnapshot(now: Date) -> ProgressSnapshot {
        let glyphs = Array("上下大工八入山口九一人力川七十三二女")
        let subjects = glyphs.enumerated().map { index, glyph in
            SubjectSnapshot(id: 970001 + index, object: "kanji", characters: String(glyph),
                            slug: String(glyph), level: 1, meanings: [], readings: [])
        }
        let assignments = subjects.enumerated().map { index, item in
            AssignmentSnapshot(
                id: 980001 + index, subjectID: item.id, subjectType: .kanji,
                srsStage: index < 16 ? 5 : 1,
                availableAt: index == 16 ? now : now.addingTimeInterval(3_600),
                unlockedAt: now.addingTimeInterval(-7 * 86_400),
                startedAt: now.addingTimeInterval(-6 * 86_400),
                passedAt: index < 16 ? now.addingTimeInterval(-86_400) : nil, burnedAt: nil, hidden: false
            )
        }
        return ProgressSnapshot(
            currentLevel: 1, accountStartedAt: nil, subjects: subjects, assignments: assignments,
            retainedReviewActivity: [], reviewStatistics: [], lastSyncDate: now, now: now,
            calendar: calendar, levelAccess: .init(maximumLevel: 3), expectedKanjiIDs: Self.levelOneKanjiIDs
        )
    }
}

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
}

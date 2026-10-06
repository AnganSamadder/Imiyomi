import Foundation
import WaniKaniCore

/// Read-only eligibility for admitted fixture accounts, with no persistence or transport.
enum HermeticExtraStudyEligibility {
    private static let mistakeWindow: TimeInterval = 24 * 60 * 60

    /// Mirrors the existing production queue rules using a validated account value.
    /// Assignment order is retained for Lessons/Burned; mistakes are newest first.
    static func snapshot(
        account: HermeticFixtureAccountProjection,
        studyDate: Date,
        callerNow: Date
    ) -> ExtraStudySnapshot {
        let subjectsByID = Dictionary(uniqueKeysWithValues: account.subjects.map { ($0.id, $0) })
        let visibleAssignments = account.assignments.filter { !$0.hidden }
        let recentLessons = visibleAssignments
            .filter { $0.startedAt != nil && (1...4).contains($0.srsStage) }
            .compactMap { subjectsByID[$0.subjectID] }
        let burnedItems = visibleAssignments
            .filter { $0.srsStage == 9 }
            .compactMap { subjectsByID[$0.subjectID] }

        let windowStart = studyDate.addingTimeInterval(-mistakeWindow)
        let reviews = account.reviews
            .filter { $0.createdAt >= windowStart }
            .sorted { $0.createdAt > $1.createdAt }
        var visitedSubjectIDs = Set<Int>()
        var recentMistakes: [SubjectSnapshot] = []
        var sourceDeadline: Date?
        // Match production's Review-history scope: hidden assignments are not
        // additionally filtered here. This is not an official hidden-item policy.
        for review in reviews where visitedSubjectIDs.insert(review.subjectID).inserted {
            guard review.totalIncorrect > 0 else { continue }
            if let subject = subjectsByID[review.subjectID] {
                recentMistakes.append(subject)
            }
            let expiration = review.createdAt.addingTimeInterval(mistakeWindow)
            sourceDeadline = min(sourceDeadline ?? expiration, expiration)
        }

        return ExtraStudySnapshot(
            recentLessons: recentLessons,
            recentMistakes: recentMistakes,
            burnedItems: burnedItems,
            recentMistakesValidUntil: translatedDeadline(
                sourceDeadline, studyDate: studyDate, callerNow: callerNow
            )
        )
    }

    /// Returns the source window's remaining lifetime in the reader's clock domain.
    /// Nil stays nil; expired/zero lifetimes must not gain a positive freshness period.
    static func translatedDeadline(
        _ sourceDeadline: Date?,
        studyDate: Date,
        callerNow: Date
    ) -> Date? {
        sourceDeadline.map {
            callerNow.addingTimeInterval($0.timeIntervalSince(studyDate))
        }
    }
}

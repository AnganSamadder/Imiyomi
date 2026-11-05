import Foundation

/// Committed review facts retained in the current account's local store.
///
/// These are not remote Review resources: saved rows do not preserve the
/// complete API envelope or establish complete account-history coverage.
public struct RetainedReviewActivity: Sendable, Hashable {
    public let assignmentID: Int
    public let subjectID: Int
    public let completedAt: Date
    public let incorrectMeaningAnswers: Int
    public let incorrectReadingAnswers: Int

    public init(
        assignmentID: Int,
        subjectID: Int,
        completedAt: Date,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int
    ) {
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.completedAt = completedAt
        self.incorrectMeaningAnswers = incorrectMeaningAnswers
        self.incorrectReadingAnswers = incorrectReadingAnswers
    }
}

extension RetainedReviewActivity {
    init(persistent review: PersistentReview) throws {
        guard let completedAt = review.createdAt else {
            throw RetainedReviewActivityReadError.missingCompletionDate
        }
        guard review.incorrectMeaningAnswers >= 0, review.incorrectReadingAnswers >= 0 else {
            throw RetainedReviewActivityReadError.invalidAnswerCounts
        }
        self.init(
            assignmentID: review.assignmentID, subjectID: review.subjectID,
            completedAt: completedAt, incorrectMeaningAnswers: review.incorrectMeaningAnswers,
            incorrectReadingAnswers: review.incorrectReadingAnswers
        )
    }
}

/// The limits of the dated activity inputs, independent of core sync freshness.
public enum ProgressActivityCoverage: Sendable, Hashable {
    /// Retained reviews and available assignment lesson-start dates only.
    /// Earlier or other-device activity may be missing, even after a core sync.
    case retainedLocalHistory
}

/// Stored history cannot supply valid activity without a date and answer counts.
public enum RetainedReviewActivityReadError: Error, LocalizedError, Equatable, Sendable {
    case missingCompletionDate
    case invalidAnswerCounts

    public var errorDescription: String? {
        switch self {
        case .missingCompletionDate:
            "Saved review activity is missing a completion date."
        case .invalidAnswerCounts:
            "Saved review activity contains invalid answer counts."
        }
    }
}

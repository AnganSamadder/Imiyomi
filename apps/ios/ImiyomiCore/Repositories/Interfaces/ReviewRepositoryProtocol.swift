import Foundation

/// Protocol defining the interface for submitting reviews.
public protocol ReviewRepositoryProtocol: Sendable {
    func fetchCurrentAssignment(id: Int) async throws -> Assignment
    func fetchCurrentReviewUser() async throws -> User
    /// Submits a review for a specific assignment.
    /// - Parameters:
    ///   - assignmentId: The ID of the assignment being reviewed.
    ///   - incorrectMeaningAnswers: Number of incorrect meaning answers.
    ///   - incorrectReadingAnswers: Number of incorrect reading answers.
    ///   - createdAt: The instant the review was completed locally.
    /// - Returns: The review plus the assignment state updated by WaniKani.
    func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date
    ) async throws -> ReviewSubmission
}

public extension ReviewRepositoryProtocol {
    func fetchCurrentReviewUser() async throws -> User {
        throw ReviewMutationError.journalUnsupported
    }
    func fetchCurrentAssignment(id _: Int) async throws -> Assignment {
        throw ReviewMutationError.journalUnsupported
    }
}

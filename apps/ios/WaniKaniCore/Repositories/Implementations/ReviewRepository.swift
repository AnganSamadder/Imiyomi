import Foundation

@MainActor
public final class ReviewRepository: ReviewRepositoryProtocol {
    private let api: WaniKaniAPI

    public init(api: WaniKaniAPI) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.reviewRepository)
        self.api = api
    }

    public func fetchCurrentAssignment(id: Int) async throws -> Assignment {
        try await api.getAssignmentForReviewRecovery(id: id)
    }

    public func fetchCurrentReviewUser() async throws -> User {
        try await api.getUser()
    }

    public func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date
    ) async throws -> ReviewSubmission {
        try await api.submitReview(
            assignmentID: assignmentId,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            createdAt: createdAt
        )
    }
}

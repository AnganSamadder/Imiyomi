import Foundation
import WaniKaniCore

// MARK: - MockAssignmentRepository
public final class MockAssignmentRepository: AssignmentRepositoryProtocol, @unchecked Sendable {
    public var mockAssignments: [AssignmentSnapshot] = []
    public var mockAssignment: AssignmentSnapshot?
    public var error: Error?

    public init() {}

    public func fetchAssignments(availableBefore: Date) async throws -> [AssignmentSnapshot] {
        if let error = error { throw error }
        return mockAssignments
    }

    public func fetchAssignment(id: Int) async throws -> AssignmentSnapshot? {
        if let error = error { throw error }
        return mockAssignment
    }
}

// MARK: - MockReviewRepository
public final class MockReviewRepository: ReviewRepositoryProtocol, @unchecked Sendable {
    public var mockSubmission: ReviewSubmission?
    public var currentAssignment: Assignment?
    public var currentAssignments: [Int: Assignment] = [:]
    public var onAssignmentLookup: (@MainActor (Int) async throws -> Void)?
    public var submit: (@MainActor (Int) throws -> ReviewSubmission)?
    public var currentUser = User.mock()
    public var currentUserError: Error?
    public private(set) var checkedAssignmentIDs: [Int] = []
    public var error: Error?
    public private(set) var submitReviewCallCount = 0
    public private(set) var lastSubmittedCreatedAt: Date?

    public init() {}

    public func fetchCurrentReviewUser() async throws -> User {
        if let currentUserError { throw currentUserError }
        return currentUser
    }

    public func fetchCurrentAssignment(id: Int) async throws -> Assignment {
        checkedAssignmentIDs.append(id)
        try await onAssignmentLookup?(id)
        guard let assignment = currentAssignments[id] ?? currentAssignment else { throw NetworkError.noConnection }
        return assignment
    }

    public func submitReview(
        assignmentId: Int,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        createdAt: Date
    ) async throws -> ReviewSubmission {
        submitReviewCallCount += 1
        lastSubmittedCreatedAt = createdAt
        if let error = error { throw error }
        if let submit { return try await submit(assignmentId) }
        guard let mockSubmission else {
            throw NSError(domain: "MockReviewRepository", code: 0, userInfo: [NSLocalizedDescriptionKey: "Mock review submission not set"])
        }
        return mockSubmission
    }
}

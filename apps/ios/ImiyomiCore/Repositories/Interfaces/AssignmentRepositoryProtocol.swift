import Foundation

public protocol AssignmentRepositoryProtocol: Sendable {
    /// Fetches assignments that are available before a specific date.
    /// - Parameter availableBefore: The cutoff date for available assignments.
    /// - Returns: An array of `AssignmentSnapshot` objects.
    func fetchAssignments(availableBefore: Date) async throws -> [AssignmentSnapshot]

    /// Fetches a specific assignment by its ID.
    /// - Parameter id: The unique identifier of the assignment.
    /// - Returns: An `AssignmentSnapshot` if found, otherwise `nil`.
    func fetchAssignment(id: Int) async throws -> AssignmentSnapshot?
}

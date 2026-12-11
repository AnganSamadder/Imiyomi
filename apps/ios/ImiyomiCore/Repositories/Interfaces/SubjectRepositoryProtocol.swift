import Foundation

public protocol SubjectRepositoryProtocol: Sendable {
    /// Fetches a specific subject by its ID.
    /// - Parameter id: The unique identifier of the subject.
    /// - Returns: A `SubjectSnapshot` if found, otherwise `nil`.
    func fetchSubject(id: Int) async throws -> SubjectSnapshot?

    /// Fetches multiple subjects by IDs.
    /// - Parameter ids: Unique identifiers of subjects.
    /// - Returns: Matching subject snapshots.
    func fetchSubjects(ids: [Int]) async throws -> [SubjectSnapshot]

    /// Reads only locally stored subjects, without hydration or network fallback.
    func fetchCachedSubjects(ids: [Int]) async throws -> [SubjectSnapshot]
}

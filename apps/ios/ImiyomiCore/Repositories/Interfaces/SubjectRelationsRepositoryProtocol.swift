import Foundation

public protocol SubjectRelationsRepositoryProtocol: Sendable {
    func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot]

    /// Reads only cached relation subjects; missing metadata never triggers a request.
    func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot]
}

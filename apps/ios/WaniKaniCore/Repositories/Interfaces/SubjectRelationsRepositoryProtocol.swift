import Foundation

public protocol SubjectRelationsRepositoryProtocol: Sendable {
    func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot]
}

import Foundation

public protocol SubjectDetailRepositoryProtocol: Sendable {
    func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot?
}

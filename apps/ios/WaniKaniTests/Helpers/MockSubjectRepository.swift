import Foundation
import WaniKaniCore

// MARK: - MockSubjectRepository
public final class MockSubjectRepository: SubjectRepositoryProtocol, @unchecked Sendable {
    public var mockSubject: SubjectSnapshot?
    public var mockSubjects: [SubjectSnapshot] = []
    public var error: Error?

    public init() {}

    public func fetchSubject(id: Int) async throws -> SubjectSnapshot? {
        if let error = error { throw error }
        return mockSubject
    }

    public func fetchSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        if let error = error { throw error }
        return mockSubjects.filter { ids.contains($0.id) }
    }

    public func fetchCachedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        if let error { throw error }
        return mockSubjects.filter { ids.contains($0.id) }
    }
}

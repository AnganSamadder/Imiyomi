import Foundation

/// A bounded set of subject-search matches and the full number of matching subjects.
public struct SubjectSearchResults: Sendable, Equatable {
    /// The subjects available for presentation in this result set.
    public let subjects: [SubjectSnapshot]
    /// The full number of subjects that matched the query before presentation limits.
    public let totalCount: Int

    /// Whether additional matching subjects exist beyond `subjects`.
    public var isTruncated: Bool {
        totalCount > subjects.count
    }

    /// Creates subject-search results while preserving the full match count.
    public init(subjects: [SubjectSnapshot], totalCount: Int) {
        self.subjects = subjects
        self.totalCount = max(totalCount, subjects.count)
    }
}

public protocol SearchRepositoryProtocol: Sendable {
    func searchSubjects(query: String) async throws -> [SubjectSnapshot]
    func searchSubjectResults(query: String) async throws -> SubjectSearchResults
}

public extension SearchRepositoryProtocol {
    /// Provides a count-aware search result for repositories that only return visible subjects.
    func searchSubjectResults(query: String) async throws -> SubjectSearchResults {
        let subjects = try await searchSubjects(query: query)
        return SubjectSearchResults(subjects: subjects, totalCount: subjects.count)
    }
}

import Foundation

public enum SubjectSearchType: String, CaseIterable, Codable, Sendable {
    case radical, kanji, vocabulary
    case kanaVocabulary = "kana_vocabulary"
}

public struct SubjectSearchFilter: Codable, Equatable, Hashable, Sendable {
    public static let all = SubjectSearchFilter()
    public let type: SubjectSearchType?
    public let level: Int?

    public init(type: SubjectSearchType? = nil, level: Int? = nil) {
        self.type = type
        self.level = level
    }

    public func validate() throws {
        guard level.map({ (1...60).contains($0) }) ?? true else { throw SubjectSearchFilterError.invalidLevel }
    }
}

public enum SubjectSearchFilterError: Error, Equatable, Sendable {
    case invalidLevel, incompleteCatalog
}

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
    func searchSubjectResults(query: String, filter: SubjectSearchFilter) async throws -> SubjectSearchResults
}

public extension SearchRepositoryProtocol {
    /// Never silently refine only a truncated prefix supplied by an older adapter.
    func searchSubjectResults(query: String, filter: SubjectSearchFilter) async throws -> SubjectSearchResults {
        try filter.validate()
        let results = try await searchSubjectResults(query: query)
        guard filter != .all else { return results }
        guard !results.isTruncated else { throw SubjectSearchFilterError.incompleteCatalog }
        return try SubjectSearchMatcher.results(in: results.subjects, query: query, filter: filter)
    }

    /// Provides a count-aware search result for repositories that only return visible subjects.
    func searchSubjectResults(query: String) async throws -> SubjectSearchResults {
        let subjects = try await searchSubjects(query: query)
        return SubjectSearchResults(subjects: subjects, totalCount: subjects.count)
    }
}

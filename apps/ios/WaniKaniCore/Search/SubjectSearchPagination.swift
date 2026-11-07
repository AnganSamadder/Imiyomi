import Foundation

/// Opaque, in-memory navigation; never persisted across account/repository lifetimes.
public struct SubjectSearchCursor: Equatable, Sendable {
    let repositoryID: UUID
    let sessionID: UUID
    let offset: Int
}

public struct SubjectSearchPageInfo: Equatable, Sendable {
    public let frameID: UUID
    public let offset: Int
    public let previous: SubjectSearchCursor?
    public let next: SubjectSearchCursor?
}

public enum SubjectSearchPageError: Error, Equatable, Sendable {
    case invalidProjection, invalidCursor, snapshotChanged, continuationUnavailable
}

public struct SubjectSearchCatalogVersion: Equatable, Sendable {
    public let id: Int
    public let updatedAt: Date?
    public init(id: Int, updatedAt: Date?) { self.id = id; self.updatedAt = updatedAt }
}

/// Exact, checked content values form the revision. Counts or sync dates cannot
/// detect an assignment's stage changing within the same coarse catalog state.
public struct SubjectSearchProjection: Equatable, Sendable {
    public let subjects: [SubjectSnapshot]
    public let assignments: [AssignmentSnapshot]
    public let catalogVersions: [SubjectSearchCatalogVersion]
    public let sourceGeneration: UUID?

    public init(subjects: [SubjectSnapshot], assignments: [AssignmentSnapshot] = [],
                catalogVersions: [SubjectSearchCatalogVersion] = [], sourceGeneration: UUID? = nil) throws {
        try Task.checkCancellation()
        guard Set(subjects.map(\.id)).count == subjects.count,
              Set(assignments.map(\.id)).count == assignments.count else {
            throw SubjectSearchPageError.invalidProjection
        }
        self.subjects = subjects.sorted { $0.id < $1.id }
        self.assignments = assignments.sorted { $0.id < $1.id }
        self.catalogVersions = catalogVersions.sorted { $0.id < $1.id }
        self.sourceGeneration = sourceGeneration
    }
}

/// Matching and content comparison stay off the UI actor. One retained frame
/// supplies bounded windows; a newer search retires every prior cursor.
public actor SubjectSearchPaginator {
    public static let batchSize = 100
    private let repositoryID = UUID()
    private var frame: Frame?

    private struct Frame {
        let id: UUID
        let query: String
        let filter: SubjectSearchFilter
        let locale: String
        let projection: SubjectSearchProjection
        let matches: [SubjectSnapshot]
    }

    public init() {}
    public func invalidate() {
        guard !Task.isCancelled else { return }
        frame = nil
    }

    public func page(in projection: SubjectSearchProjection, query: String, filter: SubjectSearchFilter = .all,
                     locale: Locale = .current,
                     after cursor: SubjectSearchCursor? = nil) throws -> SubjectSearchResults {
        try Task.checkCancellation()
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let locale = Locale(identifier: locale.identifier)
        if cursor == nil {
            frame = nil
            let matches = try SubjectSearchMatcher.rankedSubjects(in: projection.subjects,
                query: query, locale: locale, filter: filter)
            try Task.checkCancellation()
            frame = Frame(id: UUID(), query: query, filter: filter, locale: locale.identifier,
                projection: projection, matches: matches)
        }
        guard let frame else { throw SubjectSearchPageError.invalidCursor }
        let offset = cursor?.offset ?? 0
        if let cursor {
            guard cursor.repositoryID == repositoryID, cursor.sessionID == frame.id,
                  offset >= 0, offset < frame.matches.count, offset.isMultiple(of: Self.batchSize) else {
                throw SubjectSearchPageError.invalidCursor
            }
            guard frame.query == query, frame.filter == filter, frame.locale == locale.identifier,
                  frame.projection == projection else {
                self.frame = nil
                throw SubjectSearchPageError.snapshotChanged
            }
        }
        try Task.checkCancellation()
        let end = min(offset + Self.batchSize, frame.matches.count)
        let previous = offset > 0 ? token(frame: frame, offset: offset - Self.batchSize) : nil
        let next = end < frame.matches.count ? token(frame: frame, offset: end) : nil
        return SubjectSearchResults(subjects: Array(frame.matches[offset..<end]), totalCount: frame.matches.count,
            pageInfo: SubjectSearchPageInfo(frameID: frame.id, offset: offset, previous: previous, next: next))
    }

    private func token(frame: Frame, offset: Int) -> SubjectSearchCursor {
        SubjectSearchCursor(repositoryID: repositoryID, sessionID: frame.id, offset: offset)
    }
}

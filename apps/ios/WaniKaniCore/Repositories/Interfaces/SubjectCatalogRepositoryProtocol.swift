import Foundation

public protocol SubjectCatalogRepositoryProtocol: Sendable {
    func fetchSubjects(level: Int?) async throws -> [SubjectSnapshot]

    /// Returns the most recent successful full-data synchronization date, when known.
    func fetchLastSuccessfulSyncDate() async -> Date?
}

public extension SubjectCatalogRepositoryProtocol {
    /// Returns no sync date for repositories that do not persist cache metadata.
    func fetchLastSuccessfulSyncDate() async -> Date? {
        nil
    }
}

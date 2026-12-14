import Foundation

/// Loads the official read-only progress data used by the native Progress route.
public protocol ProgressRepositoryProtocol: Sendable {
    func fetchProgress(now: Date) async throws -> ProgressSnapshot
}

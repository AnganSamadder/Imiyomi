import Foundation

/// A local read failure while constructing the read-only Extra Study queues.
public enum ExtraStudyReadError: LocalizedError, Equatable, Sendable {
    case persistenceUnavailable

    public var errorDescription: String? {
        switch self {
        case .persistenceUnavailable:
            "Extra Study history is unavailable on this device. Try again."
        }
    }
}

public protocol ExtraStudyRepositoryProtocol: Sendable {
    func fetchExtraStudy(now: Date) async throws -> ExtraStudySnapshot
    func findMixUp(_ query: ExtraStudyMixUp, in snapshot: ExtraStudySnapshot) async throws -> ExtraStudyMixUp.Result
}

public extension ExtraStudyRepositoryProtocol {
    /// In-memory repositories can use the eligible items already loaded for this account.
    func findMixUp(_ query: ExtraStudyMixUp, in snapshot: ExtraStudySnapshot) async throws -> ExtraStudyMixUp.Result {
        try query.find(in: snapshot.recentLessons + snapshot.recentMistakes + snapshot.burnedItems)
    }
}

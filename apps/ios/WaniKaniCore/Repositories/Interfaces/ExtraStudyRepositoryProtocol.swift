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
}

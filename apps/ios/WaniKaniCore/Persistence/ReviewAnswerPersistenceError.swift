import Foundation

/// A repository cannot safely persist all records associated with a graded answer.
public enum ReviewAnswerPersistenceError: LocalizedError, Equatable, Sendable {
    case atomicBatchUnsupported
    case dirtyPersistenceContext

    public var errorDescription: String? {
        switch self {
        case .atomicBatchUnsupported:
            "This review repository does not support atomic answer persistence."
        case .dirtyPersistenceContext:
            "Review progress cannot be saved while other local changes are unresolved."
        }
    }
}

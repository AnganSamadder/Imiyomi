import Foundation

/// Durable Lesson progress failures that require a distinct recovery path.
public enum LessonSessionPersistenceError: LocalizedError, Equatable, Sendable {
    case corruptedSessionQuarantined
    case replacementFailed
    case resetFailed

    public var errorDescription: String? {
        switch self {
        case .corruptedSessionQuarantined:
            "Saved lesson progress is damaged and has been quarantined. Reset it before continuing."
        case .replacementFailed:
            "Lesson progress could not be saved. Your current step is still available to retry."
        case .resetFailed:
            "Saved lesson progress could not be reset. Try again before continuing."
        }
    }
}

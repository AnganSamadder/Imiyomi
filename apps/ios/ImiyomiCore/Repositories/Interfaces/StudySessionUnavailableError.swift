import Foundation

/// A supported study restriction whose safe explanation may be shown by session UI.
///
/// This is not a network failure. A non-nil reason means retrying the same session
/// cannot remove the restriction. Other errors retain their existing presentation.
public protocol StudySessionUnavailableError: LocalizedError {
    /// A user-facing explanation of the restriction, or nil for an unrelated error.
    var unavailableReason: String? { get }
}

struct StudyLevelUnavailable: StudySessionUnavailableError {
    var unavailableReason: String? {
        "This level is unavailable. Your work is saved. Check your WaniKani subscription and sync again."
    }

    var errorDescription: String? { unavailableReason }
}

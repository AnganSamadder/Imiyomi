import Foundation
import WaniKaniCore

@MainActor
enum RootSyncStatus {
    static let checkingAccount = "Checking your account…"

    static func display(_ updates: AsyncStream<SyncProgress>, progress: @MainActor (String) -> Void) async {
        var previous: String?
        for await update in updates {
            guard !Task.isCancelled else { return }
            guard let message = message(for: update), message != previous else { continue }
            previous = message
            progress(message)
        }
    }

    private static func message(for update: SyncProgress) -> String? {
        switch update {
        case .starting:
            return "Starting sync…"
        case .syncingUser:
            return "Loading your profile…"
        case .syncingSubjects(let count):
            // Zero also marks the start of a stage, before any response.
            guard count > 0 else { return "Downloading subjects…" }
            return "Downloading subjects… \(count.formatted()) so far."
        case .syncingAssignments(let count):
            guard count > 0 else { return "Checking your assignments…" }
            let noun = count == 1 ? "assignment" : "assignments"
            return "Downloaded \(count.formatted()) \(noun). Finishing sync…"
        case .completed:
            // The manifest and account setup can still fail after the download.
            return "Finishing setup…"
        case .failed:
            // Only the thrown error selects recovery. Its diagnostic may be private.
            return nil
        }
    }

    static func failure(for error: Error) -> RootBootstrapFailure {
        let failure = AccountRuntime.safeBootstrapFailure(error)
        let message: String
        switch error {
        case AccountRuntime.OwnershipError.cleanupIncomplete:
            return RootBootstrapFailure(
                kind: failure.kind,
                message: """
                    Account cleanup didn’t finish. Enter a replacement token to try again, or sign out to \
                    clear the local account. Sync can’t resume until cleanup finishes.
                    """,
                offersTokenEntry: true
            )
        case NetworkError.unauthorized:
            return RootBootstrapFailure(
                kind: failure.kind,
                message: "WaniKani didn’t accept your API token. Check that it’s still active or enter a replacement.",
                offersTokenEntry: true
            )
        case NetworkError.rateLimited(let seconds) where seconds > 0:
            let unit = seconds == 1 ? "second" : "seconds"
            message = "WaniKani asked Imiyomi to wait \(seconds.formatted()) \(unit) before trying again."
        default:
            return failure
        }
        return RootBootstrapFailure(kind: failure.kind, message: message)
    }
}

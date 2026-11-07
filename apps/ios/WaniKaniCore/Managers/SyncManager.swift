import Foundation
import SwiftData

public enum SyncProgress: Sendable {
    case starting
    case syncingUser
    case syncingSubjects(Int) // count fetched so far
    case syncingAssignments(Int) // count fetched so far
    case completed
    case failed(String)
}

/// An account-ownership failure from a sync operation.
///
/// Cancellation throws `CancellationError`; transport and checked storage
/// failures retain their original error types while the account remains current.
public enum SyncManagerError: Error, Equatable, Sendable {
    /// The captured account generation is no longer authorized to sync.
    case accountChanged
}

// Pagination's public callback cannot throw. Each invocation retains its own
// first write failure on the same actor that owns persistence.
@MainActor
private final class SubjectPageWriteState {
    var error: Error?
    var hasWrittenPage = false
}

public actor SyncManager {
    private let api: WaniKaniAPI
    private let persistence: PersistenceManager
    private let preferences: PreferencesManager
    private let offlineReference: OfflineReferenceSyncContext?
    private let isCurrentAccount: @MainActor @Sendable () -> Bool

    /// Creates an inactive sync owner for the supplied API, store and preferences.
    ///
    /// - Parameter isCurrentAccount: Required MainActor predicate for a fixed
    ///   captured account revision. It must return false after revocation or owner
    ///   release. Sync checks it alongside cancellation before writes and metadata.
    /// - Important: Construction retains the production dependency audit. Sync
    ///   methods propagate ownership, cancellation, transport and storage errors;
    ///   construction does not start a request or activate an app route.
    public init(
        api: WaniKaniAPI,
        persistence: PersistenceManager,
        preferences: PreferencesManager? = nil,
        offlineReference: OfflineReferenceSyncContext? = nil,
        isCurrentAccount: @escaping @MainActor @Sendable () -> Bool
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.syncManager)
        self.api = api
        self.persistence = persistence
        self.preferences = preferences ?? PreferencesManager()
        self.offlineReference = offlineReference
        self.isCurrentAccount = isCurrentAccount
    }

    @MainActor
    private static func check(_ isCurrentAccount: @MainActor @Sendable () -> Bool) throws {
        try Task.checkCancellation()
        guard isCurrentAccount() else { throw SyncManagerError.accountChanged }
    }

    public func syncUser() async throws {
        do {
            try await MainActor.run { try Self.check(isCurrentAccount) }
            let user = try await api.getUser()
            try await MainActor.run {
                try Self.check(isCurrentAccount)
                try persistence.saveUserOrThrow(user)
            }
        } catch {
            try await MainActor.run { try Self.check(isCurrentAccount) }
            SmartLogger.shared.error("User sync failed: \(error.localizedDescription)")
            throw error
        }
    }

    public func syncSubjects(updatedAfter: Date? = nil, progress: ((SyncProgress) -> Void)? = nil) async throws {
        let state = await SubjectPageWriteState()
        try await MainActor.run {
            try Self.check(isCurrentAccount)
            progress?(.syncingSubjects(0))
        }
        do {
            let isFullSync = updatedAfter == nil
            _ = try await api.getAllSubjects(updatedAfter: updatedAfter) { [self] pageSubjects, totalFetched in
                await MainActor.run {
                    guard state.error == nil else { return }
                    do {
                        try Self.check(isCurrentAccount)
                        if isFullSync {
                            if !state.hasWrittenPage {
                                try persistence.replaceAllSubjectsOrThrow(with: pageSubjects)
                            } else {
                                try persistence.insertSubjectsOrThrow(pageSubjects)
                            }
                        } else {
                            try persistence.saveSubjectsOrThrow(pageSubjects)
                        }
                        state.hasWrittenPage = true
                        progress?(.syncingSubjects(totalFetched))
                    } catch {
                        state.error = error
                    }
                }
            }
            try await MainActor.run {
                try Self.check(isCurrentAccount)
                if let error = state.error { throw error }
            }
        } catch {
            // A revoked owner cannot receive an earlier storage/transport error.
            try await MainActor.run {
                try Self.check(isCurrentAccount)
                if let writeError = state.error { throw writeError }
            }
            SmartLogger.shared.error("Subjects sync failed: \(error.localizedDescription)")
            throw error
        }
    }

    public func syncAssignments(updatedAfter: Date? = nil, progress: ((SyncProgress) -> Void)? = nil) async throws {
        try await MainActor.run {
            try Self.check(isCurrentAccount)
            progress?(.syncingAssignments(0))
        }
        do {
            let assignments = try await api.getAssignments(updatedAfter: updatedAfter)
            try await MainActor.run {
                try Self.check(isCurrentAccount)
                try persistence.saveAssignmentsOrThrow(assignments)
                progress?(.syncingAssignments(assignments.count))
            }
        } catch {
            try await MainActor.run { try Self.check(isCurrentAccount) }
            SmartLogger.shared.error("Assignments sync failed: \(error.localizedDescription)")
            throw error
        }
    }

    public func syncEverything(progress: ((SyncProgress) -> Void)? = nil) async throws {
        let lastSyncDate = try await MainActor.run {
            try Self.check(isCurrentAccount)
            progress?(.starting)
            return preferences.lastSyncDate
        }
        do {
            try await MainActor.run {
                try Self.check(isCurrentAccount)
                progress?(.syncingUser)
            }
            try await syncUser()

            try await MainActor.run {
                try Self.check(isCurrentAccount)
                progress?(.syncingSubjects(0))
            }
            try await syncSubjects(updatedAfter: lastSyncDate, progress: progress)

            try await MainActor.run {
                try Self.check(isCurrentAccount)
                progress?(.syncingAssignments(0))
            }
            try await syncAssignments(updatedAfter: lastSyncDate, progress: progress)

            try await MainActor.run {
                try Self.check(isCurrentAccount)
                preferences.lastSyncDate = Date()
                progress?(.completed)
            }
        } catch {
            let errorMessage = error.localizedDescription
            try await MainActor.run {
                try Self.check(isCurrentAccount)
                progress?(.failed(errorMessage))
            }
            SmartLogger.shared.error("Sync failed: \(errorMessage)")
            throw error
        }
    }
}

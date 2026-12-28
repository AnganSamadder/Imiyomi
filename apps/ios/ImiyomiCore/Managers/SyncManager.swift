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
        try await syncUser(referenceAttempt: nil)
    }

    private func syncUser(
        referenceAttempt: OfflineReferenceAttempt?, accessObserved: (() -> Void)? = nil
    ) async throws {
        do {
            try await MainActor.run { try Self.check(isCurrentAccount) }
            let user = try await api.getUser()
            try await MainActor.run { try Self.check(isCurrentAccount) }
            if let referenceAttempt, let offlineReference {
                try offlineReference.store.authority.observeAccess(
                    OfflineReferenceAccess(user: user, observedAt: offlineReference.now()), attempt: referenceAttempt
                )
                accessObserved?()
            }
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
        _ = try await syncSubjectValues(updatedAfter: updatedAfter, progress: progress)
    }

    private func syncSubjectValues(
        updatedAfter: Date?, progress: ((SyncProgress) -> Void)?,
        observePage: (([SubjectData]) -> Void)? = nil
    ) async throws -> (subjects: [SubjectData], matchesFullCount: Bool) {
        let state = await SubjectPageWriteState()
        try await MainActor.run {
            try Self.check(isCurrentAccount)
            progress?(.syncingSubjects(0))
        }
        do {
            let isFullSync = updatedAfter == nil
            let subjects = try await api.subjectCollection(updatedAfter: updatedAfter) { [self] pageSubjects, count in
                observePage?(pageSubjects)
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
                        progress?(.syncingSubjects(count))
                    } catch {
                        state.error = error
                    }
                }
            }
            try await MainActor.run {
                try Self.check(isCurrentAccount)
                if let error = state.error { throw error }
            }
            return subjects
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
        var referenceAttempt: OfflineReferenceAttempt?
        var mayRestoreAfterContentFailure = false
        var restrictedIDs = Set<Int>()
        let sourceStartedAt = offlineReference?.now() ?? Date()
        do {
            let lastSyncDate = try await MainActor.run {
                try Self.check(isCurrentAccount)
                persistence.levelKanjiCatalog = nil
                progress?(.starting)
                return preferences.lastSyncDate
            }
            if let offlineReference {
                guard offlineReference.credentialScope == api.credentialScopeDigest else {
                    throw OfflineReferenceError.accountChanged
                }
                referenceAttempt = try offlineReference.store.authority.begin(
                    credentialScope: offlineReference.credentialScope)
            }
            try await MainActor.run {
                try Self.check(isCurrentAccount)
                progress?(.syncingUser)
            }
            try await syncUser(referenceAttempt: referenceAttempt) { mayRestoreAfterContentFailure = true }

            var initialEvidence: OfflineReferenceEvidence?
            if let offlineReference, let referenceAttempt {
                mayRestoreAfterContentFailure = false
                try await observeReferenceResets(offlineReference, attempt: referenceAttempt)
                initialEvidence = try offlineReference.store.authority.evidence(for: referenceAttempt)
                mayRestoreAfterContentFailure = true
            }

            try await MainActor.run {
                try Self.check(isCurrentAccount)
                progress?(.syncingSubjects(0))
            }
            // Both traversals deliver pages serially. Record restrictions before a
            // persistence error or a later request can interrupt the traversal.
            let access = initialEvidence?.access
            let observePage: ([SubjectData]) -> Void = { page in
                guard let access else { return }
                for subject in page where !access.permits(subject) { restrictedIDs.insert(subject.id) }
            }
            let liveSource = try await syncSubjectValues(
                updatedAfter: lastSyncDate, progress: progress, observePage: observePage
            )

            try await MainActor.run {
                try Self.check(isCurrentAccount)
                progress?(.syncingAssignments(0))
            }
            try await syncAssignments(updatedAfter: lastSyncDate, progress: progress)

            let catalog: LevelKanjiCatalog?
            if let offlineReference, let referenceAttempt, let initialEvidence {
                // A complete reference traversal is independent of the live
                // watermark. Later traversals never rewrite full SwiftData pages.
                let source: (subjects: [SubjectData], matchesFullCount: Bool)
                if lastSyncDate == nil {
                    source = liveSource
                } else {
                    source = try await api.subjectCollection { page, _ in observePage(page) }
                    try await MainActor.run { try Self.check(isCurrentAccount) }
                }
                mayRestoreAfterContentFailure = false
                let user = try await api.getUser()
                try await MainActor.run { try Self.check(isCurrentAccount) }
                try offlineReference.store.authority.observeAccess(
                    OfflineReferenceAccess(user: user, observedAt: offlineReference.now()), attempt: referenceAttempt
                )
                try await observeReferenceResets(offlineReference, attempt: referenceAttempt)
                guard try offlineReference.store.authority.evidence(for: referenceAttempt) == initialEvidence else {
                    throw OfflineReferenceError.evidenceChanged
                }
                // Never republish a subject contradicted by another page of this sync.
                guard !source.subjects.contains(where: {
                    restrictedIDs.contains($0.id) && initialEvidence.access.permits($0)
                })
                else { throw OfflineReferenceError.evidenceChanged }
                let mustRevoke = try await offlineReference.store.requiresRevocation(
                    restrictedIDs: restrictedIDs, attempt: referenceAttempt
                )
                mayRestoreAfterContentFailure = true
                try await MainActor.run { try Self.check(isCurrentAccount) }
                // An incremental retry cannot recover unchanged rows missing
                // from the first traversal. Keep both publication and watermark
                // behind this check, after revalidating account access and resets.
                guard source.matchesFullCount else { throw OfflineReferenceError.invalidSubjects }
                var evidence = initialEvidence
                if mustRevoke {
                    // Rotate the epoch so previously opened readers cannot outlive the restriction.
                    try offlineReference.store.authority.revokePreviousPublication(for: referenceAttempt)
                    evidence = try offlineReference.store.authority.evidence(for: referenceAttempt)
                }
                let prepared = try await offlineReference.store.preparePublication(
                    attempt: referenceAttempt, evidence: evidence, subjects: source.subjects,
                    sourceStartedAt: sourceStartedAt, completedAt: offlineReference.now()
                )
                let kanji = prepared.currentKanjiIndices.map { source.subjects[$0] }
                try await MainActor.run {
                    try Self.check(isCurrentAccount)
                    if lastSyncDate != nil, !kanji.isEmpty {
                        try persistence.insertMissingLevelKanji(
                            kanji, access: initialEvidence.access, now: offlineReference.now()
                        )
                        try Self.check(isCurrentAccount)
                    }
                }
                try await offlineReference.store.publish(prepared)
                catalog = LevelKanjiCatalog(
                    accountID: user.id, level: user.level, ids: Set(kanji.map(\.id))
                )
            } else {
                // Without reference publication there is no separate ID validation.
                if lastSyncDate == nil {
                    guard liveSource.matchesFullCount,
                          Set(liveSource.subjects.map(\.id)).count == liveSource.subjects.count
                    else { throw OfflineReferenceError.invalidSubjects }
                }
                catalog = nil
            }

            try await MainActor.run {
                try Self.check(isCurrentAccount)
                let completedAt = Date()
                preferences.lastSyncDate = completedAt
                persistence.levelKanjiCatalog = catalog.map { (completedAt, $0) }
                progress?(.completed)
            }
        } catch {
            var failure = error
            if let offlineReference, let referenceAttempt {
                var allowPrevious = !OfflineReferenceFailurePolicy.deniesPrevious(error)
                    && (mayRestoreAfterContentFailure || OfflineReferenceFailurePolicy.isOrdinaryNetworkFailure(error))
                if allowPrevious, !restrictedIDs.isEmpty {
                    let mustRevoke = try? await offlineReference.store.requiresRevocation(
                        restrictedIDs: restrictedIDs, attempt: referenceAttempt
                    )
                    allowPrevious = mustRevoke == false
                }
                let current = await MainActor.run { isCurrentAccount() }
                do {
                    try offlineReference.store.authority.finishFailure(
                        referenceAttempt, allowPrevious: current && !Task.isCancelled && allowPrevious,
                        at: offlineReference.now()
                    )
                } catch { failure = error }
            }
            let errorMessage = failure.localizedDescription
            try await MainActor.run {
                try Self.check(isCurrentAccount)
                progress?(.failed(errorMessage))
            }
            SmartLogger.shared.error("Sync failed: \(errorMessage)")
            throw failure
        }
    }

    private func observeReferenceResets(
        _ reference: OfflineReferenceSyncContext, attempt: OfflineReferenceAttempt
    ) async throws {
        let resets = try await api.getResets { [self] page in
            try await MainActor.run { try Self.check(isCurrentAccount) }
            try reference.store.authority.observeResetPage(page, attempt: attempt)
        }
        try await MainActor.run { try Self.check(isCurrentAccount) }
        try reference.store.authority.completeResetScan(resets, attempt: attempt)
    }
}

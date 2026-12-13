import Foundation
import WaniKaniCore

enum SubjectStudyMaterialMutationLocalError: Error, Equatable, Sendable {
    case corruptLedger
    case mismatchedIdentity
    case invalidatedAccountGeneration
}

final class SubjectStudyMaterialMutationGeneration: @unchecked Sendable {
    private let lock = NSLock()
    private var isCurrent = true
    private var saveCoordinators: [Int: SubjectStudyMaterialSaveCoordinator] = [:]

    /// Account-generation scoped: recursive pages for one subject share a lane.
    func saveCoordinator(subjectID: Int) -> SubjectStudyMaterialSaveCoordinator {
        lock.lock()
        defer { lock.unlock() }
        if let coordinator = saveCoordinators[subjectID] { return coordinator }
        let coordinator = SubjectStudyMaterialSaveCoordinator()
        saveCoordinators[subjectID] = coordinator
        return coordinator
    }

    func invalidate() {
        lock.lock()
        isCurrent = false
        lock.unlock()
    }

    func requireCurrent() throws {
        try withCurrent {}
    }

    func withCurrent<Result>(_ operation: () throws -> Result) throws -> Result {
        lock.lock()
        defer { lock.unlock() }
        guard isCurrent else {
            throw SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration
        }
        return try operation()
    }
}

struct SubjectStudyMaterialMutationPayload: Codable, Equatable, Sendable {
    let subjectID: Int
    let meaningNote: String?
    let readingNote: String?
    let meaningSynonyms: [String]

    var normalized: Self {
        func note(_ value: String?) -> String? {
            guard let value else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        var seen: Set<String> = []
        let synonyms = meaningSynonyms.compactMap { value -> String? in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return nil }
            return trimmed
        }
        return Self(
            subjectID: subjectID, meaningNote: note(meaningNote), readingNote: note(readingNote),
            meaningSynonyms: synonyms
        )
    }
}

struct SubjectStudyMaterialMutationAttempt: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let payload: SubjectStudyMaterialMutationPayload
    let createdAt: Date
    let originalPayload: SubjectStudyMaterialMutationPayload?

    init(
        id: String,
        payload: SubjectStudyMaterialMutationPayload,
        createdAt: Date,
        originalPayload: SubjectStudyMaterialMutationPayload? = nil
    ) {
        self.id = id
        self.payload = payload
        self.createdAt = createdAt
        self.originalPayload = originalPayload
    }
}

struct SubjectStudyMaterialMutationResult: Codable, Equatable, Sendable {
    let payload: SubjectStudyMaterialMutationPayload
    let updatedAt: Date

    init(payload: SubjectStudyMaterialMutationPayload, updatedAt: Date) {
        self.payload = payload
        self.updatedAt = updatedAt
    }

    init(snapshot: StudyMaterialSnapshot) {
        self.init(
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: snapshot.subjectID,
                meaningNote: snapshot.meaningNote,
                readingNote: snapshot.readingNote,
                meaningSynonyms: snapshot.meaningSynonyms
            ),
            updatedAt: snapshot.updatedAt
        )
    }

    var snapshot: StudyMaterialSnapshot {
        StudyMaterialSnapshot(
            subjectID: payload.subjectID,
            meaningNote: payload.meaningNote,
            readingNote: payload.readingNote,
            meaningSynonyms: payload.meaningSynonyms,
            updatedAt: updatedAt
        )
    }
}

struct SubjectStudyMaterialMutationTransaction: Codable, Equatable, Sendable {
    enum Phase: Codable, Equatable, Sendable {
        case pending
        case offline
        case rateLimited(retryAt: Date)
        case retryable(message: String)
        case ambiguous
        case accepted(SubjectStudyMaterialMutationResult)
    }

    let attempt: SubjectStudyMaterialMutationAttempt
    let phase: Phase
}

protocol SubjectStudyMaterialMutationStoreProtocol: Sendable {
    func loadTransaction() async throws -> SubjectStudyMaterialMutationTransaction?
    func saveTransaction(_ transaction: SubjectStudyMaterialMutationTransaction) async throws
    func clearTransaction(id: String) async throws
}

actor InMemorySubjectStudyMaterialMutationStore: SubjectStudyMaterialMutationStoreProtocol {
    private var transaction: SubjectStudyMaterialMutationTransaction?
    private let isCorrupt: Bool

    init(
        transaction: SubjectStudyMaterialMutationTransaction? = nil,
        isCorrupt: Bool = false
    ) {
        self.transaction = transaction
        self.isCorrupt = isCorrupt
    }

    func loadTransaction() throws -> SubjectStudyMaterialMutationTransaction? {
        guard !isCorrupt else { throw SubjectStudyMaterialMutationLocalError.corruptLedger }
        return transaction
    }

    func saveTransaction(_ transaction: SubjectStudyMaterialMutationTransaction) throws {
        guard !isCorrupt else { throw SubjectStudyMaterialMutationLocalError.corruptLedger }
        if let existing = self.transaction, existing.attempt != transaction.attempt {
            throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
        }
        self.transaction = transaction
    }

    func clearTransaction(id: String) throws {
        guard !isCorrupt else { throw SubjectStudyMaterialMutationLocalError.corruptLedger }
        guard let transaction else { return }
        guard transaction.attempt.id == id else {
            throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
        }
        self.transaction = nil
    }
}

/// Feature-local storage. The root factory must supply an account/run-scoped
/// defaults suite and a subject-scoped key, then clear both during sign-out or
/// account replacement.
actor UserDefaultsSubjectStudyMaterialMutationStore:
    SubjectStudyMaterialMutationStoreProtocol
{
    private struct Envelope: Codable {
        let schemaVersion: Int
        let transaction: SubjectStudyMaterialMutationTransaction
    }

    private static let schemaVersion = 1

    private let defaults: UserDefaults
    private let key: String
    private let generation: SubjectStudyMaterialMutationGeneration

    init(
        defaults: UserDefaults,
        key: String,
        generation: SubjectStudyMaterialMutationGeneration =
            SubjectStudyMaterialMutationGeneration()
    ) {
        self.defaults = defaults
        self.key = key
        self.generation = generation
    }

    func loadTransaction() throws -> SubjectStudyMaterialMutationTransaction? {
        try generation.withCurrent {
            try loadTransactionWhileCurrent()
        }
    }

    func saveTransaction(_ transaction: SubjectStudyMaterialMutationTransaction) throws {
        try generation.withCurrent {
            if let existing = try loadTransactionWhileCurrent(),
               existing.attempt != transaction.attempt {
                throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
            }
            let envelope = Envelope(
                schemaVersion: Self.schemaVersion,
                transaction: transaction
            )
            defaults.set(try JSONEncoder().encode(envelope), forKey: key)
        }
    }

    func clearTransaction(id: String) throws {
        try generation.withCurrent {
            guard let transaction = try loadTransactionWhileCurrent() else { return }
            guard transaction.attempt.id == id else {
                throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
            }
            defaults.removeObject(forKey: key)
        }
    }

    private func loadTransactionWhileCurrent() throws
        -> SubjectStudyMaterialMutationTransaction? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            guard envelope.schemaVersion == Self.schemaVersion else {
                throw SubjectStudyMaterialMutationLocalError.corruptLedger
            }
            return envelope.transaction
        } catch let error as SubjectStudyMaterialMutationLocalError {
            throw error
        } catch {
            throw SubjectStudyMaterialMutationLocalError.corruptLedger
        }
    }
}

enum SubjectStudyMaterialMutationError: Error, Equatable, Sendable {
    /// The isolated writer proves that transport never started.
    case requestNotSent
    /// The request may have reached the server, but its response was lost.
    case responseLost
    case rateLimited(retryAfter: Int)
    case rejected(statusCode: Int)
    case server(statusCode: Int)
    case unauthorized
    case invalidResponse
}

enum SubjectStudyMaterialMutationReconciliation: Equatable, Sendable {
    case accepted(SubjectStudyMaterialMutationResult)
    case notAccepted
    case unknown
}

protocol SubjectStudyMaterialMutationWriterProtocol: Sendable {
    func submitStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async throws -> SubjectStudyMaterialMutationResult
}

protocol SubjectStudyMaterialMutationReconcilerProtocol: Sendable {
    func reconcileStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async throws -> SubjectStudyMaterialMutationReconciliation
}

/// Production-capable adapter for an explicitly injected repository. It maps
/// all uncertain transport failures to response loss so callers cannot blindly
/// repeat a POST. Fixture mode must inject its local recorder instead.
struct RepositorySubjectStudyMaterialMutationGateway:
    SubjectStudyMaterialMutationWriterProtocol,
    SubjectStudyMaterialMutationReconcilerProtocol
{
    private let repository: StudyMaterialRepositoryProtocol
    private let generation: SubjectStudyMaterialMutationGeneration?

    init(
        repository: StudyMaterialRepositoryProtocol,
        generation: SubjectStudyMaterialMutationGeneration? = nil
    ) {
        self.repository = repository
        self.generation = generation
    }

    func submitStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async throws -> SubjectStudyMaterialMutationResult {
        let payload = attempt.payload
        // Before the repository call starts, generation invalidation proves
        // that no request was sent. Preserve that local failure verbatim.
        try generation?.requireCurrent()
        do {
            let snapshot = try await repository.upsertStudyMaterial(
                subjectID: payload.subjectID,
                meaningNote: payload.meaningNote,
                readingNote: payload.readingNote,
                meaningSynonyms: payload.meaningSynonyms
            )
            try generation?.requireCurrent()
            let result = SubjectStudyMaterialMutationResult(snapshot: snapshot)
            guard result.payload == payload else {
                throw SubjectStudyMaterialMutationError.invalidResponse
            }
            return result
        } catch let error as SubjectStudyMaterialMutationError {
            throw error
        } catch let denial as WaniKaniAccessDenial {
            throw denial
        } catch is SubjectStudyMaterialMutationLocalError {
            // Once the repository call has started, a generation change cannot
            // prove whether the server accepted the write. Keep the attempt in
            // response-loss reconciliation instead of making it retryable.
            throw SubjectStudyMaterialMutationError.responseLost
        } catch NetworkError.requestBlockedByPolicy {
            throw SubjectStudyMaterialMutationError.requestNotSent
        } catch NetworkError.rateLimited(let retryAfter) {
            throw SubjectStudyMaterialMutationError.rateLimited(retryAfter: retryAfter)
        } catch NetworkError.unauthorized {
            throw SubjectStudyMaterialMutationError.unauthorized
        } catch NetworkError.serverError(let statusCode) {
            throw SubjectStudyMaterialMutationError.server(statusCode: statusCode)
        } catch {
            // URLSession cannot prove whether other failures happened before or
            // after the request left the device. Reconciliation is safer than a
            // duplicate POST.
            throw SubjectStudyMaterialMutationError.responseLost
        }
    }

    func reconcileStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) async throws -> SubjectStudyMaterialMutationReconciliation {
        do {
            try generation?.requireCurrent()
            try await repository.syncStudyMaterials(subjectIDs: [attempt.payload.subjectID])
            try generation?.requireCurrent()
            guard let snapshot = try await repository.fetchStudyMaterial(
                subjectID: attempt.payload.subjectID
            ) else {
                return .unknown
            }
            try generation?.requireCurrent()
            let result = SubjectStudyMaterialMutationResult(snapshot: snapshot)
            return result.payload == attempt.payload ? .accepted(result) : .unknown
        } catch let denial as WaniKaniAccessDenial {
            throw denial
        } catch let error as SubjectStudyMaterialMutationLocalError {
            throw error
        } catch NetworkError.requestBlockedByPolicy {
            throw SubjectStudyMaterialMutationError.requestNotSent
        } catch NetworkError.rateLimited(let retryAfter) {
            throw SubjectStudyMaterialMutationError.rateLimited(retryAfter: retryAfter)
        } catch NetworkError.unauthorized {
            throw SubjectStudyMaterialMutationError.unauthorized
        } catch NetworkError.serverError(let statusCode) {
            throw SubjectStudyMaterialMutationError.server(statusCode: statusCode)
        } catch {
            throw SubjectStudyMaterialMutationError.responseLost
        }
    }
}

/// Serializes the entire read/merge/ledger/write sequence, including suspension.
/// Actor isolation alone would allow reentrant writes while transport is pending.
actor SubjectStudyMaterialSaveCoordinator {
    private var isSaving = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func acquire() async {
        if isSaving {
            await withCheckedContinuation { waiters.append($0) }
        } else {
            isSaving = true
        }
    }

    func release() {
        if waiters.isEmpty {
            isSaving = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}

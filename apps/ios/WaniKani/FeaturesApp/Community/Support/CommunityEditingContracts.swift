import Foundation
import WaniKaniCore

enum CommunityEditingLocalError: Error, Equatable, Sendable {
    case corruptLedger
    case mismatchedIdentity
}

enum CommunityEditingTarget: Codable, Equatable, Hashable, Sendable {
    case post(id: Int)
    case topic(id: Int)

    var storageKey: String {
        switch self {
        case .post(let id): "post-\(id)"
        case .topic(let id): "topic-\(id)"
        }
    }
}

enum CommunityEditableContent: Codable, Equatable, Sendable {
    case postBody(raw: String)
    case topicMetadata(title: String, categoryID: Int?)
}

struct CommunityEditingSubject: Codable, Equatable, Sendable {
    let target: CommunityEditingTarget
    let original: CommunityEditableContent
    let canEdit: Bool

    static func post(id: Int, originalRawBody: String, canEdit: Bool) -> Self {
        Self(target: .post(id: id), original: .postBody(raw: originalRawBody), canEdit: canEdit)
    }

    static func topic(
        id: Int,
        originalTitle: String,
        originalCategoryID: Int?,
        canEdit: Bool
    ) -> Self {
        Self(
            target: .topic(id: id),
            original: .topicMetadata(title: originalTitle, categoryID: originalCategoryID),
            canEdit: canEdit
        )
    }
}

struct CommunityEditingDraft: Codable, Equatable, Sendable {
    let subject: CommunityEditingSubject
    var edited: CommunityEditableContent

    static func unchanged(subject: CommunityEditingSubject) -> Self {
        Self(subject: subject, edited: subject.original)
    }

    var hasChanges: Bool { edited != subject.original }
}

protocol CommunityEditingDraftStoreProtocol: Sendable {
    func loadDraft(for target: CommunityEditingTarget) async throws -> CommunityEditingDraft?
    func saveDraft(_ draft: CommunityEditingDraft) async throws
    func clearDraft(for target: CommunityEditingTarget) async throws
}

actor InMemoryCommunityEditingDraftStore: CommunityEditingDraftStoreProtocol {
    private var drafts: [CommunityEditingTarget: CommunityEditingDraft]
    private let isCorrupt: Bool

    init(drafts: [CommunityEditingDraft] = [], isCorrupt: Bool = false) {
        self.drafts = Dictionary(uniqueKeysWithValues: drafts.map { ($0.subject.target, $0) })
        self.isCorrupt = isCorrupt
    }

    func loadDraft(for target: CommunityEditingTarget) throws -> CommunityEditingDraft? {
        guard !isCorrupt else { throw CommunityEditingLocalError.corruptLedger }
        return drafts[target]
    }

    func saveDraft(_ draft: CommunityEditingDraft) throws {
        guard !isCorrupt else { throw CommunityEditingLocalError.corruptLedger }
        drafts[draft.subject.target] = draft
    }

    func clearDraft(for target: CommunityEditingTarget) throws {
        guard !isCorrupt else { throw CommunityEditingLocalError.corruptLedger }
        drafts[target] = nil
    }
}

/// Feature-local storage. The root factory owns account/run partitioning by
/// supplying an isolated defaults suite and key.
actor UserDefaultsCommunityEditingDraftStore: CommunityEditingDraftStoreProtocol {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func loadDraft(for target: CommunityEditingTarget) throws -> CommunityEditingDraft? {
        try load()[target.storageKey]
    }

    func saveDraft(_ draft: CommunityEditingDraft) throws {
        var drafts = try load()
        drafts[draft.subject.target.storageKey] = draft
        try persist(drafts)
    }

    func clearDraft(for target: CommunityEditingTarget) throws {
        var drafts = try load()
        drafts[target.storageKey] = nil
        try persist(drafts)
    }

    private func load() throws -> [String: CommunityEditingDraft] {
        guard let data = defaults.data(forKey: key) else { return [:] }
        do {
            return try JSONDecoder().decode([String: CommunityEditingDraft].self, from: data)
        } catch {
            throw CommunityEditingLocalError.corruptLedger
        }
    }

    private func persist(_ drafts: [String: CommunityEditingDraft]) throws {
        if drafts.isEmpty {
            defaults.removeObject(forKey: key)
        } else {
            defaults.set(try JSONEncoder().encode(drafts), forKey: key)
        }
    }
}

struct CommunityEditingAttempt: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let subject: CommunityEditingSubject
    let edited: CommunityEditableContent
    let createdAt: Date

    var target: CommunityEditingTarget { subject.target }
}

struct CommunityEditingTransaction: Codable, Equatable, Sendable {
    enum Phase: Codable, Equatable, Sendable {
        case pending
        case offline
        case serverError(statusCode: Int)
        case rateLimited(retryAt: Date)
        case retryable(message: String)
        case ambiguous
        case reconciliationOffline
        case reconciliationServerError(statusCode: Int)
        case reconciliationRateLimited(retryAt: Date)
        case reconciliationRetryable(message: String)
    }

    let attempt: CommunityEditingAttempt
    let phase: Phase
}

protocol CommunityEditingTransactionStoreProtocol: Sendable {
    func loadTransaction() async throws -> CommunityEditingTransaction?
    func saveTransaction(_ transaction: CommunityEditingTransaction) async throws
    func clearTransaction(id: String) async throws
}

actor InMemoryCommunityEditingTransactionStore: CommunityEditingTransactionStoreProtocol {
    private var transaction: CommunityEditingTransaction?
    private let isCorrupt: Bool

    init(transaction: CommunityEditingTransaction? = nil, isCorrupt: Bool = false) {
        self.transaction = transaction
        self.isCorrupt = isCorrupt
    }

    func loadTransaction() throws -> CommunityEditingTransaction? {
        guard !isCorrupt else { throw CommunityEditingLocalError.corruptLedger }
        return transaction
    }

    func saveTransaction(_ transaction: CommunityEditingTransaction) throws {
        guard !isCorrupt else { throw CommunityEditingLocalError.corruptLedger }
        if let existing = self.transaction, existing.attempt != transaction.attempt {
            throw CommunityEditingLocalError.mismatchedIdentity
        }
        self.transaction = transaction
    }

    func clearTransaction(id: String) throws {
        guard !isCorrupt else { throw CommunityEditingLocalError.corruptLedger }
        guard let transaction else { return }
        guard transaction.attempt.id == id else {
            throw CommunityEditingLocalError.mismatchedIdentity
        }
        self.transaction = nil
    }
}

/// A fail-closed, one-attempt ledger. Corrupt bytes, identity reuse, and a
/// mismatched clear block subsequent writes instead of erasing evidence.
actor UserDefaultsCommunityEditingTransactionStore: CommunityEditingTransactionStoreProtocol {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func loadTransaction() throws -> CommunityEditingTransaction? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(CommunityEditingTransaction.self, from: data)
        } catch {
            throw CommunityEditingLocalError.corruptLedger
        }
    }

    func saveTransaction(_ transaction: CommunityEditingTransaction) throws {
        if let existing = try loadTransaction(), existing.attempt != transaction.attempt {
            throw CommunityEditingLocalError.mismatchedIdentity
        }
        defaults.set(try JSONEncoder().encode(transaction), forKey: key)
    }

    func clearTransaction(id: String) throws {
        guard let transaction = try loadTransaction() else { return }
        guard transaction.attempt.id == id else {
            throw CommunityEditingLocalError.mismatchedIdentity
        }
        defaults.removeObject(forKey: key)
    }
}

struct CommunityEditingResult: Codable, Equatable, Sendable {
    let target: CommunityEditingTarget
    let edited: CommunityEditableContent
}

enum CommunityEditingReconciliation: Equatable, Sendable {
    case accepted(CommunityEditingResult)
    case notAccepted
    case unknown
}

protocol CommunityEditingWriterProtocol: Sendable {
    func edit(_ attempt: CommunityEditingAttempt) async throws -> CommunityEditingResult
}

protocol CommunityEditingReconcilerProtocol: Sendable {
    func reconcileEditing(
        _ attempt: CommunityEditingAttempt
    ) async throws -> CommunityEditingReconciliation
}

enum CommunityEditingFixtureOutcome: Equatable, Sendable {
    case accepted
    case failed(DiscourseError, acceptedDespiteFailure: Bool = false)
}

/// Fixture-only local writer. It has no client, transport, authentication,
/// Keychain, production persistence, repository, or singleton dependency.
actor CommunityFixtureEditingRecorder:
    CommunityEditingWriterProtocol,
    CommunityEditingReconcilerProtocol
{
    struct Record: Codable, Equatable, Sendable {
        let attempt: CommunityEditingAttempt
        let acceptedResult: CommunityEditingResult?
    }

    private struct PersistedState: Codable {
        let records: [Record]
        let consumedOutcomeCount: Int
    }

    private var scriptedOutcomes: [CommunityEditingFixtureOutcome]
    private var records: [Record]
    private var attemptByID: [String: CommunityEditingAttempt]
    private var acceptedByID: [String: Record]
    private var consumedOutcomeCount: Int
    private var requestCount = 0
    private let holdsFirstRequest: Bool
    private var heldRequestContinuation: CheckedContinuation<Void, Never>?
    private let persistenceDefaults: UserDefaults?
    private let persistenceKey: String?
    private let ledgerIsCorrupt: Bool

    init(
        scriptedOutcomes: [CommunityEditingFixtureOutcome] = [],
        holdsFirstRequest: Bool = false,
        persistenceDefaults: UserDefaults? = nil,
        persistenceKey: String? = nil
    ) {
        let data = persistenceDefaults.flatMap { defaults in
            persistenceKey.flatMap { defaults.data(forKey: $0) }
        }
        let persisted = data.flatMap { try? JSONDecoder().decode(PersistedState.self, from: $0) }
        var restoredRecords: [Record] = []
        var restoredAttemptByID: [String: CommunityEditingAttempt] = [:]
        var restoredAcceptedByID: [String: Record] = [:]
        var persistedStateIsValid = data == nil || persisted != nil
        if let persisted {
            persistedStateIsValid = persistedStateIsValid
                && persisted.consumedOutcomeCount >= 0
                && persisted.consumedOutcomeCount <= scriptedOutcomes.count
            for record in persisted.records {
                let attempt = record.attempt
                guard Self.isValid(attempt) else {
                    persistedStateIsValid = false
                    continue
                }
                if let existing = restoredAttemptByID[attempt.id], existing != attempt {
                    persistedStateIsValid = false
                    continue
                }
                restoredAttemptByID[attempt.id] = attempt
                if let result = record.acceptedResult {
                    guard Self.matches(result, attempt: attempt),
                          restoredAcceptedByID[attempt.id] == nil else {
                        persistedStateIsValid = false
                        continue
                    }
                    restoredAcceptedByID[attempt.id] = record
                }
                restoredRecords.append(record)
            }
        }
        let restoredConsumedCount = persistedStateIsValid
            ? persisted?.consumedOutcomeCount ?? 0
            : 0
        self.scriptedOutcomes = Array(scriptedOutcomes.dropFirst(restoredConsumedCount))
        self.records = restoredRecords
        self.attemptByID = restoredAttemptByID
        self.acceptedByID = restoredAcceptedByID
        self.consumedOutcomeCount = restoredConsumedCount
        self.holdsFirstRequest = holdsFirstRequest
        self.persistenceDefaults = persistenceDefaults
        self.persistenceKey = persistenceKey
        self.ledgerIsCorrupt = !persistedStateIsValid
    }

    func edit(_ attempt: CommunityEditingAttempt) async throws -> CommunityEditingResult {
        guard !ledgerIsCorrupt, Self.isValid(attempt) else {
            throw CommunityEditingLocalError.corruptLedger
        }
        if let existing = attemptByID[attempt.id], existing != attempt {
            throw CommunityEditingLocalError.mismatchedIdentity
        }
        requestCount += 1
        if holdsFirstRequest, requestCount == 1 {
            await withCheckedContinuation { continuation in
                heldRequestContinuation = continuation
            }
        }
        if let accepted = acceptedByID[attempt.id] {
            guard accepted.attempt == attempt, let result = accepted.acceptedResult else {
                throw CommunityEditingLocalError.mismatchedIdentity
            }
            return result
        }

        let outcome: CommunityEditingFixtureOutcome
        if scriptedOutcomes.isEmpty {
            outcome = .accepted
        } else {
            outcome = scriptedOutcomes.removeFirst()
            consumedOutcomeCount += 1
        }
        switch outcome {
        case .accepted:
            return accept(attempt)
        case .failed(let error, let acceptedDespiteFailure):
            if acceptedDespiteFailure {
                _ = accept(attempt)
            } else {
                records.append(Record(attempt: attempt, acceptedResult: nil))
                attemptByID[attempt.id] = attempt
                persist()
            }
            throw error
        }
    }

    func reconcileEditing(
        _ attempt: CommunityEditingAttempt
    ) throws -> CommunityEditingReconciliation {
        guard !ledgerIsCorrupt, Self.isValid(attempt) else {
            throw CommunityEditingLocalError.corruptLedger
        }
        if let existing = attemptByID[attempt.id], existing != attempt {
            throw CommunityEditingLocalError.mismatchedIdentity
        }
        guard let record = acceptedByID[attempt.id] else { return .notAccepted }
        guard record.attempt == attempt, let result = record.acceptedResult else {
            throw CommunityEditingLocalError.mismatchedIdentity
        }
        return .accepted(result)
    }

    func recordedEditingMutations() -> [Record] { records }

    /// Accepted records in ledger order, or a failure if restoration was unsafe.
    /// Unlike diagnostic record inspection, readback must not use a partial ledger.
    func acceptedEditingSnapshot() throws -> [Record] {
        guard !ledgerIsCorrupt else { throw CommunityEditingLocalError.corruptLedger }
        return try records.filter { record in
            guard let result = record.acceptedResult else { return false }
            guard Self.isValid(record.attempt), Self.matches(result, attempt: record.attempt) else {
                throw CommunityEditingLocalError.mismatchedIdentity
            }
            return true
        }
    }

    func editingRequestCount() -> Int { requestCount }

    func waitUntilFirstRequestIsHeld() async {
        while heldRequestContinuation == nil { await Task.yield() }
    }

    func releaseFirstRequest() {
        heldRequestContinuation?.resume()
        heldRequestContinuation = nil
    }

    private func accept(_ attempt: CommunityEditingAttempt) -> CommunityEditingResult {
        let result = CommunityEditingResult(target: attempt.target, edited: attempt.edited)
        let record = Record(attempt: attempt, acceptedResult: result)
        records.append(record)
        attemptByID[attempt.id] = attempt
        acceptedByID[attempt.id] = record
        persist()
        return result
    }

    private func persist() {
        guard let persistenceDefaults, let persistenceKey else { return }
        let state = PersistedState(records: records, consumedOutcomeCount: consumedOutcomeCount)
        guard let data = try? JSONEncoder().encode(state) else { return }
        persistenceDefaults.set(data, forKey: persistenceKey)
    }

    private static func isValid(_ attempt: CommunityEditingAttempt) -> Bool {
        !attempt.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && attempt.edited != attempt.subject.original
            && contentKindMatches(attempt.edited, target: attempt.target)
    }

    private static func matches(
        _ result: CommunityEditingResult,
        attempt: CommunityEditingAttempt
    ) -> Bool {
        result.target == attempt.target && result.edited == attempt.edited
    }

    private static func contentKindMatches(
        _ content: CommunityEditableContent,
        target: CommunityEditingTarget
    ) -> Bool {
        switch (content, target) {
        case (.postBody, .post), (.topicMetadata, .topic): true
        default: false
        }
    }
}

enum CommunityEditingAccess: Sendable {
    case disabled
    case signedOut
    case permissionDenied
    case fixture(CommunityFixtureEditingRecorder)

    var writer: (any CommunityEditingWriterProtocol)? {
        guard case .fixture(let recorder) = self else { return nil }
        return recorder
    }

    var reconciler: (any CommunityEditingReconcilerProtocol)? {
        guard case .fixture(let recorder) = self else { return nil }
        return recorder
    }
}

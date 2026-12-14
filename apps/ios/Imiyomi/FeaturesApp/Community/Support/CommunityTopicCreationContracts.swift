import Foundation
import WaniKaniCore

enum CommunityTopicCreationLocalError: Error, Equatable, Sendable {
    case corruptLedger
    case mismatchedIdentity
}

struct CommunityTopicDraft: Codable, Equatable, Sendable {
    var title: String
    var rawBody: String
    var categoryID: Int?

    static let empty = CommunityTopicDraft(title: "", rawBody: "", categoryID: nil)

    var hasUserContent: Bool {
        !title.isEmpty || !rawBody.isEmpty || categoryID != nil
    }
}

protocol CommunityTopicDraftStoreProtocol: Sendable {
    func loadDraft() async throws -> CommunityTopicDraft?
    func saveDraft(_ draft: CommunityTopicDraft) async throws
    func clearDraft() async throws
}

actor InMemoryCommunityTopicDraftStore: CommunityTopicDraftStoreProtocol {
    private var draft: CommunityTopicDraft?

    init(draft: CommunityTopicDraft? = nil) {
        self.draft = draft
    }

    func loadDraft() -> CommunityTopicDraft? { draft }
    func saveDraft(_ draft: CommunityTopicDraft) { self.draft = draft }
    func clearDraft() { draft = nil }
}

/// Feature-local storage. The root factory owns the account/run partition by
/// supplying an isolated defaults suite and key.
actor UserDefaultsCommunityTopicDraftStore: CommunityTopicDraftStoreProtocol {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func loadDraft() throws -> CommunityTopicDraft? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(CommunityTopicDraft.self, from: data)
        } catch {
            throw CommunityTopicCreationLocalError.corruptLedger
        }
    }

    func saveDraft(_ draft: CommunityTopicDraft) throws {
        defaults.set(try JSONEncoder().encode(draft), forKey: key)
    }

    func clearDraft() {
        defaults.removeObject(forKey: key)
    }
}

struct CommunityTopicCreationAttempt: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let title: String
    let rawBody: String
    let categoryID: Int?
    let createdAt: Date
}

struct CommunityTopicCreationTransaction: Codable, Equatable, Sendable {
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

    let attempt: CommunityTopicCreationAttempt
    let phase: Phase
}

protocol CommunityTopicCreationTransactionStoreProtocol: Sendable {
    func loadTransaction() async throws -> CommunityTopicCreationTransaction?
    func saveTransaction(_ transaction: CommunityTopicCreationTransaction) async throws
    func clearTransaction(id: String) async throws
}

actor InMemoryCommunityTopicCreationTransactionStore:
    CommunityTopicCreationTransactionStoreProtocol
{
    private var transaction: CommunityTopicCreationTransaction?
    private let isCorrupt: Bool

    init(
        transaction: CommunityTopicCreationTransaction? = nil,
        isCorrupt: Bool = false
    ) {
        self.transaction = transaction
        self.isCorrupt = isCorrupt
    }

    func loadTransaction() throws -> CommunityTopicCreationTransaction? {
        guard !isCorrupt else { throw CommunityTopicCreationLocalError.corruptLedger }
        return transaction
    }

    func saveTransaction(_ transaction: CommunityTopicCreationTransaction) throws {
        guard !isCorrupt else { throw CommunityTopicCreationLocalError.corruptLedger }
        if let existing = self.transaction {
            guard existing.attempt == transaction.attempt else {
                throw CommunityTopicCreationLocalError.mismatchedIdentity
            }
        }
        self.transaction = transaction
    }

    func clearTransaction(id: String) throws {
        guard !isCorrupt else { throw CommunityTopicCreationLocalError.corruptLedger }
        guard let transaction else { return }
        guard transaction.attempt.id == id else {
            throw CommunityTopicCreationLocalError.mismatchedIdentity
        }
        self.transaction = nil
    }
}

/// A fail-closed, one-attempt ledger. Corrupt bytes, identity reuse, and a
/// mismatched clear all block subsequent writes instead of erasing evidence.
actor UserDefaultsCommunityTopicCreationTransactionStore:
    CommunityTopicCreationTransactionStoreProtocol
{
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func loadTransaction() throws -> CommunityTopicCreationTransaction? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(CommunityTopicCreationTransaction.self, from: data)
        } catch {
            throw CommunityTopicCreationLocalError.corruptLedger
        }
    }

    func saveTransaction(_ transaction: CommunityTopicCreationTransaction) throws {
        if let existing = try loadTransaction() {
            guard existing.attempt == transaction.attempt else {
                throw CommunityTopicCreationLocalError.mismatchedIdentity
            }
        }
        defaults.set(try JSONEncoder().encode(transaction), forKey: key)
    }

    func clearTransaction(id: String) throws {
        guard let transaction = try loadTransaction() else { return }
        guard transaction.attempt.id == id else {
            throw CommunityTopicCreationLocalError.mismatchedIdentity
        }
        defaults.removeObject(forKey: key)
    }
}

enum CommunityTopicCreationReconciliation: Equatable, Sendable {
    case accepted(CommunityTopic)
    case notAccepted
    case unknown
}

protocol CommunityTopicCreationWriterProtocol: Sendable {
    func createTopic(_ attempt: CommunityTopicCreationAttempt) async throws -> CommunityTopic
}

protocol CommunityTopicCreationReconcilerProtocol: Sendable {
    func reconcileTopicCreation(
        _ attempt: CommunityTopicCreationAttempt
    ) async throws -> CommunityTopicCreationReconciliation
}

enum CommunityTopicCreationFixtureOutcome: Equatable, Sendable {
    case accepted(topicID: Int = 201)
    case failed(
        DiscourseError,
        acceptedDespiteFailure: Bool = false,
        topicID: Int? = nil
    )
}

/// Fixture-only local writer. It has no client, transport, authentication,
/// Keychain, production persistence, repository, or singleton dependency.
actor CommunityFixtureTopicCreationRecorder:
    CommunityTopicCreationWriterProtocol,
    CommunityTopicCreationReconcilerProtocol
{
    struct Record: Codable, Equatable, Sendable {
        let attempt: CommunityTopicCreationAttempt
        let acceptedTopic: CommunityTopic?
    }

    private struct PersistedState: Codable {
        let records: [Record]
        let consumedOutcomeCount: Int
    }

    private var scriptedOutcomes: [CommunityTopicCreationFixtureOutcome]
    private var records: [Record] = []
    private var attemptByID: [String: CommunityTopicCreationAttempt]
    private var acceptedByID: [String: Record]
    private var consumedOutcomeCount: Int
    private var requestCount = 0
    private let holdsFirstRequest: Bool
    private var heldRequestContinuation: CheckedContinuation<Void, Never>?
    private let persistenceDefaults: UserDefaults?
    private let persistenceKey: String?
    private let ledgerIsCorrupt: Bool

    init(
        scriptedOutcomes: [CommunityTopicCreationFixtureOutcome] = [],
        holdsFirstRequest: Bool = false,
        persistenceDefaults: UserDefaults? = nil,
        persistenceKey: String? = nil
    ) {
        let data = persistenceDefaults.flatMap { defaults in
            persistenceKey.flatMap { defaults.data(forKey: $0) }
        }
        let persisted = data.flatMap { try? JSONDecoder().decode(PersistedState.self, from: $0) }
        var restoredRecords: [Record] = []
        var restoredAttemptByID: [String: CommunityTopicCreationAttempt] = [:]
        var restoredAcceptedByID: [String: Record] = [:]
        var persistedStateIsValid = data == nil || persisted != nil
        if let persisted {
            persistedStateIsValid = persistedStateIsValid
                && persisted.consumedOutcomeCount >= 0
                && persisted.consumedOutcomeCount <= scriptedOutcomes.count
            for record in persisted.records {
                guard !record.attempt.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    persistedStateIsValid = false
                    continue
                }
                if let existingAttempt = restoredAttemptByID[record.attempt.id],
                   existingAttempt != record.attempt {
                    persistedStateIsValid = false
                    continue
                }
                restoredAttemptByID[record.attempt.id] = record.attempt
                if let topic = record.acceptedTopic {
                    guard topic.id > 0,
                          topic.title == record.attempt.title,
                          restoredAcceptedByID[record.attempt.id]?.acceptedTopic == nil else {
                        persistedStateIsValid = false
                        continue
                    }
                    restoredAcceptedByID[record.attempt.id] = record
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

    func createTopic(_ attempt: CommunityTopicCreationAttempt) async throws -> CommunityTopic {
        guard !ledgerIsCorrupt else { throw CommunityTopicCreationLocalError.corruptLedger }
        guard !attempt.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CommunityTopicCreationLocalError.corruptLedger
        }
        if let existingAttempt = attemptByID[attempt.id], existingAttempt != attempt {
            throw CommunityTopicCreationLocalError.mismatchedIdentity
        }
        requestCount += 1
        if holdsFirstRequest, requestCount == 1 {
            await withCheckedContinuation { continuation in
                heldRequestContinuation = continuation
            }
        }
        if let accepted = acceptedByID[attempt.id] {
            guard accepted.attempt == attempt, let topic = accepted.acceptedTopic else {
                throw CommunityTopicCreationLocalError.mismatchedIdentity
            }
            return topic
        }

        let outcome: CommunityTopicCreationFixtureOutcome
        if scriptedOutcomes.isEmpty {
            outcome = .accepted()
        } else {
            outcome = scriptedOutcomes.removeFirst()
            consumedOutcomeCount += 1
        }

        switch outcome {
        case .accepted(let topicID):
            return accept(attempt, topicID: topicID)
        case .failed(let error, let acceptedDespiteFailure, let topicID):
            if acceptedDespiteFailure {
                _ = accept(attempt, topicID: topicID ?? 201)
            } else {
                records.append(Record(attempt: attempt, acceptedTopic: nil))
                attemptByID[attempt.id] = attempt
                persist()
            }
            throw error
        }
    }

    func reconcileTopicCreation(
        _ attempt: CommunityTopicCreationAttempt
    ) throws -> CommunityTopicCreationReconciliation {
        guard !ledgerIsCorrupt else { throw CommunityTopicCreationLocalError.corruptLedger }
        if let existingAttempt = attemptByID[attempt.id], existingAttempt != attempt {
            throw CommunityTopicCreationLocalError.mismatchedIdentity
        }
        guard let record = acceptedByID[attempt.id] else { return .notAccepted }
        guard record.attempt == attempt, let topic = record.acceptedTopic else {
            throw CommunityTopicCreationLocalError.mismatchedIdentity
        }
        return .accepted(topic)
    }

    func recordedTopicMutations() -> [Record] { records }
    func topicCreationRequestCount() -> Int { requestCount }

    func waitUntilFirstRequestIsHeld() async {
        while heldRequestContinuation == nil { await Task.yield() }
    }

    func releaseFirstRequest() {
        heldRequestContinuation?.resume()
        heldRequestContinuation = nil
    }

    private func accept(
        _ attempt: CommunityTopicCreationAttempt,
        topicID: Int
    ) -> CommunityTopic {
        let topic = CommunityTopic(id: topicID, title: attempt.title, postsCount: 1)
        let record = Record(attempt: attempt, acceptedTopic: topic)
        records.append(record)
        attemptByID[attempt.id] = attempt
        acceptedByID[attempt.id] = record
        persist()
        return topic
    }

    private func persist() {
        guard let persistenceDefaults, let persistenceKey else { return }
        let state = PersistedState(
            records: records,
            consumedOutcomeCount: consumedOutcomeCount
        )
        guard let data = try? JSONEncoder().encode(state) else { return }
        persistenceDefaults.set(data, forKey: persistenceKey)
    }
}

enum CommunityTopicCreationAccess: Sendable {
    case disabled
    case signedOut
    case permissionDenied
    case fixture(CommunityFixtureTopicCreationRecorder)

    var writer: (any CommunityTopicCreationWriterProtocol)? {
        guard case .fixture(let recorder) = self else { return nil }
        return recorder
    }

    var reconciler: (any CommunityTopicCreationReconcilerProtocol)? {
        guard case .fixture(let recorder) = self else { return nil }
        return recorder
    }
}

import Accessibility
import Foundation
import SwiftUI
import UIKit
import WaniKaniCore

@MainActor
protocol CommunityClockProtocol {
    var now: Date { get }
    var advancesWithWallClock: Bool { get }
}

extension CommunityClockProtocol {
    var advancesWithWallClock: Bool { false }
}

@MainActor
struct SystemCommunityClock: CommunityClockProtocol {
    var now: Date { Date() }
    var advancesWithWallClock: Bool { true }
}

struct CommunitySnapshotPartition: Hashable, Sendable {
    let rawValue: String
}

enum CommunitySnapshotSource: Hashable, Sendable {
    case feed(CommunityTopicFeed, categoryID: Int?)
    case search(query: String, scope: CommunitySearchScope)
    case advancedSearch(CommunityAdvancedSearchRequest)
    case topic(id: Int)
}

struct CommunitySnapshot<Value: Equatable & Sendable>: Equatable, Sendable {
    let source: CommunitySnapshotSource
    let value: Value
    let fetchedAt: Date

    func isFresh(at date: Date, maximumAge: TimeInterval) -> Bool {
        let age = date.timeIntervalSince(fetchedAt)
        return age >= 0 && age <= max(maximumAge, 0)
    }
}

struct CommunitySearchSnapshotValue: Equatable, Sendable {
    let results: CommunitySearchResults
    let page: Int
    let hasMoreResults: Bool

    init(
        results: CommunitySearchResults,
        page: Int = 1,
        hasMoreResults: Bool = false
    ) {
        self.results = results
        self.page = max(page, 1)
        self.hasMoreResults = hasMoreResults
    }
}

protocol CommunitySnapshotStoreProtocol: Sendable {
    func feedSnapshot(
        for source: CommunitySnapshotSource,
        in partition: CommunitySnapshotPartition
    ) async -> CommunitySnapshot<CommunityTopicPage>?
    func replaceFeedSnapshot(
        _ snapshot: CommunitySnapshot<CommunityTopicPage>,
        in partition: CommunitySnapshotPartition
    ) async
    func searchSnapshot(
        for source: CommunitySnapshotSource,
        in partition: CommunitySnapshotPartition
    ) async -> CommunitySnapshot<CommunitySearchSnapshotValue>?
    func replaceSearchSnapshot(
        _ snapshot: CommunitySnapshot<CommunitySearchSnapshotValue>,
        in partition: CommunitySnapshotPartition
    ) async
    func topicSnapshot(
        for source: CommunitySnapshotSource,
        in partition: CommunitySnapshotPartition
    ) async -> CommunitySnapshot<CommunityTopicDetail>?
    func replaceTopicSnapshot(
        _ snapshot: CommunitySnapshot<CommunityTopicDetail>,
        in partition: CommunitySnapshotPartition
    ) async
    func clear(partition: CommunitySnapshotPartition) async
}

actor InMemoryCommunitySnapshotStore: CommunitySnapshotStoreProtocol {
    private var feedSnapshots: [CommunitySnapshotPartition: [CommunitySnapshotSource: CommunitySnapshot<CommunityTopicPage>]] = [:]
    private var searchSnapshots: [CommunitySnapshotPartition: [CommunitySnapshotSource: CommunitySnapshot<CommunitySearchSnapshotValue>]] = [:]
    private var topicSnapshots: [CommunitySnapshotPartition: [CommunitySnapshotSource: CommunitySnapshot<CommunityTopicDetail>]] = [:]

    func feedSnapshot(
        for source: CommunitySnapshotSource,
        in partition: CommunitySnapshotPartition
    ) -> CommunitySnapshot<CommunityTopicPage>? {
        guard case .feed = source else { return nil }
        return feedSnapshots[partition]?[source]
    }

    func replaceFeedSnapshot(
        _ snapshot: CommunitySnapshot<CommunityTopicPage>,
        in partition: CommunitySnapshotPartition
    ) {
        guard case .feed = snapshot.source else { return }
        feedSnapshots[partition, default: [:]][snapshot.source] = snapshot
    }

    func searchSnapshot(
        for source: CommunitySnapshotSource,
        in partition: CommunitySnapshotPartition
    ) -> CommunitySnapshot<CommunitySearchSnapshotValue>? {
        switch source {
        case .search, .advancedSearch: break
        case .feed, .topic: return nil
        }
        return searchSnapshots[partition]?[source]
    }

    func replaceSearchSnapshot(
        _ snapshot: CommunitySnapshot<CommunitySearchSnapshotValue>,
        in partition: CommunitySnapshotPartition
    ) {
        switch snapshot.source {
        case .search, .advancedSearch: break
        case .feed, .topic: return
        }
        searchSnapshots[partition, default: [:]][snapshot.source] = snapshot
    }

    func topicSnapshot(
        for source: CommunitySnapshotSource,
        in partition: CommunitySnapshotPartition
    ) -> CommunitySnapshot<CommunityTopicDetail>? {
        guard case .topic = source else { return nil }
        return topicSnapshots[partition]?[source]
    }

    func replaceTopicSnapshot(
        _ snapshot: CommunitySnapshot<CommunityTopicDetail>,
        in partition: CommunitySnapshotPartition
    ) {
        guard case .topic = snapshot.source else { return }
        topicSnapshots[partition, default: [:]][snapshot.source] = snapshot
    }

    func clear(partition: CommunitySnapshotPartition) {
        feedSnapshots[partition] = nil
        searchSnapshots[partition] = nil
        topicSnapshots[partition] = nil
    }
}

struct CommunityFeedRecoverySource: Codable, Hashable, Sendable {
    let feed: CommunityTopicFeed
    let categoryID: Int?

    init(feed: CommunityTopicFeed, categoryID: Int?) {
        self.feed = feed
        self.categoryID = categoryID
    }

    init?(_ source: CommunitySnapshotSource) {
        guard case let .feed(feed, categoryID) = source else { return nil }
        self.feed = feed
        self.categoryID = categoryID
    }

    var snapshotSource: CommunitySnapshotSource {
        .feed(feed, categoryID: categoryID)
    }
}

struct CommunityFeedRateLimitRecovery: Codable, Equatable, Sendable {
    let version: Int
    let scope: CommunityPaginationRecoveryScope
    let source: CommunityFeedRecoverySource
    let retryDeadline: Date

    static let currentVersion = 1
}

struct CommunityFeedRateLimitRecoverySnapshot: Equatable, Sendable {
    let revision: UInt64
    let recovery: CommunityFeedRateLimitRecovery?
}

protocol CommunityFeedRateLimitRecoveryStoreProtocol: Sendable {
    func snapshot(
        for scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) async -> CommunityFeedRateLimitRecoverySnapshot
    func replace(
        _ recovery: CommunityFeedRateLimitRecovery,
        ifRevision revision: UInt64
    ) async -> Bool
    func clear(
        scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource,
        ifRevision revision: UInt64
    ) async -> Bool
    func clear(
        scope: CommunityPaginationRecoveryScope
    ) async -> CommunityFeedRateLimitRecoveryScopeCleanupResult
}

enum CommunityFeedRateLimitRecoveryScopeCleanupResult: Equatable, Sendable {
    case cleared
    case alreadyCleared
    case quarantined
    case failed
}

actor InMemoryCommunityFeedRateLimitRecoveryStore:
    CommunityFeedRateLimitRecoveryStoreProtocol {
    private struct Key: Hashable {
        let scope: CommunityPaginationRecoveryScope
        let source: CommunityFeedRecoverySource
    }

    private struct Entry {
        var revision: UInt64
        var recovery: CommunityFeedRateLimitRecovery?
    }

    private var entries: [Key: Entry] = [:]
    private var clearedScopes: Set<CommunityPaginationRecoveryScope> = []

    func snapshot(
        for scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) -> CommunityFeedRateLimitRecoverySnapshot {
        guard !clearedScopes.contains(scope) else {
            return CommunityFeedRateLimitRecoverySnapshot(revision: .max, recovery: nil)
        }
        let entry = entries[Key(scope: scope, source: source)]
        return CommunityFeedRateLimitRecoverySnapshot(
            revision: entry?.revision ?? 0,
            recovery: entry?.recovery
        )
    }

    func replace(
        _ recovery: CommunityFeedRateLimitRecovery,
        ifRevision revision: UInt64
    ) -> Bool {
        guard !clearedScopes.contains(recovery.scope),
              revision < UInt64.max - 1,
              recovery.version == CommunityFeedRateLimitRecovery.currentVersion,
              recovery.retryDeadline.timeIntervalSinceReferenceDate.isFinite else { return false }
        let key = Key(scope: recovery.scope, source: recovery.source)
        let currentRevision = entries[key]?.revision ?? 0
        guard currentRevision == revision else { return false }
        entries[key] = Entry(revision: revision &+ 1, recovery: recovery)
        return true
    }

    func clear(
        scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource,
        ifRevision revision: UInt64
    ) -> Bool {
        guard !clearedScopes.contains(scope), revision < UInt64.max - 1 else { return false }
        let key = Key(scope: scope, source: source)
        let currentRevision = entries[key]?.revision ?? 0
        guard currentRevision == revision else { return false }
        entries[key] = Entry(revision: revision &+ 1, recovery: nil)
        return true
    }

    func clear(
        scope: CommunityPaginationRecoveryScope
    ) -> CommunityFeedRateLimitRecoveryScopeCleanupResult {
        guard !clearedScopes.contains(scope) else { return .alreadyCleared }
        entries = entries.filter { $0.key.scope != scope }
        clearedScopes.insert(scope)
        return .cleared
    }
}

struct CommunityFeedRateLimitRecoveryArchive: Codable, Sendable {
    let version: Int
    let entries: [CommunityFeedRateLimitRecoveryArchiveEntry]?
    let clearedScopes: [CommunityPaginationRecoveryScope]?
    let quarantined: Bool
}

struct CommunityFeedRateLimitRecoveryArchiveEntry: Codable, Sendable {
    let scope: CommunityPaginationRecoveryScope
    let source: CommunityFeedRecoverySource
    let revision: UInt64
    let recovery: CommunityFeedRateLimitRecovery?
}

/// Feature-local durable cooldown metadata. Root composition must provide one stable
/// key per installation and inject the account/run scope separately; this adapter
/// never reads authentication state or performs transport work.
protocol CommunityFeedRateLimitRecoveryPersistenceGateProtocol: Sendable {
    func afterLoadBeforeMutation()
}

actor UserDefaultsCommunityFeedRateLimitRecoveryStore:
    CommunityFeedRateLimitRecoveryStoreProtocol {
    private struct ActiveStorage {
        var entries: [CommunityFeedRateLimitRecoveryArchiveEntry]
        var clearedScopes: Set<CommunityPaginationRecoveryScope>
    }

    private enum StorageState {
        case active(ActiveStorage)
        case quarantined
    }

    private struct Identity: Hashable {
        let scope: CommunityPaginationRecoveryScope
        let source: CommunityFeedRecoverySource
    }

    private static let persistenceLock = NSLock()
    private let defaults: UserDefaults
    private let key: String
    private let persistenceGate: CommunityFeedRateLimitRecoveryPersistenceGateProtocol?
    private let scopeAuthority: CommunityFeedRateLimitRecoveryScopeAuthority?

    init(
        defaults: UserDefaults,
        key: String,
        persistenceGate: CommunityFeedRateLimitRecoveryPersistenceGateProtocol? = nil,
        scopeAuthority: CommunityFeedRateLimitRecoveryScopeAuthority? = nil
    ) {
        self.defaults = defaults
        self.key = key
        self.persistenceGate = persistenceGate
        self.scopeAuthority = scopeAuthority
    }

    func snapshot(
        for scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) -> CommunityFeedRateLimitRecoverySnapshot {
        Self.persistenceLock.lock()
        defer { Self.persistenceLock.unlock() }
        let read: () -> CommunityFeedRateLimitRecoverySnapshot = {
            guard case .active(let storage) = self.load(),
                  !storage.clearedScopes.contains(scope) else {
                return CommunityFeedRateLimitRecoverySnapshot(revision: .max, recovery: nil)
            }
            guard let entry = storage.entries.first(where: {
                $0.scope == scope && $0.source == source
            }) else {
                return CommunityFeedRateLimitRecoverySnapshot(revision: 0, recovery: nil)
            }
            return CommunityFeedRateLimitRecoverySnapshot(
                revision: entry.revision,
                recovery: entry.recovery
            )
        }
        guard let scopeAuthority else { return read() }
        guard let authorized = scopeAuthority.withCurrentScope(scope, perform: read) else {
            return CommunityFeedRateLimitRecoverySnapshot(revision: .max, recovery: nil)
        }
        return authorized
    }

    func replace(
        _ recovery: CommunityFeedRateLimitRecovery,
        ifRevision revision: UInt64
    ) -> Bool {
        Self.persistenceLock.lock()
        defer { Self.persistenceLock.unlock() }
        let mutation: () -> Bool = {
            guard !Task.isCancelled,
                  self.isValid(recovery),
                  revision < UInt64.max - 1,
                  case .active(var storage) = self.load(),
                  !storage.clearedScopes.contains(recovery.scope) else { return false }
            self.persistenceGate?.afterLoadBeforeMutation()
            guard !Task.isCancelled else { return false }
            let identity = Identity(scope: recovery.scope, source: recovery.source)
            let currentRevision = storage.entries.first(where: {
                Identity(scope: $0.scope, source: $0.source) == identity
            })?.revision ?? 0
            guard currentRevision == revision, !Task.isCancelled else { return false }
            let replacement = CommunityFeedRateLimitRecoveryArchiveEntry(
                scope: recovery.scope,
                source: recovery.source,
                revision: revision + 1,
                recovery: recovery
            )
            storage.entries.removeAll {
                Identity(scope: $0.scope, source: $0.source) == identity
            }
            storage.entries.append(replacement)
            guard self.persist(storage), !Task.isCancelled else { return false }
            return self.readbackMatches(replacement)
        }
        guard let scopeAuthority else { return mutation() }
        return scopeAuthority.withCurrentScope(recovery.scope, perform: mutation) ?? false
    }

    func clear(
        scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource,
        ifRevision revision: UInt64
    ) -> Bool {
        Self.persistenceLock.lock()
        defer { Self.persistenceLock.unlock() }
        let mutation: () -> Bool = {
            guard !Task.isCancelled,
                  self.isValid(scope: scope, source: source),
                  revision < UInt64.max - 1,
                  case .active(var storage) = self.load(),
                  !storage.clearedScopes.contains(scope) else { return false }
            self.persistenceGate?.afterLoadBeforeMutation()
            guard !Task.isCancelled else { return false }
            let identity = Identity(scope: scope, source: source)
            let currentRevision = storage.entries.first(where: {
                Identity(scope: $0.scope, source: $0.source) == identity
            })?.revision ?? 0
            guard currentRevision == revision, !Task.isCancelled else { return false }
            let tombstone = CommunityFeedRateLimitRecoveryArchiveEntry(
                scope: scope,
                source: source,
                revision: revision + 1,
                recovery: nil
            )
            storage.entries.removeAll {
                Identity(scope: $0.scope, source: $0.source) == identity
            }
            storage.entries.append(tombstone)
            guard self.persist(storage), !Task.isCancelled else { return false }
            return self.readbackMatches(tombstone)
        }
        guard let scopeAuthority else { return mutation() }
        return scopeAuthority.withCurrentScope(scope, perform: mutation) ?? false
    }

    func clear(
        scope: CommunityPaginationRecoveryScope
    ) -> CommunityFeedRateLimitRecoveryScopeCleanupResult {
        guard isValid(scope) else { return .failed }
        Self.persistenceLock.lock()
        defer { Self.persistenceLock.unlock() }
        let mutation: () -> CommunityFeedRateLimitRecoveryScopeCleanupResult = {
            guard !Task.isCancelled else { return .failed }
            guard case .active(var storage) = self.load() else { return .quarantined }
            guard !storage.clearedScopes.contains(scope) else { return .alreadyCleared }
            self.persistenceGate?.afterLoadBeforeMutation()
            guard !Task.isCancelled else { return .failed }
            storage.entries.removeAll { $0.scope == scope }
            storage.clearedScopes.insert(scope)
            guard self.persist(storage), !Task.isCancelled else { return .failed }
            guard case .active(let readback) = self.load(),
                  readback.clearedScopes.contains(scope),
                  !readback.entries.contains(where: { $0.scope == scope }) else {
                return .failed
            }
            return .cleared
        }
        guard let scopeAuthority else { return mutation() }
        return scopeAuthority.withCurrentScope(scope, perform: mutation) ?? .alreadyCleared
    }

    private func load() -> StorageState {
        guard let data = defaults.data(forKey: key) else {
            return .active(ActiveStorage(entries: [], clearedScopes: []))
        }
        guard let archive = try? JSONDecoder().decode(
            CommunityFeedRateLimitRecoveryArchive.self,
            from: data
        ), archive.version == CommunityFeedRateLimitRecovery.currentVersion else {
            quarantine()
            return .quarantined
        }
        if archive.quarantined, archive.entries == nil { return .quarantined }
        let clearedScopes = archive.clearedScopes ?? []
        guard !archive.quarantined,
              let entries = archive.entries,
              Set(clearedScopes).count == clearedScopes.count,
              clearedScopes.allSatisfy(isValid),
              entries.allSatisfy(isValid),
              !entries.contains(where: { clearedScopes.contains($0.scope) }),
              Set(entries.map { Identity(scope: $0.scope, source: $0.source) }).count
                == entries.count else {
            quarantine()
            return .quarantined
        }
        return .active(ActiveStorage(entries: entries, clearedScopes: Set(clearedScopes)))
    }

    private func isValid(_ entry: CommunityFeedRateLimitRecoveryArchiveEntry) -> Bool {
        guard entry.revision > 0,
              entry.revision < .max,
              isValid(scope: entry.scope, source: entry.source) else { return false }
        guard let recovery = entry.recovery else { return true }
        return recovery.scope == entry.scope
            && recovery.source == entry.source
            && isValid(recovery)
    }

    private func isValid(_ recovery: CommunityFeedRateLimitRecovery) -> Bool {
        recovery.version == CommunityFeedRateLimitRecovery.currentVersion
            && isValid(scope: recovery.scope, source: recovery.source)
            && recovery.retryDeadline.timeIntervalSinceReferenceDate.isFinite
    }

    private func isValid(_ scope: CommunityPaginationRecoveryScope) -> Bool {
        !scope.account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !scope.run.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func isValid(
        scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) -> Bool {
        isValid(scope)
            && (source.categoryID.map { $0 > 0 } ?? true)
    }

    private func persist(_ storage: ActiveStorage) -> Bool {
        let archive = CommunityFeedRateLimitRecoveryArchive(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            entries: storage.entries,
            clearedScopes: Array(storage.clearedScopes),
            quarantined: false
        )
        guard let data = try? JSONEncoder().encode(archive) else { return false }
        defaults.set(data, forKey: key)
        return true
    }

    private func readbackMatches(
        _ expected: CommunityFeedRateLimitRecoveryArchiveEntry
    ) -> Bool {
        guard case .active(let storage) = load() else { return false }
        return storage.entries.contains {
            $0.scope == expected.scope
                && $0.source == expected.source
                && $0.revision == expected.revision
                && $0.recovery == expected.recovery
        }
    }

    private func quarantine() {
        let archive = CommunityFeedRateLimitRecoveryArchive(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            entries: nil,
            clearedScopes: nil,
            quarantined: true
        )
        if let data = try? JSONEncoder().encode(archive) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

struct CommunityTopicPaginationRecovery: Codable, Equatable, Sendable {
    let version: Int
    let scope: CommunityPaginationRecoveryScope
    let source: CommunityFeedRecoverySource
    let orderedTopicIDs: [Int]
    let continuation: CommunityPageContinuation
    let retryDeadline: Date

    static let currentVersion = 1
}

enum CommunityTopicPaginationRecoveryReadResult: Equatable, Sendable {
    case empty
    case recovery(CommunityTopicPaginationRecovery)
    case quarantined
}

protocol CommunityTopicPaginationRecoveryStoreProtocol: Sendable {
    func recovery(
        for scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) async -> CommunityTopicPaginationRecoveryReadResult
    func replace(_ recovery: CommunityTopicPaginationRecovery) async
    func clear(
        scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) async
    func clear(scope: CommunityPaginationRecoveryScope) async
}

actor InMemoryCommunityTopicPaginationRecoveryStore:
    CommunityTopicPaginationRecoveryStoreProtocol {
    private struct Key: Hashable {
        let scope: CommunityPaginationRecoveryScope
        let source: CommunityFeedRecoverySource
    }

    private var records: [Key: CommunityTopicPaginationRecovery] = [:]

    func recovery(
        for scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) -> CommunityTopicPaginationRecoveryReadResult {
        records[Key(scope: scope, source: source)]
            .map(CommunityTopicPaginationRecoveryReadResult.recovery) ?? .empty
    }

    func replace(_ recovery: CommunityTopicPaginationRecovery) {
        records[Key(scope: recovery.scope, source: recovery.source)] = recovery
    }

    func clear(
        scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) {
        records[Key(scope: scope, source: source)] = nil
    }

    func clear(scope: CommunityPaginationRecoveryScope) {
        records = records.filter { $0.key.scope != scope }
    }
}

private struct CommunityTopicPaginationRecoveryArchive: Codable, Sendable {
    let version: Int
    let records: [CommunityTopicPaginationRecovery]?
    let quarantined: Bool
}

/// Feature-local metadata persistence. Root composition must provide a stable,
/// account/run-scoped key and call `clear(scope:)` during account transition.
actor UserDefaultsCommunityTopicPaginationRecoveryStore:
    CommunityTopicPaginationRecoveryStoreProtocol {
    private enum StorageState {
        case active([CommunityTopicPaginationRecovery])
        case quarantined
    }

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func recovery(
        for scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) -> CommunityTopicPaginationRecoveryReadResult {
        switch load() {
        case .quarantined:
            return .quarantined
        case .active(let records):
            return records.first { $0.scope == scope && $0.source == source }
                .map(CommunityTopicPaginationRecoveryReadResult.recovery) ?? .empty
        }
    }

    func replace(_ recovery: CommunityTopicPaginationRecovery) {
        guard isValid(recovery), case .active(var records) = load() else { return }
        records.removeAll { $0.scope == recovery.scope && $0.source == recovery.source }
        records.append(recovery)
        persist(records: records)
    }

    func clear(
        scope: CommunityPaginationRecoveryScope,
        source: CommunityFeedRecoverySource
    ) {
        guard case .active(var records) = load() else { return }
        records.removeAll { $0.scope == scope && $0.source == source }
        persist(records: records)
    }

    func clear(scope: CommunityPaginationRecoveryScope) {
        switch load() {
        case .quarantined:
            defaults.removeObject(forKey: key)
        case .active(var records):
            records.removeAll { $0.scope == scope }
            persist(records: records)
        }
    }

    private func load() -> StorageState {
        guard let data = defaults.data(forKey: key) else { return .active([]) }
        guard let archive = try? JSONDecoder().decode(
            CommunityTopicPaginationRecoveryArchive.self,
            from: data
        ), archive.version == CommunityTopicPaginationRecovery.currentVersion else {
            quarantine()
            return .quarantined
        }
        if archive.quarantined, archive.records == nil { return .quarantined }
        guard !archive.quarantined,
              let records = archive.records,
              records.allSatisfy(isValid),
              Set(records.map { RecoveryIdentity(scope: $0.scope, source: $0.source) }).count
                == records.count else {
            quarantine()
            return .quarantined
        }
        return .active(records)
    }

    private struct RecoveryIdentity: Hashable {
        let scope: CommunityPaginationRecoveryScope
        let source: CommunityFeedRecoverySource
    }

    private func isValid(_ recovery: CommunityTopicPaginationRecovery) -> Bool {
        recovery.version == CommunityTopicPaginationRecovery.currentVersion
            && !recovery.scope.account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !recovery.scope.run.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && recovery.source.categoryID.map { $0 > 0 } ?? true
            && !recovery.orderedTopicIDs.isEmpty
            && recovery.orderedTopicIDs.allSatisfy { $0 > 0 }
            && Set(recovery.orderedTopicIDs).count == recovery.orderedTopicIDs.count
            && !recovery.continuation.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && recovery.retryDeadline.timeIntervalSinceReferenceDate.isFinite
    }

    private func persist(records: [CommunityTopicPaginationRecovery]) {
        let archive = CommunityTopicPaginationRecoveryArchive(
            version: CommunityTopicPaginationRecovery.currentVersion,
            records: records,
            quarantined: false
        )
        guard let data = try? JSONEncoder().encode(archive) else { return }
        defaults.set(data, forKey: key)
    }

    private func quarantine() {
        let archive = CommunityTopicPaginationRecoveryArchive(
            version: CommunityTopicPaginationRecovery.currentVersion,
            records: nil,
            quarantined: true
        )
        if let data = try? JSONEncoder().encode(archive) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

struct CommunityReplyDraft: Codable, Equatable, Sendable {
    let topicID: Int
    let replyToPostNumber: Int
    let raw: String
}

enum CommunityReplyDraftStoreReadResult: Equatable, Sendable {
    case empty
    case draft(CommunityReplyDraft)
    case quarantined
}

enum CommunityReplyDraftStoreWriteResult: Equatable, Sendable {
    case stored
    case quarantined
}

protocol CommunityReplyDraftStoreProtocol: Sendable {
    func draftState(for topicID: Int) async -> CommunityReplyDraftStoreReadResult
    func saveDraft(_ draft: CommunityReplyDraft) async -> CommunityReplyDraftStoreWriteResult
    func clearDraft(for topicID: Int) async -> CommunityReplyDraftStoreWriteResult
    func resetQuarantinedDrafts() async -> Bool
}

extension CommunityReplyDraftStoreProtocol {
    func draft(for topicID: Int) async -> CommunityReplyDraft? {
        guard case .draft(let draft) = await draftState(for: topicID) else { return nil }
        return draft
    }
}

actor InMemoryCommunityReplyDraftStore: CommunityReplyDraftStoreProtocol {
    private var drafts: [Int: CommunityReplyDraft] = [:]

    func draftState(for topicID: Int) -> CommunityReplyDraftStoreReadResult {
        drafts[topicID].map(CommunityReplyDraftStoreReadResult.draft) ?? .empty
    }

    func saveDraft(_ draft: CommunityReplyDraft) -> CommunityReplyDraftStoreWriteResult {
        drafts[draft.topicID] = draft
        return .stored
    }

    func clearDraft(for topicID: Int) -> CommunityReplyDraftStoreWriteResult {
        drafts[topicID] = nil
        return .stored
    }

    func resetQuarantinedDrafts() -> Bool {
        false
    }
}

struct CommunityReplyDraftArchive: Codable, Equatable, Sendable {
    let version: Int
    let drafts: [String: CommunityReplyDraft]?
    let quarantinedPayload: Data?

    static func active(_ drafts: [String: CommunityReplyDraft]) -> Self {
        Self(version: 1, drafts: drafts, quarantinedPayload: nil)
    }

    static func quarantined(_ payload: Data) -> Self {
        Self(version: 1, drafts: nil, quarantinedPayload: payload)
    }
}

/// Feature-local, Codable persistence. Root factories provide an isolated,
/// account-scoped UserDefaults suite and a key that is cleared on logout.
actor UserDefaultsCommunityReplyDraftStore: CommunityReplyDraftStoreProtocol {
    private enum StorageState {
        case active([String: CommunityReplyDraft])
        case quarantined
    }

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func draftState(for topicID: Int) -> CommunityReplyDraftStoreReadResult {
        switch load() {
        case .active(let drafts):
            return drafts[String(topicID)].map(CommunityReplyDraftStoreReadResult.draft) ?? .empty
        case .quarantined:
            return .quarantined
        }
    }

    func saveDraft(_ draft: CommunityReplyDraft) -> CommunityReplyDraftStoreWriteResult {
        guard case .active(var drafts) = load() else { return .quarantined }
        drafts[String(draft.topicID)] = draft
        persistActive(drafts)
        return .stored
    }

    func clearDraft(for topicID: Int) -> CommunityReplyDraftStoreWriteResult {
        guard case .active(var drafts) = load() else { return .quarantined }
        drafts[String(topicID)] = nil
        persistActive(drafts)
        return .stored
    }

    func resetQuarantinedDrafts() -> Bool {
        guard case .quarantined = load() else { return false }
        persistActive([:])
        guard case .active(let drafts) = load() else { return false }
        return drafts.isEmpty
    }

    private func load() -> StorageState {
        guard let data = defaults.data(forKey: key) else { return .active([:]) }
        if let archive = try? JSONDecoder().decode(CommunityReplyDraftArchive.self, from: data),
           archive.version == 1 {
            if let drafts = archive.drafts,
               archive.quarantinedPayload == nil,
               hasValidDraftIdentities(drafts) {
                return .active(drafts)
            }
            if archive.drafts == nil, archive.quarantinedPayload != nil {
                return .quarantined
            }
        }
        if let legacyDrafts = try? JSONDecoder().decode(
            [String: CommunityReplyDraft].self,
            from: data
        ), hasValidDraftIdentities(legacyDrafts) {
            return .active(legacyDrafts)
        }
        persistArchive(.quarantined(data))
        return .quarantined
    }

    private func persistActive(_ drafts: [String: CommunityReplyDraft]) {
        persistArchive(.active(drafts))
    }

    private func persistArchive(_ archive: CommunityReplyDraftArchive) {
        guard let data = try? JSONEncoder().encode(archive) else { return }
        defaults.set(data, forKey: key)
    }

    private func hasValidDraftIdentities(
        _ drafts: [String: CommunityReplyDraft]
    ) -> Bool {
        drafts.allSatisfy { key, draft in key == String(draft.topicID) }
    }
}


struct CommunityPendingMutationRecord: Codable, Equatable, Identifiable, Sendable {
    enum Recovery: Codable, Equatable, Sendable {
        /// The request may have reached the server. Only reconciliation can resolve it.
        case ambiguous
        /// The transport proved that the request was never sent.
        case requestNotSent
        /// The server rejected dispatch until this absolute deadline.
        case rateLimited(retryAt: Date)
        /// Reconciliation or an explicit server response proved no mutation was accepted.
        case notAccepted(message: String)
    }

    let attempt: CommunityMutationAttempt
    let recovery: Recovery

    var id: String { attempt.id }
}

enum CommunityPendingMutationStoreReadResult: Equatable, Sendable {
    case records([CommunityPendingMutationRecord])
    case quarantined
}

enum CommunityPendingMutationStoreWriteResult: Equatable, Sendable {
    case stored
    case quarantined
}

protocol CommunityPendingMutationStoreProtocol: Sendable {
    func pendingMutationState() async -> CommunityPendingMutationStoreReadResult
    func savePendingMutationRecord(
        _ record: CommunityPendingMutationRecord
    ) async -> CommunityPendingMutationStoreWriteResult
    func clearPendingAttempt(id: String) async -> CommunityPendingMutationStoreWriteResult
    func resetQuarantinedPendingMutations() async -> Bool
}

extension CommunityPendingMutationStoreProtocol {
    func pendingMutationRecords() async -> [CommunityPendingMutationRecord] {
        guard case .records(let records) = await pendingMutationState() else { return [] }
        return records
    }

    func pendingAttempts() async -> [CommunityMutationAttempt] {
        (await pendingMutationRecords()).map(\.attempt)
    }

    func savePendingAttempt(
        _ attempt: CommunityMutationAttempt
    ) async -> CommunityPendingMutationStoreWriteResult {
        await savePendingMutationRecord(
            CommunityPendingMutationRecord(attempt: attempt, recovery: .ambiguous)
        )
    }
}

actor InMemoryCommunityPendingMutationStore: CommunityPendingMutationStoreProtocol {
    private var records: [String: CommunityPendingMutationRecord] = [:]

    func pendingMutationState() -> CommunityPendingMutationStoreReadResult {
        .records(records.values.sorted { $0.attempt.createdAt < $1.attempt.createdAt })
    }

    func savePendingMutationRecord(
        _ record: CommunityPendingMutationRecord
    ) -> CommunityPendingMutationStoreWriteResult {
        records[record.id] = record
        return .stored
    }

    func clearPendingAttempt(id: String) -> CommunityPendingMutationStoreWriteResult {
        records[id] = nil
        return .stored
    }

    func resetQuarantinedPendingMutations() -> Bool {
        false
    }
}

struct CommunityPendingMutationArchive: Codable, Equatable, Sendable {
    let version: Int
    let records: [String: CommunityPendingMutationRecord]?
    let quarantinedPayload: Data?

    static func active(_ records: [String: CommunityPendingMutationRecord]) -> Self {
        Self(version: 1, records: records, quarantinedPayload: nil)
    }

    static func quarantined(_ payload: Data) -> Self {
        Self(version: 1, records: nil, quarantinedPayload: payload)
    }
}

/// Feature-local pending-mutation persistence using one atomic Codable value.
actor UserDefaultsCommunityPendingMutationStore: CommunityPendingMutationStoreProtocol {
    private enum StorageState {
        case active([String: CommunityPendingMutationRecord])
        case quarantined
    }

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func pendingMutationState() -> CommunityPendingMutationStoreReadResult {
        switch load() {
        case .active(let records):
            return .records(records.values.sorted { $0.attempt.createdAt < $1.attempt.createdAt })
        case .quarantined:
            return .quarantined
        }
    }

    func savePendingMutationRecord(
        _ record: CommunityPendingMutationRecord
    ) -> CommunityPendingMutationStoreWriteResult {
        guard case .active(var records) = load() else { return .quarantined }
        records[record.id] = record
        persistActive(records)
        return .stored
    }

    func clearPendingAttempt(id: String) -> CommunityPendingMutationStoreWriteResult {
        guard case .active(var records) = load() else { return .quarantined }
        records[id] = nil
        persistActive(records)
        return .stored
    }

    func resetQuarantinedPendingMutations() -> Bool {
        guard case .quarantined = load() else { return false }
        persistActive([:])
        guard case .active(let records) = load() else { return false }
        return records.isEmpty
    }

    private func load() -> StorageState {
        guard let data = defaults.data(forKey: key) else { return .active([:]) }
        if let archive = try? JSONDecoder().decode(
            CommunityPendingMutationArchive.self,
            from: data
        ), archive.version == 1 {
            if let records = archive.records,
               archive.quarantinedPayload == nil,
               hasValidRecordIdentities(records) {
                return .active(records)
            }
            if archive.records == nil, archive.quarantinedPayload != nil {
                return .quarantined
            }
        }
        if let records = try? JSONDecoder().decode(
            [String: CommunityPendingMutationRecord].self,
            from: data
        ), hasValidRecordIdentities(records) {
            return .active(records)
        }
        // Attempt-only records predate authoritative recovery evidence. They
        // remain ambiguous because no safe-retry conclusion survived relaunch.
        if let attempts = try? JSONDecoder().decode(
            [String: CommunityMutationAttempt].self,
            from: data
        ), attempts.allSatisfy({ key, attempt in key == attempt.id }) {
            return .active(attempts.mapValues {
                CommunityPendingMutationRecord(attempt: $0, recovery: .ambiguous)
            })
        }
        persistArchive(.quarantined(data))
        return .quarantined
    }

    private func persistActive(_ records: [String: CommunityPendingMutationRecord]) {
        persistArchive(.active(records))
    }

    private func persistArchive(_ archive: CommunityPendingMutationArchive) {
        guard let data = try? JSONEncoder().encode(archive) else { return }
        defaults.set(data, forKey: key)
    }

    private func hasValidRecordIdentities(
        _ records: [String: CommunityPendingMutationRecord]
    ) -> Bool {
        records.allSatisfy { key, record in key == record.id }
    }
}

enum CommunityMutationReconciliation: Equatable, Sendable {
    case accepted(bookmarkID: Int? = nil)
    case notAccepted
    case unknown
}

protocol CommunityMutationReconcilerProtocol: Sendable {
    func reconcile(_ attempt: CommunityMutationAttempt) async throws -> CommunityMutationReconciliation
}

struct UnavailableCommunityMutationReconciler: CommunityMutationReconcilerProtocol {
    func reconcile(_ attempt: CommunityMutationAttempt) async throws -> CommunityMutationReconciliation {
        .unknown
    }
}

protocol CommunityMutationWriterProtocol: Sendable {
    /// Executes one frozen payload. A non-nil return is valid only for bookmark creation.
    func perform(_ attempt: CommunityMutationAttempt) async throws -> CommunityBookmark?

    /// Executes one frozen payload after authoritatively crossing the local
    /// writer/transport dispatch boundary.
    func perform(
        _ attempt: CommunityMutationAttempt,
        dispatchHandoff: CommunityMutationDispatchHandoff
    ) async throws -> CommunityBookmark?
}

extension CommunityMutationWriterProtocol {
    func perform(
        _ attempt: CommunityMutationAttempt,
        dispatchHandoff: CommunityMutationDispatchHandoff
    ) async throws -> CommunityBookmark? {
        guard dispatchHandoff.beginDispatch() else { throw CancellationError() }
        return try await perform(attempt)
    }
}

/// A synchronous one-way handoff that distinguishes cancellation before writer
/// dispatch from cancellation after a mutation may have reached its transport.
final class CommunityMutationDispatchHandoff: @unchecked Sendable {
    private let lock = NSLock()
    private var didBegin = false

    func beginDispatch() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if didBegin { return true }
        guard !Task.isCancelled else { return false }
        didBegin = true
        return true
    }

    var didBeginDispatch: Bool {
        lock.lock()
        defer { lock.unlock() }
        return didBegin
    }
}

struct RepositoryCommunityMutationWriter: CommunityMutationWriterProtocol {
    private let repository: CommunityMutationRepositoryProtocol

    init(repository: CommunityMutationRepositoryProtocol) {
        self.repository = repository
    }

    func perform(_ attempt: CommunityMutationAttempt) async throws -> CommunityBookmark? {
        switch attempt.payload {
        case .reply(let topicID, let postNumber, let raw):
            try await repository.createReply(
                topicId: topicID,
                replyToPostNumber: postNumber,
                raw: raw,
                localMutationID: attempt.id
            )
            return nil
        case .like(let postID):
            try await repository.likePost(postId: postID, localMutationID: attempt.id)
            return nil
        case .unlike(let postID):
            try await repository.unlikePost(postId: postID, localMutationID: attempt.id)
            return nil
        case .bookmark(let postID):
            return try await repository.createBookmark(postId: postID, localMutationID: attempt.id)
        case .unbookmark(_, let bookmarkID):
            try await repository.deleteBookmark(bookmarkId: bookmarkID, localMutationID: attempt.id)
            return nil
        }
    }
}

enum CommunityFixtureMutationOutcome: Equatable, Sendable {
    case accepted(bookmarkID: Int? = nil)
    case failed(DiscourseError, acceptedDespiteFailure: Bool = false, bookmarkID: Int? = nil)
}

/// A fixture-only writer with no transport, authentication, Keychain, or repository
/// dependency. Stable IDs deduplicate accepted attempts and make reconciliation exact.
actor CommunityFixtureMutationRecorder: CommunityMutationWriterProtocol, CommunityMutationReconcilerProtocol {
    struct Record: Codable, Equatable, Sendable {
        let attempt: CommunityMutationAttempt
        let accepted: Bool
        let bookmarkID: Int?
    }

    private struct PersistedState: Codable {
        let acceptedRecords: [Record]
        let scriptedOutcomeConsumed: Bool
    }

    private var scriptedOutcomes: [CommunityFixtureMutationOutcome]
    private var records: [Record] = []
    private var acceptedByID: [String: Record] = [:]
    private var scriptedOutcomeConsumed: Bool
    private let persistenceDefaults: UserDefaults?
    private let persistenceKey: String?
    private let ledgerIsCorrupt: Bool

    init(
        scriptedOutcomes: [CommunityFixtureMutationOutcome] = [],
        persistenceDefaults: UserDefaults? = nil,
        persistenceKey: String? = nil
    ) {
        let persistedData = persistenceDefaults
            .flatMap { defaults in persistenceKey.flatMap { defaults.data(forKey: $0) } }
        let persistedState: PersistedState?
        if let persistedData {
            persistedState = try? JSONDecoder().decode(PersistedState.self, from: persistedData)
        } else {
            persistedState = nil
        }
        let ledgerIsCorrupt = persistedData != nil && persistedState == nil
        self.scriptedOutcomes = persistedState?.scriptedOutcomeConsumed == true
            ? []
            : scriptedOutcomes
        self.acceptedByID = Dictionary(
            uniqueKeysWithValues: (persistedState?.acceptedRecords ?? []).map {
                ($0.attempt.id, $0)
            }
        )
        self.scriptedOutcomeConsumed = persistedState?.scriptedOutcomeConsumed ?? false
        self.persistenceDefaults = persistenceDefaults
        self.persistenceKey = persistenceKey
        self.ledgerIsCorrupt = ledgerIsCorrupt
    }

    func perform(_ attempt: CommunityMutationAttempt) async throws -> CommunityBookmark? {
        guard !ledgerIsCorrupt else { throw DiscourseError.invalidResponse }
        if let accepted = acceptedByID[attempt.id] {
            guard accepted.attempt == attempt else {
                throw DiscourseError.invalidResponse
            }
            return bookmark(for: accepted)
        }

        let usesScriptedOutcome = !scriptedOutcomes.isEmpty
        let outcome = usesScriptedOutcome ? scriptedOutcomes.removeFirst() : .accepted()
        if usesScriptedOutcome { scriptedOutcomeConsumed = true }
        switch outcome {
        case .accepted(let bookmarkID):
            let resolvedID = resolvedBookmarkID(for: attempt, scriptedID: bookmarkID)
            let record = Record(attempt: attempt, accepted: true, bookmarkID: resolvedID)
            records.append(record)
            acceptedByID[attempt.id] = record
            persistState()
            return bookmark(for: record)
        case .failed(let error, let acceptedDespiteFailure, let bookmarkID):
            let resolvedID = resolvedBookmarkID(for: attempt, scriptedID: bookmarkID)
            let record = Record(
                attempt: attempt,
                accepted: acceptedDespiteFailure,
                bookmarkID: resolvedID
            )
            records.append(record)
            if acceptedDespiteFailure { acceptedByID[attempt.id] = record }
            persistState()
            throw error
        }
    }

    func reconcile(_ attempt: CommunityMutationAttempt) async throws -> CommunityMutationReconciliation {
        guard !ledgerIsCorrupt else { return .unknown }
        guard let record = acceptedByID[attempt.id] else { return .notAccepted }
        guard record.attempt == attempt else { throw DiscourseError.invalidResponse }
        return .accepted(bookmarkID: record.bookmarkID)
    }

    func recordedMutations() -> [Record] { records }

    private func resolvedBookmarkID(
        for attempt: CommunityMutationAttempt,
        scriptedID: Int?
    ) -> Int? {
        guard case .bookmark(let postID) = attempt.payload else { return nil }
        return scriptedID ?? 1_000_000 + postID
    }

    private func bookmark(for record: Record) -> CommunityBookmark? {
        guard case .bookmark(let postID) = record.attempt.payload,
              let bookmarkID = record.bookmarkID else { return nil }
        return CommunityBookmark(id: bookmarkID, postID: postID)
    }

    private func persistState() {
        guard let persistenceDefaults, let persistenceKey else { return }
        let state = PersistedState(
            acceptedRecords: acceptedByID.values.sorted {
                $0.attempt.createdAt < $1.attempt.createdAt
            },
            scriptedOutcomeConsumed: scriptedOutcomeConsumed
        )
        guard let data = try? JSONEncoder().encode(state) else { return }
        persistenceDefaults.set(data, forKey: persistenceKey)
    }
}

enum CommunityMutationAccess: Sendable {
    case disabled
    case signedOut
    case authenticated(any CommunityMutationWriterProtocol)
    case fixture(CommunityFixtureMutationRecorder)

    var writer: (any CommunityMutationWriterProtocol)? {
        switch self {
        case .authenticated(let writer): writer
        case .fixture(let recorder): recorder
        case .disabled, .signedOut: nil
        }
    }

    var reconciler: (any CommunityMutationReconcilerProtocol)? {
        guard case .fixture(let recorder) = self else { return nil }
        return recorder
    }
}

enum CommunityActionCapability: Equatable, Sendable {
    case available
    case signedOut
    case permissionDenied
    case unavailable

    var isAvailable: Bool { self == .available }
}

enum CommunityRecoveryReason: Equatable, Sendable {
    case refreshing
    case offline
    case server(statusCode: Int)
    case rateLimited(retryAfter: Int)
    case malformed
    case signedOut
    case permissionDenied
    case unavailable
}

extension CommunityRecoveryReason {
    var message: String {
        switch self {
        case .refreshing:
            "Refreshing in the background; the saved content remains available."
        case .offline:
            "Refresh failed while offline."
        case .server(let statusCode):
            "Refresh failed because the forum returned server error \(statusCode)."
        case .rateLimited(let retryAfter):
            "Refresh was rate limited; retry after \(retryAfter) seconds."
        case .malformed:
            "Refresh returned content that could not be validated."
        case .signedOut:
            "Refresh requires a valid Community session."
        case .permissionDenied:
            "Refresh was denied for this public destination."
        case .unavailable:
            "The refreshed destination may have moved or is no longer available."
        }
    }
}

enum CommunityRecoveryPresentation {
    static func savedContentMessage(
        fetchedAt: Date,
        reason: CommunityRecoveryReason
    ) -> String {
        "Saved \(fetchedAt.formatted(date: .abbreviated, time: .shortened)). \(reason.message)"
    }
}

struct CommunityAdvancedSearchPersistedState: Codable, Equatable, Sendable {
    let query: String
    let scope: CommunitySearchScope
    let isExpanded: Bool
    let filters: CommunityAdvancedSearchFilters
    let sort: CommunitySearchSort
}

protocol CommunityAdvancedSearchStateStoreProtocol: Sendable {
    func load() async -> CommunityAdvancedSearchPersistedState?
    func save(_ state: CommunityAdvancedSearchPersistedState) async
}

actor InMemoryCommunityAdvancedSearchStateStore: CommunityAdvancedSearchStateStoreProtocol {
    private var state: CommunityAdvancedSearchPersistedState?

    init(state: CommunityAdvancedSearchPersistedState? = nil) {
        self.state = state
    }

    func load() -> CommunityAdvancedSearchPersistedState? { state }

    func save(_ state: CommunityAdvancedSearchPersistedState) {
        self.state = state
    }
}

/// Feature-local persistence. A composition root may supply an account or fixture partition.
actor UserDefaultsCommunityAdvancedSearchStateStore: CommunityAdvancedSearchStateStoreProtocol {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func load() -> CommunityAdvancedSearchPersistedState? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(CommunityAdvancedSearchPersistedState.self, from: data)
    }

    func save(_ state: CommunityAdvancedSearchPersistedState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: key)
    }
}

protocol CommunityAdvancedSearchRequestRecorderProtocol: Sendable {
    func record(_ request: CommunityAdvancedSearchRequest) async throws
}

/// Transport-free fixture ledger. When expected requests are supplied, any other
/// request is rejected before a fixture repository can be reached.
actor CommunityFixtureAdvancedSearchRequestRecorder: CommunityAdvancedSearchRequestRecorderProtocol {
    private let expectedRequests: [CommunityAdvancedSearchRequest]?
    private var requests: [CommunityAdvancedSearchRequest] = []

    init(expectedRequests: [CommunityAdvancedSearchRequest]? = nil) {
        self.expectedRequests = expectedRequests
    }

    func record(_ request: CommunityAdvancedSearchRequest) throws {
        if let expectedRequests {
            let nextIndex = requests.count
            guard expectedRequests.indices.contains(nextIndex),
                  expectedRequests[nextIndex] == request else {
                throw DiscourseError.invalidResponse
            }
        }
        requests.append(request)
    }

    func recordedRequests() -> [CommunityAdvancedSearchRequest] { requests }
}

@MainActor
final class CommunityHubViewModel: ObservableObject {
    private enum ListRetrySource: Hashable {
        case content(CommunitySnapshotSource)
        case categories
    }

    private struct TopicProjectionRequest: Hashable {
        let topicID: Int
        let filter: CommunityTopicPostFilter
    }

    private struct SearchRequest: Equatable {
        let request: CommunityAdvancedSearchRequest
    }

    private struct SearchSnapshot: Equatable {
        let request: CommunityAdvancedSearchRequest
        let results: CommunitySearchResults
        let page: Int
        let hasMoreResults: Bool

        init(
            request: CommunityAdvancedSearchRequest,
            results: CommunitySearchResults,
            page: Int = 1,
            hasMoreResults: Bool = false
        ) {
            self.request = request
            self.results = results
            self.page = page
            self.hasMoreResults = hasMoreResults
        }
    }

    private struct SearchFailureSnapshot: Equatable {
        let request: CommunityAdvancedSearchRequest
        let source: CommunitySnapshotSource
        let state: State
    }

    private enum TopicPaginationRecoveryRestoration: Equatable {
        case none
        case restored
        case quarantined
    }

    enum Section: String, CaseIterable, Equatable, Identifiable {
        case latest = "Latest"
        case top = "Top"
        case categories = "Categories"
        case search = "Search"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .latest: "clock.fill"
            case .top: "chart.line.uptrend.xyaxis"
            case .categories: "square.grid.2x2.fill"
            case .search: "magnifyingglass"
            }
        }
    }

    enum PaginationState: Equatable {
        case idle
        case loading
        case exhausted
        case signedOut
        case offline
        case serverError(statusCode: Int)
        case rateLimited(retryAfter: Int)
        case permissionDenied
        case unavailable
        case malformed
        case failed(String)
    }

    enum PostNavigationOutcome: Equatable {
        case loading(postNumber: Int)
        case ready(anchor: String)
        case unavailable(postNumber: Int)
        case retryable(postNumber: Int, paginationState: PaginationState)
    }

    enum PromotedCategoryOpenResult: Equatable {
        case selected(kind: CommunityPromotedCategory, categoryID: Int)
        case unavailable(kind: CommunityPromotedCategory)
        case categoryLoadFailed(kind: CommunityPromotedCategory, state: State)
        case nativePreviewUnavailable(kind: CommunityPromotedCategory)
        case superseded(kind: CommunityPromotedCategory)
        case cancelled(kind: CommunityPromotedCategory)
    }

    enum State: Equatable {
        case handoffOnly
        case idle
        case loading
        case loaded(categoryCount: Int, topicCount: Int)
        case stale(
            categoryCount: Int,
            topicCount: Int,
            fetchedAt: Date,
            reason: CommunityRecoveryReason
        )
        case empty
        case searchEmpty(query: String)
        case signedOut
        case offline
        case serverError(statusCode: Int)
        case rateLimited(retryAfter: Int)
        case permissionDenied
        case malformed
        case unavailable
        case failed(String)
    }

    enum TopicDetailState: Equatable {
        case idle
        case loading
        case loaded(CommunityTopicDetail)
        case stale(
            detail: CommunityTopicDetail,
            fetchedAt: Date,
            reason: CommunityRecoveryReason
        )
        case signedOut
        case offline
        case serverError(statusCode: Int)
        case rateLimited(retryAfter: Int)
        case permissionDenied
        case malformed
        case unavailable
        case failed(String)
    }

    enum MutationAction: Equatable, Sendable {
        case reply(topicID: Int, postNumber: Int)
        case like(postID: Int)
        case unlike(postID: Int)
        case bookmark(postID: Int)
        case unbookmark(postID: Int)

        var progressLabel: String {
            switch self {
            case .reply: "Posting reply…"
            case .like: "Liking…"
            case .unlike: "Removing like…"
            case .bookmark: "Saving bookmark…"
            case .unbookmark: "Removing bookmark…"
            }
        }
    }

    enum MutationState: Equatable, Sendable {
        case idle
        case pending(CommunityMutationAttempt)
        case succeeded(CommunityMutationAttempt, message: String)
        case signedOut(MutationAction)
        case permissionDenied(MutationAction)
        case offline(CommunityMutationAttempt)
        case serverError(CommunityMutationAttempt, statusCode: Int)
        case rateLimited(CommunityMutationAttempt, retryAt: Date)
        case retryable(CommunityMutationAttempt, message: String)
        case ambiguous(CommunityMutationAttempt)
        case failed(MutationAction, message: String)

        var isPending: Bool {
            if case .pending = self { return true }
            return false
        }

        var clearsFrozenAttempt: Bool {
            switch self {
            case .offline, .serverError, .rateLimited, .retryable, .ambiguous, .pending:
                false
            case .idle, .succeeded, .signedOut, .permissionDenied, .failed:
                true
            }
        }
    }

    struct PostActionState: Equatable, Sendable {
        var likeCapability: CommunityActionCapability
        var bookmarkCapability: CommunityActionCapability
        var isLiked: Bool
        var likeCount: Int?
        var isBookmarked: Bool
        var bookmarkID: Int?
        var likeMutationState: MutationState = .idle
        var bookmarkMutationState: MutationState = .idle

        var hasPendingMutation: Bool {
            likeMutationState.isPending || bookmarkMutationState.isPending
        }
    }

    struct ReplyDraftConflict: Equatable, Sendable {
        let saved: CommunityReplyDraft
        let requestedPostNumber: Int
    }

    enum ReplyDraftRecoveryState: Equatable, Sendable {
        case available
        case quarantined
    }

    enum PendingMutationPersistenceRecoveryState: Equatable, Sendable {
        case available
        case quarantined
    }

    @Published private(set) var state: State
    @Published private(set) var categoryState: State
    @Published private(set) var topicDetailState: TopicDetailState = .idle
    @Published private(set) var topicPaginationState: PaginationState = .idle
    @Published private(set) var paginationRetryDeadline: Date?
    @Published private(set) var postPaginationState: PaginationState = .idle
    @Published private(set) var postPaginationRetryDeadline: Date?
    @Published private(set) var topicRetryDeadline: Date?
    @Published private(set) var selectedSection: Section = .latest
    @Published private(set) var selectedTopPeriod: CommunityTopPeriod = .yearly
    @Published private(set) var selectedCategory: CommunityCategory?
    @Published private(set) var unavailablePromotedCategory: CommunityPromotedCategory?
    @Published private(set) var categories: [CommunityCategory] = []
    @Published private(set) var topics: [CommunityTopic] = []
    @Published private(set) var searchResults: CommunitySearchResults = .topicsAndPosts([])
    @Published private(set) var searchHasMoreResults = false
    @Published private(set) var searchPaginationState: PaginationState = .exhausted
    @Published private(set) var selectedSearchScope: CommunitySearchScope = .topicsAndPosts
    @Published private(set) var submittedSearchQuery = ""
    @Published private(set) var isAdvancedSearchExpanded = false
    @Published private(set) var advancedSearchFilters = CommunityAdvancedSearchFilters()
    @Published private(set) var advancedSearchSort: CommunitySearchSort = .relevance
    @Published private(set) var advancedSearchValidationMessage: String?
    @Published private(set) var isReplyComposerPresented = false
    @Published private(set) var replyMutationState: MutationState = .idle
    @Published private(set) var postActionStates: [Int: PostActionState] = [:]
    @Published private(set) var replyDraft = ""
    @Published private(set) var replyDestinationPostNumber: Int?
    @Published private(set) var replyDraftConflict: ReplyDraftConflict?
    @Published private(set) var replyDraftRecoveryState: ReplyDraftRecoveryState = .available
    @Published private(set) var isReplyDraftRecoveryPresented = false
    @Published private(set) var pendingMutationPersistenceRecoveryState:
        PendingMutationPersistenceRecoveryState = .available
    @Published private(set) var isPendingMutationRecoveryPresented = false
    @Published var searchQuery = ""
    @Published var googleFallbackQuery = ""

    private let repository: CommunityRepositoryProtocol
    let linkActions: CommunityLinkActionAdapter
    private let navigationPersistence: CommunityNavigationPersistence
    @Published var navigationPath: [CommunityNavigationDestination] = [] {
        didSet {
            if oldValue != navigationPath {
                // Revoke the old destination before SwiftUI schedules the next
                // task; a late response must not publish between push and load.
                _ = beginTopicRequest()
            }
            navigationPersistence.updatePath(navigationPath)
            navigationPersistenceIssue = navigationPersistence.issue
        }
    }
    @Published private(set) var navigationPersistenceIssue: CommunityNavigationPersistenceIssue?
    private let clock: CommunityClockProtocol
    private let loadsNativePreview: Bool
    private let snapshotStore: CommunitySnapshotStoreProtocol?
    private let snapshotPartition: CommunitySnapshotPartition?
    private let topicPaginationRecoveryStore:
        CommunityTopicPaginationRecoveryStoreProtocol?
    private let topicPaginationRecoveryScope: CommunityPaginationRecoveryScope?
    private let feedRateLimitRecoveryStore: CommunityFeedRateLimitRecoveryStoreProtocol?
    private let snapshotMaximumAge: TimeInterval
    private let topicPageSize: Int
    private let postPageSize: Int
    private let mutationAccess: CommunityMutationAccess
    private let replyDraftStore: CommunityReplyDraftStoreProtocol?
    private let pendingMutationStore: CommunityPendingMutationStoreProtocol?
    private let mutationReconciler: CommunityMutationReconcilerProtocol
    private let advancedSearchStateStore: CommunityAdvancedSearchStateStoreProtocol?
    private let advancedSearchRequestRecorder: CommunityAdvancedSearchRequestRecorderProtocol?
    private let mutationIDProvider: @MainActor () -> String
    let topicCreation: CommunityTopicCreationViewModel
    let editing: CommunityEditingViewModel
    private let editingReadbackAdmission: CommunityEditingReadbackAdmission?
    private var visibleTopicCount: Int
    private var visiblePostCount: Int
    private var topicContinuation: CommunityPageContinuation?
    private var topicPageTask: Task<CommunityTopicPage, Error>?
    private var topicPageSource: CommunitySnapshotSource?
    private var searchTask: Task<CommunitySearchPage, Error>?
    private var searchSource: CommunitySnapshotSource?
    private var searchPaginationTask: Task<CommunitySearchPage, Error>?
    private var searchRequestGenerationInFlight: Int?
    private var activeSearchRequest: CommunityAdvancedSearchRequest?
    private var searchPageNumber = 1
    private var searchPaginationRetryDeadline: Date?
    private var topicDetailTask: Task<CommunityTopicDetail, Error>?
    private var categoryTask: Task<[CommunityCategory], Error>?
    private var categoryMetadataWaiters: [CheckedContinuation<Void, Never>] = []
    private var topicDetailSource: CommunitySnapshotSource?
    private var topicDetailFilter: CommunityTopicPostFilter?
    private var topicRetryDeadlines: [TopicProjectionRequest: Date] = [:]
    private var displayedListSource: CommunitySnapshotSource?
    private var displayedTopicSource: CommunitySnapshotSource?
    private var displayedTopicFilter: CommunityTopicPostFilter?
    private var displayedListSnapshotFetchedAt: Date?
    private var displayedTopicSnapshotFetchedAt: Date?
    private var categorySnapshotFetchedAt: Date?
    private var stableCategoryState: State
    private var feedSnapshotLookupSource: CommunitySnapshotSource?
    private var searchSnapshotLookupSource: CommunitySnapshotSource?
    private var topicSnapshotLookupSource: CommunitySnapshotSource?
    private var listRetryDeadlines: [ListRetrySource: Date] = [:]
    private var topicPaginationRetryDeadlines: [CommunitySnapshotSource: Date] = [:]
    private var quarantinedTopicPaginationSources: Set<CommunitySnapshotSource> = []
    private var paginationTask: Task<CommunityTopicPage, Error>?
    private var automaticPaginationTask: Task<Void, Never>?
    private var automaticPaginationGeneration = 0
    private var postPaginationTask: Task<[CommunityPost], Error>?
    private var listRequestGeneration = 0
    private var categoryRequestGeneration = 0
    private var promotedCategoryOpenGeneration = 0
    private var topicRequestGeneration = 0
    private var feedPaginationRevision = 0
    private var postPaginationRevision = 0
    private var searchSnapshots: [CommunityAdvancedSearchRequest: SearchSnapshot] = [:]
    private var failedSearchRequest: SearchRequest?
    private var retainedSearchFailure: SearchFailureSnapshot?
    private var advancedSearchPersistenceTask: Task<Void, Never>?
    private var replyDraftTopicID: Int?
    private var replyDraftPersistenceTask: Task<Void, Never>?
    private var restoredPostRecords: [Int: [PostMutationFamily: CommunityPendingMutationRecord]] = [:]
    private var activePostMutationReservations: Set<PostMutationReservation> = []

    private enum PostMutationFamily: Hashable {
        case like
        case bookmark
    }

    private struct PostMutationReservation: Hashable {
        let postID: Int
        let family: PostMutationFamily
    }

    var visibleTopics: [CommunityTopic] {
        Array(topicSource.prefix(visibleTopicCount))
    }

    var topicPostSearchResults: [CommunityTopicPostSearchResult] {
        guard case .topicsAndPosts(let results) = searchResults else { return [] }
        return results
    }

    var categorySearchResults: [CommunityCategorySearchResult] {
        guard case .categories(let results) = searchResults else { return [] }
        return results
    }

    var rootCategories: [CommunityCategory] {
        let availableIDs = Set(categories.map(\.id))
        return categories.filter { category in
            guard let parentCategoryID = category.parentCategoryID else { return true }
            return availableIDs.contains(parentCategoryID) == false
        }
    }

    var displaysCategories: Bool {
        guard !categories.isEmpty else { return false }
        switch categoryState {
        case .loaded, .stale:
            return true
        default:
            return false
        }
    }

    func subcategories(for category: CommunityCategory) -> [CommunityCategory] {
        categories.filter { $0.parentCategoryID == category.id }
    }

    func catalogTopics(for category: CommunityCategory) -> [CommunityTopic] {
        Array((category.catalogTopics ?? []).prefix(3))
    }

    var selectedCategoryParent: CommunityCategory? {
        guard let parentCategoryID = selectedCategory?.parentCategoryID else { return nil }
        return categories.first { $0.id == parentCategoryID }
    }

    var selectedCategoryTrail: [CommunityCategory] {
        guard let selectedCategory else { return [] }
        return [selectedCategoryParent, selectedCategory].compactMap { $0 }
    }

    var topPeriodReferenceDate: Date {
        clock.now
    }

    var userSearchResults: [CommunityUserSearchResult] {
        guard case .users(let results) = searchResults else { return [] }
        return results
    }

    var searchResultCount: Int { searchResults.count }

    var activeAdvancedSearchFilterCount: Int { advancedSearchFilters.activeFilterCount }

    var canClearAdvancedSearch: Bool {
        activeAdvancedSearchFilterCount > 0 || advancedSearchSort != .relevance
    }

    var availableAdvancedSearchTopicPostFilters: [CommunitySearchTopicPostFilter] {
        CommunitySearchTopicPostFilter.allCases.filter {
            !advancedSearchFilters.topicPostFilters.contains($0)
        }
    }

    var searchResultHeading: String {
        let noun = searchResultCount == 1 ? "result" : "results"
        let qualifier = searchHasMoreResults ? "+" : ""
        return "\(searchResultCount)\(qualifier) \(noun) for \(submittedSearchQuery)"
    }

    var showsGoogleFallback: Bool {
        guard selectedSearchScope == .topicsAndPosts,
              case .searchEmpty(let query) = state else { return false }
        return !query.isEmpty
    }

    func setAdvancedSearchExpanded(_ isExpanded: Bool) {
        isAdvancedSearchExpanded = isExpanded
        scheduleAdvancedSearchPersistence()
    }

    func setSearchQuery(_ value: String) {
        searchQuery = value
        scheduleAdvancedSearchPersistence()
    }

    func selectAdvancedSearchCategory(_ category: CommunityCategory?) {
        advancedSearchValidationMessage = nil
        guard let category else {
            advancedSearchFilters.category = nil
            scheduleAdvancedSearchPersistence()
            return
        }
        guard let slug = category.slug else {
            advancedSearchValidationMessage = CommunityAdvancedSearchValidationError
                .invalidCategory.message
            return
        }
        advancedSearchFilters.category = CommunitySearchCategoryFilter(
            id: category.id,
            slug: slug
        )
        scheduleAdvancedSearchPersistence()
    }

    func setAdvancedSearchAuthor(_ value: String) {
        advancedSearchFilters.authorInput = value
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func addAdvancedSearchTopicPostFilter(_ filter: CommunitySearchTopicPostFilter) {
        advancedSearchFilters.topicPostFilters.append(filter)
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func removeAdvancedSearchTopicPostFilter(_ filter: CommunitySearchTopicPostFilter) {
        advancedSearchFilters.topicPostFilters.removeAll { $0 == filter }
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func setAdvancedSearchTopicLocation(_ location: CommunitySearchTopicLocation) {
        advancedSearchFilters.topicLocation = location
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func setAdvancedSearchSort(_ sort: CommunitySearchSort) {
        advancedSearchSort = sort
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func setAdvancedSearchDateRelation(_ relation: CommunitySearchDateRelation?) {
        advancedSearchFilters.postedDateRelation = relation
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func setAdvancedSearchDate(_ value: String) {
        advancedSearchFilters.postedDateInput = value
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func setAdvancedSearchPostMinimum(_ value: String) {
        advancedSearchFilters.postCount.minimum = value
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func setAdvancedSearchPostMaximum(_ value: String) {
        advancedSearchFilters.postCount.maximum = value
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func setAdvancedSearchViewMinimum(_ value: String) {
        advancedSearchFilters.viewCount.minimum = value
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func setAdvancedSearchViewMaximum(_ value: String) {
        advancedSearchFilters.viewCount.maximum = value
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func clearAdvancedSearchFilters() {
        advancedSearchFilters = CommunityAdvancedSearchFilters()
        advancedSearchSort = .relevance
        advancedSearchValidationMessage = nil
        scheduleAdvancedSearchPersistence()
    }

    func persistAdvancedSearchState() async {
        guard let persistenceTask = enqueueAdvancedSearchPersistence() else { return }
        await persistenceTask.value
    }

    func restoreAdvancedSearchState() async {
        await advancedSearchPersistenceTask?.value
        guard let state = await advancedSearchStateStore?.load() else { return }
        searchQuery = state.query
        selectedSearchScope = state.scope
        isAdvancedSearchExpanded = state.isExpanded
        advancedSearchFilters = state.filters
        advancedSearchSort = state.sort
        advancedSearchValidationMessage = nil
    }

    private func scheduleAdvancedSearchPersistence() {
        _ = enqueueAdvancedSearchPersistence()
    }

    private func enqueueAdvancedSearchPersistence() -> Task<Void, Never>? {
        guard let store = advancedSearchStateStore else { return nil }
        let state = CommunityAdvancedSearchPersistedState(
            query: searchQuery,
            scope: selectedSearchScope,
            isExpanded: isAdvancedSearchExpanded,
            filters: advancedSearchFilters,
            sort: advancedSearchSort
        )
        let previousTask = advancedSearchPersistenceTask
        let persistenceTask = Task {
            await previousTask?.value
            await store.save(state)
        }
        advancedSearchPersistenceTask = persistenceTask
        return persistenceTask
    }

    var hasMoreTopics: Bool {
        visibleTopicCount < topicSource.count || topicContinuation != nil
    }

    var topicDetail: CommunityTopicDetail? {
        switch topicDetailState {
        case .loaded(let detail), .stale(let detail, _, _): detail
        default: nil
        }
    }

    var visiblePosts: [CommunityPost] {
        guard let topicDetail else { return [] }
        return Array(contiguousPosts(in: topicDetail).prefix(visiblePostCount))
    }

    var hasMorePosts: Bool {
        guard let topicDetail else { return false }
        let contiguousPostCount = contiguousPosts(in: topicDetail).count
        return visiblePostCount < contiguousPostCount || contiguousPostCount < topicDetail.orderedPostIDs.count
    }

    var canUseCommunityMutations: Bool {
        mutationAccess.writer != nil
    }

    var isReadOnlyCommunity: Bool {
        !canUseCommunityMutations && topicCreation.capability != .available && editing.capability != .available
    }

    var allowsFixtureRichContentMedia: Bool {
        if case .fixture = mutationAccess { return true }
        return false
    }

    func postActionState(for post: CommunityPost) -> PostActionState {
        var state = postActionStates[post.id] ?? PostActionState(
            likeCapability: capability(serverAllows: post.canLike, inverseAvailable: post.isLiked == true),
            bookmarkCapability: capability(
                // Older Discourse payloads may omit can_bookmark while still
                // serializing the authenticated bookmark state explicitly.
                serverAllows: post.canBookmark ?? post.isBookmarked.map { _ in true },
                inverseAvailable: post.isBookmarked == true && post.bookmarkID != nil
            ),
            isLiked: post.isLiked ?? false,
            likeCount: post.likeCount,
            isBookmarked: post.isBookmarked ?? false,
            bookmarkID: post.bookmarkID
        )
        if let record = restoredPostRecords[post.id]?[.like], state.likeMutationState == .idle {
            state.likeMutationState = Self.restoredMutationState(from: record)
        }
        if let record = restoredPostRecords[post.id]?[.bookmark], state.bookmarkMutationState == .idle {
            state.bookmarkMutationState = Self.restoredMutationState(from: record)
        }
        return state
    }

    func replyCapability(for detail: CommunityTopicDetail) -> CommunityActionCapability {
        capability(serverAllows: detail.canReply, inverseAvailable: false)
    }

    func postEditingCapability(for post: CommunityPost) -> CommunityActionCapability {
        guard editingReadbackScopeAllows(post) else { return .unavailable }
        guard post.rawBody != nil else { return .unavailable }
        return editingCapability(serverAllows: post.canEdit)
    }

    func hasAcceptedEditingReceipt(for post: CommunityPost) -> Bool {
        guard case .succeeded(_, let result) = editing.state,
              result.target == .post(id: post.id) else { return false }
        return editingReadbackScopeAllows(post)
    }

    private func editingReadbackScopeAllows(_ post: CommunityPost) -> Bool {
        guard let admission = editingReadbackAdmission else { return true }
        guard let detail = topicDetail,
              case .topic(let destination)? = navigationPath.last,
              destination.topic.id == detail.topic.id,
              admission.canEditPost(topicID: detail.topic.id, postID: post.id),
              detail.posts.contains(post) else { return false }
        return true
    }

    func topicEditingCapability(for detail: CommunityTopicDetail) -> CommunityActionCapability {
        if let admission = editingReadbackAdmission,
           !admission.canEditTopic(topicID: detail.topic.id) { return .unavailable }
        return editingCapability(serverAllows: detail.canEditMetadata)
    }

    func presentPostEditor(for post: CommunityPost) async {
        if editingReadbackAdmission != nil,
           postEditingCapability(for: post) != .available { return }
        guard let rawBody = post.rawBody else { return }
        await editing.present(
            subject: .post(
                id: post.id,
                originalRawBody: rawBody,
                canEdit: postEditingCapability(for: post) == .available
            ),
            availableCategories: categories
        )
    }

    func presentTopicEditor(for detail: CommunityTopicDetail) async {
        if editingReadbackAdmission != nil { return }
        await editing.present(
            subject: .topic(
                id: detail.topic.id,
                originalTitle: detail.topic.title,
                originalCategoryID: detail.topic.categoryID,
                canEdit: topicEditingCapability(for: detail) == .available
            ),
            availableCategories: categories
        )
    }

    func refreshAcceptedEditingReadback(
        presentationPath: [CommunityNavigationDestination]
    ) async {
        guard let admission = editingReadbackAdmission,
              !editing.isPresented,
              presentationPath == navigationPath,
              case .topic(let destination)? = presentationPath.last,
              case .succeeded(let attempt, let result) = editing.state,
              case .post(let postID) = result.target,
              attempt.target == result.target,
              admission.canEditPost(topicID: destination.topic.id, postID: postID) else { return }
        // Never join a pre-acceptance read. Its cancelled/late response cannot
        // overwrite the accepted readback or publish into a different leaf.
        _ = beginTopicRequest()
        await loadNavigationDestination(destination)
        // Loading owns its existing error presentation; keep the accepted receipt
        // and never dispatch another edit because a read failed.
    }

    private func editingCapability(serverAllows: Bool?) -> CommunityActionCapability {
        switch editing.capability {
        case .available:
            switch serverAllows {
            case true: .available
            case false: .permissionDenied
            case nil: .unavailable
            }
        case .signedOut: .signedOut
        case .permissionDenied: .permissionDenied
        case .unavailable: .unavailable
        }
    }

    private func capability(
        serverAllows: Bool?,
        inverseAvailable: Bool
    ) -> CommunityActionCapability {
        switch mutationAccess {
        case .signedOut:
            return .signedOut
        case .disabled:
            return .unavailable
        case .authenticated, .fixture:
            if inverseAvailable { return .available }
            switch serverAllows {
            case true: return .available
            case false: return .permissionDenied
            case nil: return .unavailable
            }
        }
    }

    private func mutationUnavailableState(
        for capability: CommunityActionCapability,
        action: MutationAction
    ) -> MutationState {
        switch capability {
        case .available:
            return .failed(action, message: "Community action state changed. Try again.")
        case .signedOut:
            return .signedOut(action)
        case .permissionDenied:
            return .permissionDenied(action)
        case .unavailable:
            return .failed(action, message: "This Community action is unavailable for the current session.")
        }
    }

    private func applyReplyDraft(_ draft: CommunityReplyDraft) {
        replyDraftTopicID = draft.topicID
        replyDestinationPostNumber = draft.replyToPostNumber
        replyDraft = draft.raw
    }

    func updateReplyDraft(_ draft: String, topicID: Int) {
        guard !isReplyDraftLocked,
              replyDraftTopicID == topicID,
              let postNumber = replyDestinationPostNumber else { return }
        replyDraft = draft
        guard let replyDraftStore else { return }
        let snapshot = CommunityReplyDraft(
            topicID: topicID,
            replyToPostNumber: postNumber,
            raw: draft
        )
        let previousSave = replyDraftPersistenceTask
        replyDraftPersistenceTask = Task {
            await previousSave?.value
            let result: CommunityReplyDraftStoreWriteResult
            if snapshot.raw.isEmpty {
                result = await replyDraftStore.clearDraft(for: snapshot.topicID)
            } else {
                result = await replyDraftStore.saveDraft(snapshot)
            }
            handleReplyDraftWriteResult(result)
        }
    }

    func presentReplyComposer(replyingTo post: CommunityPost) async {
        guard let detail = topicDetail else { return }
        guard let postNumber = post.postNumber else {
            replyMutationState = .failed(
                .reply(topicID: detail.topic.id, postNumber: 0),
                message: "This post’s reply destination is unavailable. Refresh before replying."
            )
            return
        }
        let action = MutationAction.reply(topicID: detail.topic.id, postNumber: postNumber)
        guard replyCapability(for: detail) == .available else {
            replyMutationState = mutationUnavailableState(
                for: replyCapability(for: detail),
                action: action
            )
            return
        }
        await replyDraftPersistenceTask?.value
        if let frozen = frozenAttempt(from: replyMutationState),
           case .reply(let frozenTopicID, let frozenPostNumber, let frozenRaw) = frozen.payload,
           frozenTopicID == detail.topic.id {
            let frozenDraft = CommunityReplyDraft(
                topicID: frozenTopicID,
                replyToPostNumber: frozenPostNumber,
                raw: frozenRaw
            )
            if frozenPostNumber != postNumber {
                replyDraftConflict = ReplyDraftConflict(
                    saved: frozenDraft,
                    requestedPostNumber: postNumber
                )
                return
            }
            applyReplyDraft(frozenDraft)
            isReplyComposerPresented = true
            return
        }
        let savedDraft: CommunityReplyDraft?
        if let replyDraftStore {
            switch await replyDraftStore.draftState(for: detail.topic.id) {
            case .empty:
                savedDraft = nil
            case .draft(let draft):
                savedDraft = draft
            case .quarantined:
                presentReplyDraftRecovery()
                return
            }
        } else {
            savedDraft = nil
        }
        if let savedDraft, !savedDraft.raw.isEmpty,
           savedDraft.replyToPostNumber != postNumber {
            replyDraftConflict = ReplyDraftConflict(
                saved: savedDraft,
                requestedPostNumber: postNumber
            )
            return
        }
        applyReplyDraft(
            savedDraft.flatMap { $0.raw.isEmpty ? nil : $0 }
                ?? CommunityReplyDraft(
                topicID: detail.topic.id,
                replyToPostNumber: postNumber,
                raw: ""
            )
        )
        if case .succeeded = replyMutationState { replyMutationState = .idle }
        isReplyComposerPresented = true
    }

    func keepSavedReplyDraft() {
        guard let conflict = replyDraftConflict else { return }
        replyDraftConflict = nil
        applyReplyDraft(conflict.saved)
        isReplyComposerPresented = true
    }

    func cancelReplyDraftSwitch() {
        replyDraftConflict = nil
    }

    func discardSavedDraftAndSwitchDestination() async {
        guard let conflict = replyDraftConflict else { return }
        guard !replyMutationState.isPending, !isReplyMutationAmbiguous else { return }
        if let frozen = frozenAttempt(from: replyMutationState) {
            guard await clearPendingMutationAttempt(id: frozen.id) else { return }
            replyMutationState = .idle
        }
        await clearPersistedReplyDraft(for: conflict.saved.topicID)
        replyDraftConflict = nil
        applyReplyDraft(
            CommunityReplyDraft(
                topicID: conflict.saved.topicID,
                replyToPostNumber: conflict.requestedPostNumber,
                raw: ""
            )
        )
        isReplyComposerPresented = true
    }

    func dismissReplyComposer() async {
        guard !replyMutationState.isPending else { return }
        await persistReplyDraft()
        isReplyComposerPresented = false
    }

    func dismissReplyDraftRecovery() {
        isReplyDraftRecoveryPresented = false
    }

    func resetQuarantinedReplyDrafts() async {
        await replyDraftPersistenceTask?.value
        guard let replyDraftStore else { return }
        let didReset = await replyDraftStore.resetQuarantinedDrafts()
        let probeTopicID = replyDraftTopicID ?? topicDetail?.topic.id ?? -1
        let readback = await replyDraftStore.draftState(for: probeTopicID)
        guard didReset, readback == .empty else {
            presentReplyDraftRecovery()
            return
        }
        replyDraftRecoveryState = .available
        isReplyDraftRecoveryPresented = false
        guard let topicID = replyDraftTopicID,
              let postNumber = replyDestinationPostNumber,
              !replyDraft.isEmpty else { return }
        let result = await replyDraftStore.saveDraft(
            CommunityReplyDraft(
                topicID: topicID,
                replyToPostNumber: postNumber,
                raw: replyDraft
            )
        )
        handleReplyDraftWriteResult(result)
    }

    func discardReplyDraft() async {
        guard !replyMutationState.isPending, let topicID = topicDetail?.topic.id else { return }
        guard !isReplyMutationAmbiguous else { return }
        if let frozen = frozenAttempt(from: replyMutationState) {
            guard await clearPendingMutationAttempt(id: frozen.id) else { return }
        }
        replyDraft = ""
        replyMutationState = .idle
        replyDestinationPostNumber = nil
        replyDraftTopicID = nil
        await clearPersistedReplyDraft(for: topicID)
        isReplyComposerPresented = false
    }

    func persistReplyDraft() async {
        guard let topicID = replyDraftTopicID,
              let postNumber = replyDestinationPostNumber else { return }
        await replyDraftPersistenceTask?.value
        let result: CommunityReplyDraftStoreWriteResult?
        if replyDraft.isEmpty {
            result = await replyDraftStore?.clearDraft(for: topicID)
        } else {
            result = await replyDraftStore?.saveDraft(
                CommunityReplyDraft(
                    topicID: topicID,
                    replyToPostNumber: postNumber,
                    raw: replyDraft
                )
            )
        }
        if let result { handleReplyDraftWriteResult(result) }
    }

    private func clearPersistedReplyDraft(for topicID: Int) async {
        await replyDraftPersistenceTask?.value
        if let result = await replyDraftStore?.clearDraft(for: topicID) {
            handleReplyDraftWriteResult(result)
        }
    }

    private func handleReplyDraftWriteResult(_ result: CommunityReplyDraftStoreWriteResult) {
        guard result == .quarantined else { return }
        presentReplyDraftRecovery()
    }

    private func presentReplyDraftRecovery() {
        replyDraftRecoveryState = .quarantined
        isReplyDraftRecoveryPresented = true
    }

    private func ensureReplyDraftPersistenceAvailable(for topicID: Int) async -> Bool {
        await replyDraftPersistenceTask?.value
        guard replyDraftRecoveryState != .quarantined else {
            presentReplyDraftRecovery()
            return false
        }
        guard let replyDraftStore else { return true }
        guard case .quarantined = await replyDraftStore.draftState(for: topicID) else {
            return true
        }
        presentReplyDraftRecovery()
        return false
    }

    func dismissPendingMutationRecovery() {
        isPendingMutationRecoveryPresented = false
    }

    func resetQuarantinedPendingMutations() async {
        guard let pendingMutationStore else { return }
        let didReset = await pendingMutationStore.resetQuarantinedPendingMutations()
        let readback = await pendingMutationStore.pendingMutationState()
        guard didReset, readback == .records([]) else {
            presentPendingMutationRecovery()
            return
        }
        pendingMutationPersistenceRecoveryState = .available
        isPendingMutationRecoveryPresented = false
        restoredPostRecords = [:]
        replyMutationState = .idle
        postActionStates = [:]
    }

    private func presentPendingMutationRecovery() {
        pendingMutationPersistenceRecoveryState = .quarantined
        isPendingMutationRecoveryPresented = true
    }

    private func ensurePendingMutationPersistenceAvailable() async -> Bool {
        guard let pendingMutationStore else { return true }
        switch await pendingMutationStore.pendingMutationState() {
        case .records:
            return true
        case .quarantined:
            presentPendingMutationRecovery()
            return false
        }
    }

    private func persistPendingMutationRecord(
        _ record: CommunityPendingMutationRecord
    ) async -> Bool {
        guard let pendingMutationStore else { return true }
        let result = await pendingMutationStore.savePendingMutationRecord(record)
        guard result == .stored else {
            presentPendingMutationRecovery()
            return false
        }
        return true
    }

    private func clearPendingMutationAttempt(id: String) async -> Bool {
        guard let pendingMutationStore else { return true }
        let result = await pendingMutationStore.clearPendingAttempt(id: id)
        guard result == .stored else {
            presentPendingMutationRecovery()
            return false
        }
        return true
    }

    var isReplyDraftLocked: Bool {
        frozenAttempt(from: replyMutationState) != nil || replyDraftRecoveryState == .quarantined
    }

    var isCommunityMutationPersistenceBlocked: Bool {
        pendingMutationPersistenceRecoveryState == .quarantined
    }

    var isReplySubmissionBlocked: Bool {
        replyDraftRecoveryState == .quarantined || isCommunityMutationPersistenceBlocked
    }

    func hasUnresolvedMutation(_ state: MutationState) -> Bool {
        frozenAttempt(from: state) != nil
    }

    var isReplyMutationAmbiguous: Bool {
        if case .ambiguous = replyMutationState { return true }
        return false
    }

    var replyValidationMessage: String? {
        guard !replyDraft.isEmpty,
              replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return "A reply can’t contain only spaces or line breaks."
    }

    func submitReply() async {
        guard !isReplySubmissionBlocked else {
            if replyDraftRecoveryState == .quarantined { presentReplyDraftRecovery() }
            if isCommunityMutationPersistenceBlocked { presentPendingMutationRecovery() }
            return
        }
        guard let detail = topicDetail, let postNumber = replyDestinationPostNumber else { return }
        guard await ensureReplyDraftPersistenceAvailable(for: detail.topic.id) else { return }
        guard await ensurePendingMutationPersistenceAvailable() else { return }
        guard !isReplySubmissionBlocked else {
            if replyDraftRecoveryState == .quarantined { presentReplyDraftRecovery() }
            if isCommunityMutationPersistenceBlocked { presentPendingMutationRecovery() }
            return
        }
        let action = MutationAction.reply(topicID: detail.topic.id, postNumber: postNumber)
        let capability = replyCapability(for: detail)
        guard capability == .available else {
            replyMutationState = mutationUnavailableState(for: capability, action: action)
            return
        }
        guard !replyMutationState.isPending else { return }
        guard !replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            replyMutationState = .failed(action, message: "Enter a reply before posting.")
            return
        }
        let attempt = retryAttempt(from: replyMutationState) ?? CommunityMutationAttempt(
            id: mutationIDProvider(),
            payload: .reply(topicID: detail.topic.id, postNumber: postNumber, raw: replyDraft),
            createdAt: clock.now
        )
        guard canDispatch(attempt: attempt, from: replyMutationState) else { return }
        await executeReply(attempt)
    }

    func reconcileReply() async {
        guard await ensurePendingMutationPersistenceAvailable() else { return }
        guard case .ambiguous(let attempt) = replyMutationState else { return }
        await reconcile(attempt, post: nil)
    }

    func toggleLike(for post: CommunityPost) async {
        // Claim the post/family before the first store await so a repeated tap
        // cannot construct another identity while the durable journal suspends.
        let reservation = PostMutationReservation(postID: post.id, family: .like)
        guard activePostMutationReservations.insert(reservation).inserted else { return }
        defer { activePostMutationReservations.remove(reservation) }
        guard await ensurePendingMutationPersistenceAvailable() else { return }
        var presentation = postActionState(for: post)
        let action = presentation.isLiked ? MutationAction.unlike(postID: post.id) : .like(postID: post.id)
        guard !presentation.likeMutationState.isPending else { return }
        guard presentation.likeCapability == .available else {
            presentation.likeMutationState = mutationUnavailableState(
                for: presentation.likeCapability,
                action: action
            )
            postActionStates[post.id] = presentation
            return
        }
        if let frozen = frozenAttempt(from: presentation.likeMutationState),
           postMutationFamily(for: frozen) != .like {
            // Corrupt or legacy state must never cross-dispatch another action family.
            return
        }
        let attempt = retryAttempt(
            from: presentation.likeMutationState,
            matching: .like
        ) ?? CommunityMutationAttempt(
            id: mutationIDProvider(),
            payload: presentation.isLiked ? .unlike(postID: post.id) : .like(postID: post.id),
            createdAt: clock.now
        )
        guard canDispatch(attempt: attempt, from: presentation.likeMutationState) else { return }
        await executePostMutation(attempt, post: post, family: .like)
    }

    func toggleBookmark(for post: CommunityPost) async {
        // Like and bookmark remain independent, but each family permits only one
        // owner for this post across journal, dispatch, and recovery publication.
        let reservation = PostMutationReservation(postID: post.id, family: .bookmark)
        guard activePostMutationReservations.insert(reservation).inserted else { return }
        defer { activePostMutationReservations.remove(reservation) }
        guard await ensurePendingMutationPersistenceAvailable() else { return }
        var presentation = postActionState(for: post)
        let action = presentation.isBookmarked ? MutationAction.unbookmark(postID: post.id) : .bookmark(postID: post.id)
        guard !presentation.bookmarkMutationState.isPending else { return }
        guard presentation.bookmarkCapability == .available else {
            presentation.bookmarkMutationState = mutationUnavailableState(
                for: presentation.bookmarkCapability,
                action: action
            )
            postActionStates[post.id] = presentation
            return
        }
        if presentation.isBookmarked, presentation.bookmarkID == nil {
            presentation.bookmarkMutationState = .failed(action, message: "The bookmark identity is missing. Refresh before removing it.")
            postActionStates[post.id] = presentation
            return
        }
        if let frozen = frozenAttempt(from: presentation.bookmarkMutationState),
           postMutationFamily(for: frozen) != .bookmark {
            return
        }
        let attempt = retryAttempt(
            from: presentation.bookmarkMutationState,
            matching: .bookmark
        ) ?? CommunityMutationAttempt(
            id: mutationIDProvider(),
            payload: presentation.isBookmarked
                ? .unbookmark(postID: post.id, bookmarkID: presentation.bookmarkID ?? -1)
                : .bookmark(postID: post.id),
            createdAt: clock.now
        )
        guard canDispatch(attempt: attempt, from: presentation.bookmarkMutationState) else { return }
        await executePostMutation(attempt, post: post, family: .bookmark)
    }

    func reconcilePostMutation(for post: CommunityPost) async {
        await reconcileLikeMutation(for: post)
        await reconcileBookmarkMutation(for: post)
    }

    func reconcileLikeMutation(for post: CommunityPost) async {
        guard await ensurePendingMutationPersistenceAvailable() else { return }
        let presentation = postActionState(for: post)
        if case .ambiguous(let attempt) = presentation.likeMutationState {
            await reconcile(attempt, post: post, family: .like)
        }
    }

    func reconcileBookmarkMutation(for post: CommunityPost) async {
        guard await ensurePendingMutationPersistenceAvailable() else { return }
        let presentation = postActionState(for: post)
        if case .ambiguous(let attempt) = presentation.bookmarkMutationState {
            await reconcile(attempt, post: post, family: .bookmark)
        }
    }

    func canRetryMutation(_ state: MutationState) -> Bool {
        switch state {
        case .offline, .retryable:
            true
        case .rateLimited(_, let retryAt):
            clock.now >= retryAt
        default:
            false
        }
    }

    func canRetryMutation(atWallClockDate date: Date, state: MutationState) -> Bool {
        switch state {
        case .rateLimited(_, let retryAt):
            return retryReferenceDate(for: date) >= retryAt
        default:
            return canRetryMutation(state)
        }
    }

    func mutationRetrySecondsRemaining(atWallClockDate date: Date, state: MutationState) -> Int {
        guard case .rateLimited(_, let retryAt) = state else { return 0 }
        return max(Int(ceil(retryAt.timeIntervalSince(retryReferenceDate(for: date)))), 0)
    }

    func canRetryMutationIfNeeded(_ state: MutationState) -> Bool {
        switch state {
        case .idle, .failed:
            true
        case .offline, .rateLimited, .retryable:
            canRetryMutation(state)
        case .serverError, .pending, .succeeded, .signedOut, .permissionDenied, .ambiguous:
            false
        }
    }

    private func executeReply(_ attempt: CommunityMutationAttempt) async {
        guard case .reply(let topicID, let postNumber, let raw) = attempt.payload else { return }
        guard let writer = mutationAccess.writer else {
            replyMutationState = .failed(
                .reply(topicID: topicID, postNumber: postNumber),
                message: "Reply writing is unavailable for this session."
            )
            return
        }
        guard await persistPendingMutationRecord(
            CommunityPendingMutationRecord(attempt: attempt, recovery: .ambiguous)
        ) else { return }
        replyMutationState = .pending(attempt)
        guard await ensureReplyDraftPersistenceAvailable(for: topicID) else {
            replyDraft = raw
            replyDraftTopicID = topicID
            replyDestinationPostNumber = postNumber
            let safeState = MutationState.offline(attempt)
            await persistPendingMutationState(safeState, attempt: attempt)
            guard replyMutationState == .pending(attempt) else { return }
            replyMutationState = safeState
            return
        }
        do {
            let response = try await writer.perform(attempt)
            guard response == nil else { throw DiscourseError.responseLost }
            guard replyMutationState == .pending(attempt) else { return }
            replyDraft = ""
            await clearPersistedReplyDraft(for: topicID)
            replyDraftTopicID = nil
            _ = await clearPendingMutationAttempt(id: attempt.id)
            replyMutationState = .succeeded(attempt, message: "Reply posted.")
        } catch {
            guard replyMutationState == .pending(attempt) else { return }
            let nextState = Self.mutationState(for: error, attempt: attempt, now: clock.now)
            await persistPendingMutationState(nextState, attempt: attempt)
            guard replyMutationState == .pending(attempt) else { return }
            replyMutationState = nextState
            replyDraft = raw
            replyDraftTopicID = topicID
            replyDestinationPostNumber = postNumber
            await replyDraftPersistenceTask?.value
            if let result = await replyDraftStore?.saveDraft(
                CommunityReplyDraft(
                    topicID: topicID,
                    replyToPostNumber: postNumber,
                    raw: raw
                )
            ) {
                handleReplyDraftWriteResult(result)
            }
        }
    }

    private func executePostMutation(
        _ attempt: CommunityMutationAttempt,
        post: CommunityPost,
        family: PostMutationFamily
    ) async {
        guard let writer = mutationAccess.writer else { return }
        var presentation = postActionState(for: post)
        let priorMutationState = mutationState(family: family, in: presentation)
        setMutationState(.pending(attempt), family: family, in: &presentation)
        postActionStates[post.id] = presentation
        guard await persistPendingMutationRecord(
            CommunityPendingMutationRecord(attempt: attempt, recovery: .ambiguous)
        ) else {
            guard var current = postActionStates[post.id],
                  mutationState(family: family, in: current) == .pending(attempt) else { return }
            setMutationState(priorMutationState, family: family, in: &current)
            postActionStates[post.id] = current
            return
        }
        let dispatchHandoff = CommunityMutationDispatchHandoff()
        do {
            let bookmark = try await writer.perform(
                attempt,
                dispatchHandoff: dispatchHandoff
            )
            guard dispatchHandoff.didBeginDispatch else {
                throw DiscourseError.responseLost
            }
            let returnedBookmarkID: Int?
            if case .bookmark(let postID) = attempt.payload {
                guard let bookmark, bookmark.postID == postID else {
                    throw DiscourseError.responseLost
                }
                returnedBookmarkID = bookmark.id
            } else {
                guard bookmark == nil else { throw DiscourseError.responseLost }
                returnedBookmarkID = nil
            }
            guard attempt.postID == post.id,
                  postMutationFamily(for: attempt) == family else {
                throw DiscourseError.responseLost
            }
            // A validated accepted response resolves the durable attempt even if
            // navigation removed its post before visible projection can publish.
            guard await clearPendingMutationAttempt(id: attempt.id) else { return }
            restoredPostRecords[post.id]?[family] = nil
            guard var current = postActionStates[post.id],
                  mutationState(family: family, in: current) == .pending(attempt) else { return }
            guard projectAccepted(attempt, bookmarkID: returnedBookmarkID, into: &current) else {
                throw DiscourseError.responseLost
            }
            setMutationState(
                .succeeded(attempt, message: Self.successMessage(for: attempt)),
                family: family,
                in: &current
            )
            postActionStates[post.id] = current
        } catch {
            let classifiedError: Error
            if let discourseError = error as? DiscourseError,
               discourseError == .requestNotSent {
                classifiedError = discourseError
            } else if !dispatchHandoff.didBeginDispatch {
                classifiedError = DiscourseError.requestNotSent
            } else {
                classifiedError = error
            }
            let nextState = Self.mutationState(
                for: classifiedError,
                attempt: attempt,
                now: clock.now
            )
            // Dispatch truth outlives the currently visible topic. Persist it
            // before checking whether this attempt still owns UI publication.
            await persistPendingMutationState(nextState, attempt: attempt)
            guard var current = postActionStates[post.id],
                  mutationState(family: family, in: current) == .pending(attempt) else { return }
            setMutationState(nextState, family: family, in: &current)
            postActionStates[post.id] = current
        }
    }

    private func reconcile(
        _ attempt: CommunityMutationAttempt,
        post: CommunityPost?,
        family: PostMutationFamily? = nil
    ) async {
        do {
            let result = try await mutationReconciler.reconcile(attempt)
            switch result {
            case .accepted(let bookmarkID):
                if let post {
                    guard let family else { return }
                    var current = postActionState(for: post)
                    guard projectAccepted(attempt, bookmarkID: bookmarkID, into: &current) else { return }
                    setMutationState(
                        .succeeded(attempt, message: Self.successMessage(for: attempt)),
                        family: family,
                        in: &current
                    )
                    postActionStates[post.id] = current
                    restoredPostRecords[post.id]?[family] = nil
                } else if case .reply(let topicID, _, _) = attempt.payload {
                    replyDraft = ""
                    await clearPersistedReplyDraft(for: topicID)
                    replyDraftTopicID = nil
                    replyMutationState = .succeeded(attempt, message: "Reply posted.")
                }
                _ = await clearPendingMutationAttempt(id: attempt.id)
            case .notAccepted:
                let message = "The prior request was not accepted. It is safe to try the same action again."
                let nextState = MutationState.retryable(attempt, message: message)
                if let post {
                    guard let family else { return }
                    var current = postActionState(for: post)
                    guard mutationState(family: family, in: current) == .ambiguous(attempt) else {
                        return
                    }
                    await persistPendingMutationState(nextState, attempt: attempt)
                    current = postActionState(for: post)
                    guard mutationState(family: family, in: current) == .ambiguous(attempt) else {
                        return
                    }
                    setMutationState(nextState, family: family, in: &current)
                    postActionStates[post.id] = current
                } else {
                    guard replyMutationState == .ambiguous(attempt) else { return }
                    await persistPendingMutationState(nextState, attempt: attempt)
                    guard replyMutationState == .ambiguous(attempt) else { return }
                    replyMutationState = nextState
                }
            case .unknown:
                break
            }
        } catch {
            // A failed read cannot safely resolve whether the mutation was accepted.
        }
    }

    private func projectAccepted(
        _ attempt: CommunityMutationAttempt,
        bookmarkID: Int?,
        into presentation: inout PostActionState
    ) -> Bool {
        switch attempt.payload {
        case .like:
            if !presentation.isLiked {
                presentation.isLiked = true
                presentation.likeCount = presentation.likeCount.map { $0 + 1 }
            }
        case .unlike:
            if presentation.isLiked {
                presentation.isLiked = false
                presentation.likeCount = presentation.likeCount.map { max($0 - 1, 0) }
            }
        case .bookmark:
            guard let bookmarkID else { return false }
            presentation.isBookmarked = true
            presentation.bookmarkID = bookmarkID
        case .unbookmark:
            presentation.isBookmarked = false
            presentation.bookmarkID = nil
        case .reply:
            return false
        }
        return true
    }

    private func postMutationFamily(
        for attempt: CommunityMutationAttempt
    ) -> PostMutationFamily? {
        switch attempt.payload {
        case .like, .unlike: .like
        case .bookmark, .unbookmark: .bookmark
        case .reply: nil
        }
    }

    private func mutationState(
        family: PostMutationFamily,
        in presentation: PostActionState
    ) -> MutationState {
        switch family {
        case .like: presentation.likeMutationState
        case .bookmark: presentation.bookmarkMutationState
        }
    }

    private func setMutationState(
        _ state: MutationState,
        family: PostMutationFamily,
        in presentation: inout PostActionState
    ) {
        switch family {
        case .like: presentation.likeMutationState = state
        case .bookmark: presentation.bookmarkMutationState = state
        }
    }

    private func retryAttempt(
        from state: MutationState,
        matching family: PostMutationFamily? = nil
    ) -> CommunityMutationAttempt? {
        switch state {
        case .offline(let attempt), .serverError(let attempt, _),
             .rateLimited(let attempt, _), .retryable(let attempt, _):
            guard family.map({ postMutationFamily(for: attempt) == $0 }) ?? true else { return nil }
            return attempt
        default:
            return nil
        }
    }

    private func frozenAttempt(from state: MutationState) -> CommunityMutationAttempt? {
        switch state {
        case .pending(let attempt), .offline(let attempt), .serverError(let attempt, _),
             .rateLimited(let attempt, _), .retryable(let attempt, _), .ambiguous(let attempt):
            attempt
        case .idle, .succeeded, .signedOut, .permissionDenied, .failed:
            nil
        }
    }

    private func canDispatch(
        attempt: CommunityMutationAttempt,
        from state: MutationState
    ) -> Bool {
        switch state {
        case .rateLimited(let frozen, let retryAt):
            return frozen.id == attempt.id && clock.now >= retryAt
        case .ambiguous, .pending:
            return false
        default:
            return true
        }
    }

    private func persistPendingMutationState(
        _ state: MutationState,
        attempt: CommunityMutationAttempt
    ) async {
        let recovery: CommunityPendingMutationRecord.Recovery?
        switch state {
        case .offline:
            recovery = .requestNotSent
        case .rateLimited(_, let retryAt):
            recovery = .rateLimited(retryAt: retryAt)
        case .retryable(_, let message):
            recovery = .notAccepted(message: message)
        case .pending, .serverError, .ambiguous:
            recovery = .ambiguous
        case .idle, .succeeded, .signedOut, .permissionDenied, .failed:
            recovery = nil
        }

        if let recovery {
            _ = await persistPendingMutationRecord(
                CommunityPendingMutationRecord(attempt: attempt, recovery: recovery)
            )
        } else {
            _ = await clearPendingMutationAttempt(id: attempt.id)
        }
    }

    private static func restoredMutationState(
        from record: CommunityPendingMutationRecord
    ) -> MutationState {
        switch record.recovery {
        case .ambiguous:
            .ambiguous(record.attempt)
        case .requestNotSent:
            .offline(record.attempt)
        case .rateLimited(let retryAt):
            .rateLimited(record.attempt, retryAt: retryAt)
        case .notAccepted(let message):
            .retryable(record.attempt, message: message)
        }
    }

    private func restorePendingMutations(
        _ pending: [CommunityPendingMutationRecord],
        topicID: Int
    ) {
        restoredPostRecords = [:]
        for record in pending {
            let attempt = record.attempt
            if attempt.topicID == topicID {
                replyMutationState = Self.restoredMutationState(from: record)
                if case .reply(let restoredTopicID, let postNumber, let raw) = attempt.payload {
                    replyDraftTopicID = restoredTopicID
                    replyDestinationPostNumber = postNumber
                    replyDraft = raw
                }
            } else if let postID = attempt.postID,
                      let family = postMutationFamily(for: attempt) {
                restoredPostRecords[postID, default: [:]][family] = record
            }
        }
    }

    init(
        repository: CommunityRepositoryProtocol,
        loadsNativePreview: Bool,
        topicPageSize: Int = 10,
        postPageSize: Int = 5,
        clock: CommunityClockProtocol? = nil,
        snapshotStore: CommunitySnapshotStoreProtocol? = nil,
        snapshotPartition: CommunitySnapshotPartition? = nil,
        topicPaginationRecoveryStore: CommunityTopicPaginationRecoveryStoreProtocol? = nil,
        topicPaginationRecoveryScope: CommunityPaginationRecoveryScope? = nil,
        feedRateLimitRecoveryStore: CommunityFeedRateLimitRecoveryStoreProtocol? = nil,
        snapshotMaximumAge: TimeInterval = 300,
        mutationAccess: CommunityMutationAccess = .disabled,
        replyDraftStore: CommunityReplyDraftStoreProtocol? = nil,
        pendingMutationStore: CommunityPendingMutationStoreProtocol? = nil,
        mutationReconciler: CommunityMutationReconcilerProtocol? = nil,
        advancedSearchStateStore: CommunityAdvancedSearchStateStoreProtocol? = nil,
        advancedSearchRequestRecorder: CommunityAdvancedSearchRequestRecorderProtocol? = nil,
        mutationIDProvider: @escaping @MainActor () -> String = { UUID().uuidString },
        topicCreationAccess: CommunityTopicCreationAccess = .disabled,
        topicDraftStore: CommunityTopicDraftStoreProtocol? = nil,
        topicCreationTransactionStore: CommunityTopicCreationTransactionStoreProtocol? = nil,
        topicCreationReconciler: CommunityTopicCreationReconcilerProtocol? = nil,
        topicMutationIDProvider: @escaping @MainActor () -> String = { UUID().uuidString },
        editingAccess: CommunityEditingAccess = .disabled,
        editingDraftStore: CommunityEditingDraftStoreProtocol? = nil,
        editingTransactionStore: CommunityEditingTransactionStoreProtocol? = nil,
        editingReconciler: CommunityEditingReconcilerProtocol? = nil,
        editingMutationIDProvider: @escaping @MainActor () -> String = { UUID().uuidString },
        editingReadbackAdmission: CommunityEditingReadbackAdmission? = nil,
        linkActions: CommunityLinkActionAdapter? = nil,
        navigationStore: (any CommunityNavigationStateStoreProtocol)? = nil,
        navigationScope: String? = nil
    ) {
        let resolvedClock = clock ?? SystemCommunityClock()
        self.repository = repository
        self.linkActions = linkActions ?? .resolvedForCurrentProcess()
        navigationPersistence = CommunityNavigationPersistence(store: navigationStore, scope: navigationScope)
        self.clock = resolvedClock
        self.loadsNativePreview = loadsNativePreview
        self.snapshotStore = snapshotStore
        self.snapshotPartition = snapshotPartition
        self.topicPaginationRecoveryStore = topicPaginationRecoveryStore
        self.topicPaginationRecoveryScope = topicPaginationRecoveryScope
        self.feedRateLimitRecoveryStore = feedRateLimitRecoveryStore
        self.snapshotMaximumAge = max(snapshotMaximumAge, 0)
        self.mutationAccess = mutationAccess
        self.replyDraftStore = replyDraftStore
        self.pendingMutationStore = pendingMutationStore
        self.advancedSearchStateStore = advancedSearchStateStore
        self.advancedSearchRequestRecorder = advancedSearchRequestRecorder
        self.mutationReconciler = mutationReconciler
            ?? mutationAccess.reconciler
            ?? UnavailableCommunityMutationReconciler()
        self.mutationIDProvider = mutationIDProvider
        self.editingReadbackAdmission = editingReadbackAdmission
        self.topicCreation = CommunityTopicCreationViewModel(
            clock: resolvedClock,
            access: topicCreationAccess,
            draftStore: topicDraftStore,
            transactionStore: topicCreationTransactionStore,
            reconciler: topicCreationReconciler,
            mutationIDProvider: topicMutationIDProvider
        )
        self.editing = CommunityEditingViewModel(
            clock: resolvedClock,
            access: editingAccess,
            draftStore: editingDraftStore,
            transactionStore: editingTransactionStore,
            reconciler: editingReconciler,
            mutationIDProvider: editingMutationIDProvider
        )
        self.topicPageSize = max(topicPageSize, 1)
        self.postPageSize = max(postPageSize, 1)
        self.visibleTopicCount = max(topicPageSize, 1)
        self.visiblePostCount = max(postPageSize, 1)
        state = loadsNativePreview ? .idle : .handoffOnly
        categoryState = loadsNativePreview ? .idle : .handoffOnly
        stableCategoryState = loadsNativePreview ? .idle : .handoffOnly
        navigationPath = navigationPersistence.path
        navigationPersistenceIssue = navigationPersistence.issue
    }

    var hasDurableNavigationStore: Bool { navigationPersistence.isDurable }

    func navigationFilter(for destination: CommunityTopicNavigationDestination) -> CommunityTopicPostFilter {
        navigationPersistence.filter(for: destination)
    }

    func setNavigationFilter(_ filter: CommunityTopicPostFilter, for destination: CommunityTopicNavigationDestination) {
        guard navigationPath.last == .topic(destination) else { return }
        if navigationFilter(for: destination) != filter { _ = beginTopicRequest() }
        objectWillChange.send()
        navigationPersistence.setFilter(filter, for: destination)
        navigationPersistenceIssue = navigationPersistence.issue
    }

    func loadNavigationDestination(_ destination: CommunityTopicNavigationDestination) async {
        // Restoring several frames can instantiate ancestor views too. Only the
        // visible topic may replace the shared topic detail projection.
        guard navigationPath.last == .topic(destination) else { return }
        // SwiftUI can cancel its loader while this restored leaf stays visible.
        // Metadata belongs to that leaf, not the transient view-loading task.
        let metadataLoad = Task {
            guard navigationPath.last == .topic(destination) else { return }
            await hydrateTopicCategoryMetadata(for: destination)
        }
        await loadTopic(
            id: destination.topic.id, filter: navigationFilter(for: destination)
        )
        await metadataLoad.value
    }

    private func hydrateTopicCategoryMetadata(
        for destination: CommunityTopicNavigationDestination
    ) async {
        guard loadsNativePreview, !Task.isCancelled,
              navigationPath.last == .topic(destination),
              categorySnapshotFetchedAt == nil else { return }
        if categoryTask != nil {
            // Join the publication boundary, not just the transport result.
            // Explicit Categories Retry still owns supersession/cancellation.
            await withCheckedContinuation { categoryMetadataWaiters.append($0) }
            guard !Task.isCancelled, navigationPath.last == .topic(destination),
                  categorySnapshotFetchedAt == nil, categoryState == .idle else { return }
            // A covered hub load can be cancelled when the detail appears.
            // One visible-leaf read may replace that cancelled initial load;
            // failures/cooldowns are not automatically retried in a loop.
        }
        await loadCategories()
    }

    func retryNavigationSave() {
        navigationPersistence.retrySave()
        navigationPersistenceIssue = navigationPersistence.issue
    }

    func resetSavedNavigation() {
        if navigationPersistence.resetSavedNavigation() {
            navigationPath = []
        }
        navigationPersistenceIssue = navigationPersistence.issue
    }

    func load() async {
        guard loadsNativePreview else { return }
        invalidatePromotedCategoryOpen()
        selectedSection = .latest
        selectedCategory = nil
        async let categoryLoad: Void = loadCategoriesForInitialHub()
        async let topicLoad: Void = loadTopics(feed: .latest, categoryId: nil)
        _ = await (categoryLoad, topicLoad)
    }

    private func loadCategoriesForInitialHub() async {
        if categoryTask != nil {
            // A restored topic may already own catalog hydration. Covered hub
            // startup must not supersede that read or cancel its publication.
            await withCheckedContinuation { categoryMetadataWaiters.append($0) }
            return
        }
        await loadCategories()
    }

    func showCategories() {
        guard loadsNativePreview else { return }
        invalidatePromotedCategoryOpen()
        invalidateListRequest()
        selectedSection = .categories
        unavailablePromotedCategory = nil
        topicContinuation = nil
        topicPaginationState = .idle
    }

    func showSearch() {
        guard loadsNativePreview else { return }
        invalidatePromotedCategoryOpen()
        invalidateListRequest()
        selectedSection = .search
        selectedCategory = nil
        topicContinuation = nil
        topicPaginationState = .idle
        resetVisibleTopicCount()
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = try? searchRequest(query: query, scope: selectedSearchScope)
        if restoreRetainedSearchFailure() {
            return
        }
        if let request, let snapshot = searchSnapshots[request] {
            applySearchSnapshot(snapshot)
        } else {
            searchResults = .empty(for: selectedSearchScope)
            activeSearchRequest = nil
            searchHasMoreResults = false
            searchPaginationState = .exhausted
            displayedListSource = nil
            displayedListSnapshotFetchedAt = nil
            state = .searchEmpty(query: submittedSearchQuery == query ? query : "")
        }
    }

    func showLatest() async {
        guard loadsNativePreview else { return }
        invalidatePromotedCategoryOpen()
        selectedSection = .latest
        selectedCategory = nil
        await loadTopics(feed: .latest, categoryId: nil)
    }

    func showTop(period: CommunityTopPeriod) async {
        guard loadsNativePreview else { return }
        invalidatePromotedCategoryOpen()
        selectedSection = .top
        selectedTopPeriod = period
        selectedCategory = nil
        await loadTopics(feed: .top(period), categoryId: nil)
    }

    func selectCategory(_ category: CommunityCategory) async {
        guard loadsNativePreview else { return }
        invalidatePromotedCategoryOpen()
        selectedSection = .latest
        selectedCategory = category
        unavailablePromotedCategory = nil
        await loadTopics(feed: .latest, categoryId: category.id)
    }

    func openPromotedCategory(
        _ destination: CommunityPromotedCategoryDestination
    ) async -> PromotedCategoryOpenResult {
        guard loadsNativePreview else {
            return .nativePreviewUnavailable(kind: destination.kind)
        }
        let generation = beginPromotedCategoryOpen()

        selectedSection = .categories
        selectedCategory = nil
        unavailablePromotedCategory = nil

        if categories.isEmpty {
            await loadCategories()
        }

        guard !Task.isCancelled else {
            return .cancelled(kind: destination.kind)
        }
        guard generation == promotedCategoryOpenGeneration else {
            return .superseded(kind: destination.kind)
        }
        guard categories.isEmpty == false else {
            return .categoryLoadFailed(kind: destination.kind, state: categoryState)
        }
        guard let category = destination.resolve(in: categories) else {
            unavailablePromotedCategory = destination.kind
            return .unavailable(kind: destination.kind)
        }

        selectedSection = .latest
        selectedCategory = category
        unavailablePromotedCategory = nil
        await loadTopics(feed: .latest, categoryId: category.id)
        guard !Task.isCancelled else {
            return .cancelled(kind: destination.kind)
        }
        guard generation == promotedCategoryOpenGeneration else {
            return .superseded(kind: destination.kind)
        }
        return .selected(kind: destination.kind, categoryID: category.id)
    }

    func dismissPromotedCategoryUnavailable() {
        unavailablePromotedCategory = nil
    }

    func search() async {
        guard loadsNativePreview else { return }
        invalidatePromotedCategoryOpen()
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        searchQuery = query
        selectedSection = .search
        selectedCategory = nil
        invalidateListRequest()
        let submissionGeneration = listRequestGeneration
        searchRequestGenerationInFlight = submissionGeneration
        defer {
            if searchRequestGenerationInFlight == submissionGeneration {
                searchRequestGenerationInFlight = nil
            }
        }

        guard !query.isEmpty else {
            clearSearch()
            return
        }
        clearRetainedSearchFailure()
        do {
            let request = try searchRequest(query: query, scope: selectedSearchScope)
            advancedSearchValidationMessage = nil
            await persistAdvancedSearchState()
            await performSearch(request: request)
        } catch let error as CommunityAdvancedSearchValidationError {
            advancedSearchValidationMessage = error.message
            submittedSearchQuery = query
            searchResults = .empty(for: selectedSearchScope)
            searchHasMoreResults = false
            searchPaginationState = .exhausted
            state = .searchEmpty(query: query)
        } catch {
            advancedSearchValidationMessage = DiscourseError.invalidResponse.localizedDescription
            submittedSearchQuery = query
            searchResults = .empty(for: selectedSearchScope)
            searchHasMoreResults = false
            searchPaginationState = .exhausted
            state = .searchEmpty(query: query)
        }
    }

    func selectSearchScope(_ scope: CommunitySearchScope) async {
        guard loadsNativePreview, scope != selectedSearchScope else { return }
        invalidatePromotedCategoryOpen()
        invalidateListRequest()
        let submissionGeneration = listRequestGeneration
        searchRequestGenerationInFlight = submissionGeneration
        defer {
            if searchRequestGenerationInFlight == submissionGeneration {
                searchRequestGenerationInFlight = nil
            }
        }
        selectedSection = .search
        selectedCategory = nil
        selectedSearchScope = scope
        scheduleAdvancedSearchPersistence()
        topicContinuation = nil
        topicPaginationState = .exhausted
        resetVisibleTopicCount()
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        searchQuery = query

        guard !query.isEmpty else {
            searchResults = .empty(for: scope)
            activeSearchRequest = nil
            searchHasMoreResults = false
            searchPaginationState = .exhausted
            state = .searchEmpty(query: "")
            return
        }

        let request: CommunityAdvancedSearchRequest
        do {
            request = try searchRequest(query: query, scope: scope)
            advancedSearchValidationMessage = nil
        } catch let error as CommunityAdvancedSearchValidationError {
            advancedSearchValidationMessage = error.message
            searchResults = .empty(for: scope)
            activeSearchRequest = nil
            searchHasMoreResults = false
            searchPaginationState = .exhausted
            state = .searchEmpty(query: query)
            return
        } catch {
            advancedSearchValidationMessage = DiscourseError.invalidResponse.localizedDescription
            return
        }
        if let snapshot = searchSnapshots[request] {
            applySearchSnapshot(snapshot)
            return
        }
        await persistAdvancedSearchState()
        await performSearch(request: request)
    }

    private func searchRequest(
        query: String,
        scope: CommunitySearchScope
    ) throws -> CommunityAdvancedSearchRequest {
        if scope == .topicsAndPosts {
            return try advancedSearchFilters.validatedRequest(
                query: query,
                scope: scope,
                sort: advancedSearchSort
            )
        }
        return try CommunityAdvancedSearchFilters().validatedRequest(
            query: query,
            scope: scope,
            sort: .relevance
        )
    }

    private func performSearch(request: CommunityAdvancedSearchRequest) async {
        let query = request.query
        let scope = request.scope
        let source: CommunitySnapshotSource = request.hasAdvancedFilters
            ? .advancedSearch(request)
            : .search(query: query, scope: scope)
        let retrySource = ListRetrySource.content(source)
        if searchSnapshotLookupSource == source { return }
        if let activeTask = searchTask, searchSource == source {
            _ = try? await value(of: activeTask)
            return
        }
        let generation = beginListRequest()
        searchRequestGenerationInFlight = generation
        defer {
            if searchRequestGenerationInFlight == generation {
                searchRequestGenerationInFlight = nil
            }
        }
        let preservesDisplayedContent = displaysSearchContent(for: source)
        displayedListSource = source
        if !preservesDisplayedContent { displayedListSnapshotFetchedAt = nil }
        clearRetainedSearchFailure()
        submittedSearchQuery = query
        if !preservesDisplayedContent {
            topicContinuation = nil
            topicPaginationState = .exhausted
            searchHasMoreResults = false
            searchPageNumber = 1
            searchPaginationState = .exhausted
            searchPaginationRetryDeadline = nil
            resetVisibleTopicCount()
            // The selected query owns the visible result family before persistence can
            // suspend. A matching snapshot replaces this source-correct loading state.
            searchResults = .empty(for: scope)
            state = .loading
        }
        searchSnapshotLookupSource = source
        let savedSnapshot = await storedSearchSnapshot(for: source)
        if searchSnapshotLookupSource == source { searchSnapshotLookupSource = nil }
        guard generation == listRequestGeneration else { return }
        reconcileSearchSnapshotForRefresh(
            savedSnapshot,
            source: source,
            preservesDisplayedContent: preservesDisplayedContent
        )
        guard !Task.isCancelled else {
            restoreSearchAfterCancellation(source: source)
            return
        }
        guard canStartListRequest(retrySource, at: clock.now) else {
            let secondsRemaining = listRetrySecondsRemaining(for: retrySource, at: clock.now)
            let reason = CommunityRecoveryReason.rateLimited(retryAfter: secondsRemaining)
            if let savedSnapshot {
                applySearchRecoverySnapshot(savedSnapshot, reason: reason)
            } else {
                retainSearchFailure(
                    request: request,
                    source: source,
                    state: .rateLimited(retryAfter: secondsRemaining)
                )
            }
            return
        }
        listRetryDeadlines[retrySource] = nil
        do {
            try await advancedSearchRequestRecorder?.record(request)
        } catch {
            guard generation == listRequestGeneration else { return }
            retainSearchFailure(
                request: request,
                source: source,
                state: Self.state(for: error)
            )
            return
        }
        let requestTask = Task { try await performAdvancedSearchPage(request, page: 1) }
        searchTask = requestTask
        searchSource = source
        defer {
            if generation == listRequestGeneration {
                searchTask = nil
                searchSource = nil
            }
        }
        do {
            let page = try await value(of: requestTask)
            guard generation == listRequestGeneration else { return }
            guard !Task.isCancelled else {
                restoreSearchAfterCancellation(source: source)
                return
            }
            guard page.page == 1, page.results.scope == scope else {
                if let savedSnapshot {
                    applySearchRecoverySnapshot(savedSnapshot, reason: .malformed)
                } else {
                    retainSearchFailure(
                        request: request,
                        source: source,
                        state: .malformed
                    )
                }
                return
            }
            let normalizedResults = deduplicatedSearchResults(page.results)
            let localSnapshot = SearchSnapshot(
                request: request,
                results: normalizedResults,
                page: page.page,
                hasMoreResults: page.hasMoreResults
            )
            searchSnapshots[request] = localSnapshot
            applySearchSnapshot(localSnapshot)
            let fetchedAt = clock.now
            displayedListSnapshotFetchedAt = fetchedAt
            await replaceSearchSnapshot(
                CommunitySnapshot(
                    source: source,
                    value: CommunitySearchSnapshotValue(
                        results: normalizedResults,
                        page: page.page,
                        hasMoreResults: page.hasMoreResults
                    ),
                    fetchedAt: fetchedAt
                )
            )
        } catch {
            guard generation == listRequestGeneration else { return }
            if requestTask.isCancelled || Task.isCancelled {
                restoreSearchAfterCancellation(source: source)
                return
            }
            recordListRateLimit(error, for: retrySource)
            if let savedSnapshot, let reason = Self.recoveryReason(for: error) {
                applySearchRecoverySnapshot(savedSnapshot, reason: reason)
            } else {
                retainSearchFailure(
                    request: request,
                    source: source,
                    state: Self.state(for: error)
                )
            }
        }
    }

    func clearSearch() {
        guard loadsNativePreview else { return }
        invalidatePromotedCategoryOpen()
        invalidateListRequest()
        searchQuery = ""
        googleFallbackQuery = ""
        submittedSearchQuery = ""
        clearAdvancedSearchFilters()
        searchSnapshots.removeAll()
        clearRetainedSearchFailure()
        searchResults = .empty(for: selectedSearchScope)
        activeSearchRequest = nil
        searchPageNumber = 1
        searchHasMoreResults = false
        searchPaginationState = .exhausted
        searchPaginationRetryDeadline = nil
        displayedListSource = nil
        displayedListSnapshotFetchedAt = nil
        topicContinuation = nil
        resetVisibleTopicCount()
        topicPaginationState = .exhausted
        state = .searchEmpty(query: "")
    }

    func loadMoreSearchResults() async {
        guard loadsNativePreview,
              selectedSection == .search,
              searchHasMoreResults,
              searchPaginationState != .loading,
              searchRequestGenerationInFlight == nil,
              let request = activeSearchRequest else { return }
        await loadMoreSearchResults(request: request)
    }

    private func loadMoreSearchResults(
        request: CommunityAdvancedSearchRequest
    ) async {
        if case .rateLimited = searchPaginationState,
           !canRetryMoreSearchResults(at: clock.now) {
            return
        }
        let nextPage = searchPageNumber + 1
        guard nextPage <= 10 else {
            searchHasMoreResults = false
            searchPaginationState = .exhausted
            return
        }
        let generation = listRequestGeneration
        searchPaginationState = .loading
        let requestTask = Task { try await performAdvancedSearchPage(request, page: nextPage) }
        searchPaginationTask = requestTask
        defer {
            if generation == listRequestGeneration {
                searchPaginationTask = nil
            }
        }

        do {
            try await receiveAdditionalSearchPage(
                from: requestTask,
                request: request,
                expectedPage: nextPage,
                generation: generation
            )
        } catch {
            handleSearchPaginationFailure(
                error,
                requestTask: requestTask,
                generation: generation
            )
        }
    }

    private func receiveAdditionalSearchPage(
        from requestTask: Task<CommunitySearchPage, Error>,
        request: CommunityAdvancedSearchRequest,
        expectedPage: Int,
        generation: Int
    ) async throws {
        let page = try await value(of: requestTask)
        guard generation == listRequestGeneration,
              activeSearchRequest == request,
              selectedSection == .search else { return }
        guard page.page == expectedPage, page.results.scope == request.scope else {
            throw DiscourseError.invalidResponse
        }
        let mergedResults = try mergingSearchResults(searchResults, with: page.results)
        searchResults = mergedResults
        searchPageNumber = page.page
        searchHasMoreResults = page.hasMoreResults && page.page < 10
        searchPaginationState = searchHasMoreResults ? .idle : .exhausted
        searchPaginationRetryDeadline = nil
        searchSnapshots[request] = SearchSnapshot(
            request: request,
            results: mergedResults,
            page: page.page,
            hasMoreResults: searchHasMoreResults
        )
        state = .loaded(categoryCount: categories.count, topicCount: mergedResults.count)
        await persistMergedSearchResults(mergedResults, request: request)
    }

    private func handleSearchPaginationFailure(
        _ error: Error,
        requestTask: Task<CommunitySearchPage, Error>,
        generation: Int
    ) {
        guard generation == listRequestGeneration else { return }
        if requestTask.isCancelled || Task.isCancelled {
            searchPaginationState = searchHasMoreResults ? .idle : .exhausted
            return
        }
        let failureState = Self.paginationState(for: error)
        searchPaginationState = failureState
        if case .rateLimited(let retryAfter) = failureState {
            searchPaginationRetryDeadline = clock.now.addingTimeInterval(
                TimeInterval(max(retryAfter, 0))
            )
        }
    }

    private func persistMergedSearchResults(
        _ results: CommunitySearchResults,
        request: CommunityAdvancedSearchRequest
    ) async {
        let source: CommunitySnapshotSource = request.hasAdvancedFilters
            ? .advancedSearch(request)
            : .search(query: request.query, scope: request.scope)
        let fetchedAt = displayedListSnapshotFetchedAt ?? clock.now
        await replaceSearchSnapshot(
            CommunitySnapshot(
                source: source,
                value: CommunitySearchSnapshotValue(
                    results: results,
                    page: searchPageNumber,
                    hasMoreResults: searchHasMoreResults
                ),
                fetchedAt: fetchedAt
            )
        )
    }

    func retryMoreSearchResults() async {
        guard canRetryMoreSearchResults(at: clock.now) else { return }
        await loadMoreSearchResults()
    }

    func canRetryMoreSearchResults(at date: Date) -> Bool {
        guard searchHasMoreResults, searchPaginationState != .loading else { return false }
        switch searchPaginationState {
        case .rateLimited:
            return searchPaginationRetryDeadline.map { date >= $0 } ?? true
        case .signedOut, .offline, .serverError, .permissionDenied,
             .unavailable, .malformed, .failed:
            return true
        case .idle, .loading, .exhausted:
            return false
        }
    }

    func searchRetrySecondsRemaining(at wallClockDate: Date) -> Int {
        guard let deadline = searchPaginationRetryDeadline else { return 0 }
        return max(
            Int(ceil(deadline.timeIntervalSince(retryReferenceDate(for: wallClockDate)))),
            0
        )
    }

    func searchRetrySecondsRemaining(
        at wallClockDate: Date,
        fallback: Int
    ) -> Int {
        guard searchPaginationRetryDeadline != nil else { return max(fallback, 0) }
        return searchRetrySecondsRemaining(at: wallClockDate)
    }

    func canRetryMoreSearchResults(atWallClockDate date: Date) -> Bool {
        canRetryMoreSearchResults(at: retryReferenceDate(for: date))
    }

    func loadMoreTopicsIfNeeded(afterDisplaying topicID: Int) {
        guard topicPaginationState == .idle,
              visibleTopics.last?.id == topicID,
              automaticPaginationTask == nil else { return }
        automaticPaginationGeneration += 1
        let generation = automaticPaginationGeneration
        automaticPaginationTask = Task { [weak self] in
            guard let self else { return }
            await self.loadMoreTopics()
            self.finishAutomaticPagination(generation: generation)
        }
    }

    func loadMoreTopics() async {
        guard loadsNativePreview else { return }
        guard displayedListSource.map({ !quarantinedTopicPaginationSources.contains($0) })
            ?? true else { return }
        guard hasMoreTopics else { return }
        guard topicPaginationState != .loading else { return }
        if topicPaginationState != .idle,
           !canRetryMoreTopics(at: clock.now) {
            return
        }

        if visibleTopicCount < topicSource.count {
            visibleTopicCount = min(visibleTopicCount + topicPageSize, topicSource.count)
            updateTopicPaginationState()
            return
        }

        guard selectedSection != .search, let continuation = topicContinuation else {
            topicPaginationState = .exhausted
            return
        }

        let generation = listRequestGeneration
        let feed = currentTopicFeed
        let categoryId = selectedCategory?.id
        topicPaginationState = .loading
        paginationRetryDeadline = nil
        let requestTask = Task {
            try await repository.fetchTopicPage(
                feed: feed,
                categoryId: categoryId,
                continuation: continuation
            )
        }
        paginationTask = requestTask
        defer {
            if generation == listRequestGeneration { paginationTask = nil }
        }
        do {
            let page = try await value(of: requestTask)
            guard generation == listRequestGeneration else { return }
            guard !Task.isCancelled else {
                topicPaginationState = hasMoreTopics ? .idle : .exhausted
                return
            }
            topics = merging(topics, with: page.topics, by: \.id)
            visibleTopicCount = topics.count
            topicContinuation = page.continuation == continuation ? nil : page.continuation
            feedPaginationRevision += 1
            switch state {
            case .stale(_, _, let fetchedAt, let reason):
                state = .stale(
                    categoryCount: categories.count,
                    topicCount: topics.count,
                    fetchedAt: fetchedAt,
                    reason: reason
                )
            default:
                state = topics.isEmpty
                    ? .empty
                    : .loaded(categoryCount: categories.count, topicCount: topics.count)
            }
            let source = CommunitySnapshotSource.feed(feed, categoryID: categoryId)
            topicPaginationRetryDeadlines[source] = nil
            listRetryDeadlines[.content(source)] = nil
            let fetchedAt = displayedListSnapshotFetchedAt ?? clock.now
            await replaceFeedSnapshot(
                CommunitySnapshot(
                    source: source,
                    value: CommunityTopicPage(
                        topics: topics,
                        continuation: topicContinuation
                    ),
                    fetchedAt: fetchedAt
                )
            )
            await clearTopicPaginationRecovery(for: source)
            guard generation == listRequestGeneration,
                  displayedListSource == source else { return }
            updateTopicPaginationState(ignoringActiveRequest: true)
        } catch {
            guard generation == listRequestGeneration else { return }
            if requestTask.isCancelled || Task.isCancelled {
                topicPaginationState = hasMoreTopics ? .idle : .exhausted
                return
            }
            let failureState = Self.paginationState(for: error)
            topicPaginationState = failureState
            if case .rateLimited(let retryAfter) = failureState {
                let deadline = clock.now.addingTimeInterval(TimeInterval(max(retryAfter, 0)))
                let source = CommunitySnapshotSource.feed(feed, categoryID: categoryId)
                topicPaginationRetryDeadlines[source] = deadline
                listRetryDeadlines[.content(source)] = deadline
                paginationRetryDeadline = deadline
                await persistTopicPaginationRecovery(
                    source: source,
                    orderedTopicIDs: topics.map(\.id),
                    continuation: continuation,
                    retryDeadline: deadline
                )
            }
        }
    }

    func retryMoreTopics() async {
        guard canRetryMoreTopics(at: clock.now) else { return }
        await loadMoreTopics()
    }

    func canRetryMoreTopics(at date: Date) -> Bool {
        guard displayedListSource.map({ !quarantinedTopicPaginationSources.contains($0) })
            ?? true else { return false }
        guard hasMoreTopics, topicPaginationState != .loading else { return false }
        switch topicPaginationState {
        case .rateLimited:
            return paginationRetryDeadline.map { date >= $0 } ?? true
        case .signedOut, .offline, .serverError, .permissionDenied,
             .unavailable, .malformed, .failed:
            return true
        case .idle, .exhausted, .loading:
            return false
        }
    }

    func retry() async {
        guard loadsNativePreview else { return }
        switch selectedSection {
        case .latest:
            await loadTopics(feed: .latest, categoryId: selectedCategory?.id)
        case .top:
            await loadTopics(feed: .top(selectedTopPeriod), categoryId: nil)
        case .categories:
            await loadCategories()
        case .search:
            if let failedSearchRequest,
               failedSearchRequest.request.scope == selectedSearchScope {
                invalidateListRequest()
                let submissionGeneration = listRequestGeneration
                searchRequestGenerationInFlight = submissionGeneration
                defer {
                    if searchRequestGenerationInFlight == submissionGeneration {
                        searchRequestGenerationInFlight = nil
                    }
                }
                searchQuery = failedSearchRequest.request.query
                if failedSearchRequest.request.scope == .topicsAndPosts {
                    restoreAdvancedSearchDraft(from: failedSearchRequest.request)
                }
                advancedSearchValidationMessage = nil
                await persistAdvancedSearchState()
                await performSearch(request: failedSearchRequest.request)
            } else {
                await search()
            }
        }
    }

    func loadTopic(id: Int) async {
        await loadTopic(id: id, filter: .all)
    }

    func loadTopic(
        id: Int,
        filter: CommunityTopicPostFilter
    ) async {
        guard loadsNativePreview else { return }
        let source = CommunitySnapshotSource.topic(id: id)
        let usesOrdinarySnapshot = filter == .all
        let projectionRequest = TopicProjectionRequest(topicID: id, filter: filter)
        guard canRetryTopic(id: id, filter: filter, at: clock.now) else {
            // A retained destination may become visible while another topic request
            // is still in flight. Invalidate that request before publishing this
            // blocked destination so its eventual response cannot leak across Back.
            _ = beginTopicRequest()
            topicRetryDeadline = topicRetryDeadlines[projectionRequest]
            let replacesAnotherTopic = displayedTopicSource != source
            displayedTopicSource = source
            displayedTopicFilter = nil
            displayedTopicSnapshotFetchedAt = nil
            topicDetailState = .rateLimited(
                retryAfter: topicRetrySecondsRemaining(at: clock.now)
            )
            postPaginationState = .exhausted
            if replacesAnotherTopic {
                replyDraft = ""
                replyDraftTopicID = nil
                replyDestinationPostNumber = nil
                replyMutationState = .idle
                postActionStates = [:]
                restoredPostRecords = [:]
            }
            return
        }
        if usesOrdinarySnapshot, topicSnapshotLookupSource == source { return }
        if let activeTask = topicDetailTask,
           topicDetailSource == source,
           topicDetailFilter == filter {
            _ = try? await value(of: activeTask)
            return
        }
        let generation = beginTopicRequest()
        topicRetryDeadlines[projectionRequest] = nil
        topicRetryDeadline = nil
        let preservesTopicInteraction = displaysTopicContent(for: source)
        let preservesDisplayedContent = usesOrdinarySnapshot
            && displayedTopicFilter == .all
            && displaysTopicContent(for: source)
        displayedTopicSource = source
        if !preservesDisplayedContent { displayedTopicSnapshotFetchedAt = nil }
        if !preservesDisplayedContent {
            // Never render the previously opened topic beneath a newly selected title
            // while the feature-local store resolves the exact-source snapshot.
            topicDetailState = .loading
            displayedTopicFilter = nil
            if !preservesTopicInteraction {
                replyDraft = ""
                replyDraftTopicID = nil
                replyDestinationPostNumber = nil
                replyMutationState = .idle
                postActionStates = [:]
                restoredPostRecords = [:]
            }
        }
        let savedSnapshot: CommunitySnapshot<CommunityTopicDetail>?
        if usesOrdinarySnapshot {
            topicSnapshotLookupSource = source
            savedSnapshot = await storedTopicSnapshot(for: source)
        } else {
            savedSnapshot = nil
        }
        let pendingState = await pendingMutationStore?.pendingMutationState()
            ?? .records([])
        if topicSnapshotLookupSource == source { topicSnapshotLookupSource = nil }
        guard generation == topicRequestGeneration else { return }
        let pendingRecords: [CommunityPendingMutationRecord]
        switch pendingState {
        case .records(let records):
            pendingRecords = records
        case .quarantined:
            pendingRecords = []
            presentPendingMutationRecovery()
        }
        // Restore durable uncertainty before any cached or stale body can expose an
        // apparently idle action. Later post pages consult the same post-ID map.
        restorePendingMutations(pendingRecords, topicID: id)
        reconcileTopicSnapshotForRefresh(
            savedSnapshot,
            source: source,
            preservesDisplayedContent: preservesDisplayedContent
        )
        guard !Task.isCancelled else {
            restoreTopicAfterCancellation(source: source)
            return
        }
        let paginationRevisionAtRequestStart = postPaginationRevision
        let postIDsAtRequestStart = Set(topicDetail?.posts.map(\.id) ?? [])
        let requestTask = Task { try await fetchTopic(id: id, filter: filter) }
        topicDetailTask = requestTask
        topicDetailSource = source
        topicDetailFilter = filter
        defer {
            if generation == topicRequestGeneration {
                topicDetailTask = nil
                topicDetailSource = nil
                topicDetailFilter = nil
            }
        }
        do {
            let detail = try await value(of: requestTask)
            guard generation == topicRequestGeneration else { return }
            guard !Task.isCancelled else {
                restoreTopicAfterCancellation(source: source)
                return
            }
            guard detail.topic.id == id else {
                if let savedSnapshot {
                    applyTopicRecoveryPreservingCurrentContent(
                        source: source,
                        fallback: savedSnapshot,
                        reason: .malformed
                    )
                } else {
                    topicDetailState = .malformed
                }
                return
            }
            let resolvedDetail = usesOrdinarySnapshot
                ? reconciledTopicRefreshDetail(
                    detail,
                    source: source,
                    paginationRevisionAtRequestStart: paginationRevisionAtRequestStart,
                    postIDsAtRequestStart: postIDsAtRequestStart
                )
                : detail
            topicDetailState = .loaded(resolvedDetail)
            displayedTopicFilter = filter
            visiblePostCount = min(
                postPaginationRevision == paginationRevisionAtRequestStart
                    ? postPageSize
                    : max(visiblePostCount, postPageSize),
                contiguousPosts(in: resolvedDetail).count
            )
            updatePostPaginationState()
            let fetchedAt = clock.now
            if usesOrdinarySnapshot {
                displayedTopicSnapshotFetchedAt = fetchedAt
                await replaceTopicSnapshot(
                    CommunitySnapshot(source: source, value: resolvedDetail, fetchedAt: fetchedAt)
                )
            } else {
                displayedTopicSnapshotFetchedAt = nil
            }
            guard generation == topicRequestGeneration else { return }
        } catch {
            guard generation == topicRequestGeneration else { return }
            if requestTask.isCancelled || Task.isCancelled {
                restoreTopicAfterCancellation(source: source)
                return
            }
            if let discourseError = error as? DiscourseError,
               case .rateLimited(let retryAfter) = discourseError {
                let deadline = clock.now.addingTimeInterval(
                    TimeInterval(max(retryAfter, 0))
                )
                topicRetryDeadlines[projectionRequest] = deadline
                topicRetryDeadline = deadline
            }
            if let savedSnapshot, let reason = Self.recoveryReason(for: error) {
                applyTopicRecoveryPreservingCurrentContent(
                    source: source,
                    fallback: savedSnapshot,
                    reason: reason
                )
            } else {
                topicDetailState = Self.topicState(for: error)
            }
        }
    }

    private func fetchTopic(
        id: Int,
        filter: CommunityTopicPostFilter
    ) async throws -> CommunityTopicDetail {
        if filter == .all {
            return try await repository.fetchTopic(id: id)
        }
        guard let filteringRepository = repository as? any CommunityTopicFilteringRepositoryProtocol else {
            throw DiscourseError.invalidResponse
        }
        return try await filteringRepository.fetchTopic(id: id, filter: filter)
    }

    func canRetryTopic(
        id: Int,
        filter: CommunityTopicPostFilter,
        at date: Date
    ) -> Bool {
        let request = TopicProjectionRequest(topicID: id, filter: filter)
        guard let deadline = topicRetryDeadlines[request] else {
            return true
        }
        return date >= deadline
    }

    func topicRetrySecondsRemaining(at date: Date) -> Int {
        guard let deadline = topicRetryDeadline else { return 0 }
        return max(Int(ceil(deadline.timeIntervalSince(retryReferenceDate(for: date)))), 0)
    }

    func canRetryTopic(
        id: Int,
        filter: CommunityTopicPostFilter,
        atWallClockDate date: Date
    ) -> Bool {
        canRetryTopic(id: id, filter: filter, at: retryReferenceDate(for: date))
    }

    func loadMorePosts() async {
        guard loadsNativePreview else { return }
        guard hasMorePosts, let topicDetail else { return }
        guard postPaginationState != .loading else { return }
        if postPaginationState != .idle,
           !canRetryMorePosts(at: clock.now) {
            return
        }

        let contiguousPostCount = contiguousPosts(in: topicDetail).count
        if visiblePostCount < contiguousPostCount {
            visiblePostCount = min(visiblePostCount + postPageSize, contiguousPostCount)
            updatePostPaginationState()
            return
        }

        let requestedPostIDs = Array(missingPostIDs(in: topicDetail).prefix(postPageSize))
        guard !requestedPostIDs.isEmpty else {
            postPaginationState = .exhausted
            return
        }

        let generation = topicRequestGeneration
        let topicID = topicDetail.topic.id
        postPaginationState = .loading
        postPaginationRetryDeadline = nil
        let requestTask = Task {
            try await repository.fetchTopicPosts(topicID: topicID, postIDs: requestedPostIDs)
        }
        postPaginationTask = requestTask
        defer {
            if generation == topicRequestGeneration { postPaginationTask = nil }
        }

        do {
            let incomingPosts = try await value(of: requestTask)
            guard generation == topicRequestGeneration, !Task.isCancelled else { return }
            let currentDetail: CommunityTopicDetail
            let staleRecovery: (fetchedAt: Date, reason: CommunityRecoveryReason)?
            switch topicDetailState {
            case .loaded(let detail):
                currentDetail = detail
                staleRecovery = nil
            case .stale(let detail, let fetchedAt, let reason):
                currentDetail = detail
                staleRecovery = (fetchedAt: fetchedAt, reason: reason)
            default:
                return
            }
            guard currentDetail.topic.id == topicID else { return }
            let requestedIDs = Set(requestedPostIDs)
            let canonicalPostIDs = Set(currentDetail.orderedPostIDs)
            let acceptedPosts = deduplicated(
                incomingPosts.filter {
                    requestedIDs.contains($0.id) && canonicalPostIDs.contains($0.id)
                },
                by: \.id
            )
            guard !acceptedPosts.isEmpty else {
                if requestedIDs.isDisjoint(with: canonicalPostIDs) {
                    updatePostPaginationState(ignoringActiveRequest: true)
                } else {
                    postPaginationState = .failed("No additional posts were returned.")
                }
                return
            }

            let mergedPosts = merging(currentDetail.posts, with: acceptedPosts, by: \.id)
            let mergedDetail = CommunityTopicDetail(
                topic: currentDetail.topic,
                posts: mergedPosts,
                orderedPostIDs: currentDetail.orderedPostIDs,
                canReply: currentDetail.canReply,
                canEditMetadata: currentDetail.canEditMetadata,
                relatedTopics: currentDetail.relatedTopics
            )
            if let staleRecovery {
                topicDetailState = .stale(
                    detail: mergedDetail,
                    fetchedAt: staleRecovery.fetchedAt,
                    reason: staleRecovery.reason
                )
            } else {
                topicDetailState = .loaded(mergedDetail)
            }
            postPaginationRevision += 1
            visiblePostCount = min(
                visiblePostCount + postPageSize,
                contiguousPosts(in: mergedDetail).count
            )
            let source = CommunitySnapshotSource.topic(id: topicID)
            let fetchedAt = displayedTopicSnapshotFetchedAt ?? clock.now
            await replaceTopicSnapshot(
                CommunitySnapshot(source: source, value: mergedDetail, fetchedAt: fetchedAt)
            )
            guard generation == topicRequestGeneration,
                  displayedTopicSource == source else { return }
            updatePostPaginationState(ignoringActiveRequest: true)
        } catch {
            guard generation == topicRequestGeneration else { return }
            if requestTask.isCancelled || Task.isCancelled {
                postPaginationState = hasMorePosts ? .idle : .exhausted
                return
            }
            let failureState = Self.paginationState(for: error)
            postPaginationState = failureState
            if case .rateLimited(let retryAfter) = failureState {
                postPaginationRetryDeadline = clock.now.addingTimeInterval(
                    TimeInterval(max(retryAfter, 0))
                )
            }
        }
    }

    func preparePostNavigation(
        topicID: Int,
        postNumber: Int
    ) async -> PostNavigationOutcome {
        guard postNumber > 0,
              topicDetail?.topic.id == topicID else {
            return .unavailable(postNumber: postNumber)
        }

        while true {
            if visiblePosts.contains(where: { $0.postNumber == postNumber }) {
                return .ready(anchor: CommunityTopicNavigationAnchor.post(postNumber))
            }
            guard hasMorePosts else {
                return .unavailable(postNumber: postNumber)
            }

            let previousVisibleCount = visiblePosts.count
            let previousLoadedCount = topicDetail?.posts.count ?? 0
            await loadMorePosts()

            if visiblePosts.contains(where: { $0.postNumber == postNumber }) {
                return .ready(anchor: CommunityTopicNavigationAnchor.post(postNumber))
            }
            switch postPaginationState {
            case .signedOut, .offline, .serverError, .rateLimited,
                 .permissionDenied, .unavailable, .malformed, .failed:
                return .retryable(
                    postNumber: postNumber,
                    paginationState: postPaginationState
                )
            case .idle, .loading, .exhausted:
                break
            }

            let madeProgress = visiblePosts.count > previousVisibleCount
                || (topicDetail?.posts.count ?? 0) > previousLoadedCount
            guard madeProgress else {
                return .unavailable(postNumber: postNumber)
            }
        }
    }

    func retryMorePosts() async {
        guard canRetryMorePosts(at: clock.now) else { return }
        await loadMorePosts()
    }

    func canRetryMorePosts(at date: Date) -> Bool {
        guard hasMorePosts, postPaginationState != .loading else { return false }
        switch postPaginationState {
        case .rateLimited:
            return postPaginationRetryDeadline.map { date >= $0 } ?? true
        case .signedOut, .offline, .serverError, .permissionDenied,
             .unavailable, .malformed, .failed:
            return true
        case .idle, .exhausted, .loading:
            return false
        }
    }

    var canRetryMorePostsNow: Bool {
        canRetryMorePosts(at: clock.now)
    }

    func postRetrySecondsRemaining(at date: Date) -> Int {
        guard let deadline = postPaginationRetryDeadline else { return 0 }
        return max(Int(ceil(deadline.timeIntervalSince(retryReferenceDate(for: date)))), 0)
    }

    func canRetryMorePosts(atWallClockDate date: Date) -> Bool {
        canRetryMorePosts(at: retryReferenceDate(for: date))
    }

    private var topicSource: [CommunityTopic] {
        guard selectedSection == .search else { return topics }
        var seen = Set<Int>()
        return topicPostSearchResults.map(\.topic).filter { seen.insert($0.id).inserted }
    }

    private var currentTopicFeed: CommunityTopicFeed {
        selectedSection == .top ? .top(selectedTopPeriod) : .latest
    }

    private func loadTopics(feed: CommunityTopicFeed, categoryId: Int?) async {
        guard loadsNativePreview else { return }
        let source = CommunitySnapshotSource.feed(feed, categoryID: categoryId)
        let retrySource = ListRetrySource.content(source)
        if feedSnapshotLookupSource == source { return }
        if let activeTask = topicPageTask, topicPageSource == source {
            _ = try? await value(of: activeTask)
            return
        }
        let generation = beginListRequest()
        paginationRetryDeadline = topicPaginationRetryDeadlines[source]
        let preservesDisplayedContent = displaysFeedContent(for: source)
        displayedListSource = source
        if !preservesDisplayedContent { displayedListSnapshotFetchedAt = nil }
        if !preservesDisplayedContent {
            topicContinuation = nil
            resetVisibleTopicCount()
            topicPaginationState = .idle
            paginationRetryDeadline = nil
            // Source selection is synchronous from the user's perspective. Clear rows
            // from the previous feed before an exact-source cache lookup can suspend.
            state = .loading
            topics = []
        }
        feedSnapshotLookupSource = source
        let savedSnapshot = await storedFeedSnapshot(for: source)
        let feedRateLimitRevision = await restoreFeedRateLimitRecovery(
            for: source,
            at: clock.now,
            generation: generation
        )
        let restoredPaginationRecovery = await restorePersistedTopicPaginationRecovery(
            for: source,
            snapshot: savedSnapshot,
            at: clock.now
        )
        if feedSnapshotLookupSource == source { feedSnapshotLookupSource = nil }
        guard generation == listRequestGeneration else { return }
        reconcileFeedSnapshotForRefresh(
            savedSnapshot,
            source: source,
            preservesDisplayedContent: preservesDisplayedContent
        )
        if restoredPaginationRecovery == .quarantined {
            topicPaginationRetryDeadlines[source] = nil
            listRetryDeadlines[retrySource] = nil
            paginationRetryDeadline = nil
            if let savedSnapshot {
                applyFeedRecoveryPreservingCurrentContent(
                    source: source,
                    fallback: savedSnapshot,
                    reason: .malformed
                )
            } else {
                state = .malformed
            }
            topicPaginationState = .failed(
                "Saved pagination recovery could not be validated."
            )
            return
        }
        if restoredPaginationRecovery == .restored,
           let deadline = topicPaginationRetryDeadlines[source],
           deadline <= clock.now {
            paginationRetryDeadline = deadline
            topicPaginationState = .rateLimited(retryAfter: 0)
            if let savedSnapshot {
                applyFeedRecoveryPreservingCurrentContent(
                    source: source,
                    fallback: savedSnapshot,
                    reason: .rateLimited(retryAfter: 0)
                )
            }
            return
        }
        restoreTopicPaginationRateLimit(for: source, at: clock.now)
        guard !Task.isCancelled else {
            restoreFeedAfterCancellation(source: source)
            return
        }
        guard canStartListRequest(retrySource, at: clock.now) else {
            let secondsRemaining = listRetrySecondsRemaining(for: retrySource, at: clock.now)
            let reason = CommunityRecoveryReason.rateLimited(retryAfter: secondsRemaining)
            if let savedSnapshot {
                applyFeedRecoveryPreservingCurrentContent(
                    source: source,
                    fallback: savedSnapshot,
                    reason: reason
                )
            } else {
                state = .rateLimited(retryAfter: secondsRemaining)
            }
            return
        }
        listRetryDeadlines[retrySource] = nil
        let paginationRevisionAtRequestStart = feedPaginationRevision
        let topicIDsAtRequestStart = Set(topics.map(\.id))
        let requestTask = Task {
            try await repository.fetchTopicPage(
                feed: feed,
                categoryId: categoryId,
                continuation: nil
            )
        }
        topicPageTask = requestTask
        topicPageSource = source
        defer {
            if generation == listRequestGeneration {
                topicPageTask = nil
                topicPageSource = nil
            }
        }
        do {
            let page = try await value(of: requestTask)
            guard generation == listRequestGeneration else { return }
            guard !Task.isCancelled else {
                restoreFeedAfterCancellation(source: source)
                return
            }
            let normalizedPage = CommunityTopicPage(
                topics: deduplicated(page.topics, by: \.id),
                continuation: page.continuation
            )
            let resolvedPage = reconciledFeedRefreshPage(
                normalizedPage,
                source: source,
                paginationRevisionAtRequestStart: paginationRevisionAtRequestStart,
                topicIDsAtRequestStart: topicIDsAtRequestStart
            )
            let reconciledVisibleCount = visibleTopicCount
            applyFeedPage(resolvedPage)
            if feedPaginationRevision != paginationRevisionAtRequestStart {
                visibleTopicCount = min(
                    max(reconciledVisibleCount, topicPageSize),
                    resolvedPage.topics.count
                )
                updateTopicPaginationState()
            }
            let fetchedAt = clock.now
            displayedListSnapshotFetchedAt = fetchedAt
            await replaceFeedSnapshot(
                CommunitySnapshot(source: source, value: resolvedPage, fetchedAt: fetchedAt)
            )
            await clearFeedRateLimitRecovery(
                for: source,
                startingAt: feedRateLimitRevision,
                generation: generation
            )
            await clearTopicPaginationRecovery(for: source)
        } catch {
            guard generation == listRequestGeneration else { return }
            if requestTask.isCancelled || Task.isCancelled {
                restoreFeedAfterCancellation(source: source)
                return
            }
            if case DiscourseError.rateLimited(let retryAfter) = error {
                let deadline = clock.now.addingTimeInterval(
                    TimeInterval(max(retryAfter, 0))
                )
                let accepted = await persistFeedRateLimitRecovery(
                    source: source,
                    retryDeadline: deadline,
                    startingAt: feedRateLimitRevision,
                    generation: generation
                )
                guard generation == listRequestGeneration,
                      !Task.isCancelled else { return }
                guard accepted else { return }
                listRetryDeadlines[retrySource] = deadline
            } else {
                recordListRateLimit(error, for: retrySource)
            }
            if let savedSnapshot, let reason = Self.recoveryReason(for: error) {
                applyFeedRecoveryPreservingCurrentContent(
                    source: source,
                    fallback: savedSnapshot,
                    reason: reason
                )
            } else {
                state = Self.state(for: error)
            }
        }
    }

    private func loadCategories() async {
        guard loadsNativePreview else { return }
        let retrySource = ListRetrySource.categories
        guard canStartListRequest(retrySource, at: clock.now) else { return }
        listRetryDeadlines[retrySource] = nil
        let generation = beginCategoryRequest()
        if !categories.isEmpty, let fetchedAt = categorySnapshotFetchedAt {
            categoryState = .stale(
                categoryCount: categories.count,
                topicCount: 0,
                fetchedAt: fetchedAt,
                reason: .refreshing
            )
        } else {
            categoryState = .loading
        }
        let requestTask = Task { try await repository.fetchCategories() }
        categoryTask = requestTask
        defer {
            if generation == categoryRequestGeneration {
                categoryTask = nil
                let waiters = categoryMetadataWaiters
                categoryMetadataWaiters.removeAll()
                waiters.forEach { $0.resume() }
            }
        }
        do {
            let result = try await value(of: requestTask)
            guard generation == categoryRequestGeneration else { return }
            guard !requestTask.isCancelled, !Task.isCancelled else {
                categoryState = stableCategoryState
                return
            }
            categories = deduplicated(result, by: \.id)
            categorySnapshotFetchedAt = clock.now
            if let selectedCategory {
                self.selectedCategory = categories.first { $0.id == selectedCategory.id }
            }
            let nextState: State = categories.isEmpty
                ? .empty
                : .loaded(categoryCount: categories.count, topicCount: 0)
            categoryState = nextState
            stableCategoryState = nextState
            updateCategoryCountInTopicState()
        } catch {
            guard generation == categoryRequestGeneration else { return }
            guard !(error is CancellationError),
                  !requestTask.isCancelled,
                  !Task.isCancelled else {
                categoryState = stableCategoryState
                return
            }
            recordListRateLimit(error, for: retrySource)
            let nextState: State
            if !categories.isEmpty,
               let fetchedAt = categorySnapshotFetchedAt,
               let reason = Self.recoveryReason(for: error) {
                nextState = .stale(
                    categoryCount: categories.count,
                    topicCount: 0,
                    fetchedAt: fetchedAt,
                    reason: reason
                )
            } else {
                nextState = Self.state(for: error)
            }
            categoryState = nextState
            stableCategoryState = nextState
        }
    }

    private func storedFeedSnapshot(
        for source: CommunitySnapshotSource
    ) async -> CommunitySnapshot<CommunityTopicPage>? {
        guard let snapshotStore, let snapshotPartition else { return nil }
        return await snapshotStore.feedSnapshot(for: source, in: snapshotPartition)
    }

    private func replaceFeedSnapshot(_ snapshot: CommunitySnapshot<CommunityTopicPage>) async {
        guard let snapshotStore, let snapshotPartition else { return }
        await snapshotStore.replaceFeedSnapshot(snapshot, in: snapshotPartition)
    }

    private func restorePersistedTopicPaginationRecovery(
        for source: CommunitySnapshotSource,
        snapshot: CommunitySnapshot<CommunityTopicPage>?,
        at date: Date
    ) async -> TopicPaginationRecoveryRestoration {
        guard let topicPaginationRecoveryStore,
              let topicPaginationRecoveryScope,
              let recoverySource = CommunityFeedRecoverySource(source) else { return .none }
        let result = await topicPaginationRecoveryStore.recovery(
            for: topicPaginationRecoveryScope,
            source: recoverySource
        )
        guard case .recovery(let recovery) = result else {
            if result == .quarantined {
                quarantinedTopicPaginationSources.insert(source)
                return .quarantined
            }
            quarantinedTopicPaginationSources.remove(source)
            return .none
        }
        quarantinedTopicPaginationSources.remove(source)
        guard recovery.version == CommunityTopicPaginationRecovery.currentVersion,
              recovery.scope == topicPaginationRecoveryScope,
              recovery.source == recoverySource,
              recovery.retryDeadline >= date,
              let snapshot,
              snapshot.source == source,
              snapshot.value.topics.map(\.id) == recovery.orderedTopicIDs,
              snapshot.value.continuation == recovery.continuation else {
            await topicPaginationRecoveryStore.clear(
                scope: topicPaginationRecoveryScope,
                source: recoverySource
            )
            return .none
        }
        topicPaginationRetryDeadlines[source] = recovery.retryDeadline
        listRetryDeadlines[.content(source)] = recovery.retryDeadline
        return .restored
    }

    private func restoreFeedRateLimitRecovery(
        for source: CommunitySnapshotSource,
        at date: Date,
        generation: Int
    ) async -> UInt64? {
        guard let feedRateLimitRecoveryStore,
              let topicPaginationRecoveryScope,
              let recoverySource = CommunityFeedRecoverySource(source) else { return nil }
        let snapshot = await feedRateLimitRecoveryStore.snapshot(
            for: topicPaginationRecoveryScope,
            source: recoverySource
        )
        guard generation == listRequestGeneration,
              !Task.isCancelled else { return nil }
        if snapshot.revision >= UInt64.max - 1 {
            guard let recovery = snapshot.recovery,
                  recovery.version == CommunityFeedRateLimitRecovery.currentVersion,
                  recovery.scope == topicPaginationRecoveryScope,
                  recovery.source == recoverySource,
                  recovery.retryDeadline.timeIntervalSinceReferenceDate.isFinite,
                  recovery.retryDeadline > date else { return nil }
            listRetryDeadlines[.content(source)] = recovery.retryDeadline
            return nil
        }
        guard let recovery = snapshot.recovery else { return snapshot.revision }
        guard
              recovery.version == CommunityFeedRateLimitRecovery.currentVersion,
              recovery.scope == topicPaginationRecoveryScope,
              recovery.source == recoverySource,
              recovery.retryDeadline.timeIntervalSinceReferenceDate.isFinite else {
            return snapshot.revision
        }
        guard recovery.retryDeadline > date else {
            await clearFeedRateLimitRecovery(
                for: source,
                startingAt: snapshot.revision,
                generation: generation
            )
            return nil
        }
        listRetryDeadlines[.content(source)] = recovery.retryDeadline
        return snapshot.revision
    }

    private func persistFeedRateLimitRecovery(
        source: CommunitySnapshotSource,
        retryDeadline: Date,
        startingAt initialRevision: UInt64?,
        generation: Int
    ) async -> Bool {
        guard generation == listRequestGeneration, !Task.isCancelled else { return false }
        guard let feedRateLimitRecoveryStore,
              let topicPaginationRecoveryScope,
              let recoverySource = CommunityFeedRecoverySource(source) else { return true }
        let recovery = CommunityFeedRateLimitRecovery(
            version: CommunityFeedRateLimitRecovery.currentVersion,
            scope: topicPaginationRecoveryScope,
            source: recoverySource,
            retryDeadline: retryDeadline
        )
        var revision = initialRevision
        while generation == listRequestGeneration, !Task.isCancelled {
            if revision == nil {
                let latest = await feedRateLimitRecoveryStore.snapshot(
                    for: topicPaginationRecoveryScope,
                    source: recoverySource
                )
                guard latest.revision < UInt64.max - 1 else { return true }
                revision = latest.revision
                guard generation == listRequestGeneration, !Task.isCancelled else { return false }
            }
            guard let expectedRevision = revision else { return false }
            if await feedRateLimitRecoveryStore.replace(
                recovery,
                ifRevision: expectedRevision
            ) {
                return true
            }
            guard generation == listRequestGeneration, !Task.isCancelled else { return false }
            revision = nil
        }
        return false
    }

    private func clearFeedRateLimitRecovery(
        for source: CommunitySnapshotSource,
        startingAt initialRevision: UInt64?,
        generation: Int
    ) async {
        guard generation == listRequestGeneration, !Task.isCancelled else { return }
        guard let feedRateLimitRecoveryStore,
              let topicPaginationRecoveryScope,
              let recoverySource = CommunityFeedRecoverySource(source) else {
            listRetryDeadlines[.content(source)] = nil
            return
        }
        var revision = initialRevision
        while generation == listRequestGeneration, !Task.isCancelled {
            if revision == nil {
                let latest = await feedRateLimitRecoveryStore.snapshot(
                    for: topicPaginationRecoveryScope,
                    source: recoverySource
                )
                guard latest.revision < UInt64.max - 1 else {
                    listRetryDeadlines[.content(source)] = nil
                    return
                }
                revision = latest.revision
                guard generation == listRequestGeneration, !Task.isCancelled else { return }
            }
            guard let expectedRevision = revision else { return }
            if await feedRateLimitRecoveryStore.clear(
                scope: topicPaginationRecoveryScope,
                source: recoverySource,
                ifRevision: expectedRevision
            ) {
                guard generation == listRequestGeneration,
                      !Task.isCancelled else { return }
                listRetryDeadlines[.content(source)] = nil
                return
            }
            guard generation == listRequestGeneration, !Task.isCancelled else { return }
            revision = nil
        }
    }

    private func persistTopicPaginationRecovery(
        source: CommunitySnapshotSource,
        orderedTopicIDs: [Int],
        continuation: CommunityPageContinuation,
        retryDeadline: Date
    ) async {
        guard let topicPaginationRecoveryStore,
              let topicPaginationRecoveryScope,
              let recoverySource = CommunityFeedRecoverySource(source),
              !orderedTopicIDs.isEmpty else { return }
        await topicPaginationRecoveryStore.replace(
            CommunityTopicPaginationRecovery(
                version: CommunityTopicPaginationRecovery.currentVersion,
                scope: topicPaginationRecoveryScope,
                source: recoverySource,
                orderedTopicIDs: orderedTopicIDs,
                continuation: continuation,
                retryDeadline: retryDeadline
            )
        )
    }

    private func clearTopicPaginationRecovery(for source: CommunitySnapshotSource) async {
        guard let topicPaginationRecoveryStore,
              let topicPaginationRecoveryScope,
              let recoverySource = CommunityFeedRecoverySource(source) else { return }
        await topicPaginationRecoveryStore.clear(
            scope: topicPaginationRecoveryScope,
            source: recoverySource
        )
    }

    private func storedSearchSnapshot(
        for source: CommunitySnapshotSource
    ) async -> CommunitySnapshot<CommunitySearchSnapshotValue>? {
        guard let snapshotStore, let snapshotPartition else { return nil }
        return await snapshotStore.searchSnapshot(for: source, in: snapshotPartition)
    }

    private func replaceSearchSnapshot(
        _ snapshot: CommunitySnapshot<CommunitySearchSnapshotValue>
    ) async {
        guard let snapshotStore, let snapshotPartition else { return }
        await snapshotStore.replaceSearchSnapshot(snapshot, in: snapshotPartition)
    }

    private func storedTopicSnapshot(
        for source: CommunitySnapshotSource
    ) async -> CommunitySnapshot<CommunityTopicDetail>? {
        guard let snapshotStore, let snapshotPartition else { return nil }
        return await snapshotStore.topicSnapshot(for: source, in: snapshotPartition)
    }

    private func replaceTopicSnapshot(_ snapshot: CommunitySnapshot<CommunityTopicDetail>) async {
        guard let snapshotStore, let snapshotPartition else { return }
        await snapshotStore.replaceTopicSnapshot(snapshot, in: snapshotPartition)
    }

    private func applyFeedPage(_ page: CommunityTopicPage) {
        topics = page.topics
        topicContinuation = page.continuation
        resetVisibleTopicCount()
        state = topics.isEmpty
            ? .empty
            : .loaded(categoryCount: categories.count, topicCount: topics.count)
        updateTopicPaginationState()
    }

    private func applyFeedSnapshotForRefresh(
        _ snapshot: CommunitySnapshot<CommunityTopicPage>
    ) {
        displayedListSource = snapshot.source
        displayedListSnapshotFetchedAt = snapshot.fetchedAt
        topics = snapshot.value.topics
        topicContinuation = snapshot.value.continuation
        resetVisibleTopicCount()
        updateTopicPaginationState()
        if snapshot.isFresh(at: clock.now, maximumAge: snapshotMaximumAge) {
            state = topics.isEmpty
                ? .empty
                : .loaded(categoryCount: categories.count, topicCount: topics.count)
        } else {
            state = .stale(
                categoryCount: categories.count,
                topicCount: topics.count,
                fetchedAt: snapshot.fetchedAt,
                reason: .refreshing
            )
        }
    }

    private func applyFeedRecoverySnapshot(
        _ snapshot: CommunitySnapshot<CommunityTopicPage>,
        reason: CommunityRecoveryReason
    ) {
        displayedListSource = snapshot.source
        displayedListSnapshotFetchedAt = snapshot.fetchedAt
        topics = snapshot.value.topics
        topicContinuation = snapshot.value.continuation
        resetVisibleTopicCount()
        updateTopicPaginationState()
        state = .stale(
            categoryCount: categories.count,
            topicCount: topics.count,
            fetchedAt: snapshot.fetchedAt,
            reason: reason
        )
    }

    private func applyFeedRecoveryPreservingCurrentContent(
        source: CommunitySnapshotSource,
        fallback snapshot: CommunitySnapshot<CommunityTopicPage>,
        reason: CommunityRecoveryReason
    ) {
        guard displayedListSource == source else {
            applyFeedRecoverySnapshot(snapshot, reason: reason)
            return
        }
        let fetchedAt: Date
        switch state {
        case .stale(_, _, let currentFetchedAt, _):
            fetchedAt = currentFetchedAt
        case .loaded(_, _), .empty:
            fetchedAt = snapshot.fetchedAt
        default:
            applyFeedRecoverySnapshot(snapshot, reason: reason)
            return
        }
        state = .stale(
            categoryCount: categories.count,
            topicCount: topics.count,
            fetchedAt: fetchedAt,
            reason: reason
        )
    }

    private func retainSearchFailure(
        request: CommunityAdvancedSearchRequest,
        source: CommunitySnapshotSource,
        state: State
    ) {
        failedSearchRequest = SearchRequest(request: request)
        retainedSearchFailure = SearchFailureSnapshot(
            request: request,
            source: source,
            state: state
        )
        self.state = state
    }

    private func clearRetainedSearchFailure() {
        failedSearchRequest = nil
        retainedSearchFailure = nil
    }

    private func restoreRetainedSearchFailure() -> Bool {
        guard let failure = retainedSearchFailure else { return false }
        let request = failure.request
        selectedSearchScope = request.scope
        searchQuery = request.query
        if request.scope == .topicsAndPosts {
            restoreAdvancedSearchDraft(from: request)
        }
        advancedSearchValidationMessage = nil
        displayedListSource = failure.source
        displayedListSnapshotFetchedAt = nil
        failedSearchRequest = SearchRequest(request: request)
        submittedSearchQuery = request.query
        googleFallbackQuery = ""
        searchResults = .empty(for: request.scope)
        activeSearchRequest = request
        searchPageNumber = 1
        searchHasMoreResults = false
        searchPaginationState = .exhausted
        searchPaginationRetryDeadline = nil
        topicContinuation = nil
        topicPaginationState = .exhausted
        resetVisibleTopicCount()
        if case .rateLimited = failure.state {
            state = .rateLimited(
                retryAfter: listRetrySecondsRemaining(
                    for: .content(failure.source),
                    at: clock.now
                )
            )
        } else {
            state = failure.state
        }
        return true
    }

    private func applySearchRecoverySnapshot(
        _ snapshot: CommunitySnapshot<CommunitySearchSnapshotValue>,
        reason: CommunityRecoveryReason
    ) {
        guard let request = advancedSearchRequest(for: snapshot.source),
              request.scope == snapshot.value.results.scope else {
            state = .malformed
            return
        }
        displayedListSource = snapshot.source
        displayedListSnapshotFetchedAt = snapshot.fetchedAt
        retainedSearchFailure = nil
        failedSearchRequest = SearchRequest(request: request)
        submittedSearchQuery = request.query
        searchResults = snapshot.value.results
        activeSearchRequest = request
        searchPageNumber = snapshot.value.page
        searchHasMoreResults = snapshot.value.hasMoreResults && snapshot.value.page < 10
        searchPaginationState = searchHasMoreResults ? .idle : .exhausted
        searchPaginationRetryDeadline = nil
        searchSnapshots[request] = SearchSnapshot(
            request: request,
            results: snapshot.value.results,
            page: snapshot.value.page,
            hasMoreResults: searchHasMoreResults
        )
        topicContinuation = nil
        resetVisibleTopicCount()
        topicPaginationState = .exhausted
        state = .stale(
            categoryCount: categories.count,
            topicCount: snapshot.value.results.count,
            fetchedAt: snapshot.fetchedAt,
            reason: reason
        )
    }

    private func applySearchSnapshotForRefresh(
        _ snapshot: CommunitySnapshot<CommunitySearchSnapshotValue>
    ) {
        guard let request = advancedSearchRequest(for: snapshot.source),
              request.scope == snapshot.value.results.scope else {
            state = .malformed
            return
        }
        displayedListSource = snapshot.source
        displayedListSnapshotFetchedAt = snapshot.fetchedAt
        submittedSearchQuery = request.query
        searchResults = snapshot.value.results
        activeSearchRequest = request
        searchPageNumber = snapshot.value.page
        searchHasMoreResults = snapshot.value.hasMoreResults && snapshot.value.page < 10
        searchPaginationState = searchHasMoreResults ? .idle : .exhausted
        searchPaginationRetryDeadline = nil
        searchSnapshots[request] = SearchSnapshot(
            request: request,
            results: snapshot.value.results,
            page: snapshot.value.page,
            hasMoreResults: searchHasMoreResults
        )
        if snapshot.isFresh(at: clock.now, maximumAge: snapshotMaximumAge) {
            state = snapshot.value.results.count == 0
                ? .searchEmpty(query: request.query)
                : .loaded(categoryCount: categories.count, topicCount: snapshot.value.results.count)
        } else {
            state = .stale(
                categoryCount: categories.count,
                topicCount: snapshot.value.results.count,
                fetchedAt: snapshot.fetchedAt,
                reason: .refreshing
            )
        }
    }

    private func applyTopicRecoverySnapshot(
        _ snapshot: CommunitySnapshot<CommunityTopicDetail>,
        reason: CommunityRecoveryReason
    ) {
        displayedTopicSource = snapshot.source
        displayedTopicFilter = .all
        displayedTopicSnapshotFetchedAt = snapshot.fetchedAt
        topicDetailState = .stale(
            detail: snapshot.value,
            fetchedAt: snapshot.fetchedAt,
            reason: reason
        )
        visiblePostCount = min(postPageSize, contiguousPosts(in: snapshot.value).count)
        updatePostPaginationState()
    }

    private func applyTopicSnapshotForRefresh(
        _ snapshot: CommunitySnapshot<CommunityTopicDetail>
    ) {
        displayedTopicSource = snapshot.source
        displayedTopicFilter = .all
        displayedTopicSnapshotFetchedAt = snapshot.fetchedAt
        visiblePostCount = min(postPageSize, contiguousPosts(in: snapshot.value).count)
        if snapshot.isFresh(at: clock.now, maximumAge: snapshotMaximumAge) {
            topicDetailState = .loaded(snapshot.value)
        } else {
            topicDetailState = .stale(
                detail: snapshot.value,
                fetchedAt: snapshot.fetchedAt,
                reason: .refreshing
            )
        }
        updatePostPaginationState()
    }

    private func applyTopicRecoveryPreservingCurrentContent(
        source: CommunitySnapshotSource,
        fallback snapshot: CommunitySnapshot<CommunityTopicDetail>,
        reason: CommunityRecoveryReason
    ) {
        guard displayedTopicSource == source else {
            applyTopicRecoverySnapshot(snapshot, reason: reason)
            return
        }
        switch topicDetailState {
        case .loaded(let detail):
            topicDetailState = .stale(
                detail: detail,
                fetchedAt: snapshot.fetchedAt,
                reason: reason
            )
        case .stale(let detail, let fetchedAt, _):
            topicDetailState = .stale(
                detail: detail,
                fetchedAt: fetchedAt,
                reason: reason
            )
        default:
            applyTopicRecoverySnapshot(snapshot, reason: reason)
        }
    }

    private func applySearchSnapshot(_ snapshot: SearchSnapshot) {
        displayedListSource = snapshot.request.hasAdvancedFilters
            ? .advancedSearch(snapshot.request)
            : .search(query: snapshot.request.query, scope: snapshot.request.scope)
        displayedListSnapshotFetchedAt = nil
        clearRetainedSearchFailure()
        submittedSearchQuery = snapshot.request.query
        searchResults = snapshot.results
        activeSearchRequest = snapshot.request
        searchPageNumber = snapshot.page
        searchHasMoreResults = snapshot.hasMoreResults && snapshot.page < 10
        searchPaginationState = searchHasMoreResults ? .idle : .exhausted
        searchPaginationRetryDeadline = nil
        topicContinuation = nil
        resetVisibleTopicCount()
        topicPaginationState = .exhausted
        if snapshot.results.count == 0 {
            if snapshot.results.scope == .topicsAndPosts {
                googleFallbackQuery = snapshot.request.query
            }
            state = .searchEmpty(query: snapshot.request.query)
        } else {
            state = .loaded(
                categoryCount: categories.count,
                topicCount: snapshot.results.count
            )
        }
    }

    private func reconcileFeedSnapshotForRefresh(
        _ snapshot: CommunitySnapshot<CommunityTopicPage>?,
        source: CommunitySnapshotSource,
        preservesDisplayedContent: Bool
    ) {
        guard preservesDisplayedContent, displaysFeedContent(for: source) else {
            if let snapshot, snapshot.source == source {
                applyFeedSnapshotForRefresh(snapshot)
            }
            return
        }
        if let snapshot {
            guard snapshot.source == source else { return }
            if let displayedListSnapshotFetchedAt {
                if snapshot.fetchedAt > displayedListSnapshotFetchedAt {
                    applyFeedSnapshotForRefresh(snapshot)
                    return
                }
            } else {
                applyFeedSnapshotForRefresh(snapshot)
                return
            }
        }
        guard let fetchedAt = displayedListSnapshotFetchedAt else { return }
        if isFresh(fetchedAt: fetchedAt) {
            state = topics.isEmpty
                ? .empty
                : .loaded(categoryCount: categories.count, topicCount: topics.count)
        } else {
            state = .stale(
                categoryCount: categories.count,
                topicCount: topics.count,
                fetchedAt: fetchedAt,
                reason: .refreshing
            )
        }
    }

    private func reconcileSearchSnapshotForRefresh(
        _ snapshot: CommunitySnapshot<CommunitySearchSnapshotValue>?,
        source: CommunitySnapshotSource,
        preservesDisplayedContent: Bool
    ) {
        guard preservesDisplayedContent, displaysSearchContent(for: source) else {
            if let snapshot, snapshot.source == source {
                applySearchSnapshotForRefresh(snapshot)
            }
            return
        }
        if let snapshot {
            guard snapshot.source == source else { return }
            if let displayedListSnapshotFetchedAt {
                if snapshot.fetchedAt > displayedListSnapshotFetchedAt {
                    applySearchSnapshotForRefresh(snapshot)
                    return
                }
            } else {
                applySearchSnapshotForRefresh(snapshot)
                return
            }
        }
        guard let query = advancedSearchRequest(for: source)?.query,
              let fetchedAt = displayedListSnapshotFetchedAt else { return }
        if isFresh(fetchedAt: fetchedAt) {
            state = searchResults.count == 0
                ? .searchEmpty(query: query)
                : .loaded(categoryCount: categories.count, topicCount: searchResults.count)
        } else {
            state = .stale(
                categoryCount: categories.count,
                topicCount: searchResults.count,
                fetchedAt: fetchedAt,
                reason: .refreshing
            )
        }
    }

    private func reconcileTopicSnapshotForRefresh(
        _ snapshot: CommunitySnapshot<CommunityTopicDetail>?,
        source: CommunitySnapshotSource,
        preservesDisplayedContent: Bool
    ) {
        guard preservesDisplayedContent, displaysTopicContent(for: source) else {
            if let snapshot, snapshot.source == source {
                applyTopicSnapshotForRefresh(snapshot)
            }
            return
        }
        if let snapshot {
            guard snapshot.source == source else { return }
            if let displayedTopicSnapshotFetchedAt {
                if snapshot.fetchedAt > displayedTopicSnapshotFetchedAt {
                    applyTopicSnapshotForRefresh(snapshot)
                    return
                }
            } else {
                applyTopicSnapshotForRefresh(snapshot)
                return
            }
        }
        guard let detail = topicDetail,
              let fetchedAt = displayedTopicSnapshotFetchedAt else { return }
        if isFresh(fetchedAt: fetchedAt) {
            topicDetailState = .loaded(detail)
        } else {
            topicDetailState = .stale(
                detail: detail,
                fetchedAt: fetchedAt,
                reason: .refreshing
            )
        }
    }

    private func restoreFeedAfterCancellation(source: CommunitySnapshotSource) {
        guard displayedListSource == source else { return }
        guard !displaysFeedContent(for: source) else { return }
        state = .unavailable
        topicPaginationState = .exhausted
    }

    private func restoreSearchAfterCancellation(source: CommunitySnapshotSource) {
        guard displayedListSource == source else { return }
        guard !displaysSearchContent(for: source) else { return }
        guard let request = advancedSearchRequest(for: source) else { return }
        failedSearchRequest = SearchRequest(request: request)
        googleFallbackQuery = request.query
        state = .searchEmpty(query: request.query)
    }

    private func restoreTopicAfterCancellation(source: CommunitySnapshotSource) {
        guard displayedTopicSource == source else { return }
        guard !displaysTopicContent(for: source) else { return }
        topicDetailState = .unavailable
        postPaginationState = .exhausted
    }

    private func reconciledFeedRefreshPage(
        _ refreshedPage: CommunityTopicPage,
        source: CommunitySnapshotSource,
        paginationRevisionAtRequestStart: Int,
        topicIDsAtRequestStart: Set<Int>
    ) -> CommunityTopicPage {
        guard displayedListSource == source,
              feedPaginationRevision != paginationRevisionAtRequestStart else {
            return refreshedPage
        }
        let paginatedTopics = topics.filter { !topicIDsAtRequestStart.contains($0.id) }
        return CommunityTopicPage(
            topics: merging(refreshedPage.topics, with: paginatedTopics, by: \.id),
            continuation: topicContinuation
        )
    }

    private func reconciledTopicRefreshDetail(
        _ refreshedDetail: CommunityTopicDetail,
        source: CommunitySnapshotSource,
        paginationRevisionAtRequestStart: Int,
        postIDsAtRequestStart: Set<Int>
    ) -> CommunityTopicDetail {
        guard displayedTopicSource == source,
              postPaginationRevision != paginationRevisionAtRequestStart,
              let currentDetail = topicDetail else {
            return refreshedDetail
        }
        let canonicalPostIDs = Set(refreshedDetail.orderedPostIDs)
        let paginatedPosts = currentDetail.posts.filter {
            !postIDsAtRequestStart.contains($0.id) && canonicalPostIDs.contains($0.id)
        }
        return CommunityTopicDetail(
            topic: refreshedDetail.topic,
            posts: merging(refreshedDetail.posts, with: paginatedPosts, by: \.id),
            orderedPostIDs: refreshedDetail.orderedPostIDs,
            canReply: refreshedDetail.canReply,
            canEditMetadata: refreshedDetail.canEditMetadata,
            relatedTopics: refreshedDetail.relatedTopics
        )
    }

    private func isFresh(fetchedAt: Date) -> Bool {
        let age = clock.now.timeIntervalSince(fetchedAt)
        return age >= 0 && age <= snapshotMaximumAge
    }

    private func deduplicatedSearchResults(
        _ results: CommunitySearchResults
    ) -> CommunitySearchResults {
        switch results {
        case .topicsAndPosts(let matches):
            return .topicsAndPosts(deduplicated(matches, by: \.id))
        case .categories(let matches):
            return .categories(deduplicated(matches, by: \.id))
        case .users(let matches):
            return .users(deduplicated(matches, by: \.id))
        }
    }

    private func mergingSearchResults(
        _ current: CommunitySearchResults,
        with additional: CommunitySearchResults
    ) throws -> CommunitySearchResults {
        switch (current, additional) {
        case (.topicsAndPosts(let current), .topicsAndPosts(let additional)):
            return .topicsAndPosts(deduplicated(current + additional, by: \.id))
        case (.categories(let current), .categories(let additional)):
            return .categories(deduplicated(current + additional, by: \.id))
        case (.users(let current), .users(let additional)):
            return .users(deduplicated(current + additional, by: \.id))
        default:
            throw DiscourseError.invalidResponse
        }
    }

    private func advancedSearchRequest(
        for source: CommunitySnapshotSource
    ) -> CommunityAdvancedSearchRequest? {
        switch source {
        case .search(let query, let scope):
            CommunityAdvancedSearchRequest(query: query, scope: scope)
        case .advancedSearch(let request):
            request
        case .feed, .topic:
            nil
        }
    }

    private func performAdvancedSearchPage(
        _ request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage {
        if let paginatedRepository = repository as? CommunityPaginatedSearchRepositoryProtocol {
            return try await paginatedRepository.searchCommunityPage(request: request, page: page)
        }
        guard page == 1 else { throw DiscourseError.invalidResponse }
        let results: CommunitySearchResults
        if let advancedRepository = repository as? CommunityAdvancedSearchRepositoryProtocol {
            results = try await advancedRepository.searchCommunity(request: request)
        } else {
            results = try await repository.searchCommunity(
                query: request.composedQuery,
                scope: request.scope
            )
        }
        return CommunitySearchPage(
            results: results,
            page: 1,
            hasMoreResults: false
        )
    }

    private func restoreAdvancedSearchDraft(from request: CommunityAdvancedSearchRequest) {
        advancedSearchFilters = CommunityAdvancedSearchFilters(
            category: request.category,
            topicPostFilters: request.topicPostFilters,
            topicLocation: request.topicLocation,
            authorInput: request.authorUsername ?? "",
            postedDateRelation: request.postedDate?.relation,
            postedDateInput: request.postedDate?.isoDate ?? "",
            postCount: CommunitySearchNumericRangeInput(
                minimum: request.postCount.minimum.map(String.init) ?? "",
                maximum: request.postCount.maximum.map(String.init) ?? ""
            ),
            viewCount: CommunitySearchNumericRangeInput(
                minimum: request.viewCount.minimum.map(String.init) ?? "",
                maximum: request.viewCount.maximum.map(String.init) ?? ""
            )
        )
        advancedSearchSort = request.sort
    }

    private func displaysFeedContent(for source: CommunitySnapshotSource) -> Bool {
        guard displayedListSource == source else { return false }
        switch state {
        case .loaded(_, _), .stale(_, _, _, _), .empty:
            return true
        default:
            return false
        }
    }

    private func displaysSearchContent(for source: CommunitySnapshotSource) -> Bool {
        guard displayedListSource == source else { return false }
        switch state {
        case .loaded(_, _), .stale(_, _, _, _), .searchEmpty(_):
            return true
        default:
            return false
        }
    }

    private func displaysTopicContent(for source: CommunitySnapshotSource) -> Bool {
        guard displayedTopicSource == source else { return false }
        switch topicDetailState {
        case .loaded(_), .stale(_, _, _):
            return true
        default:
            return false
        }
    }

    private func beginListRequest() -> Int {
        topicPageTask?.cancel()
        searchTask?.cancel()
        searchPaginationTask?.cancel()
        cancelAutomaticPagination()
        paginationTask?.cancel()
        topicPageTask = nil
        topicPageSource = nil
        searchTask = nil
        searchSource = nil
        searchPaginationTask = nil
        searchRequestGenerationInFlight = nil
        feedSnapshotLookupSource = nil
        searchSnapshotLookupSource = nil
        paginationTask = nil
        paginationRetryDeadline = nil
        listRequestGeneration += 1
        return listRequestGeneration
    }

    private func invalidateListRequest() {
        topicPageTask?.cancel()
        searchTask?.cancel()
        searchPaginationTask?.cancel()
        cancelAutomaticPagination()
        paginationTask?.cancel()
        topicPageTask = nil
        topicPageSource = nil
        searchTask = nil
        searchSource = nil
        searchPaginationTask = nil
        searchRequestGenerationInFlight = nil
        feedSnapshotLookupSource = nil
        searchSnapshotLookupSource = nil
        paginationTask = nil
        paginationRetryDeadline = nil
        listRequestGeneration += 1
    }

    private func finishAutomaticPagination(generation: Int) {
        guard generation == automaticPaginationGeneration else { return }
        automaticPaginationTask = nil
    }

    private func cancelAutomaticPagination() {
        automaticPaginationGeneration += 1
        automaticPaginationTask?.cancel()
        automaticPaginationTask = nil
    }

    private func beginCategoryRequest() -> Int {
        categoryTask?.cancel()
        categoryTask = nil
        categoryRequestGeneration += 1
        return categoryRequestGeneration
    }

    private func beginPromotedCategoryOpen() -> Int {
        invalidatePromotedCategoryOpen()
        return promotedCategoryOpenGeneration
    }

    private func invalidatePromotedCategoryOpen() {
        promotedCategoryOpenGeneration += 1
    }

    private func beginTopicRequest() -> Int {
        topicDetailTask?.cancel()
        postPaginationTask?.cancel()
        topicDetailTask = nil
        topicDetailSource = nil
        topicDetailFilter = nil
        topicSnapshotLookupSource = nil
        postPaginationTask = nil
        postPaginationRetryDeadline = nil
        postPaginationState = .idle
        topicRequestGeneration += 1
        return topicRequestGeneration
    }

    private func updateCategoryCountInTopicState() {
        switch state {
        case .loaded(_, let topicCount):
            state = .loaded(categoryCount: categories.count, topicCount: topicCount)
        case .stale(_, let topicCount, let fetchedAt, let reason):
            state = .stale(
                categoryCount: categories.count,
                topicCount: topicCount,
                fetchedAt: fetchedAt,
                reason: reason
            )
        default:
            break
        }
    }

    private func resetVisibleTopicCount() {
        visibleTopicCount = topicPageSize
    }

    private func updateTopicPaginationState(ignoringActiveRequest: Bool = false) {
        if paginationTask != nil, !ignoringActiveRequest {
            topicPaginationState = .loading
            return
        }
        if let source = displayedListSource,
           case .feed = source,
           restoreTopicPaginationRateLimit(for: source, at: clock.now) {
            return
        }
        paginationRetryDeadline = nil
        topicPaginationState = hasMoreTopics ? .idle : .exhausted
    }

    @discardableResult
    private func restoreTopicPaginationRateLimit(
        for source: CommunitySnapshotSource,
        at date: Date
    ) -> Bool {
        guard let deadline = topicPaginationRetryDeadlines[source] else { return false }
        guard deadline > date, hasMoreTopics else {
            topicPaginationRetryDeadlines[source] = nil
            if displayedListSource == source { paginationRetryDeadline = nil }
            return false
        }
        paginationRetryDeadline = deadline
        topicPaginationState = .rateLimited(
            retryAfter: max(Int(ceil(deadline.timeIntervalSince(date))), 0)
        )
        return true
    }

    private func updatePostPaginationState(ignoringActiveRequest: Bool = false) {
        postPaginationRetryDeadline = nil
        if postPaginationTask != nil, !ignoringActiveRequest {
            postPaginationState = .loading
            return
        }
        postPaginationState = hasMorePosts ? .idle : .exhausted
    }

    private func missingPostIDs(in detail: CommunityTopicDetail) -> [Int] {
        let loadedIDs = Set(detail.posts.map(\.id))
        return detail.orderedPostIDs.filter { !loadedIDs.contains($0) }
    }

    private func contiguousPosts(in detail: CommunityTopicDetail) -> [CommunityPost] {
        let postsByID = Dictionary(uniqueKeysWithValues: detail.posts.map { ($0.id, $0) })
        var result: [CommunityPost] = []
        for postID in detail.orderedPostIDs {
            guard let post = postsByID[postID] else { break }
            result.append(post)
        }
        return result
    }

    func canRetryCurrentList(atWallClockDate date: Date) -> Bool {
        guard let source = activeListRetrySource else { return true }
        return canStartListRequest(source, at: retryReferenceDate(for: date))
    }

    func listRetrySecondsRemaining(atWallClockDate date: Date) -> Int {
        guard let source = activeListRetrySource else { return 0 }
        return listRetrySecondsRemaining(
            for: source,
            at: retryReferenceDate(for: date)
        )
    }

    private func listRetrySecondsRemaining(
        for source: ListRetrySource,
        at date: Date
    ) -> Int {
        guard let deadline = listRetryDeadlines[source] else { return 0 }
        return max(
            Int(ceil(deadline.timeIntervalSince(date))),
            0
        )
    }

    private var activeListRetrySource: ListRetrySource? {
        switch selectedSection {
        case .categories:
            return .categories
        case .latest, .top, .search:
            if let displayedListSource {
                return .content(displayedListSource)
            }
            if selectedSection == .top {
                return .content(.feed(.top(selectedTopPeriod), categoryID: nil))
            }
            if selectedSection == .latest {
                return .content(.feed(.latest, categoryID: selectedCategory?.id))
            }
            return nil
        }
    }

    private func canStartListRequest(_ source: ListRetrySource, at date: Date) -> Bool {
        guard let deadline = listRetryDeadlines[source] else { return true }
        return date >= deadline
    }

    private func recordListRateLimit(_ error: Error, for source: ListRetrySource) {
        guard case DiscourseError.rateLimited(let retryAfter) = error else { return }
        listRetryDeadlines[source] = clock.now.addingTimeInterval(
            TimeInterval(max(retryAfter, 0))
        )
    }

    private func retryReferenceDate(for wallClockDate: Date) -> Date {
        clock.advancesWithWallClock ? wallClockDate : clock.now
    }

    private func value<Success>(of task: Task<Success, Error>) async throws -> Success {
        try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func deduplicated<Element, ID: Hashable>(
        _ elements: [Element],
        by id: KeyPath<Element, ID>
    ) -> [Element] {
        var seen = Set<ID>()
        return elements.filter { seen.insert($0[keyPath: id]).inserted }
    }

    private func merging<Element, ID: Hashable>(
        _ existing: [Element],
        with incoming: [Element],
        by id: KeyPath<Element, ID>
    ) -> [Element] {
        var merged = existing
        var positions = Dictionary(uniqueKeysWithValues: existing.enumerated().map { ($0.element[keyPath: id], $0.offset) })
        for element in incoming {
            let elementID = element[keyPath: id]
            if let index = positions[elementID] {
                merged[index] = element
            } else {
                positions[elementID] = merged.count
                merged.append(element)
            }
        }
        return merged
    }

    private static func state(for error: Error) -> State {
        switch error {
        case DiscourseError.unauthorized: .signedOut
        case DiscourseError.transport: .offline
        case DiscourseError.server(statusCode: 404): .unavailable
        case DiscourseError.server(let statusCode): .serverError(statusCode: statusCode)
        case DiscourseError.rateLimited(let retryAfter): .rateLimited(retryAfter: retryAfter)
        case DiscourseError.permissionDenied: .permissionDenied
        case DiscourseError.decodeFailure, DiscourseError.invalidResponse: .malformed
        default: .failed(error.localizedDescription)
        }
    }

    private static func topicState(for error: Error) -> TopicDetailState {
        switch error {
        case DiscourseError.unauthorized: .signedOut
        case DiscourseError.transport: .offline
        case DiscourseError.server(statusCode: 404): .unavailable
        case DiscourseError.server(let statusCode): .serverError(statusCode: statusCode)
        case DiscourseError.rateLimited(let retryAfter): .rateLimited(retryAfter: retryAfter)
        case DiscourseError.permissionDenied: .permissionDenied
        case DiscourseError.decodeFailure, DiscourseError.invalidResponse: .malformed
        default: .failed(error.localizedDescription)
        }
    }

    private static func recoveryReason(for error: Error) -> CommunityRecoveryReason? {
        switch error {
        case DiscourseError.unauthorized: .signedOut
        case DiscourseError.transport: .offline
        case DiscourseError.server(statusCode: 404): .unavailable
        case DiscourseError.server(let statusCode): .server(statusCode: statusCode)
        case DiscourseError.rateLimited(let retryAfter): .rateLimited(retryAfter: retryAfter)
        case DiscourseError.permissionDenied: .permissionDenied
        case DiscourseError.decodeFailure, DiscourseError.invalidResponse: .malformed
        default: nil
        }
    }

    private static func paginationState(for error: Error) -> PaginationState {
        switch error {
        case DiscourseError.unauthorized: .signedOut
        case DiscourseError.transport: .offline
        case DiscourseError.server(statusCode: 404): .unavailable
        case DiscourseError.server(let statusCode): .serverError(statusCode: statusCode)
        case DiscourseError.rateLimited(let retryAfter): .rateLimited(retryAfter: retryAfter)
        case DiscourseError.permissionDenied: .permissionDenied
        case DiscourseError.decodeFailure, DiscourseError.invalidResponse: .malformed
        default: .failed(error.localizedDescription)
        }
    }

    private static func mutationState(
        for error: Error,
        attempt: CommunityMutationAttempt,
        now: Date
    ) -> MutationState {
        let action = action(for: attempt)
        return switch error {
        case DiscourseError.unauthorized:
            .signedOut(action)
        case DiscourseError.permissionDenied:
            .permissionDenied(action)
        case DiscourseError.requestNotSent:
            .offline(attempt)
        case DiscourseError.responseLost,
             DiscourseError.transport,
             DiscourseError.server,
             DiscourseError.decodeFailure,
             DiscourseError.invalidResponse:
            .ambiguous(attempt)
        case DiscourseError.rateLimited(let retryAfter):
            .rateLimited(
                attempt,
                retryAt: now.addingTimeInterval(TimeInterval(max(retryAfter, 0)))
            )
        case DiscourseError.notAccepted(let statusCode):
            .retryable(
                attempt,
                message: "Community rejected this request (status \(statusCode)). It is safe to retry the exact frozen action."
            )
        case DiscourseError.invalidURL,
             DiscourseError.invalidSearchQuery,
             DiscourseError.unsupportedSearchScope,
             DiscourseError.unsupportedWriteAction:
            .failed(action, message: error.localizedDescription)
        default:
            // Cancellation and future writer failures do not prove whether a
            // dispatched request committed. Preserve the durable identity and
            // require reconciliation instead of enabling a fresh submission.
            .ambiguous(attempt)
        }
    }

    static func action(for attempt: CommunityMutationAttempt) -> MutationAction {
        switch attempt.payload {
        case .reply(let topicID, let postNumber, _):
            .reply(topicID: topicID, postNumber: postNumber)
        case .like(let postID):
            .like(postID: postID)
        case .unlike(let postID):
            .unlike(postID: postID)
        case .bookmark(let postID):
            .bookmark(postID: postID)
        case .unbookmark(let postID, _):
            .unbookmark(postID: postID)
        }
    }

    private static func successMessage(for attempt: CommunityMutationAttempt) -> String {
        switch attempt.payload {
        case .reply: "Reply posted."
        case .like: "Post liked."
        case .unlike: "Like removed."
        case .bookmark: "Post bookmarked."
        case .unbookmark: "Bookmark removed."
        }
    }
}

enum CommunityPostTextParser {
    static func plainText(from html: String) -> String {
        CommunityPostDocumentParser.document(from: html).searchText
    }
}

struct CommunityTopPeriodPresentation: Equatable {
    static let officialOrder: [CommunityTopPeriod] = [
        .all,
        .yearly,
        .quarterly,
        .monthly,
        .weekly,
        .daily
    ]

    let title: String
    let dateDisclosure: String?

    var accessibilityLabel: String {
        dateDisclosure.map { "\(title), \($0)" } ?? title
    }

    static func officialCalendar(timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = timeZone
        return calendar
    }

    init(
        period: CommunityTopPeriod,
        referenceDate: Date,
        calendar: Calendar = CommunityTopPeriodPresentation.officialCalendar()
    ) {
        title = Self.title(for: period)
        dateDisclosure = Self.dateDisclosure(
            for: period,
            referenceDate: referenceDate,
            calendar: calendar
        )
    }

    private static func title(for period: CommunityTopPeriod) -> String {
        switch period {
        case .daily: "Today"
        case .weekly: "Week"
        case .monthly: "Month"
        case .quarterly: "Quarter"
        case .yearly: "Year"
        case .all: "All time"
        }
    }

    private static func dateDisclosure(
        for period: CommunityTopPeriod,
        referenceDate: Date,
        calendar: Calendar
    ) -> String? {
        switch period {
        case .all:
            return nil
        case .daily:
            let month = formatted(referenceDate, format: "MMMM", calendar: calendar)
            let day = calendar.component(.day, from: referenceDate)
            return "\(month) \(day)\(ordinalSuffix(for: day))".uppercased()
        case .weekly, .monthly, .quarterly, .yearly:
            guard let startDate = startDate(
                for: period,
                referenceDate: referenceDate,
                calendar: calendar
            ) else { return nil }

            let crossesYear = calendar.component(.year, from: startDate)
                != calendar.component(.year, from: referenceDate)
            let format = crossesYear ? "MMM d, yyyy" : "MMM d"
            return "\(formatted(startDate, format: format, calendar: calendar)) – "
                + formatted(referenceDate, format: format, calendar: calendar)
        }
    }

    private static func startDate(
        for period: CommunityTopPeriod,
        referenceDate: Date,
        calendar: Calendar
    ) -> Date? {
        switch period {
        case .all, .daily:
            return nil
        case .weekly:
            return calendar.date(byAdding: .day, value: -6, to: referenceDate)
        case .monthly:
            return calendar.date(byAdding: .month, value: -1, to: referenceDate)
        case .quarterly:
            return calendar.date(byAdding: .month, value: -3, to: referenceDate)
        case .yearly:
            return calendar.date(byAdding: .year, value: -1, to: referenceDate)
        }
    }

    private static func formatted(
        _ date: Date,
        format: String,
        calendar: Calendar
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter.string(from: date).uppercased()
    }

    private static func ordinalSuffix(for day: Int) -> String {
        if (11...13).contains(day % 100) { return "th" }
        switch day % 10 {
        case 1: return "st"
        case 2: return "nd"
        case 3: return "rd"
        default: return "th"
        }
    }
}

enum CommunityGoogleSearchPolicy {
    private static let allowedHost = "www.google.com"
    private static let allowedPath = "/search"
    private static let communityConstraint = "site:community.wanikani.com"
    private static let constrainedPhrasePrefix = communityConstraint + " \""

    static func url(for query: String) -> URL? {
        let phrase = normalizedPhrase(query)
        guard !phrase.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = allowedHost
        components.path = allowedPath
        components.queryItems = [
            URLQueryItem(name: "q", value: constrainedPhrasePrefix + phrase + "\"")
        ]
        guard let url = components.url, isAllowed(url) else { return nil }
        return url
    }

    static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              url.host?.lowercased() == allowedHost,
              url.path == allowedPath,
              url.user == nil,
              url.password == nil,
              url.port == nil,
              url.fragment == nil,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let queryItems = components.queryItems,
              queryItems.count == 1,
              queryItems[0].name == "q",
              let value = queryItems[0].value,
              value.hasPrefix(constrainedPhrasePrefix),
              value.hasSuffix("\"") else {
            return false
        }
        let phrase = String(value.dropFirst(constrainedPhrasePrefix.count).dropLast())
        return !phrase.isEmpty && !phrase.contains("\"")
    }

    private static func normalizedPhrase(_ query: String) -> String {
        query
            // An ASCII quote could terminate the constrained phrase and expose
            // user-provided Google operators. A preceding backslash could escape
            // our closing quote. Typographic replacements remain inert content.
            .replacingOccurrences(of: "\"", with: "”")
            .replacingOccurrences(of: "\\", with: "＼")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

struct CommunityHubView: View {
    @Environment(\.isSampleAccount) private var isSampleAccount
    @AppAppearance private var appearance
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var viewModel: CommunityHubViewModel
    @ObservedObject private var editingViewModel: CommunityEditingViewModel
    private let sessionViewModel: CommunitySessionViewModel?
    private let onAuthorizationBoundary: (CommunityAuthorizationBoundaryIntent) -> Void
    private let onRevocationBoundary: (CommunityRevocationBoundaryIntent) -> Void
    private let navigationRequest: CommunityNativeNavigationRequest?
    private let onNavigationRequestHandled: (Int) -> Void
    private let onDismiss: (@MainActor () -> Void)?
    @State private var googleSearchConfirmation: CommunityGoogleSearchConfirmation?
    @State private var googleSearchError: String?
    @State private var isTopPeriodDisclosureExpanded = false
    @State private var hubScrollTarget: String?
    @State private var editingPresentationPath: [CommunityNavigationDestination]?

    init(
        viewModel: CommunityHubViewModel,
        sessionViewModel: CommunitySessionViewModel? = nil,
        onAuthorizationBoundary: @escaping (CommunityAuthorizationBoundaryIntent) -> Void = { _ in },
        onRevocationBoundary: @escaping (CommunityRevocationBoundaryIntent) -> Void = { _ in },
        navigationRequest: CommunityNativeNavigationRequest? = nil,
        onNavigationRequestHandled: @escaping (Int) -> Void = { _ in },
        onDismiss: (@MainActor () -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.editingViewModel = viewModel.editing
        self.sessionViewModel = sessionViewModel
        self.onAuthorizationBoundary = onAuthorizationBoundary
        self.onRevocationBoundary = onRevocationBoundary
        self.navigationRequest = navigationRequest
        self.onNavigationRequestHandled = onNavigationRequestHandled
        self.onDismiss = onDismiss
    }

    // Repeated topic destinations are valid saved frames. A single presenter
    // avoids asking equal covered ancestors to present or dismiss this editor.
    private var editingPresentationBinding: Binding<Bool> {
        Binding(
            get: {
                guard case .topic? = viewModel.navigationPath.last else { return false }
                return editingViewModel.isPresented
            },
            set: { isPresented in
                guard case .topic? = viewModel.navigationPath.last else { return }
                if !isPresented { Task { await editingViewModel.dismiss() } }
            }
        )
    }

    var body: some View {
        AppScreen(
            title: "Community",
            subtitle: isSampleAccount ? "Example discussion" : "Official WaniKani discussions",
            showsHeader: false,
            scrollTarget: $hubScrollTarget
        ) {
            CommunityNavigationPersistenceNotice(viewModel: viewModel)
            Text(isSampleAccount ? "Example discussion" : "Official WaniKani discussions")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
                .id(AppScreenScrollAnchor.header)
            if viewModel.state == .handoffOnly {
                handoffOnlyContent
            } else {
                nativeCommunityContent
                if !viewModel.isReadOnlyCommunity {
                    secureHandoffContent
                }
            }
        }
        .navigationTitle("Community")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(appearance.screenBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .toolbar { sheetDismissalToolbar }
        .navigationDestination(for: CommunityNavigationDestination.self) { destination in
            switch destination {
            case .topic(let topic):
                CommunityTopicDetailView(
                    destination: topic,
                    viewModel: viewModel,
                    editingViewModel: viewModel.editing
                )
                    .toolbar { sheetDismissalToolbar }
            case .user(let user):
                CommunityUserSearchResultView(user: user)
                    .toolbar { sheetDismissalToolbar }
            }
        }
        .refreshable { await viewModel.retry() }
        .onChange(of: viewModel.selectedSection) {
            hubScrollTarget = AppScreenScrollAnchor.header
        }
        .onChange(of: dynamicTypeSize) {
            hubScrollTarget = AppScreenScrollAnchor.header
        }
        .task(id: navigationRequest?.id) {
            await viewModel.restoreAdvancedSearchState()
            if let navigationRequest {
                await apply(navigationRequest)
            } else if viewModel.state == .idle {
                await viewModel.load()
            }
        }
        .sheet(item: $googleSearchConfirmation) { confirmation in
            CommunityGoogleSearchConfirmationSheet(query: confirmation.query)
                .presentationDetents([.medium, .large])
        }
        .onChange(of: editingViewModel.isPresented) { _, isPresented in
            if isPresented { editingPresentationPath = viewModel.navigationPath }
        }
        .sheet(isPresented: editingPresentationBinding, onDismiss: {
            let path = editingPresentationPath
            editingPresentationPath = nil
            if let path {
                Task { await viewModel.refreshAcceptedEditingReadback(presentationPath: path) }
            }
        }) {
            CommunityEditingView(viewModel: editingViewModel)
        }
    }

    // Attach dismissal to each navigation content view. A toolbar on the outer
    // NavigationStack did not render on either the root or pushed destinations.
    @ToolbarContentBuilder
    private var sheetDismissalToolbar: some ToolbarContent {
        if let onDismiss {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 0) {
                    Button(action: onDismiss) {
                        Text("Done")
                            .font(.body)
                            .foregroundStyle(appearance.accent.legibleForeground)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(appearance.accent, in: .rect(cornerRadius: AppTheme.cardRadius))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .tint(appearance.accent.legibleForeground)
                    .accessibilityIdentifier("presented-route-dismiss")
                }
            }
        }
    }

    private func apply(_ request: CommunityNativeNavigationRequest) async {
        defer { onNavigationRequestHandled(request.id) }
        viewModel.navigationPath = []
        switch request.destination {
        case .forums:
            await viewModel.load()
        case .promoted(let destination):
            _ = await viewModel.openPromotedCategory(destination)
        }
    }

    @ViewBuilder
    private var nativeCommunityContent: some View {
        if viewModel.isReadOnlyCommunity {
            CommunityReadOnlyParticipationCard(accessibilityIdentifier: "community-reader-notice")
            Text(isSampleAccount
                ? "Search for mountain to find the sample discussion."
                : "Your WaniKani API token is never shared with Community.")
                .font(.footnote)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityIdentifier("community-privacy-note")
        }
        if !isSampleAccount, let sessionViewModel {
            AppCard {
                NavigationLink {
                    CommunitySessionView(
                        viewModel: sessionViewModel,
                        onAuthorizationBoundary: onAuthorizationBoundary,
                        onRevocationBoundary: onRevocationBoundary
                    )
                } label: {
                    Label("Community Session", systemImage: "person.badge.shield.checkmark")
                }
                .accessibilityHint("Review website participation and manage the local Community session")
                .accessibilityIdentifier("community-session-link")
            }
        }

        AppSectionTitle(icon: "bubble.left.and.bubble.right.fill", text: "Browse Discussions")
        AppCard {
            CommunitySectionControl(selectedSection: viewModel.selectedSection, select: selectSection)
        }

        if !viewModel.isReadOnlyCommunity,
           viewModel.selectedSection == .latest || viewModel.selectedSection == .categories {
            CommunityTopicCreationEntryView(
                viewModel: viewModel.topicCreation,
                selectedCategory: viewModel.selectedCategory,
                categories: viewModel.categories
            )
        }

        if viewModel.selectedSection == .search { searchCard }
        if viewModel.selectedSection == .top { topPeriodCard }
        if viewModel.selectedSection == .latest, !viewModel.selectedCategoryTrail.isEmpty {
            selectedCategoryContextCard
        }
        statusContent

        switch viewModel.selectedSection {
        case .categories: categoriesContent
        case .search: searchResultsContent
        case .latest, .top: topicsContent
        }
    }

    private var topPeriodCard: some View {
        AppCard {
            Button {
                isTopPeriodDisclosureExpanded.toggle()
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    topPeriodText(selectedTopPeriodPresentation)
                    Spacer(minLength: 8)
                    Image(
                        systemName: isTopPeriodDisclosureExpanded
                            ? "chevron.up"
                            : "chevron.down"
                    )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .accessibilityHidden(true)
                }
                .frame(
                    maxWidth: .infinity,
                    minHeight: 44,
                    alignment: .leading
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                "Top period, \(selectedTopPeriodPresentation.accessibilityLabel)"
            )
            .accessibilityValue(isTopPeriodDisclosureExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint("Expands or collapses every Top period and its date disclosure")
            .accessibilityIdentifier("community-top-period")

            if isTopPeriodDisclosureExpanded {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(CommunityTopPeriodPresentation.officialOrder, id: \.self) { period in
                        let presentation = topPeriodPresentation(for: period)
                        Button {
                            isTopPeriodDisclosureExpanded = false
                            Task { await viewModel.showTop(period: period) }
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                topPeriodText(presentation)
                                Spacer(minLength: 8)
                                if period == viewModel.selectedTopPeriod {
                                    Image(systemName: "checkmark")
                                        .font(.subheadline.weight(.bold))
                                        .accessibilityHidden(true)
                                }
                            }
                            .frame(
                                maxWidth: .infinity,
                                minHeight: 44,
                                alignment: .leading
                            )
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(presentation.accessibilityLabel)
                        .accessibilityValue(
                            period == viewModel.selectedTopPeriod ? "Selected" : "Not selected"
                        )
                        .accessibilityHint("Loads \(presentation.title) Community topics")
                        .accessibilityIdentifier("community-top-period-\(period.rawValue)")

                        if period != .daily {
                            Divider()
                        }
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private func topPeriodText(_ presentation: CommunityTopPeriodPresentation) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(presentation.title)
                .font(.headline.weight(.semibold))
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            if let dateDisclosure = presentation.dateDisclosure {
                Text(dateDisclosure)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var searchCard: some View {
        AppCard {
            TextField("Search Community", text: searchQueryBinding)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { Task { await viewModel.search() } }
                .accessibilityIdentifier("community-search-field")

            Picker(
                "Search scope",
                selection: Binding(
                    get: { viewModel.selectedSearchScope },
                    set: { scope in Task { await viewModel.selectSearchScope(scope) } }
                )
            ) {
                ForEach(CommunitySearchScope.allCases, id: \.self) { scope in
                    Text(scope.displayName)
                        .accessibilityIdentifier("community-search-scope-\(scope.rawValue)")
                        .tag(scope)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("community-search-scope")

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { searchActions }
                VStack(alignment: .leading, spacing: 8) { searchActions }
            }

            if viewModel.selectedSearchScope == .topicsAndPosts {
                Button {
                    viewModel.setAdvancedSearchExpanded(!viewModel.isAdvancedSearchExpanded)
                } label: {
                    HStack {
                        Text(advancedSearchButtonLabel)
                        Spacer()
                        Image(
                            systemName: viewModel.isAdvancedSearchExpanded
                                ? "chevron.up"
                                : "chevron.down"
                        )
                    }
                }
                .buttonStyle(.bordered)
                .accessibilityHint(
                    viewModel.isAdvancedSearchExpanded
                        ? "Collapses advanced search filters"
                        : "Expands advanced search filters"
                )
                .accessibilityIdentifier("community-advanced-search-toggle")

                if viewModel.isAdvancedSearchExpanded {
                    advancedSearchFields
                }

                Picker("Sort by", selection: advancedSearchSortBinding) {
                    ForEach(CommunitySearchSort.allCases, id: \.self) { sort in
                        Text(sort.displayName).tag(sort)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityHint(
                    "Orders Posts results using the selected official sort"
                )
                .accessibilityIdentifier("community-search-sort")
            }
        }
    }

    private var selectedCategoryContextCard: some View {
        AppCard {
            Text(viewModel.selectedCategoryTrail.map(\.name).joined(separator: " › "))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button("Back to Categories") { viewModel.showCategories() }
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
                .accessibilityHint(categoryBackAccessibilityHint)
                .accessibilityIdentifier("community-category-back")
        }
        .accessibilityIdentifier("community-category-trail")
    }

    private var advancedSearchButtonLabel: String {
        let count = viewModel.activeAdvancedSearchFilterCount
        return count == 0 ? "Advanced filters" : "Advanced filters (\(count))"
    }

    private var advancedSearchFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Categorized", selection: advancedCategoryBinding) {
                Text("All categories").tag(nil as Int?)
                ForEach(viewModel.categories.filter { $0.slug != nil }, id: \.id) { category in
                    Text(category.name).tag(category.id as Int?)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("community-advanced-search-category")

            VStack(alignment: .leading, spacing: 8) {
                Text("Only return topics/posts…")
                    .font(.subheadline.weight(.semibold))

                if viewModel.advancedSearchFilters.topicPostFilters.isEmpty {
                    Text("Select…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("community-advanced-search-topic-post-empty")
                }

                ForEach(
                    viewModel.advancedSearchFilters.topicPostFilters,
                    id: \.self
                ) { filter in
                    HStack {
                        Text(filter.displayName)
                            .font(.subheadline)
                        Spacer()
                        Button {
                            viewModel.removeAdvancedSearchTopicPostFilter(filter)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .accessibilityHidden(true)
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel("Remove \(filter.displayName)")
                        .accessibilityIdentifier(
                            "community-advanced-search-topic-post-remove-\(filter.rawValue)"
                        )
                    }
                }

                Menu {
                    ForEach(
                        viewModel.availableAdvancedSearchTopicPostFilters,
                        id: \.self
                    ) { filter in
                        Button(filter.displayName) {
                            viewModel.addAdvancedSearchTopicPostFilter(filter)
                        }
                        .accessibilityIdentifier(
                            "community-advanced-search-topic-post-add-\(filter.rawValue)"
                        )
                    }
                } label: {
                    Label("Add filter", systemImage: "plus.circle")
                }
                .frame(minHeight: 44)
                .disabled(viewModel.availableAdvancedSearchTopicPostFilters.isEmpty)
                .accessibilityHint("Adds another official topic or post predicate")
                .accessibilityIdentifier("community-advanced-search-topic-post-add")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("community-advanced-search-topic-post-filter")

            Picker("Where topics", selection: advancedTopicLocationBinding) {
                ForEach(CommunitySearchTopicLocation.allCases, id: \.self) { location in
                    Text(location.displayName).tag(location)
                }
            }
            .pickerStyle(.menu)
            .accessibilityHint("Restricts results using one official topic state")
            .accessibilityIdentifier("community-advanced-search-location")

            TextField("Posted by", text: advancedAuthorBinding)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("community-advanced-search-author")

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { postedDateFields }
                VStack(alignment: .leading, spacing: 8) { postedDateFields }
            }

            numericRangeFields(
                title: "Posts",
                minimum: advancedPostMinimumBinding,
                maximum: advancedPostMaximumBinding,
                identifier: "posts"
            )
            numericRangeFields(
                title: "Views",
                minimum: advancedViewMinimumBinding,
                maximum: advancedViewMaximumBinding,
                identifier: "views"
            )

            if let message = viewModel.advancedSearchValidationMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("community-advanced-search-validation")
            }

            Button("Search") { Task { await viewModel.search() } }
                .appProminentButtonStyle()
                .frame(maxWidth: .infinity)
                .disabled(
                    viewModel.searchQuery
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .isEmpty
                )
                .accessibilityHint("Submits the query and advanced filters")
                .accessibilityIdentifier("community-advanced-search-submit")

            Button("Clear filters") { viewModel.clearAdvancedSearchFilters() }
                .buttonStyle(.bordered)
                .disabled(!viewModel.canClearAdvancedSearch)
                .accessibilityHint("Keeps the Community search query")
                .accessibilityIdentifier("community-advanced-search-clear")
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private var postedDateFields: some View {
        Picker("Posted", selection: advancedDateRelationBinding) {
            Text("Select…").tag(nil as CommunitySearchDateRelation?)
            ForEach(CommunitySearchDateRelation.allCases, id: \.self) { relation in
                Text(relation.displayName).tag(relation as CommunitySearchDateRelation?)
            }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("community-advanced-search-date-relation")
        TextField("YYYY-MM-DD", text: advancedDateBinding)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityLabel("Posted date")
            .accessibilityIdentifier("community-advanced-search-date")
    }

    private func numericRangeFields(
        title: String,
        minimum: Binding<String>,
        maximum: Binding<String>,
        identifier: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    numericField("Minimum", text: minimum, identifier: "\(identifier)-minimum")
                    Image(systemName: "arrow.left.and.right")
                        .accessibilityHidden(true)
                    numericField("Maximum", text: maximum, identifier: "\(identifier)-maximum")
                }
                VStack(alignment: .leading, spacing: 8) {
                    numericField("Minimum", text: minimum, identifier: "\(identifier)-minimum")
                    numericField("Maximum", text: maximum, identifier: "\(identifier)-maximum")
                }
            }
        }
    }

    @ViewBuilder
    private var searchPaginationContent: some View {
        switch viewModel.searchPaginationState {
        case .idle:
            if viewModel.searchHasMoreResults {
                Button("Load More Results") {
                    Task { await viewModel.loadMoreSearchResults() }
                }
                .appProminentButtonStyle()
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .accessibilityHint("Loads the next server-authored Community search page")
                .accessibilityIdentifier("community-search-load-more")
            }
        case .loading:
            ProgressView("Loading more results…")
                .frame(maxWidth: .infinity, alignment: .center)
                .accessibilityIdentifier("community-search-load-more-progress")
        case .exhausted:
            EmptyView()
        case .signedOut:
            searchPaginationRetry("The Community session is signed out.")
        case .offline:
            searchPaginationRetry("Couldn’t load more results while offline.")
        case .serverError:
            searchPaginationRetry("The forum couldn’t load the next search page.")
        case .rateLimited(let retryAfter):
            searchRateLimitRecoveryCard(fallbackRetryAfter: retryAfter)
        case .permissionDenied:
            searchPaginationRetry("The next search page is not available to this session.")
        case .unavailable:
            searchPaginationRetry("The next search page is no longer available.")
        case .malformed:
            searchPaginationRetry("The next search page could not be validated safely.")
        case .failed:
            searchPaginationRetry("Couldn’t display the next search page safely.")
        }
    }

    private func numericField(
        _ title: String,
        text: Binding<String>,
        identifier: String
    ) -> some View {
        TextField(title, text: text)
            .keyboardType(.numberPad)
            .accessibilityLabel(title)
            .accessibilityIdentifier("community-advanced-search-\(identifier)")
    }

    private var advancedCategoryBinding: Binding<Int?> {
        Binding(
            get: { viewModel.advancedSearchFilters.category?.id },
            set: { categoryID in
                viewModel.selectAdvancedSearchCategory(
                    viewModel.categories.first { $0.id == categoryID }
                )
            }
        )
    }

    private var searchQueryBinding: Binding<String> {
        Binding(
            get: { viewModel.searchQuery },
            set: viewModel.setSearchQuery
        )
    }

    private var advancedAuthorBinding: Binding<String> {
        Binding(
            get: { viewModel.advancedSearchFilters.authorInput },
            set: viewModel.setAdvancedSearchAuthor
        )
    }

    private var advancedTopicLocationBinding: Binding<CommunitySearchTopicLocation> {
        Binding(
            get: { viewModel.advancedSearchFilters.topicLocation },
            set: viewModel.setAdvancedSearchTopicLocation
        )
    }

    private var advancedSearchSortBinding: Binding<CommunitySearchSort> {
        Binding(
            get: { viewModel.advancedSearchSort },
            set: viewModel.setAdvancedSearchSort
        )
    }

    private var advancedDateRelationBinding: Binding<CommunitySearchDateRelation?> {
        Binding(
            get: { viewModel.advancedSearchFilters.postedDateRelation },
            set: viewModel.setAdvancedSearchDateRelation
        )
    }

    private var advancedDateBinding: Binding<String> {
        Binding(
            get: { viewModel.advancedSearchFilters.postedDateInput },
            set: viewModel.setAdvancedSearchDate
        )
    }

    private var advancedPostMinimumBinding: Binding<String> {
        Binding(
            get: { viewModel.advancedSearchFilters.postCount.minimum },
            set: viewModel.setAdvancedSearchPostMinimum
        )
    }

    private var advancedPostMaximumBinding: Binding<String> {
        Binding(
            get: { viewModel.advancedSearchFilters.postCount.maximum },
            set: viewModel.setAdvancedSearchPostMaximum
        )
    }

    private var advancedViewMinimumBinding: Binding<String> {
        Binding(
            get: { viewModel.advancedSearchFilters.viewCount.minimum },
            set: viewModel.setAdvancedSearchViewMinimum
        )
    }

    private var advancedViewMaximumBinding: Binding<String> {
        Binding(
            get: { viewModel.advancedSearchFilters.viewCount.maximum },
            set: viewModel.setAdvancedSearchViewMaximum
        )
    }

    @ViewBuilder
    private var searchActions: some View {
        Button("Clear") { viewModel.clearSearch() }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
            .disabled(viewModel.searchQuery.isEmpty)
        Button("Search") { Task { await viewModel.search() } }
            .appProminentButtonStyle()
            .frame(maxWidth: .infinity)
            .disabled(viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("community-search-submit")
    }

    @ViewBuilder
    private var statusContent: some View {
        switch displayedState {
        case .idle, .handoffOnly, .loaded:
            EmptyView()
        case .stale(_, _, let fetchedAt, let reason):
            savedRecoveryCard(fetchedAt: fetchedAt, reason: reason)
        case .loading:
            AppCard {
                ProgressView(
                    viewModel.selectedSection == .search
                        ? "Searching Community…"
                        : "Loading Community…"
                )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("community-loading")
            }
        case .empty:
            AppCard {
                ContentUnavailableView(
                    emptyStateTitle,
                    systemImage: viewModel.selectedSection == .categories
                        ? "square.grid.2x2"
                        : "bubble.left.and.bubble.right.fill",
                    description: Text(emptyStateDescription)
                )
            }
        case .searchEmpty(let query):
            AppCard {
                if query.isEmpty {
                    ContentUnavailableView(
                        "Search Community",
                        systemImage: "magnifyingglass",
                        description: Text("Enter a topic title or keyword.")
                    )
                } else {
                    ContentUnavailableView(
                        "No results found.",
                        systemImage: "magnifyingglass",
                        description: Text("No \(viewModel.selectedSearchScope.displayName.lowercased()) matched \(query).")
                    )
                    if !isSampleAccount, viewModel.showsGoogleFallback {
                        googleFallbackContent
                    }
                }
            }
        case .signedOut:
            recoveryCard(
                title: "Community Session Signed Out",
                message: "Public topics do not use your WaniKani API token. Retry public browsing or use the secure website handoff to sign in there.",
                icon: "person.crop.circle.badge.xmark"
            )
        case .offline:
            recoveryCard(
                title: "Community Is Offline",
                message: "Check your connection. Any topics already shown remain available while you retry.",
                icon: "wifi.slash"
            )
        case .serverError:
            recoveryCard(
                title: "Community Is Unavailable",
                message: "The forum returned a server error. Try again in a moment.",
                icon: "exclamationmark.icloud.fill"
            )
        case .rateLimited(let retryAfter):
            listRateLimitRecoveryCard(
                title: "Please Wait",
                message: "The forum asked this app to wait \(retryAfter) seconds before trying again.",
                icon: "clock.badge.exclamationmark"
            )
        case .permissionDenied:
            recoveryCard(
                title: "Topic Not Available",
                message: "This discussion may require permission or may no longer be public.",
                icon: "hand.raised.fill"
            )
        case .malformed:
            destinationRecoveryCard(
                title: "Couldn’t Safely Display Community",
                message: "The Community returned content this app could not validate. Retry or choose another public destination.",
                icon: "exclamationmark.triangle.fill"
            )
        case .unavailable:
            destinationRecoveryCard(
                title: "Community Content Unavailable",
                message: "This public destination may have moved or no longer be available. Choose another Community view or retry.",
                icon: "questionmark.folder.fill"
            )
        case .failed:
            recoveryCard(
                title: "Couldn’t Load Community",
                message: "The response could not be displayed safely. Try again.",
                icon: "exclamationmark.triangle.fill"
            )
        }
    }

    @ViewBuilder
    private var categoriesContent: some View {
        if let unavailablePromotedCategory = viewModel.unavailablePromotedCategory {
            AppCard {
                Label(
                    "\(unavailablePromotedCategory.displayName) Unavailable",
                    systemImage: "questionmark.folder.fill"
                )
                    .font(.headline)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                Text(
                    "The official destination did not match a current server-authored "
                        + "Community category. Browse the available categories instead."
                )
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Browse Categories") {
                    viewModel.dismissPromotedCategoryUnavailable()
                }
                    .appProminentButtonStyle()
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("community-promoted-category-unavailable-dismiss")
            }
            .accessibilityIdentifier("community-promoted-category-unavailable")
        }

        if viewModel.displaysCategories {
            AppSectionTitle(icon: "square.grid.2x2.fill", text: "Categories")
            if !viewModel.selectedCategoryTrail.isEmpty {
                AppCard {
                    Label("Browsing context", systemImage: "arrow.uturn.backward.circle.fill")
                        .font(.headline)
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                    Text(viewModel.selectedCategoryTrail.map(\.name).joined(separator: " › "))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Your last category remains selected after returning to this catalog.")
                        .font(.footnote)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("community-category-restored-context")
            }
            ForEach(viewModel.rootCategories, id: \.id) { category in
                let catalogTopics = viewModel.catalogTopics(for: category)
                AppCard {
                    categoryButton(category, isSubcategory: false, showsActivity: false)
                    ForEach(catalogTopics, id: \.id) { topic in
                        Divider()
                            .accessibilityHidden(true)
                        NavigationLink(
                            value: CommunityNavigationDestination.topic(CommunityTopicNavigationDestination(topic: topic))
                        ) {
                            CommunityCategoryCatalogTopicRow(topic: topic)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(
                            "community-category-\(category.id)-topic-\(topic.id)"
                        )
                    }
                    ForEach(viewModel.subcategories(for: category), id: \.id) { subcategory in
                        Divider()
                        categoryButton(subcategory, isSubcategory: true)
                    }
                    if let activity = categoryActivity(category) {
                        Divider()
                            .accessibilityHidden(true)
                        Text(activity)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityLabel(
                                CommunityCategoryAccessibilityPresentation(
                                    category: category,
                                    isSubcategory: false,
                                    includesActivityInAction: false
                                ).footerLabel ?? activity
                            )
                    }
                }
            }
        }
    }

    private func categoryButton(
        _ category: CommunityCategory,
        isSubcategory: Bool,
        showsActivity: Bool = true
    ) -> some View {
        Button { Task { await viewModel.selectCategory(category) } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if let color = categoryColor(category.colorHex) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color)
                        .frame(width: isSubcategory ? 6 : 10, height: isSubcategory ? 28 : 44)
                        .accessibilityHidden(true)
                }
                if isSubcategory {
                    Image(systemName: "arrow.turn.down.right")
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(category.name)
                        .font(isSubcategory ? .subheadline.weight(.semibold) : .headline)
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                    if let description = category.descriptionText, !description.isEmpty {
                        Text(description)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(
                            isSubcategory
                                ? "View latest subcategory discussions"
                                : "View latest discussions"
                        )
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                    if showsActivity, let activity = categoryActivity(category) {
                        Text(activity)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(minHeight: 44)
        .accessibilityAddTraits(viewModel.selectedCategory?.id == category.id ? .isSelected : [])
        .accessibilityLabel(
            CommunityCategoryAccessibilityPresentation(
                category: category,
                isSubcategory: isSubcategory,
                includesActivityInAction: showsActivity
            ).actionLabel
        )
        .accessibilityHint(
            isSubcategory
                ? "Shows latest discussions in this subcategory"
                : "Shows latest discussions in this category"
        )
        .accessibilityIdentifier("community-category-\(category.id)")
    }

    private func categoryActivity(_ category: CommunityCategory) -> String? {
        CommunityCategoryActivityPresentation(category: category).displayLabel
    }

    private var categoryBackAccessibilityHint: String {
        if viewModel.selectedCategoryParent == nil {
            return "Returns to the category catalog with this category selected"
        }
        return "Returns to the category catalog with this parent and subcategory selected"
    }

    private func categoryColor(_ rawHex: String?) -> Color? {
        guard let rawHex,
              rawHex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).count == 6,
              let value = UInt64(
                  rawHex.trimmingCharacters(in: CharacterSet(charactersIn: "#")),
                  radix: 16
              ) else {
            return nil
        }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    @ViewBuilder
    private var searchResultsContent: some View {
        if viewModel.searchResultCount > 0 {
            AppSectionTitle(icon: "magnifyingglass", text: viewModel.searchResultHeading)
            switch viewModel.searchResults {
            case .topicsAndPosts:
                ForEach(viewModel.topicPostSearchResults, id: \.id) { result in
                    AppCard {
                        NavigationLink(
                            value: CommunityNavigationDestination.topic(CommunityTopicNavigationDestination(
                                topic: result.topic,
                                postNumber: result.postNumber
                            ))
                        ) {
                            CommunityTopicPostSearchRow(
                                result: result,
                                query: viewModel.submittedSearchQuery
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("community-search-topic-post-\(result.id)")
                    }
                }
            case .categories:
                AppSectionTitle(icon: "square.grid.2x2.fill", text: "Categories")
                ForEach(viewModel.categorySearchResults, id: \.id) { result in
                    AppCard {
                        Button {
                            Task { await viewModel.selectCategory(result.category) }
                        } label: {
                            CommunityCategorySearchRow(result: result)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Shows latest discussions in this category")
                        .accessibilityIdentifier("community-search-category-\(result.id)")
                    }
                }
            case .users:
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 140), spacing: 12)],
                    alignment: .leading,
                    spacing: 12
                ) {
                    ForEach(viewModel.userSearchResults, id: \.id) { result in
                        NavigationLink(value: CommunityNavigationDestination.user(result)) {
                            CommunityUserSearchCard(user: result)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("community-search-user-\(result.username)")
                    }
                }
            }
            searchPaginationContent
        }
    }

    private func searchPaginationRetry(_ message: String) -> some View {
        AppCard {
            VStack(alignment: .leading, spacing: 8) {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button("Retry") {
                    Task { await viewModel.retryMoreSearchResults() }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("community-search-load-more-retry")
            }
        }
    }

    private func searchRateLimitRecoveryCard(fallbackRetryAfter: Int) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = viewModel.searchRetrySecondsRemaining(
                at: context.date,
                fallback: fallbackRetryAfter
            )
            AppCard {
                Text("Please wait \(remaining) seconds, then retry.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button("Retry") {
                    Task { await viewModel.retryMoreSearchResults() }
                }
                .buttonStyle(.bordered)
                .disabled(
                    !viewModel.canRetryMoreSearchResults(
                        atWallClockDate: context.date
                    )
                )
                .accessibilityIdentifier("community-search-load-more-retry")
            }
        }
    }

    private var googleFallbackContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Can’t find what you’re looking for? Try searching with Google instead:")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { googleFallbackControls }
                VStack(alignment: .leading, spacing: 8) { googleFallbackControls }
            }
            if let googleSearchError {
                Text(googleSearchError)
                    .font(.footnote)
                    .foregroundStyle(AppTheme.errorText(for: colorScheme))
                    .accessibilityIdentifier("community-google-search-error")
            }
        }
    }

    @ViewBuilder
    private var googleFallbackControls: some View {
        TextField("Google search", text: $viewModel.googleFallbackQuery)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .onSubmit(prepareGoogleSearch)
            .accessibilityIdentifier("community-google-search-field")
        Button("Google", action: prepareGoogleSearch)
            .appProminentButtonStyle()
            .disabled(viewModel.googleFallbackQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityHint("Asks before opening an allowlisted Google search in your browser")
            .accessibilityIdentifier("community-google-search-submit")
    }

    private func prepareGoogleSearch() {
        googleSearchError = nil
        let query = viewModel.googleFallbackQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard CommunityGoogleSearchPolicy.url(for: query) != nil else {
            googleSearchError = "Enter a search query before continuing."
            return
        }
        viewModel.googleFallbackQuery = query
        googleSearchConfirmation = CommunityGoogleSearchConfirmation(query: query)
    }

    @ViewBuilder
    private var topicsContent: some View {
        if !viewModel.visibleTopics.isEmpty {
            AppSectionTitle(
                icon: viewModel.selectedSection == .search ? "magnifyingglass" : "clock.fill",
                text: topicSectionTitle
            )
            AppCard {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(viewModel.visibleTopics, id: \.id) { topic in
                        VStack(alignment: .leading, spacing: 0) {
                            NavigationLink(
                                value: CommunityNavigationDestination.topic(CommunityTopicNavigationDestination(topic: topic))
                            ) {
                                CommunityTopicRow(
                                    topic: topic,
                                    categories: viewModel.categories,
                                    selectedCategoryName: viewModel.selectedCategory?.name
                                )
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 8)
                            .accessibilityIdentifier("community-topic-\(topic.id)")

                            if topic.id != viewModel.visibleTopics.last?.id {
                                Divider()
                                    .accessibilityHidden(true)
                            }
                        }
                        .onAppear {
                            viewModel.loadMoreTopicsIfNeeded(afterDisplaying: topic.id)
                        }
                    }
                }
            }
            if viewModel.hasMoreTopics, viewModel.topicPaginationState == .idle {
                Button("Load More Topics") { Task { await viewModel.loadMoreTopics() } }
                    .appProminentButtonStyle()
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .accessibilityLabel("Load more Community topics")
                    .accessibilityHint(
                        "Loads the next topics if automatic loading has not started"
                    )
                    .accessibilityIdentifier("community-load-more-topics")
            }
            paginationStatusContent
        }
    }

    @ViewBuilder
    private var paginationStatusContent: some View {
        switch viewModel.topicPaginationState {
        case .idle, .exhausted:
            EmptyView()
        case .loading:
            ProgressView("Loading more topics…")
                .frame(maxWidth: .infinity, alignment: .center)
                .accessibilityIdentifier("community-load-more-progress")
        case .signedOut:
            paginationRetry(
                message: "This request needs Community account access. "
                    + "Use the official website, or retry the public request."
            )
        case .offline:
            paginationRetry(message: "Couldn’t load more topics while offline.")
        case .serverError:
            paginationRetry(message: "The forum couldn’t load the next page.")
        case .rateLimited(let retryAfter):
            paginationRetry(message: "Please wait \(retryAfter) seconds, then retry.")
        case .permissionDenied:
            paginationRetry(message: "The next page is not available to this session.")
        case .unavailable:
            paginationRetry(message: "The next page is no longer available.")
        case .malformed:
            paginationRetry(message: "The next page could not be validated safely.")
        case .failed:
            paginationRetry(message: "Couldn’t display the next page safely.")
        }
    }

    private func paginationRetry(message: String) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            AppCard {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button("Retry More Topics") { Task { await viewModel.retryMoreTopics() } }
                    .appProminentButtonStyle()
                    .frame(minHeight: 44)
                    .disabled(!viewModel.canRetryMoreTopics(at: context.date))
                    .accessibilityHint(
                        viewModel.canRetryMoreTopics(at: context.date)
                            ? "Retries the same Community page"
                            : "Available after the Community retry delay expires"
                    )
                    .accessibilityIdentifier("community-retry-more-topics")
            }
        }
    }

    private var topicSectionTitle: String {
        if viewModel.selectedSection == .search { return "Search Results" }
        if viewModel.selectedSection == .top {
            if viewModel.selectedTopPeriod == .all { return "All Top Topics" }
            return "Top \(selectedTopPeriodPresentation.title) Topics"
        }
        if let category = viewModel.selectedCategory { return category.name }
        return "Latest Topics"
    }

    private var selectedTopPeriodPresentation: CommunityTopPeriodPresentation {
        topPeriodPresentation(for: viewModel.selectedTopPeriod)
    }

    private func topPeriodPresentation(
        for period: CommunityTopPeriod
    ) -> CommunityTopPeriodPresentation {
        CommunityTopPeriodPresentation(
            period: period,
            referenceDate: viewModel.topPeriodReferenceDate
        )
    }

    private var displayedState: CommunityHubViewModel.State {
        viewModel.selectedSection == .categories ? viewModel.categoryState : viewModel.state
    }

    private var emptyStateTitle: String {
        if viewModel.selectedSection == .categories { return "No Categories" }
        return viewModel.selectedCategory == nil ? "No Topics" : "No Topics in This Category"
    }

    private var emptyStateDescription: String {
        if viewModel.selectedSection == .categories {
            return "No public Community categories were returned. Refresh to try again."
        }
        return "Try another category or refresh the discussion list."
    }

    private var handoffOnlyContent: some View {
        Group {
            AppSectionTitle(icon: "shield.lefthalf.filled", text: "Secure Browser Handoff")
            AppCard {
                Text("Community discussions open on the official WaniKani forum in your browser.")
                    .font(.headline.weight(.semibold))
                Text("The app does not copy your API token, cookies, or account session into the forum.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .accessibilityIdentifier("community-privacy-note")
            }
            AppCard { SecureExternalHandoffButton(destination: .community) }
        }
    }

    private var secureHandoffContent: some View {
        Group {
            AppSectionTitle(icon: "safari.fill", text: "Official Community Website")
            AppCard {
                Text("Open the official forum for account-only actions. Your WaniKani API token is never shared with Community.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .accessibilityIdentifier("community-privacy-note")
                SecureExternalHandoffButton(destination: .community)
            }
        }
    }

    private func selectSection(_ section: CommunityHubViewModel.Section) {
        switch section {
        case .latest: Task { await viewModel.showLatest() }
        case .top: Task { await viewModel.showTop(period: viewModel.selectedTopPeriod) }
        case .categories: viewModel.showCategories()
        case .search: viewModel.showSearch()
        }
    }

    private func recoveryCard(title: String, message: String, icon: String) -> some View {
        AppCard {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button("Retry") { Task { await viewModel.retry() } }
                .appProminentButtonStyle()
                .frame(minHeight: 44)
                .accessibilityIdentifier("community-retry")
        }
    }

    private func savedRecoveryCard(
        fetchedAt: Date,
        reason: CommunityRecoveryReason
    ) -> some View {
        Group {
            if case .rateLimited = reason {
                listRateLimitRecoveryCard(
                    title: "Saved Community Content",
                    message: CommunityRecoveryPresentation.savedContentMessage(
                        fetchedAt: fetchedAt,
                        reason: reason
                    ),
                    icon: "clock.arrow.circlepath"
                )
            } else {
                AppCard {
                    Label("Saved Community Content", systemImage: "clock.arrow.circlepath")
                        .font(.headline)
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                    Text(CommunityRecoveryPresentation.savedContentMessage(
                        fetchedAt: fetchedAt,
                        reason: reason
                    ))
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .accessibilityIdentifier("community-saved-content-status")
                    Button("Retry") { Task { await viewModel.retry() } }
                        .appProminentButtonStyle()
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("community-retry")
                }
            }
        }
    }

    private func listRateLimitRecoveryCard(
        title: String,
        message: String,
        icon: String
    ) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let canRetry = viewModel.canRetryCurrentList(atWallClockDate: context.date)
            let secondsRemaining = viewModel.listRetrySecondsRemaining(
                atWallClockDate: context.date
            )
            AppCard {
                Label(title, systemImage: icon)
                    .font(.headline)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .accessibilityIdentifier("community-saved-content-status")
                Button(canRetry ? "Retry" : "Retry in \(secondsRemaining)s") {
                    Task { await viewModel.retry() }
                }
                    .appProminentButtonStyle()
                    .frame(minHeight: 44)
                    .disabled(!canRetry)
                    .accessibilityHint(
                        canRetry
                            ? "Retries the same Community destination"
                            : "Available after the Community retry delay expires"
                    )
                    .accessibilityIdentifier("community-retry")
            }
        }
    }

    private func destinationRecoveryCard(
        title: String,
        message: String,
        icon: String
    ) -> some View {
        AppCard {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { unavailableDestinations }
                VStack(alignment: .leading, spacing: 8) { unavailableDestinations }
            }
            Button("Retry") { Task { await viewModel.retry() } }
                .appProminentButtonStyle()
                .frame(minHeight: 44)
                .accessibilityIdentifier("community-retry")
        }
    }

    @ViewBuilder
    private var unavailableDestinations: some View {
        Button("Home") { Task { await viewModel.showLatest() } }
            .buttonStyle(.bordered)
        Button("Search") { viewModel.showSearch() }
            .buttonStyle(.bordered)
        Button("Popular") { Task { await viewModel.showTop(period: .weekly) } }
            .buttonStyle(.bordered)
        Button("Recent") { Task { await viewModel.showLatest() } }
            .buttonStyle(.bordered)
    }
}

private struct CommunityGoogleSearchConfirmation: Identifiable {
    let query: String

    var id: String { query }
}

private struct CommunityGoogleSearchConfirmationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let query: String
    let systemActionPolicy: CommunitySystemActionPolicy
    @State private var result: CommunityLinkActionOutcome?

    init(
        query: String,
        systemActionPolicy: CommunitySystemActionPolicy = .currentProcess
    ) {
        self.query = query
        self.systemActionPolicy = systemActionPolicy
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label("External search", systemImage: "safari.fill")
                        .font(.headline)
                    Text("This sends the following public search query to Google, limited to community.wanikani.com:")
                        .font(.body)
                    Text(query)
                        .font(.body.monospaced())
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("community-google-confirmation-query")
                    Text("No WaniKani API token, Community session, or account data is included.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let result {
                        Label(result.message, systemImage: result.symbolName)
                            .font(.footnote)
                            .foregroundStyle(
                                result.isFailure ? Color.red : Color.secondary
                            )
                            .accessibilityAddTraits(.updatesFrequently)
                            .accessibilityLabel(result.message)
                            .accessibilityIdentifier("community-google-confirmation-result")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Search with Google?")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button("Continue in Browser", action: continueInBrowser)
                        .appProminentButtonStyle()
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .disabled(result != nil)
                        .accessibilityIdentifier("community-google-confirmation-continue")
                    Button(result == nil ? "Cancel" : "Done", role: .cancel) {
                        if result == nil {
                            record(.externalCancelled(host: "www.google.com"))
                        }
                        dismiss()
                    }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("community-google-confirmation-cancel")
                }
                .padding()
                .background(.bar)
            }
        }
    }

    private func continueInBrowser() {
        guard let url = CommunityGoogleSearchPolicy.url(for: query),
              CommunityGoogleSearchPolicy.isAllowed(url) else {
            record(.externalPolicyBlocked)
            return
        }
        guard systemActionPolicy == .allowed else {
            record(.externalFixtureBlocked(host: "www.google.com"))
            return
        }
        openURL(url) { accepted in
            record(
                accepted
                    ? .externalAccepted(host: "www.google.com")
                    : .externalDeclined(host: "www.google.com")
            )
        }
    }

    private func record(_ outcome: CommunityLinkActionOutcome) {
        result = outcome
        AccessibilityNotification.Announcement(outcome.message).post()
    }
}

enum CommunitySectionLayout: Equatable {
    case horizontalScroller
    case verticalStack
}

enum CommunitySectionLayoutPolicy {
    static func layout(for dynamicTypeSize: DynamicTypeSize) -> CommunitySectionLayout {
        dynamicTypeSize.isAccessibilitySize ? .verticalStack : .horizontalScroller
    }
}

private struct CommunitySectionControl: View {
    @AppAppearance private var appearance
    let selectedSection: CommunityHubViewModel.Section
    let select: (CommunityHubViewModel.Section) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            switch CommunitySectionLayoutPolicy.layout(for: dynamicTypeSize) {
            case .horizontalScroller:
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        buttons(expandsHorizontally: false)
                    }
                    .padding(.vertical, 1)
                }
            case .verticalStack:
                VStack(spacing: 8) {
                    buttons(expandsHorizontally: true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Community sections")
    }

    @ViewBuilder
    private func buttons(expandsHorizontally: Bool) -> some View {
        ForEach(CommunityHubViewModel.Section.allCases) { section in
            Button { select(section) } label: {
                Label(section.rawValue, systemImage: section.icon)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: !expandsHorizontally, vertical: false)
                    .foregroundStyle(section == selectedSection ? appearance.accent.legibleForeground : Color.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                    .frame(
                        maxWidth: expandsHorizontally ? .infinity : nil,
                        minHeight: 44,
                        alignment: .leading
                    )
                    .background(section == selectedSection ? appearance.accent : Color.clear)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(appearance.accent, lineWidth: 1)
                    }
                    .clipShape(.rect(cornerRadius: 8))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: expandsHorizontally ? .infinity : nil, minHeight: 44)
            .accessibilityAddTraits(section == selectedSection ? .isSelected : [])
            .accessibilityIdentifier("community-section-\(section.rawValue.lowercased())")
        }
    }
}

private struct CommunityTopicPostSearchRow: View {
    let result: CommunityTopicPostSearchResult
    let query: String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CommunitySearchAvatar(
                username: result.authorUsername ?? "Community",
                accessibilityLabel: result.authorDisplayName ?? result.authorUsername ?? "Community author"
            )
            VStack(alignment: .leading, spacing: 6) {
                CommunityHighlightedText(
                    text: result.topic.title,
                    query: query,
                    font: .headline
                )
                if !metadata.isEmpty {
                    Text(metadata.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                if let excerpt = result.excerptHTML {
                    CommunityHighlightedText(
                        text: CommunityPostTextParser.plainText(from: excerpt),
                        query: query,
                        font: .subheadline
                    )
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .lineLimit(4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the matching discussion")
    }

    private var metadata: [String] {
        var values: [String] = []
        if let parent = result.parentCategoryName, let category = result.categoryName {
            values.append("\(parent) › \(category)")
        } else if let category = result.categoryName {
            values.append(category)
        }
        if let username = result.authorUsername { values.append("@\(username)") }
        if let postNumber = result.postNumber { values.append("Post \(postNumber)") }
        if let createdAt = result.createdAt {
            values.append(createdAt.formatted(.dateTime.month(.abbreviated).year()))
        }
        return values
    }
}

private struct CommunityCategorySearchRow: View {
    let result: CommunityCategorySearchResult

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 4)
                .fill(categoryColor)
                .frame(width: 18, height: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(result.name)
                    .font(.headline)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                if let description = result.description, !description.isEmpty {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .lineLimit(3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(result.name) category")
    }

    private var categoryColor: Color {
        guard let colorHex = result.colorHex,
              let value = UInt64(colorHex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16),
              colorHex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).count == 6 else {
            return WKColor.kanji
        }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

private struct CommunityUserSearchCard: View {
    let user: CommunityUserSearchResult

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppCard {
            HStack(spacing: 10) {
                CommunitySearchAvatar(
                    username: user.username,
                    accessibilityLabel: user.displayName ?? user.username
                )
                VStack(alignment: .leading, spacing: 2) {
                    if let displayName = user.displayName, !displayName.isEmpty {
                        Text(displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                    }
                    Text("@\(user.username)")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens this public user search result")
        }
    }
}

private struct CommunityUserSearchResultView: View {
    let user: CommunityUserSearchResult

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppScreen(title: user.displayName ?? user.username, subtitle: "Community search result") {
            AppCard {
                CommunitySearchAvatar(
                    username: user.username,
                    accessibilityLabel: user.displayName ?? user.username,
                    size: 64
                )
                if let displayName = user.displayName, !displayName.isEmpty {
                    Text(displayName)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                }
                Text("@\(user.username)")
                    .font(.body)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Text("This search summary is public. No WaniKani API token or Community session is used.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            AppCard {
                Label("Profile Requires Community Sign-In", systemImage: "person.crop.circle.badge.exclamationmark")
                    .font(.headline)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                    .accessibilityAddTraits(.isHeader)
                Text("The official signed-out destination says: You must log in to view user profiles.")
                    .font(.body)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                Text(
                    "Account-only profile details are available on the official Community website. "
                        + "Your WaniKani API token is never used for Community sign-in."
                )
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            .accessibilityIdentifier("community-user-profile-signed-out")
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct CommunitySearchAvatar: View {
    @AppAppearance private var appearance
    let username: String
    let accessibilityLabel: String
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle().fill(appearance.decoration.opacity(0.18))
            Text(initials)
                .font(.caption.weight(.bold))
                .foregroundStyle(WKColor.textPrimary)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var initials: String {
        let parts = username.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        let value = parts.prefix(2).compactMap(\.first).map(String.init).joined()
        return value.isEmpty ? "?" : value.uppercased()
    }
}

private struct CommunityHighlightedText: View {
    let text: String
    let query: String
    let font: Font

    var body: some View {
        highlightedText
            .font(font)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var highlightedText: Text {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return Text(text) }

        var highlighted = Text("")
        var searchRange = text.startIndex..<text.endIndex
        while let match = text.range(
            of: trimmedQuery,
            options: [.caseInsensitive, .diacriticInsensitive],
            range: searchRange
        ) {
            highlighted = highlighted
                + Text(String(text[searchRange.lowerBound..<match.lowerBound]))
                + Text(String(text[match])).bold().underline()
            guard match.upperBound < text.endIndex else { return highlighted }
            searchRange = match.upperBound..<text.endIndex
        }
        return highlighted + Text(String(text[searchRange]))
    }
}

struct CommunityCategoryActivityPresentation: Equatable {
    let totalTopics: Int?
    let topicsPerWeek: Int?

    init(totalTopics: Int?, topicsPerWeek: Int?) {
        self.totalTopics = totalTopics
        self.topicsPerWeek = topicsPerWeek
    }

    init(category: CommunityCategory) {
        self.init(
            totalTopics: category.topicCount,
            topicsPerWeek: category.topicsPerWeek
        )
    }

    var displayLabel: String? {
        components(weeklyLabel: { "\($0.formatted()) / week" })
            .joinedOrNil(separator: " · ")
    }

    var accessibilityLabel: String? {
        components(weeklyLabel: { "\($0.formatted()) per week" })
            .joinedOrNil(separator: ", ")
    }

    private func components(weeklyLabel: (Int) -> String) -> [String] {
        [
            totalTopics.map { "\($0.formatted()) total" },
            topicsPerWeek.map(weeklyLabel)
        ].compactMap { $0 }
    }
}

struct CommunityCategoryAccessibilityPresentation: Equatable {
    let category: CommunityCategory
    let isSubcategory: Bool
    let includesActivityInAction: Bool

    var actionLabel: String {
        var components = [
            isSubcategory
                ? "\(category.name) subcategory"
                : "\(category.name) category"
        ]
        if let description = category.descriptionText, !description.isEmpty {
            components.append(description)
        }
        if includesActivityInAction, let activityLabel {
            components.append(activityLabel)
        }
        return components.joined(separator: ", ")
    }

    var footerLabel: String? {
        includesActivityInAction ? nil : activityLabel
    }

    private var activityLabel: String? {
        CommunityCategoryActivityPresentation(category: category).accessibilityLabel
    }
}

private extension Array where Element == String {
    func joinedOrNil(separator: String) -> String? {
        isEmpty ? nil : joined(separator: separator)
    }
}

private struct CommunityCategoryCatalogTopicRow: View {
    let topic: CommunityTopic
    @Environment(\.colorScheme) private var colorScheme

    private var presentation: CommunityTopicRowPresentation {
        CommunityTopicRowPresentation(
            topic: topic,
            categories: [],
            selectedCategoryName: nil
        )
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    ForEach(presentation.statuses, id: \.self) { status in
                        Image(systemName: status.systemImage)
                            .font(.caption)
                            .accessibilityLabel(status.label)
                    }
                    Text(topic.title)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.leading)
                }
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))

                if let lastPostedAt = presentation.lastPostedAt {
                    Text(lastPostedAt, style: .relative)
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(presentation.replyCount.formatted())
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityLabel(replyAccessibilityLabel)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens this category discussion")
    }

    private var replyAccessibilityLabel: String {
        let noun = presentation.replyCount == 1 ? "reply" : "replies"
        return "\(presentation.replyCount.formatted()) \(noun)"
    }
}

struct CommunityTopicRowPresentation: Equatable {
    let title: String
    let categoryName: String?
    let statuses: [CommunityTopicRowStatus]
    let replyCount: Int
    let viewCount: Int?
    let lastPostedAt: Date?
    let participants: [CommunityTopicParticipant]
    let excerptText: String?

    init(
        topic: CommunityTopic,
        categories: [CommunityCategory],
        selectedCategoryName: String?
    ) {
        title = topic.title
        if let categoryID = topic.categoryID {
            categoryName = categories.first(where: { $0.id == categoryID })?.name
        } else {
            categoryName = selectedCategoryName
        }
        statuses = CommunityTopicRowStatus.statuses(for: topic)
        replyCount = max(topic.postsCount - 1, 0)
        viewCount = topic.viewCount
        lastPostedAt = topic.lastPostedAt
        participants = topic.participants
        let plainExcerpt = topic.excerptHTML.map {
            CommunityPostTextParser.plainText(from: $0)
        }.map {
            let compactText = $0.components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            return compactText.replacingOccurrences(
                of: #" ([.,!?;:、。！？])"#,
                with: "$1",
                options: .regularExpression
            )
        }
        excerptText = plainExcerpt?.isEmpty == false ? plainExcerpt : nil
    }

    func accessibilityComponents(
        visibleParticipants: [CommunityTopicParticipant]
    ) -> [CommunityTopicRowAccessibilityComponent] {
        var components: [CommunityTopicRowAccessibilityComponent] = [.title(title)]
        components.append(contentsOf: statuses.map {
            .status($0.label)
        })
        if let excerptText {
            components.append(.excerpt(excerptText))
        }
        components.append(contentsOf: visibleParticipants.map {
            .participant($0.displayName ?? $0.username)
        })
        let additionalParticipantCount = max(
            participants.count - visibleParticipants.count,
            0
        )
        if additionalParticipantCount > 0 {
            components.append(.additionalParticipants(additionalParticipantCount))
        }
        if let categoryName {
            components.append(.category(categoryName))
        }
        components.append(.replies(replyCount))
        if let viewCount {
            components.append(.views(viewCount))
        }
        if let lastPostedAt {
            components.append(.activity(lastPostedAt))
        }
        return components
    }
}

enum CommunityTopicRowAccessibilityComponent: Equatable {
    case title(String)
    case status(String)
    case excerpt(String)
    case participant(String)
    case additionalParticipants(Int)
    case category(String)
    case replies(Int)
    case views(Int)
    case activity(Date)

    var spokenText: String {
        switch self {
        case .title(let title):
            title
        case .status(let status):
            status
        case .excerpt(let excerpt):
            excerpt
        case .participant(let participant):
            "Participant, \(participant)"
        case .additionalParticipants(let count):
            "and \(count) more \(count == 1 ? "participant" : "participants")"
        case .category(let category):
            "Category, \(category)"
        case .replies(let count):
            "\(count.formatted()) \(count == 1 ? "reply" : "replies")"
        case .views(let count):
            "\(count.formatted()) \(count == 1 ? "view" : "views")"
        case .activity(let date):
            "Last activity \(date.formatted(date: .abbreviated, time: .shortened))"
        }
    }
}

private struct CommunityTopicRow: View {
    let topic: CommunityTopic
    let categories: [CommunityCategory]
    let selectedCategoryName: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var presentation: CommunityTopicRowPresentation {
        CommunityTopicRowPresentation(
            topic: topic,
            categories: categories,
            selectedCategoryName: selectedCategoryName
        )
    }

    private var visibleParticipantCount: Int {
        CommunityTopicRowParticipantDensityPolicy.visibleCount(
            availableCount: presentation.participants.count,
            horizontalSizeClass: horizontalSizeClass,
            dynamicTypeSize: dynamicTypeSize
        )
    }

    private var visibleParticipants: [CommunityTopicParticipant] {
        CommunityTopicRowParticipantSelection.visibleParticipants(
            presentation.participants,
            visibleCount: visibleParticipantCount
        )
    }

    private var accessibilityLabel: String {
        presentation.accessibilityComponents(visibleParticipants: visibleParticipants)
            .map(\.spokenText)
            .joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(topic.title)
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let excerptText = presentation.excerptText {
                Text(excerptText)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    participantMetadata
                    statusMetadata
                    metadata
                }
                VStack(alignment: .leading, spacing: 4) {
                    participantMetadata
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            statusMetadata
                            metadata
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            statusMetadata
                            metadata
                        }
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Opens this discussion")
    }

    @ViewBuilder
    private var participantMetadata: some View {
        if !presentation.participants.isEmpty {
            CommunityTopicParticipantsView(
                participants: presentation.participants,
                visibleCount: visibleParticipantCount
            )
        }
    }

    @ViewBuilder
    private var metadata: some View {
        if let categoryName = presentation.categoryName {
            Label(categoryName, systemImage: "folder.fill")
        }
        Label(replyLabel, systemImage: "bubble.left.and.bubble.right")
        if let viewCount = presentation.viewCount {
            Label("\(viewCount.formatted()) views", systemImage: "eye.fill")
        }
        if let lastPostedAt = presentation.lastPostedAt {
            Label {
                HStack(spacing: 3) {
                    Text("Active")
                    Text(lastPostedAt, style: .relative)
                }
            } icon: {
                Image(systemName: "clock.fill")
            }
        }
    }

    private var statusMetadata: some View {
        CommunityTopicStatusMetadata(statuses: presentation.statuses)
    }

    private var replyLabel: String {
        let noun = presentation.replyCount == 1 ? "reply" : "replies"
        return "\(presentation.replyCount.formatted()) \(noun)"
    }
}

private struct CommunityTopicStatusMetadata: View {
    let statuses: [CommunityTopicRowStatus]

    var body: some View {
        ForEach(statuses, id: \.self) { status in
            Label(status.label, systemImage: status.systemImage)
        }
    }
}

enum CommunityTopicRowParticipantDensityPolicy {
    static func visibleCount(
        availableCount: Int,
        horizontalSizeClass: UserInterfaceSizeClass?,
        dynamicTypeSize: DynamicTypeSize
    ) -> Int {
        guard availableCount > 0 else { return 0 }
        let visibleLimit = horizontalSizeClass == .regular
            && !dynamicTypeSize.isAccessibilitySize
            ? 5
            : 1
        return min(availableCount, visibleLimit)
    }
}

enum CommunityTopicRowParticipantSelection {
    static func visibleParticipants(
        _ participants: [CommunityTopicParticipant],
        visibleCount: Int
    ) -> [CommunityTopicParticipant] {
        guard visibleCount > 0 else { return [] }
        if visibleCount == 1,
           let latestPoster = participants.first(where: { $0.isLatestPoster == true }) {
            return [latestPoster]
        }
        return Array(participants.prefix(visibleCount))
    }
}

private struct CommunityTopicParticipantsView: View {
    @AppAppearance private var appearance
    let participants: [CommunityTopicParticipant]
    let visibleCount: Int

    @ScaledMetric(relativeTo: .caption) private var avatarSize = 28.0

    private var visibleParticipants: [CommunityTopicParticipant] {
        CommunityTopicRowParticipantSelection.visibleParticipants(
            participants,
            visibleCount: visibleCount
        )
    }

    private var remainingCount: Int {
        max(participants.count - visibleParticipants.count, 0)
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(visibleParticipants, id: \.userID) { participant in
                CommunitySearchAvatar(
                    username: participant.username,
                    accessibilityLabel: participant.displayName ?? participant.username,
                    size: avatarSize
                )
            }
            if remainingCount > 0 {
                Text("+\(remainingCount)")
                    .font(.caption2.weight(.semibold))
                    .frame(minWidth: avatarSize, minHeight: avatarSize)
                    .background(appearance.decoration.opacity(0.12), in: Circle())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        CommunityParticipantAccessibilityPresentation.label(
            visibleParticipants: visibleParticipants, totalCount: participants.count
        )
    }
}

private struct CommunityRelatedTopicsSection: View {
    let topics: [CommunityTopic]
    let categories: [CommunityCategory]
    @State private var isExpanded = false

    private var presentations: [CommunityRelatedTopicPresentation] {
        CommunityRelatedTopicList.presentations(
            topics: topics,
            categories: categories,
            isExpanded: isExpanded
        )
    }

    private var remainingCount: Int {
        CommunityRelatedTopicList.remainingCount(
            topics: topics,
            isExpanded: isExpanded
        )
    }

    var body: some View {
        if !topics.isEmpty {
            AppSectionTitle(icon: "sparkles", text: "Related Topics")
                .id(CommunityTopicNavigationAnchor.relatedTopics)
            ForEach(presentations, id: \.topic.id) { presentation in
                AppCard {
                    NavigationLink(
                        value: CommunityNavigationDestination.topic(CommunityTopicNavigationDestination(topic: presentation.topic))
                    ) {
                        CommunityRelatedTopicRow(presentation: presentation)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("community-related-topic-\(presentation.topic.id)")
                }
            }
            if topics.count > CommunityRelatedTopicList.collapsedCount {
                Button(
                    isExpanded
                        ? "Show Fewer Related Topics"
                        : "Show \(remainingCount) More Related Topics"
                ) {
                    isExpanded.toggle()
                }
                .buttonStyle(.bordered)
                .foregroundStyle(WKColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityHint(
                    isExpanded
                        ? "Collapses the related topic list to five topics"
                        : "Expands the remaining related topics without leaving this discussion"
                )
                .accessibilityIdentifier("community-related-topics-toggle")
            }
        }
    }
}

private struct CommunityRelatedTopicRow: View {
    let presentation: CommunityRelatedTopicPresentation
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(presentation.topic.title)
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !presentation.participants.isEmpty {
                CommunityTopicParticipantsView(
                    participants: presentation.participants,
                    visibleCount: CommunityTopicRowParticipantDensityPolicy.visibleCount(
                        availableCount: presentation.participants.count,
                        horizontalSizeClass: horizontalSizeClass,
                        dynamicTypeSize: dynamicTypeSize
                    )
                )
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { metadata }
                VStack(alignment: .leading, spacing: 4) { metadata }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens this related discussion")
    }

    @ViewBuilder
    private var metadata: some View {
        CommunityTopicStatusMetadata(statuses: presentation.statuses)
        Label(presentation.replyLabel, systemImage: "bubble.left.and.bubble.right")
        if let viewCount = presentation.viewCount {
            Label("\(viewCount.formatted()) views", systemImage: "eye.fill")
        }
        if let categoryName = presentation.categoryName {
            Label(categoryName, systemImage: "folder.fill")
        }
        if let lastPostedAt = presentation.topic.lastPostedAt {
            Label {
                Text("Active ") + Text(lastPostedAt, style: .relative)
            } icon: {
                Image(systemName: "clock.fill")
            }
        }
    }
}

@MainActor
private struct SystemCommunityClipboardWriter: CommunityClipboardWriting {
    func copy(_ value: String) -> Bool {
        UIPasteboard.general.string = value
        return UIPasteboard.general.string == value
    }
}

private struct CommunityNavigationPersistenceNotice: View {
    static let scrollAnchor = "community-navigation-save-notice"

    @ObservedObject var viewModel: CommunityHubViewModel
    @State private var confirmsReset = false

    var body: some View {
        if let issue = viewModel.navigationPersistenceIssue {
            AppCard {
                Label("Navigation Not Saved", systemImage: "exclamationmark.triangle")
                    .font(.headline)
                Text(issue.message)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                if issue.offersReset {
                    Button("Reset Saved Navigation", role: .destructive) { confirmsReset = true }
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("community-navigation-reset")
                } else if issue == .saveFailed {
                    Button { viewModel.retryNavigationSave() } label: {
                        Text("Retry Saving Navigation")
                            .foregroundStyle(Color.primary)
                    }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("community-navigation-save-retry")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("community-navigation-save-status")
            .id(Self.scrollAnchor)
            .confirmationDialog("Reset saved Community navigation?", isPresented: $confirmsReset) {
                Button("Reset Saved Navigation", role: .destructive) { viewModel.resetSavedNavigation() }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This clears only the saved topic path and filters. It does not change posts, drafts, or account settings.")
            }
        }
    }
}

private struct CommunityTopicDetailView: View {
    @AppAppearance private var appearance
    let destination: CommunityTopicNavigationDestination
    @ObservedObject var viewModel: CommunityHubViewModel
    @ObservedObject var editingViewModel: CommunityEditingViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var linkSession = CommunityLinkPresentationSession()
    @State private var scrollTarget: String?
    @State private var postNavigationOutcome: CommunityHubViewModel.PostNavigationOutcome?
    @State private var hasAppeared = false

    private var topic: CommunityTopic { destination.topic }
    private var linkFeedback: CommunityLinkFeedback? { linkSession.feedback }
    private var selectedPostFilter: CommunityTopicPostFilter { viewModel.navigationFilter(for: destination) }

    var body: some View {
        AppScreen(
            title: topic.title,
            subtitle: "Community topic",
            scrollTarget: $scrollTarget
        ) {
            CommunityNavigationPersistenceNotice(viewModel: viewModel)
            topicStateContent
        }
        .navigationTitle("Topic")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(appearance.screenBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .task(id: destination) {
            await loadDestination()
        }
        .onAppear {
            guard hasAppeared else {
                hasAppeared = true
                return
            }
            Task { await loadDestination() }
        }
        .onChange(of: destination) {
            linkSession.invalidate()
            postNavigationOutcome = nil
            scrollTarget = nil
        }
        .onChange(of: dynamicTypeSize) {
            if viewModel.navigationPersistenceIssue == .saveFailed {
                revealNavigationRecoveryOrPreparedPost()
            } else {
                scrollTarget = AppScreenScrollAnchor.header
            }
        }
        .onChange(of: viewModel.navigationPersistenceIssue, initial: true) { previousIssue, issue in
            guard issue == .saveFailed || (previousIssue == .saveFailed && issue == nil) else { return }
            revealNavigationRecoveryOrPreparedPost()
        }
        .sheet(
            isPresented: Binding(
                get: { viewModel.isReplyComposerPresented },
                set: { isPresented in
                    if !isPresented { Task { await viewModel.dismissReplyComposer() } }
                }
            )
        ) {
            CommunityReplyComposerView(topic: topic, viewModel: viewModel)
        }
        .sheet(item: linkPresentationBinding, onDismiss: revealPostLinkFeedback) { presentation in
            linkPresentationContent(presentation)
        }
        .confirmationDialog(
            "Switch reply destination?",
            isPresented: Binding(
                get: { viewModel.replyDraftConflict != nil },
                set: { isPresented in
                    if !isPresented { viewModel.cancelReplyDraftSwitch() }
                }
            )
        ) {
            Button("Keep Saved Draft") { viewModel.keepSavedReplyDraft() }
            if !viewModel.isReplyMutationAmbiguous {
                Button("Discard Draft and Switch", role: .destructive) {
                    Task { await viewModel.discardSavedDraftAndSwitchDestination() }
                }
            }
            Button("Cancel", role: .cancel) { viewModel.cancelReplyDraftSwitch() }
        } message: {
            if let conflict = viewModel.replyDraftConflict {
                Text(
                    "Your saved draft replies to post #\(conflict.saved.replyToPostNumber). "
                        + (viewModel.isReplyMutationAmbiguous
                            ? "Its result must be reconciled before replying to post #\(conflict.requestedPostNumber)."
                            : "Choose whether to keep it or discard it before replying to post #\(conflict.requestedPostNumber).")
                )
            }
        }
        .alert(
            "Saved reply draft is unreadable",
            isPresented: Binding(
                get: { viewModel.isReplyDraftRecoveryPresented },
                set: { isPresented in
                    if !isPresented { viewModel.dismissReplyDraftRecovery() }
                }
            )
        ) {
            Button("Keep Quarantined", role: .cancel) {
                viewModel.dismissReplyDraftRecovery()
            }
            Button("Reset Draft Storage", role: .destructive) {
                Task { await viewModel.resetQuarantinedReplyDrafts() }
            }
        } message: {
            Text(
                "The saved draft could not be read, so the app preserved it and did not send another "
                    + "Community request. Reset draft storage before creating or saving another reply."
            )
        }
        .alert(
            "Pending Community actions are unreadable",
            isPresented: Binding(
                get: { viewModel.isPendingMutationRecoveryPresented },
                set: { isPresented in
                    if !isPresented { viewModel.dismissPendingMutationRecovery() }
                }
            )
        ) {
            Button("Keep Quarantined", role: .cancel) {
                viewModel.dismissPendingMutationRecovery()
            }
            Button("Reset Pending Actions", role: .destructive) {
                Task { await viewModel.resetQuarantinedPendingMutations() }
            }
        } message: {
            Text(
                "The local action ledger could not be read. No reply, like, or bookmark can be sent "
                    + "until you explicitly reset the quarantined ledger."
            )
        }
    }

    @ViewBuilder
    private var topicStateContent: some View {
        switch viewModel.topicDetailState {
        case .idle, .loading:
            AppCard {
                ProgressView("Loading discussion…")
                    .accessibilityIdentifier("community-topic-loading")
            }
        case .loaded(let detail), .stale(let detail, _, _):
            if case .stale(_, let fetchedAt, let reason) = viewModel.topicDetailState {
                if case .rateLimited(let retryAfter) = reason {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        topicRateLimitRecoveryCard(
                            retryAfter: retryAfter,
                            wallClockDate: context.date,
                            title: "Saved Discussion",
                            message: CommunityRecoveryPresentation.savedContentMessage(
                                fetchedAt: fetchedAt,
                                reason: reason
                            )
                        )
                    }
                    .accessibilityIdentifier("community-topic-saved-content-status")
                } else {
                    detailRecoveryCard(
                        title: "Saved Discussion",
                        message: CommunityRecoveryPresentation.savedContentMessage(
                            fetchedAt: fetchedAt,
                            reason: reason
                        ),
                        icon: "clock.arrow.circlepath"
                    )
                    .accessibilityIdentifier("community-topic-saved-content-status")
                }
            }
            if viewModel.isReadOnlyCommunity {
                CommunityReadOnlyParticipationCard(accessibilityIdentifier: "community-topic-reader-notice")
            }
            AppSectionTitle(icon: "bubble.left.and.bubble.right.fill", text: "Discussion")
            AppCard {
                Text(detail.topic.title)
                    .font(.title2.bold())
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                Text(
                    selectedPostFilter == .topReplies
                        ? "\(viewModel.visiblePosts.count) server-ranked posts"
                        : "\(viewModel.visiblePosts.count) shown of \(detail.topic.postsCount) posts"
                )
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .accessibilityIdentifier("community-topic-progress")
                topicMetadata(detail.topic)
                topicLinkActions(detail.topic)
                if let linkFeedback, linkFeedback.sourceID == "topic" {
                    linkFeedbackLabel(linkFeedback)
                        .accessibilityIdentifier("community-link-result")
                }
                replyControl(for: detail)
                topicEditingControl(for: detail)
            }
            topicPostFilterControl(for: detail)
            postNavigationStatus
            ForEach(Array(viewModel.visiblePosts.enumerated()), id: \.element.id) { index, post in
                AppCard {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) {
                            postAuthor(post)
                            Spacer(minLength: 8)
                            postOrdinal(post.postNumber ?? index + 1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            postAuthor(post)
                            postOrdinal(post.postNumber ?? index + 1)
                        }
                    }
                    postMetadata(post)
                    CommunityPostRichContentView(
                        html: post.cookedHTML,
                        postID: post.id,
                        allowsFixtureMedia: viewModel.allowsFixtureRichContentMedia,
                        onShowCommunityHome: {
                            viewModel.navigationPath = []
                            Task {
                                await viewModel.showLatest()
                            }
                        },
                        onSelectCategory: { category in
                            viewModel.navigationPath = []
                            Task {
                                await viewModel.selectCategory(category)
                            }
                        },
                        onRequestExternalConfirmation: { confirmation in
                            linkSession.present(.external(confirmation))
                        }
                    )
                    if let linkFeedback,
                       linkFeedback.sourceID == "external-post-\(post.id)" {
                        linkFeedbackLabel(linkFeedback)
                            .accessibilityIdentifier("community-external-link-result-\(post.id)")
                    }
                    postActions(for: post)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("community-post-\(post.id)")
                .id(
                    CommunityTopicNavigationAnchor.post(
                        post.postNumber ?? index + 1
                    )
                )
            }
            CommunityRelatedTopicsSection(
                topics: detail.relatedTopics,
                categories: viewModel.categories
            )
            postPaginationContent
        case .signedOut:
            detailRecoveryCard(
                title: "Community Session Signed Out",
                message: "The requested \(requestedProjectionName.lowercased()) did not allow a signed-out read. You can return to public topics or use the official website.",
                icon: "person.crop.circle.badge.xmark"
            )
        case .offline:
            detailRecoveryCard(
                title: "\(requestedProjectionName) Is Offline",
                message: "Check your connection and retry the same read-only projection without leaving this topic.",
                icon: "wifi.slash"
            )
        case .serverError:
            detailRecoveryCard(
                title: "\(requestedProjectionName) Is Unavailable",
                message: "The forum returned a server error. Retry the same projection in a moment.",
                icon: "exclamationmark.icloud.fill"
            )
        case .rateLimited(let retryAfter):
            TimelineView(.periodic(from: .now, by: 1)) { context in
                topicRateLimitRecoveryCard(
                    retryAfter: retryAfter,
                    wallClockDate: context.date
                )
            }
        case .permissionDenied:
            detailRecoveryCard(
                title: "\(requestedProjectionName) Not Available",
                message: "This projection may require permission or the discussion may no longer be public.",
                icon: "hand.raised.fill"
            )
        case .malformed:
            detailDestinationRecoveryCard(
                title: "Couldn’t Safely Display \(requestedProjectionName)",
                message: "The Community returned content this app could not validate. Retry the same projection or choose another destination.",
                icon: "exclamationmark.triangle.fill"
            )
        case .unavailable:
            detailDestinationRecoveryCard(
                title: "\(requestedProjectionName) Unavailable",
                message: "This discussion may have moved or no longer be public. Choose another Community destination or retry the same projection.",
                icon: "questionmark.folder.fill"
            )
        case .failed:
            detailRecoveryCard(
                title: "Couldn’t Display \(requestedProjectionName)",
                message: "The response could not be displayed safely. Retry the same projection.",
                icon: "exclamationmark.triangle.fill"
            )
        }
    }

    @ViewBuilder
    private var postNavigationStatus: some View {
        switch postNavigationOutcome {
        case nil, .ready:
            EmptyView()
        case .loading(let postNumber):
            AppCard {
                ProgressView("Loading post #\(postNumber)…")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("community-post-navigation-loading")
        case .unavailable(let postNumber):
            AppCard {
                Label("Post #\(postNumber) Isn’t Available", systemImage: "text.page.slash.fill")
                    .font(.headline)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                Text("The topic loaded, but that exact post is not present in its public post stream.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("community-post-navigation-unavailable")
        case .retryable(let postNumber, let paginationState):
            if case .rateLimited = paginationState {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    postNavigationRetryCard(
                        postNumber: postNumber,
                        paginationState: paginationState,
                        wallClockDate: context.date
                    )
                }
            } else {
                postNavigationRetryCard(
                    postNumber: postNumber,
                    paginationState: paginationState,
                    wallClockDate: nil
                )
            }
        }
    }

    private func postNavigationRetryCard(
        postNumber: Int,
        paginationState: CommunityHubViewModel.PaginationState,
        wallClockDate: Date?
    ) -> some View {
        AppCard {
            Label("Couldn’t Reach Post #\(postNumber)", systemImage: "arrow.clockwise.circle.fill")
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            Text(postNavigationMessage(for: paginationState, postNumber: postNumber))
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button("Retry Post #\(postNumber)") {
                Task { await prepareRequestedPostNavigation() }
            }
            .appProminentButtonStyle()
            .frame(minHeight: 44)
            .disabled(
                wallClockDate.map {
                    !viewModel.canRetryMorePosts(atWallClockDate: $0)
                } ?? !viewModel.canRetryMorePostsNow
            )
            .accessibilityHint("Retries the missing posts without leaving this topic")
            .accessibilityIdentifier("community-post-navigation-retry")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("community-post-navigation-retryable")
    }

    private func prepareRequestedPostNavigation() async {
        guard let postNumber = destination.requestedPostNumber,
              viewModel.navigationPath.last == .topic(destination),
              viewModel.topicDetail?.topic.id == topic.id else {
            return
        }
        postNavigationOutcome = .loading(postNumber: postNumber)
        let outcome = await viewModel.preparePostNavigation(
            topicID: topic.id,
            postNumber: postNumber
        )
        guard !Task.isCancelled, viewModel.navigationPath.last == .topic(destination) else { return }
        postNavigationOutcome = outcome
        if case .ready = outcome {
            await Task.yield()
            guard !Task.isCancelled, viewModel.navigationPath.last == .topic(destination) else { return }
            revealNavigationRecoveryOrPreparedPost()
        }
    }

    private func revealNavigationRecoveryOrPreparedPost() {
        guard viewModel.navigationPath.last == .topic(destination) else { return }
        // An exact-post landing must not hide an actionable save failure. Keep
        // its prepared anchor so a successful retry can return to that post.
        if viewModel.navigationPersistenceIssue == .saveFailed {
            scrollTarget = CommunityNavigationPersistenceNotice.scrollAnchor
        } else if let anchor = postLinkFeedbackAnchor {
            // A dismissal-triggered reload must not hide its retained receipt.
            scrollTarget = anchor
        } else if viewModel.topicDetail?.topic.id == topic.id,
                  let postNavigationOutcome,
                  case .ready(let anchor) = postNavigationOutcome {
            scrollTarget = anchor
        }
    }

    private func loadDestination() async {
        guard viewModel.navigationPath.last == .topic(destination) else { return }
        postNavigationOutcome = nil
        scrollTarget = nil
        revealNavigationRecoveryOrPreparedPost()
        await viewModel.loadNavigationDestination(destination)
        guard !Task.isCancelled, viewModel.navigationPath.last == .topic(destination) else { return }
        await prepareRequestedPostNavigation()
    }

    @ViewBuilder
    private func topicPostFilterControl(for detail: CommunityTopicDetail) -> some View {
        if detail.topic.postsCount > 1 {
            if selectedPostFilter == .topReplies {
                AppCard {
                    Label("Top Replies", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.headline)
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                    Text("Showing \(viewModel.visiblePosts.count) server-ranked posts. This is a summary, not the complete discussion.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    Button("Show All Posts") {
                        viewModel.setNavigationFilter(.all, for: destination)
                        Task { await loadDestination() }
                    }
                    .appProminentButtonStyle()
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityHint("Reloads the complete post stream for this topic")
                    .accessibilityIdentifier("community-topic-show-all-posts")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("community-topic-top-replies-status")
            } else {
                Button("Show Top Replies", systemImage: "line.3.horizontal.decrease.circle") {
                    viewModel.setNavigationFilter(.topReplies, for: destination)
                    Task { await loadDestination() }
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityHint("Loads the server-ranked summary while keeping this topic open")
                .accessibilityIdentifier("community-topic-show-top-replies")
            }
        }
    }

    private var requestedProjectionName: String {
        selectedPostFilter == .topReplies ? "Top Replies" : "Topic"
    }

    private func postNavigationMessage(
        for state: CommunityHubViewModel.PaginationState,
        postNumber: Int
    ) -> String {
        switch state {
        case .signedOut:
            "The public topic loaded, but post #\(postNumber) requires a Community session."
        case .offline:
            "Post #\(postNumber) couldn’t be loaded while offline. Earlier posts remain visible."
        case .serverError(let statusCode):
            "Community returned server error \(statusCode) while loading post #\(postNumber). Earlier posts remain visible."
        case .rateLimited(let retryAfter):
            "Community asked this app to wait \(retryAfter) seconds before loading post #\(postNumber) again."
        case .permissionDenied:
            "Post #\(postNumber) is not available to this Community session."
        case .unavailable:
            "Post #\(postNumber) is no longer available. Earlier posts remain visible."
        case .malformed:
            "Post #\(postNumber) couldn’t be validated safely. Earlier posts remain visible."
        case .failed(let message):
            "Post #\(postNumber) couldn’t be displayed safely. \(message)"
        case .idle, .loading, .exhausted:
            "Post #\(postNumber) couldn’t be loaded. Earlier posts remain visible."
        }
    }

    @ViewBuilder
    private func topicLinkActions(_ loadedTopic: CommunityTopic) -> some View {
        if let topicURL = CommunityCanonicalLinkPolicy.topicURL(for: loadedTopic) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    canonicalLinkActions(
                        url: topicURL,
                        title: loadedTopic.title,
                        kind: .topic,
                        feedbackID: "topic"
                    )
                }
                VStack(alignment: .leading, spacing: 8) {
                    canonicalLinkActions(
                        url: topicURL,
                        title: loadedTopic.title,
                        kind: .topic,
                        feedbackID: "topic"
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func replyControl(for detail: CommunityTopicDetail) -> some View {
        switch viewModel.replyCapability(for: detail) {
        case _ where viewModel.isReadOnlyCommunity:
            EmptyView()
        case .available:
            Label("Reply available", systemImage: "arrowshape.turn.up.left.fill")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        case .signedOut:
            Label("Reply on the official Community website", systemImage: "person.crop.circle.badge.xmark")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        case .permissionDenied:
            Label("You don’t have permission to reply", systemImage: "hand.raised.fill")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        case .unavailable:
            Label("Reply is unavailable for this session", systemImage: "lock.fill")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }

        if viewModel.replyMutationState != .idle,
           !viewModel.isReplyComposerPresented {
            mutationFeedback(viewModel.replyMutationState)
                .accessibilityIdentifier("community-reply-result")
        }
    }

    @ViewBuilder
    private func topicEditingControl(for detail: CommunityTopicDetail) -> some View {
        switch viewModel.topicEditingCapability(for: detail) {
        case _ where viewModel.isReadOnlyCommunity:
            EmptyView()
        case .available:
            Button("Edit Topic", systemImage: "square.and.pencil") {
                Task { await viewModel.presentTopicEditor(for: detail) }
            }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
            .accessibilityHint("Edits this topic’s title and category in the isolated fixture")
            .accessibilityIdentifier("community-topic-edit")
        case .signedOut:
            Label(
                "Check topic-editing access on the official Community website",
                systemImage: "person.crop.circle.badge.xmark"
            )
                .font(.caption)
        case .permissionDenied:
            Label("You don’t have permission to edit this topic", systemImage: "hand.raised.fill")
                .font(.caption)
        case .unavailable:
            Label("Topic editing is unavailable for this session", systemImage: "lock.fill")
                .font(.caption)
        }
        if case .succeeded(_, let result) = editingViewModel.state,
           result.target == .topic(id: detail.topic.id) {
            Label("Fixture topic edit saved locally", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .accessibilityIdentifier("community-topic-edit-result")
        }
    }

    @ViewBuilder
    private func postActions(for post: CommunityPost) -> some View {
        let presentation = viewModel.postActionState(for: post)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { postActionButtons(post, presentation: presentation) }
            VStack(alignment: .leading, spacing: 8) { postActionButtons(post, presentation: presentation) }
        }
        if !viewModel.isReadOnlyCommunity {
            capabilityExplanation(presentation.likeCapability, actionName: "Like")
            capabilityExplanation(presentation.bookmarkCapability, actionName: "Bookmark")
            capabilityExplanation(viewModel.postEditingCapability(for: post), actionName: "Edit")
        }
        if viewModel.canUseCommunityMutations && post.postNumber == nil {
            Text("Reply is unavailable until this post’s destination number is refreshed.")
                .font(.caption)
        }
        postMutationFeedback(
            presentation.likeMutationState,
            post: post,
            family: .like
        )
        postMutationFeedback(
            presentation.bookmarkMutationState,
            post: post,
            family: .bookmark
        )
        if viewModel.hasAcceptedEditingReceipt(for: post) {
            Label("Fixture edit saved locally", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .accessibilityIdentifier("community-post-edit-result-\(post.id)")
        }
    }

    private enum PostActionFamily: Equatable {
        case like
        case bookmark
    }

    @ViewBuilder
    private func postMutationFeedback(
        _ state: CommunityHubViewModel.MutationState,
        post: CommunityPost,
        family: PostActionFamily
    ) -> some View {
        if state != .idle {
            mutationFeedback(state)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
                .accessibilityIdentifier(
                    "community-post-\(family == .like ? "like" : "bookmark")-result-\(post.id)"
                )
                .onChange(of: state, initial: true) { _, currentState in
                    let message = mutationMessage(for: currentState)
                    if !message.isEmpty {
                        AccessibilityNotification.Announcement(message).post()
                    }
                }
            switch state {
            case .offline, .serverError, .retryable:
                postRetryButton(state, post: post, family: family, wallClockDate: nil)
            case .rateLimited:
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(
                            "Retry available in \(viewModel.mutationRetrySecondsRemaining(atWallClockDate: context.date, state: state)) seconds."
                        )
                        .font(.caption)
                        postRetryButton(state, post: post, family: family, wallClockDate: context.date)
                    }
                }
            case .ambiguous:
                Button("Reconcile \(family == .like ? "Like" : "Bookmark") Result") {
                    Task {
                        switch family {
                        case .like: await viewModel.reconcileLikeMutation(for: post)
                        case .bookmark: await viewModel.reconcileBookmarkMutation(for: post)
                        }
                    }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(
                    "community-post-\(family == .like ? "like" : "bookmark")-reconcile-\(post.id)"
                )
            default:
                EmptyView()
            }
        }
    }

    private func postRetryButton(
        _ state: CommunityHubViewModel.MutationState,
        post: CommunityPost,
        family: PostActionFamily,
        wallClockDate: Date?
    ) -> some View {
        Button("Retry Same \(family == .like ? "Like" : "Bookmark") Action") {
            Task {
                switch family {
                case .like: await viewModel.toggleLike(for: post)
                case .bookmark: await viewModel.toggleBookmark(for: post)
                }
            }
        }
        .buttonStyle(.bordered)
        .disabled(
            wallClockDate.map {
                !viewModel.canRetryMutation(atWallClockDate: $0, state: state)
            } ?? !viewModel.canRetryMutation(state)
        )
        .accessibilityIdentifier(
            "community-post-\(family == .like ? "like" : "bookmark")-retry-\(post.id)"
        )
    }

    @ViewBuilder
    private func capabilityExplanation(
        _ capability: CommunityActionCapability,
        actionName: String
    ) -> some View {
        switch capability {
        case .available:
            EmptyView()
        case .signedOut:
            Text("To \(actionName.lowercased()) posts, use the official Community website.")
                .font(.caption)
        case .permissionDenied:
            Text("Your Community account does not have permission to use \(actionName).")
                .font(.caption)
        case .unavailable:
            Text("\(actionName) is unavailable for this session.")
                .font(.caption)
        }
    }

    @ViewBuilder
    private func postActionButtons(
        _ post: CommunityPost,
        presentation: CommunityHubViewModel.PostActionState
    ) -> some View {
        if viewModel.canUseCommunityMutations {
            Button {
                Task { await viewModel.presentReplyComposer(replyingTo: post) }
            } label: {
                Label("Reply", systemImage: "arrowshape.turn.up.left.fill")
            }
            .appProminentButtonStyle()
            .frame(minHeight: 44)
            .disabled(
                post.postNumber == nil ||
                    viewModel.isReplySubmissionBlocked ||
                    (viewModel.topicDetail.map {
                        viewModel.replyCapability(for: $0) != .available
                    } ?? true)
            )
            .accessibilityHint(
                post.postNumber.map { "Replies to post \($0) in this topic" }
                    ?? "Reply destination unavailable until this post is refreshed"
            )
            .accessibilityIdentifier("community-post-reply-\(post.id)")
        }

        if let postNumber = post.postNumber,
           let loadedTopic = viewModel.topicDetail?.topic,
           let postURL = CommunityCanonicalLinkPolicy.postURL(
               for: loadedTopic,
               postNumber: postNumber
           ) {
            canonicalLinkActions(
                url: postURL,
                title: "\(loadedTopic.title), post \(postNumber)",
                kind: .post,
                feedbackID: "post-\(post.id)"
            )
        }
        if let linkFeedback, linkFeedback.sourceID == "post-\(post.id)" {
            linkFeedbackLabel(linkFeedback)
                .accessibilityIdentifier("community-post-link-result-\(post.id)")
                .id("community-post-link-result-\(post.id)")
                .onAppear { revealPostLinkFeedback() }
        }

        if viewModel.canUseCommunityMutations {
            Button {
                Task { await viewModel.toggleLike(for: post) }
            } label: {
                Label(
                    presentation.isLiked ? "Unlike" : "Like",
                    systemImage: presentation.isLiked ? "heart.fill" : "heart"
                )
            }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
            .disabled(
                viewModel.hasUnresolvedMutation(presentation.likeMutationState) ||
                    viewModel.isCommunityMutationPersistenceBlocked ||
                    presentation.likeCapability != .available
            )
            .accessibilityValue(presentation.isLiked ? "Liked" : "Not liked")
            .accessibilityIdentifier("community-post-like-\(post.id)")

            Button {
                Task { await viewModel.toggleBookmark(for: post) }
            } label: {
                Label(
                    presentation.isBookmarked ? "Remove Bookmark" : "Bookmark",
                    systemImage: presentation.isBookmarked ? "bookmark.fill" : "bookmark"
                )
            }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
            .disabled(
                viewModel.hasUnresolvedMutation(presentation.bookmarkMutationState) ||
                    viewModel.isCommunityMutationPersistenceBlocked ||
                    presentation.bookmarkCapability != .available
            )
            .accessibilityValue(presentation.isBookmarked ? "Bookmarked" : "Not bookmarked")
            .accessibilityIdentifier("community-post-bookmark-\(post.id)")

            switch viewModel.postEditingCapability(for: post) {
            case .available:
                Button("Edit", systemImage: "square.and.pencil") {
                    Task { await viewModel.presentPostEditor(for: post) }
                }
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
                .accessibilityLabel("Edit post")
                .accessibilityHint("Edits this post body in the isolated fixture")
                .accessibilityIdentifier("community-post-edit-\(post.id)")
            case .signedOut, .permissionDenied, .unavailable:
                EmptyView()
            }

            if presentation.hasPendingMutation {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Community action in progress")
            }
        }
    }

    @ViewBuilder
    private func canonicalLinkActions(
        url: URL,
        title: String,
        kind: CommunityCanonicalLinkKind,
        feedbackID: String
    ) -> some View {
        Button {
            copyCanonicalLink(url, kind: kind, feedbackID: feedbackID)
        } label: {
            Label("Copy \(kind.title) Link", systemImage: "doc.on.doc")
                .foregroundStyle(Color.primary)
        }
        .buttonStyle(.bordered)
        .frame(minHeight: 44)
        .accessibilityHint("Copies the canonical Community link")
        .accessibilityIdentifier("community-copy-\(kind.rawValue)-link")

        Button {
            guard let validatedRequest = CommunityCanonicalLinkAction.shareRequest(
                url,
                title: title,
                kind: kind,
                feedbackID: feedbackID
            ) else {
                recordLinkFeedback(.shareFailed(kind: kind), sourceID: feedbackID)
                return
            }
            switch viewModel.linkActions.shareDisposition(for: validatedRequest) {
            case .blocked(let outcome):
                recordLinkFeedback(outcome, sourceID: feedbackID)
            case .system, .simulated:
                linkSession.present(.share(validatedRequest))
            }
        } label: {
            Label("Share \(kind.title)", systemImage: "square.and.arrow.up")
                .foregroundStyle(Color.primary)
        }
        .buttonStyle(.bordered)
        .frame(minHeight: 44)
        .accessibilityHint(viewModel.linkActions.isIsolated
            ? "Handles the canonical link locally without starting a system share activity"
            : "Opens the system share sheet with the canonical Community link")
        .accessibilityIdentifier("community-share-\(kind.rawValue)")
    }

    private func copyCanonicalLink(
        _ url: URL,
        kind: CommunityCanonicalLinkKind,
        feedbackID: String
    ) {
        recordLinkFeedback(
            viewModel.linkActions.copy(
                url,
                kind: kind
            ) { SystemCommunityClipboardWriter() },
            sourceID: feedbackID,
            isSimulated: viewModel.linkActions.isIsolated
        )
    }

    private func recordLinkFeedback(
        _ outcome: CommunityLinkActionOutcome,
        sourceID: String,
        isSimulated: Bool = false
    ) {
        linkSession.feedback = CommunityLinkFeedback(sourceID: sourceID, outcome: outcome, isSimulated: isSimulated)
        announceLinkFeedback()
        // Direct Copy/blocked Share may repeat the same outcome without a new label.
        revealPostLinkFeedback()
    }

    private var postLinkFeedbackAnchor: String? {
        guard linkSession.active == nil,
              viewModel.navigationPath.last == .topic(destination),
              viewModel.topicDetail?.topic.id == topic.id,
              let linkFeedback,
              let post = viewModel.visiblePosts.first(where: { linkFeedback.sourceID == "post-\($0.id)" }) else {
            return nil
        }
        return "community-post-link-result-\(post.id)"
    }

    private func revealPostLinkFeedback() {
        guard let anchor = postLinkFeedbackAnchor else { return }
        scrollTarget = viewModel.navigationPersistenceIssue == .saveFailed
            ? CommunityNavigationPersistenceNotice.scrollAnchor
            : anchor
    }

    private var linkPresentationBinding: Binding<CommunityLinkPresentation?> {
        let presentationID = linkSession.active?.id
        return Binding(
            get: { linkSession.active },
            set: { newValue in
                guard case nil = newValue, let presentationID else { return }
                if linkSession.dismiss(id: presentationID, isSimulated: viewModel.linkActions.simulatesInteractionOutcomes) {
                    announceLinkFeedback()
                }
            }
        )
    }

    @ViewBuilder
    private func linkPresentationContent(_ presentation: CommunityLinkPresentation) -> some View {
        switch presentation.content {
        case .external(let confirmation):
            CommunityExternalLinkConfirmationSheet(
                confirmation: confirmation,
                linkActions: viewModel.linkActions,
                onResult: { outcome, isSimulated in
                    finishLinkPresentation(presentation.id, outcome: outcome, isSimulated: isSimulated)
                }
            )
        case .share(let request):
            if viewModel.linkActions.simulatesInteractionOutcomes {
                CommunityFixtureShareSheet(request: request) { outcome in
                    finishLinkPresentation(presentation.id, outcome: outcome, isSimulated: true)
                    linkSession.dismiss(id: presentation.id, isSimulated: true)
                }
            } else {
                CommunityActivityShareSheet(request: request) { outcome in
                    finishLinkPresentation(presentation.id, outcome: outcome, isSimulated: false)
                    linkSession.dismiss(id: presentation.id, isSimulated: false)
                }
            }
        }
    }

    private func finishLinkPresentation(_ id: UUID, outcome: CommunityLinkActionOutcome, isSimulated: Bool) {
        if linkSession.finish(id: id, outcome: outcome, isSimulated: isSimulated) {
            announceLinkFeedback()
        }
    }

    private func announceLinkFeedback() {
        if let feedback = linkSession.feedback {
            AccessibilityNotification.Announcement(feedback.message).post()
        }
    }

    private func linkFeedbackLabel(_ feedback: CommunityLinkFeedback) -> some View {
        Label(feedback.message, systemImage: feedback.outcome.symbolName)
            .font(.caption)
            .foregroundStyle(
                feedback.outcome.isFailure
                    ? (colorScheme == .dark
                        ? Color(red: 1.0, green: 0.45, blue: 0.42)
                        : AppTheme.errorText(for: colorScheme))
                    : AppTheme.secondaryText(for: colorScheme)
            )
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(feedback.message)
            .accessibilityAddTraits(.updatesFrequently)
    }

    private func mutationFeedback(
        _ state: CommunityHubViewModel.MutationState
    ) -> some View {
        Label(mutationMessage(for: state), systemImage: mutationIcon(for: state))
            .font(.caption)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func mutationMessage(
        for state: CommunityHubViewModel.MutationState
    ) -> String {
        switch state {
        case .idle:
            ""
        case .pending(let attempt):
            CommunityHubViewModel.action(for: attempt).progressLabel
        case .succeeded(_, let message), .failed(_, let message):
            message
        case .signedOut:
            "Sign in to Community before using this action."
        case .permissionDenied:
            "Your Community account doesn’t have permission for this action."
        case .offline:
            "This action couldn’t reach Community. Nothing was retried automatically."
        case .serverError(_, let statusCode):
            "Community returned server error \(statusCode). Nothing was retried automatically."
        case .rateLimited(_, let retryAt):
            "Community asked this app to wait until \(retryAt.formatted(date: .omitted, time: .standard)) before trying again."
        case .retryable(_, let message):
            message
        case .ambiguous:
            "Community may have accepted this action. Reconcile its result before trying again."
        }
    }

    private func mutationIcon(
        for state: CommunityHubViewModel.MutationState
    ) -> String {
        switch state {
        case .idle: "circle"
        case .pending: "hourglass"
        case .succeeded: "checkmark.circle.fill"
        case .signedOut: "person.crop.circle.badge.xmark"
        case .permissionDenied: "hand.raised.fill"
        case .offline: "wifi.slash"
        case .serverError, .retryable, .failed: "exclamationmark.triangle.fill"
        case .rateLimited: "clock.badge.exclamationmark"
        case .ambiguous: "questionmark.circle.fill"
        }
    }

    private func detailRecoveryCard(title: String, message: String, icon: String) -> some View {
        AppCard {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button("Retry Topic") { Task { await loadDestination() } }
                .appProminentButtonStyle()
                .frame(minHeight: 44)
                .accessibilityIdentifier("community-topic-retry")
        }
    }

    private func topicRateLimitRecoveryCard(
        retryAfter: Int,
        wallClockDate: Date,
        title: String = "Please Wait",
        message: String? = nil
    ) -> some View {
        let canRetry = viewModel.canRetryTopic(
            id: topic.id,
            filter: selectedPostFilter,
            atWallClockDate: wallClockDate
        )
        let secondsRemaining = viewModel.topicRetrySecondsRemaining(at: wallClockDate)
        return AppCard {
            Label(title, systemImage: "clock.badge.exclamationmark")
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            Text(
                message
                    ?? ("The forum asked this app to wait \(retryAfter) seconds before loading "
                        + "\(requestedProjectionName.lowercased()) again.")
            )
            .font(.subheadline)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button(canRetry ? "Retry Topic" : "Retry in \(secondsRemaining)s") {
                Task { await loadDestination() }
            }
            .appProminentButtonStyle()
            .frame(minHeight: 44)
            .disabled(!canRetry)
            .accessibilityIdentifier("community-topic-retry")
        }
    }

    private func detailDestinationRecoveryCard(
        title: String,
        message: String,
        icon: String
    ) -> some View {
        AppCard {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button("Retry Topic") { Task { await loadDestination() } }
                .appProminentButtonStyle()
                .frame(minHeight: 44)
                .accessibilityIdentifier("community-topic-retry")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { detailUnavailableDestinations }
                VStack(alignment: .leading, spacing: 8) { detailUnavailableDestinations }
            }
            .accessibilityIdentifier("community-topic-unavailable-destinations")
        }
    }

    @ViewBuilder
    private var detailUnavailableDestinations: some View {
        Button("Home") {
            viewModel.navigationPath = []
            Task { await viewModel.showLatest() }
        }
        .buttonStyle(.bordered)
        Button("Search") {
            viewModel.showSearch()
            viewModel.navigationPath = []
        }
        .buttonStyle(.bordered)
        Button("Popular") {
            viewModel.navigationPath = []
            Task { await viewModel.showTop(period: .weekly) }
        }
        .buttonStyle(.bordered)
        Button("Recent") {
            viewModel.navigationPath = []
            Task { await viewModel.showLatest() }
        }
        .buttonStyle(.bordered)
    }

    @ViewBuilder
    private func topicMetadata(_ topic: CommunityTopic) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { topicIdentityMetadata(topic) }
            VStack(alignment: .leading, spacing: 4) { topicIdentityMetadata(topic) }
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { topicActivityMetadata(topic) }
            VStack(alignment: .leading, spacing: 4) { topicActivityMetadata(topic) }
        }
    }

    @ViewBuilder
    private func topicIdentityMetadata(_ topic: CommunityTopic) -> some View {
        if let categoryName = categoryName(for: topic.categoryID) {
            Label(categoryName, systemImage: "folder.fill")
        }
        if topic.isPinned {
            Label("Pinned", systemImage: "pin.fill")
        }
        if topic.isClosed {
            Label("Closed", systemImage: "lock.fill")
        }
        if topic.isSolved {
            Label("Solved", systemImage: "checkmark.seal.fill")
        }
    }

    @ViewBuilder
    private func topicActivityMetadata(_ topic: CommunityTopic) -> some View {
        if let viewCount = topic.viewCount {
            Label("\(viewCount) views", systemImage: "eye.fill")
        }
        if let likeCount = topic.likeCount {
            Label("\(likeCount) likes", systemImage: "heart.fill")
        }
        if let createdAt = topic.createdAt {
            Label("Created \(formatted(createdAt))", systemImage: "calendar")
        }
        if let lastPostedAt = topic.lastPostedAt {
            Label("Active \(formatted(lastPostedAt))", systemImage: "clock.fill")
        }
    }

    private func categoryName(for categoryID: Int?) -> String? {
        guard let categoryID else { return nil }
        return viewModel.categories.first(where: { $0.id == categoryID })?.name
    }

    private func postAuthor(_ post: CommunityPost) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(post.authorDisplayName ?? post.authorUsername)
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            if let authorSummary = authorSummary(post) {
                Text(authorSummary)
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        }
    }

    private func authorSummary(_ post: CommunityPost) -> String? {
        var components: [String] = []
        if post.authorDisplayName != nil {
            components.append("@\(post.authorUsername)")
        }
        if let authorTitle = post.authorTitle, !authorTitle.isEmpty {
            components.append(authorTitle)
        }
        if let authorTrustLevel = post.authorTrustLevel {
            components.append("Trust \(authorTrustLevel)")
        }
        return components.isEmpty ? nil : components.joined(separator: " · ")
    }

    private func postOrdinal(_ ordinal: Int) -> some View {
        Text("Post \(ordinal)")
            .font(.caption)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
    }

    @ViewBuilder
    private func postMetadata(_ post: CommunityPost) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { postMetadataLabels(post) }
            VStack(alignment: .leading, spacing: 4) { postMetadataLabels(post) }
        }
    }

    @ViewBuilder
    private func postMetadataLabels(_ post: CommunityPost) -> some View {
        if let createdAt = post.createdAt {
            Label(formatted(createdAt), systemImage: "calendar")
        }
        if let editCount = post.editCount, editCount > 0 {
            Label(editDescription(count: editCount, updatedAt: post.updatedAt), systemImage: "pencil")
        }
        if let replyCount = post.replyCount {
            Label("\(replyCount) replies", systemImage: "arrowshape.turn.up.left.fill")
        }
        if let readCount = post.readCount {
            Label("\(readCount) reads", systemImage: "eye")
        }
        if let likeCount = viewModel.postActionState(for: post).likeCount {
            Label("\(likeCount) likes", systemImage: "heart.fill")
        }
        if let linkCount = post.linkCount {
            Label("\(linkCount) links", systemImage: "link")
        }
    }

    private func editDescription(count: Int, updatedAt: Date?) -> String {
        let countDescription = count == 1 ? "Edited once" : "Edited \(count) times"
        guard let updatedAt else { return countDescription }
        return "\(countDescription) · \(formatted(updatedAt))"
    }

    private func formatted(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    @ViewBuilder
    private var postPaginationContent: some View {
        switch viewModel.postPaginationState {
        case .idle where viewModel.hasMorePosts:
            Button("Load More Posts") { Task { await viewModel.loadMorePosts() } }
                .appProminentButtonStyle()
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .accessibilityHint("Loads the next posts without changing discussion order")
                .accessibilityIdentifier("community-load-more-posts")
        case .loading:
            AppCard {
                ProgressView("Loading more posts…")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("community-post-pagination-loading")
            }
        case .signedOut:
            postPaginationRecoveryCard(
                title: "Community Session Signed Out",
                message: "The posts already shown remain available. Sign in on the official website or retry public reading."
            )
        case .offline:
            postPaginationRecoveryCard(
                title: "More Posts Are Offline",
                message: "The posts already shown remain available while you check your connection."
            )
        case .serverError:
            postPaginationRecoveryCard(
                title: "More Posts Are Unavailable",
                message: "The forum returned a server error. The posts already shown were not removed."
            )
        case .rateLimited(let retryAfter):
            postRateLimitRecoveryCard(fallbackRetryAfter: retryAfter)
        case .permissionDenied:
            postPaginationRecoveryCard(
                title: "More Posts Aren’t Available",
                message: "Later posts may require permission or may no longer be public."
            )
        case .unavailable:
            postPaginationRecoveryCard(
                title: "More Posts Are No Longer Available",
                message: "The posts already shown remain available. The requested page was not found."
            )
        case .malformed:
            postPaginationRecoveryCard(
                title: "Couldn’t Safely Display More Posts",
                message: "The response could not be validated. The posts already shown remain available."
            )
        case .failed:
            postPaginationRecoveryCard(
                title: "Couldn’t Load More Posts",
                message: "The response could not be displayed safely. The posts already shown remain available."
            )
        case .exhausted, .idle:
            Text("End of discussion")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .frame(maxWidth: .infinity, alignment: .center)
                .accessibilityIdentifier("community-post-pagination-end")
        }
    }

    private func postPaginationRecoveryCard(title: String, message: String) -> some View {
        AppCard {
            Text(title)
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button("Retry More Posts") { Task { await viewModel.retryMorePosts() } }
                .appProminentButtonStyle()
                .frame(minHeight: 44)
                .disabled(!viewModel.canRetryMorePostsNow)
                .accessibilityIdentifier("community-post-pagination-retry")
        }
    }

    private func postRateLimitRecoveryCard(fallbackRetryAfter: Int) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = viewModel.postPaginationRetryDeadline == nil
                ? fallbackRetryAfter
                : viewModel.postRetrySecondsRemaining(at: context.date)
            AppCard {
                Text("Please Wait")
                    .font(.headline)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                Text("The forum asked this app to wait \(remaining) seconds. The posts already shown remain available.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button("Retry More Posts") { Task { await viewModel.retryMorePosts() } }
                    .appProminentButtonStyle()
                    .frame(minHeight: 44)
                    .disabled(!viewModel.canRetryMorePosts(atWallClockDate: context.date))
                    .accessibilityIdentifier("community-post-pagination-retry")
            }
        }
    }
}

private struct CommunityReplyComposerView: View {
    @AppAppearance private var appearance
    let topic: CommunityTopic
    @ObservedObject var viewModel: CommunityHubViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    // UIKit owns the actual responder; an unassociated SwiftUI FocusState can
    // reset this request during draft updates and dismiss the native keyboard.
    @State private var isEditorFocused = false
    @State private var showsDiscardConfirmation = false

    private var draftBinding: Binding<String> {
        Binding(
            get: { viewModel.replyDraft },
            set: { viewModel.updateReplyDraft($0, topicID: topic.id) }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(
                            viewModel.replyDestinationPostNumber.map { "Reply to post #\($0)" }
                                ?? "Reply destination unavailable"
                        )
                        .font(.headline)
                        Text(topic.title)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("community-reply-destination")

                    CommunityRawBodyEditor(
                        text: draftBinding,
                        isFocused: Binding(
                            get: { isEditorFocused },
                            set: { isEditorFocused = $0 }
                        ),
                        isEditable: !viewModel.isReplyDraftLocked,
                        documentID: "reply-\(topic.id)-\(viewModel.replyDestinationPostNumber ?? 0)",
                        minimumHeight: 180,
                        editorLabel: "Reply text",
                        editorHint: viewModel.replyDraftRecoveryState == .quarantined
                            ? "Draft storage is quarantined. Reset it before editing or submitting this reply."
                            : viewModel.isReplyDraftLocked
                                ? "This exact payload is locked until its pending result is resolved or safely discarded"
                                : "Enter a multiline reply to the selected post",
                        editorIdentifier: "community-reply-editor",
                        insertionIdentifier: "community-reply-insert-spoiler"
                    )
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(appearance.cardBackground)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(appearance.cardBorder, lineWidth: 1)
                        }

                    replyStatus
                    Spacer(minLength: 0)
                }
            }
            .padding()
            .navigationTitle("Reply")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { Task { await viewModel.dismissReplyComposer() } }
                        .disabled(viewModel.replyMutationState.isPending)
                        .accessibilityIdentifier("community-reply-cancel")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Reply") { Task { await viewModel.submitReply() } }
                        .disabled(
                            viewModel.replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                viewModel.isReplySubmissionBlocked ||
                                viewModel.replyMutationState.isPending ||
                                viewModel.hasUnresolvedMutation(viewModel.replyMutationState) ||
                                !viewModel.canRetryMutationIfNeeded(viewModel.replyMutationState)
                        )
                        .accessibilityIdentifier("community-reply-submit")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isEditorFocused = false }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !viewModel.replyDraft.isEmpty,
                   !viewModel.replyMutationState.isPending,
                   !viewModel.isReplyMutationAmbiguous {
                    Button("Discard Draft", role: .destructive) {
                        isEditorFocused = false
                        showsDiscardConfirmation = true
                    }
                    .padding(.horizontal)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("community-reply-discard")
                }
            }
            .sheet(isPresented: $showsDiscardConfirmation) {
                discardConfirmation
            }
            .interactiveDismissDisabled(viewModel.replyMutationState.isPending)
            .task { isEditorFocused = !viewModel.isReplyDraftLocked }
            .onDisappear { Task { await viewModel.persistReplyDraft() } }
        }
    }

    private var discardConfirmation: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("This removes only the saved draft on this device. It does not cancel a submitted reply.")
                        .fixedSize(horizontal: false, vertical: true)
                    Text("A request with an uncertain result can’t be discarded here and must be reconciled.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.body)
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                let actionLayout = verticalSizeClass == .compact
                    ? AnyLayout(HStackLayout(spacing: 12))
                    : AnyLayout(VStackLayout(spacing: 12))
                actionLayout {
                    Button("Keep Draft", role: .cancel) {
                        showsDiscardConfirmation = false
                    }
                    .buttonStyle(DiscardConfirmationButtonStyle())
                    .accessibilityIdentifier("community-reply-discard-keep")

                    Button("Discard Draft", role: .destructive) {
                        showsDiscardConfirmation = false
                        Task { await viewModel.discardReplyDraft() }
                    }
                    .buttonStyle(DiscardConfirmationButtonStyle())
                    .accessibilityIdentifier("community-reply-discard-confirm")
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(.background)
            }
            .navigationTitle("Discard Draft")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private struct DiscardConfirmationButtonStyle: ButtonStyle {
        @AppAppearance private var appearance
        @Environment(\.colorScheme) private var colorScheme

        func makeBody(configuration: Configuration) -> some View {
            let isDestructive = configuration.role == .destructive
            let destructiveFill = colorScheme == .dark
                ? Color(.sRGB, red: 0.64, green: 0.10, blue: 0.12, opacity: 1)
                : Color(.sRGB, red: 0.70, green: 0.10, blue: 0.08, opacity: 1)
            let shape = RoundedRectangle(cornerRadius: 12)

            configuration.label
                .font(.body.weight(.semibold))
                .foregroundStyle(isDestructive ? Color.white : AppTheme.primaryText(for: colorScheme))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(shape.fill(isDestructive ? destructiveFill : appearance.cardBackground))
                .overlay {
                    shape.strokeBorder(
                        configuration.isPressed
                            ? AppTheme.primaryText(for: colorScheme)
                            : appearance.cardBorder,
                        lineWidth: configuration.isPressed ? 2 : 1
                    )
                }
                .contentShape(shape)
        }
    }

    @ViewBuilder
    private var replyStatus: some View {
        Group {
            if viewModel.replyDraftRecoveryState == .quarantined {
                replyFailure("Draft storage is quarantined. Reset it before editing or submitting.")
            } else if viewModel.isCommunityMutationPersistenceBlocked {
                replyFailure("Pending Community actions are quarantined. Reset them before submitting.")
            } else {
                switch viewModel.replyMutationState {
        case .idle:
            if let validation = viewModel.replyValidationMessage {
                replyFailure(validation)
            } else {
                Text("Your draft is saved locally until this reply succeeds or you discard it.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        case .pending(let attempt):
            Label(
                CommunityHubViewModel.action(for: attempt).progressLabel,
                systemImage: "hourglass"
            )
            .accessibilityIdentifier("community-reply-pending")
        case .succeeded(_, let message):
            Label(message, systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .accessibilityIdentifier("community-reply-success")
        case .signedOut:
            replyFailure("Sign in to Community before replying.")
        case .permissionDenied:
            replyFailure("Your Community account doesn’t have permission to reply here.")
        case .offline:
            replyRetry(
                "The reply was proven not to have left this device. The exact frozen draft is safe to retry.",
                wallClockDate: nil
            )
        case .serverError(_, let statusCode):
            replyFailure("Community returned server error \(statusCode). Reconcile the frozen reply before any retry.")
        case .rateLimited(_, let retryAt):
            TimelineView(.periodic(from: .now, by: 1)) { context in
                replyRetry(
                    "Wait \(viewModel.mutationRetrySecondsRemaining(atWallClockDate: context.date, state: viewModel.replyMutationState)) seconds before retrying the exact frozen reply (deadline \(retryAt.formatted(date: .omitted, time: .standard))).",
                    wallClockDate: context.date
                )
            }
        case .retryable(_, let message):
            replyRetry(message, wallClockDate: nil)
        case .ambiguous:
            VStack(alignment: .leading, spacing: 8) {
                replyFailure("Community may have accepted this reply. Do not submit it again until its result is reconciled.")
                Button("Reconcile Result") { Task { await viewModel.reconcileReply() } }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("community-reply-reconcile")
            }
        case .failed(_, let message):
            replyFailure(message)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.updatesFrequently)
        .onChange(of: viewModel.replyMutationState, initial: true) { _, state in
            let message = replyAccessibilityMessage(for: state)
            if !message.isEmpty {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    private func replyFailure(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("community-reply-failure")
    }

    private func replyAccessibilityMessage(
        for state: CommunityHubViewModel.MutationState
    ) -> String {
        switch state {
        case .idle:
            return viewModel.replyValidationMessage ?? ""
        case .pending(let attempt):
            return CommunityHubViewModel.action(for: attempt).progressLabel
        case .succeeded(_, let message), .failed(_, let message), .retryable(_, let message):
            return message
        case .signedOut:
            return "Sign in to Community before replying."
        case .permissionDenied:
            return "Your Community account doesn’t have permission to reply here."
        case .offline:
            return "The reply was not sent. The exact frozen draft is safe to retry."
        case .serverError(_, let statusCode):
            return "Community returned server error \(statusCode). Reconciliation is required."
        case .rateLimited:
            return "Community rate limited this reply. The exact draft remains frozen."
        case .ambiguous:
            return "Community may have accepted this reply. Reconcile before trying again."
        }
    }

    private func replyRetry(_ message: String, wallClockDate: Date?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            replyFailure(message)
            Button("Retry Same Reply") { Task { await viewModel.submitReply() } }
                .buttonStyle(.bordered)
                .disabled(
                    viewModel.isReplySubmissionBlocked ||
                    wallClockDate.map {
                        !viewModel.canRetryMutation(
                            atWallClockDate: $0,
                            state: viewModel.replyMutationState
                        )
                    } ?? !viewModel.canRetryMutation(viewModel.replyMutationState)
                )
                .accessibilityIdentifier("community-reply-retry")
        }
    }
}

import Combine
import CryptoKit
import Foundation
import WaniKaniCore

/// Reads one preferences snapshot without repairing or removing recovery evidence.
/// A malformed registry is unresolved work, not an empty list of journals.
@MainActor
enum CachedAccountMutationInspection {
    private static let communityRegistry = "WaniKani.Account.Community.PendingMutationKeys.v1"
    private static let materialRegistry = "WaniKani.Account.Subject.StudyMaterialMutationKeys.v1"
    private static let communityPrefix = "WaniKani.Account.Community.PendingMutations.v1."
    private static let materialPrefix = "WaniKani.Account.Subject.StudyMaterialMutation.v1."

    static func hasReplyDraft(in defaults: UserDefaults) -> Bool {
        let values = defaults.dictionaryRepresentation()
        let prefix = "WaniKani.Account.Community.ReplyDrafts.v1."
        if let raw = values["WaniKani.Account.Community.ReplyDraftKeys.v1"] {
            guard let keys = raw as? [String], keys.allSatisfy({ $0.hasPrefix(prefix) }) else { return true }
        }
        for (key, value) in values where key.hasPrefix(prefix) {
            guard let data = value as? Data else { return true }
            let decoder = JSONDecoder()
            if let archive = try? decoder.decode(CommunityReplyDraftArchive.self, from: data) {
                guard archive.version == 1, archive.quarantinedPayload == nil,
                      archive.drafts?.isEmpty == true else { return true }
            } else if (try? decoder.decode([String: CommunityReplyDraft].self, from: data))?.isEmpty != true {
                return true
            }
        }
        return false
    }

    static func pendingCount(in defaults: UserDefaults) -> Int {
        let values = defaults.dictionaryRepresentation()
        func registeredKeys(_ registry: String) -> Set<String>? {
            guard let raw = values[registry] else { return [] }
            guard let keys = raw as? [String], keys.allSatisfy({ !$0.isEmpty }) else { return nil }
            return Set(keys)
        }
        guard var communityKeys = registeredKeys(communityRegistry),
              var materialKeys = registeredKeys(materialRegistry) else { return 1 }
        // A missing or damaged registry must not hide a journal that still exists.
        communityKeys.formUnion(values.keys.filter { $0.hasPrefix(communityPrefix) })
        materialKeys.formUnion(values.keys.filter { $0.hasPrefix(materialPrefix) })
        var count = 0
        for key in communityKeys {
            // Registration precedes the first save. No value is legitimately empty;
            // an existing value of an unexpected type remains unresolved.
            guard let raw = values[key] else { continue }
            count += communityPendingCount(raw)
        }
        // Keep the existing conservative rule for study-material journals: every
        // retained value requires online reconciliation, regardless of raw type.
        count += materialKeys.filter { values[$0] != nil }.count
        return count
    }

    private static func communityPendingCount(_ raw: Any) -> Int {
        guard let data = raw as? Data else { return 1 }
        let decoder = JSONDecoder()
        if let archive = try? decoder.decode(CommunityPendingMutationArchive.self, from: data) {
            guard archive.version == 1, archive.quarantinedPayload == nil,
                  let records = archive.records,
                  records.allSatisfy({ key, record in key == record.id }) else { return 1 }
            return records.count
        }
        if let records = try? decoder.decode([String: CommunityPendingMutationRecord].self, from: data) {
            guard records.allSatisfy({ key, record in key == record.id }) else { return 1 }
            return records.count
        }
        if let attempts = try? decoder.decode([String: CommunityMutationAttempt].self, from: data) {
            guard attempts.allSatisfy({ key, attempt in key == attempt.id }) else { return 1 }
            return attempts.count
        }
        return 1
    }
}

@MainActor
protocol RootAppBootstrapping {
    func bootstrap(
        apiToken: String,
        progress: @escaping @MainActor (String) -> Void
    ) async throws
}

struct RootBootstrapFailure: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case offline
        case server(statusCode: Int)
        case rateLimited(retryAfter: Int)
        case other
    }

    let kind: Kind
    let message: String
    let offersTokenEntry: Bool

    init(kind: Kind, message: String, offersTokenEntry: Bool = false) {
        self.kind = kind
        self.message = message
        self.offersTokenEntry = offersTokenEntry
    }

    init(error: Error) {
        offersTokenEntry = false
        switch error {
        case NetworkError.noConnection:
            kind = .offline
        case NetworkError.serverError(let statusCode):
            kind = .server(statusCode: statusCode)
        case NetworkError.rateLimited(let retryAfter):
            kind = .rateLimited(retryAfter: retryAfter)
        default:
            kind = .other
        }
        message = error.localizedDescription
    }
}

struct CachedContinuationPresentation: Equatable, Sendable {
    let freshness: String
    let details: String
    let unavailableReason: String?
}

struct CachedAccountManifestDisplaySnapshot: Codable, Equatable, Sendable {
    let currentLevel: Int
    let subjectCount: Int
    let assignmentCount: Int
    let subjects: [CachedSubjectDisplay]
}

struct CachedAccountManifest: Codable, Equatable, Sendable {
    static let currentVersion = 2

    let version: Int
    let accountScope: String
    let userIdentityHash: String
    let successfulSyncAt: Date?
    let displaySnapshot: CachedAccountManifestDisplaySnapshot?

    init(
        accountScope: String,
        userIdentityHash: String,
        successfulSyncAt: Date?,
        displaySnapshot: CachedAccountManifestDisplaySnapshot?
    ) {
        version = Self.currentVersion
        self.accountScope = accountScope
        self.userIdentityHash = userIdentityHash
        self.successfulSyncAt = successfulSyncAt
        self.displaySnapshot = displaySnapshot
    }
}

struct CachedSubjectDisplay: Codable, Equatable, Sendable, Identifiable {
    let id: Int
    let object: String
    let characters: String?
    let primaryMeaning: String

    init(id: Int, object: String, characters: String?, primaryMeaning: String) {
        self.id = id
        self.object = object
        self.characters = characters
        self.primaryMeaning = primaryMeaning
    }

    init(subject: SubjectSnapshot) {
        self.init(
            id: subject.id,
            object: subject.object,
            characters: subject.characters,
            primaryMeaning: subject.primaryMeaning ?? "Meaning unavailable"
        )
    }
}

struct CachedReadOnlyAccountSnapshot: Equatable, Sendable {
    let currentLevel: Int
    let subjectCount: Int
    let assignmentCount: Int
    let successfulSyncAt: Date
    let subjects: [CachedSubjectDisplay]
}

struct CachedAccountInspection: Sendable {
    let userIdentityHash: String
    let currentLevel: Int
    let subjects: [SubjectSnapshot]
    let assignmentCount: Int
    let pendingMutationCount: Int
    var totalSubjectCount: Int? = nil

    var subjectCount: Int { totalSubjectCount ?? subjects.count }
}

enum CachedAccountInspectionFailure: Error, Equatable, Sendable {
    case unreadable
}

enum CachedContinuationState: Equatable, Sendable {
    case fresh
    case stale
    case missingManifest
    case missingSyncTime
    case wrongAccount
    case partial
    case corrupt
    case pendingMutation
    case accessUnverified
    case unreadable
}

struct CachedContinuationPolicy: Equatable, Sendable {
    let state: CachedContinuationState
    let lastSyncDate: Date?
    let limitations: [String]
    let snapshot: CachedReadOnlyAccountSnapshot?

    var isEligible: Bool {
        (state == .fresh || state == .stale) && snapshot != nil
    }

    func presentation(referenceDate: Date = Date()) -> CachedContinuationPresentation {
        let freshness: String
        if let lastSyncDate {
            let age = max(0, referenceDate.timeIntervalSince(lastSyncDate))
            if age < 60 {
                freshness = "Last synced less than a minute ago."
            } else if age < 3_600 {
                let minutes = Int(age / 60)
                freshness = "Last synced \(minutes) minute\(minutes == 1 ? "" : "s") ago."
            } else if age < 86_400 {
                let hours = Int(age / 3_600)
                freshness = "Last synced \(hours) hour\(hours == 1 ? "" : "s") ago."
            } else {
                let days = Int(age / 86_400)
                freshness = "Last synced \(days) day\(days == 1 ? "" : "s") ago."
            }
        } else {
            freshness = "The last successful sync time is unavailable."
        }

        let unavailableReason: String? = switch state {
        case .fresh, .stale:
            nil
        case .missingManifest:
            "No verified cached account is available."
        case .missingSyncTime:
            "The cached account has no verified successful-sync time."
        case .wrongAccount:
            "Cached data belongs to a different account and cannot be opened."
        case .partial:
            "The cached account is incomplete and cannot be opened safely."
        case .corrupt:
            "The cached-account manifest is damaged and cannot be read safely."
        case .pendingMutation:
            "Cached mode is unavailable while local study changes are pending."
        case .unreadable:
            "Local account data could not be read safely."
        case .accessUnverified:
            limitations.first ?? "Reconnect and verify account access before opening cached data."
        }
        return CachedContinuationPresentation(
            freshness: freshness,
            details: ([freshness] + limitations).joined(separator: " "),
            unavailableReason: unavailableReason
        )
    }

    static let unavailable = CachedContinuationPolicy(
        state: .missingManifest,
        lastSyncDate: nil,
        limitations: ["Cached mode never performs network requests or study mutations."],
        snapshot: nil
    )

    static func verificationRequired(reason: String) -> CachedContinuationPolicy {
        CachedContinuationPolicy(state: .accessUnverified, lastSyncDate: nil, limitations: [reason], snapshot: nil)
    }

    static let accessUnverified = CachedContinuationPolicy(
        state: .accessUnverified, lastSyncDate: nil,
        limitations: ["Saved account access needs verification. Retry Sync when connected."], snapshot: nil
    )
}

struct CachedContinuationEvaluator {
    static let staleInterval: TimeInterval = 86_400

    func evaluate(
        currentAccountScope: String?,
        manifestData: Data?,
        inspection: Result<CachedAccountInspection, CachedAccountInspectionFailure>,
        referenceDate: Date
    ) -> CachedContinuationPolicy {
        let baseLimitations = [
            "Cached mode is read-only.",
            "It never refreshes data or submits lessons, reviews, settings, or community changes."
        ]
        guard let manifestData else {
            return policy(.missingManifest, limitations: baseLimitations)
        }
        guard let manifest = try? JSONDecoder().decode(
            CachedAccountManifest.self,
            from: manifestData
        ), manifest.version == CachedAccountManifest.currentVersion else {
            return policy(.corrupt, limitations: baseLimitations)
        }
        guard let successfulSyncAt = manifest.successfulSyncAt else {
            return policy(.missingSyncTime, limitations: baseLimitations)
        }
        guard let displaySnapshot = manifest.displaySnapshot,
              isValid(displaySnapshot) else {
            return policy(
                .partial,
                lastSyncDate: successfulSyncAt,
                limitations: baseLimitations
            )
        }
        guard let currentAccountScope,
              !currentAccountScope.isEmpty,
              currentAccountScope == manifest.accountScope else {
            return policy(
                .wrongAccount,
                lastSyncDate: successfulSyncAt,
                limitations: baseLimitations
            )
        }
        guard case .success(let inspection) = inspection else {
            return policy(
                .unreadable,
                lastSyncDate: successfulSyncAt,
                limitations: baseLimitations
            )
        }
        guard inspection.userIdentityHash == manifest.userIdentityHash else {
            return policy(
                .wrongAccount,
                lastSyncDate: successfulSyncAt,
                limitations: baseLimitations
            )
        }
        guard inspection.pendingMutationCount == 0 else {
            return policy(
                .pendingMutation,
                lastSyncDate: successfulSyncAt,
                limitations: baseLimitations
            )
        }

        let isStale = referenceDate.timeIntervalSince(successfulSyncAt) > Self.staleInterval
        let state: CachedContinuationState = isStale ? .stale : .fresh
        let staleDisclosure = isStale
            ? ["This cache is more than 24 hours old and may be substantially out of date."]
            : []
        return CachedContinuationPolicy(
            state: state,
            lastSyncDate: successfulSyncAt,
            limitations: staleDisclosure + baseLimitations,
            snapshot: CachedReadOnlyAccountSnapshot(
                currentLevel: displaySnapshot.currentLevel,
                subjectCount: displaySnapshot.subjectCount,
                assignmentCount: displaySnapshot.assignmentCount,
                successfulSyncAt: successfulSyncAt,
                subjects: displaySnapshot.subjects
            )
        )
    }

    private func isValid(_ snapshot: CachedAccountManifestDisplaySnapshot) -> Bool {
        snapshot.currentLevel > 0 &&
            snapshot.subjectCount > 0 &&
            snapshot.assignmentCount >= 0 &&
            snapshot.subjects.count == min(20, snapshot.subjectCount) &&
            Set(snapshot.subjects.map(\.id)).count == snapshot.subjects.count &&
            snapshot.subjects.allSatisfy {
                $0.id > 0 && !$0.object.isEmpty && !$0.primaryMeaning.isEmpty
            }
    }

    private func policy(
        _ state: CachedContinuationState,
        lastSyncDate: Date? = nil,
        limitations: [String]
    ) -> CachedContinuationPolicy {
        CachedContinuationPolicy(
            state: state,
            lastSyncDate: lastSyncDate,
            limitations: limitations,
            snapshot: nil
        )
    }
}

@MainActor
protocol CachedAccountManifestStoring: AnyObject {
    var data: Data? { get set }
}

@MainActor
final class PreferencesCachedAccountManifestStore: CachedAccountManifestStoring {
    private let preferences: PreferencesManager

    init(preferences: PreferencesManager) {
        self.preferences = preferences
    }

    var data: Data? {
        get { preferences.cachedAccountManifestData }
        set { preferences.cachedAccountManifestData = newValue }
    }
}

@MainActor
final class UserDefaultsCachedAccountManifestStore: CachedAccountManifestStoring {
    private static let key = "WaniKani.Fixture.CachedAccountManifest.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var data: Data? {
        get { defaults.data(forKey: Self.key) }
        set { defaults.set(newValue, forKey: Self.key) }
    }
}

enum CachedAccountIdentityHasher {
    static func hash(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

@MainActor
final class RootBootstrapStatus: ObservableObject {
    @Published private(set) var lastFailure: RootBootstrapFailure?
    @Published private(set) var continuedWithCachedData = false

    func recordFailure(_ error: Error) -> RootBootstrapFailure {
        let failure = RootBootstrapFailure(error: error)
        lastFailure = failure
        continuedWithCachedData = false
        return failure
    }

    @discardableResult
    func recordCachedContinuation(policy: CachedContinuationPolicy) -> Bool {
        guard lastFailure != nil, policy.isEligible else { return false }
        continuedWithCachedData = true
        return true
    }

    func clear() {
        lastFailure = nil
        continuedWithCachedData = false
    }
}

import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct CachedAccountStateTests {
    private let syncDate = Date(timeIntervalSince1970: 1_700_000_000)
    private let scope = "synthetic-cache-account"
    private let identity = "synthetic-user-identity"

    @Test
    func unverifiedAccessNeverExposesTheLegacyDisplayOrFreshness() {
        let policy = CachedContinuationPolicy.accessUnverified
        #expect(!policy.isEligible)
        #expect(policy.snapshot == nil)
        #expect(policy.lastSyncDate == nil)
        #expect(policy.presentation().unavailableReason != nil)
    }

    @Test(arguments: [86_399.0, 86_400.0, 86_401.0])
    func freshnessIncludesExactlyTwentyFourHours(age: TimeInterval) throws {
        let policy = try evaluate(age: age)

        #expect(policy.state == (age > 86_400 ? .stale : .fresh))
        #expect(policy.isEligible)
        #expect(policy.lastSyncDate == syncDate)
        #expect(policy.snapshot?.successfulSyncAt == syncDate)
        #expect(policy.limitations.contains("Cached mode is read-only."))
    }

    @Test
    func continuationUsesSavedDisplayInsteadOfChangedLiveInspection() throws {
        let live = CachedAccountInspection(
            userIdentityHash: identity,
            currentLevel: 99,
            subjects: [],
            assignmentCount: 999,
            pendingMutationCount: 0
        )
        let policy = CachedContinuationEvaluator().evaluate(
            currentAccountScope: scope,
            manifestData: try manifestData(),
            inspection: .success(live),
            referenceDate: syncDate
        )
        let snapshot = try #require(policy.snapshot)

        #expect(snapshot.currentLevel == 2)
        #expect(snapshot.subjectCount == 1)
        #expect(snapshot.assignmentCount == 3)
        #expect(snapshot.subjects == [savedSubject])
    }

    enum Rejection: CaseIterable {
        case missingManifest, corruptManifest, wrongVersion, missingSyncTime
        case missingDisplay, emptyDisplay, duplicateSubjects, invalidSubject
        case missingScope, emptyScope, wrongScope, wrongIdentity, unreadable, pending
    }

    @Test(arguments: Rejection.allCases)
    func deniedInputsNeverExposeACachedSnapshot(reason: Rejection) throws {
        var data: Data? = try manifestData()
        var currentScope: String? = scope
        var inspection: Result<CachedAccountInspection, CachedAccountInspectionFailure> = .success(makeInspection())
        let expected: CachedContinuationState
        switch reason {
        case .missingManifest:
            data = nil
            expected = .missingManifest
        case .corruptManifest:
            data = Data("not-json".utf8)
            expected = .corrupt
        case .wrongVersion:
            data = try modifiedManifest { $0["version"] = 1 }
            expected = .corrupt
        case .missingSyncTime:
            data = try modifiedManifest { $0.removeValue(forKey: "successfulSyncAt") }
            expected = .missingSyncTime
        case .missingDisplay:
            data = try modifiedManifest { $0.removeValue(forKey: "displaySnapshot") }
            expected = .partial
        case .emptyDisplay:
            data = try manifestData(subjects: [])
            expected = .partial
        case .duplicateSubjects:
            data = try manifestData(subjects: [savedSubject, savedSubject], subjectCount: 2)
            expected = .partial
        case .invalidSubject:
            data = try manifestData(subjects: [
                CachedSubjectDisplay(id: 0, object: "radical", characters: nil, primaryMeaning: "One")
            ])
            expected = .partial
        case .missingScope:
            currentScope = nil
            expected = .wrongAccount
        case .emptyScope:
            currentScope = ""
            expected = .wrongAccount
        case .wrongScope:
            currentScope = "another-synthetic-account"
            expected = .wrongAccount
        case .wrongIdentity:
            inspection = .success(makeInspection(userIdentity: "another-synthetic-user"))
            expected = .wrongAccount
        case .unreadable:
            inspection = .failure(.unreadable)
            expected = .unreadable
        case .pending:
            inspection = .success(makeInspection(pendingCount: 1))
            expected = .pendingMutation
        }
        let policy = CachedContinuationEvaluator().evaluate(
            currentAccountScope: currentScope,
            manifestData: data,
            inspection: inspection,
            referenceDate: syncDate
        )

        #expect(policy.state == expected)
        #expect(policy.isEligible == false)
        #expect(policy.snapshot == nil)
        #expect(policy.presentation(referenceDate: syncDate).unavailableReason != nil)
    }

    @Test
    func matchingEmptyManifestAndCurrentScopesStillRejectContinuation() throws {
        let data = try modifiedManifest { $0["accountScope"] = "" }
        let policy = CachedContinuationEvaluator().evaluate(
            currentAccountScope: "",
            manifestData: data,
            inspection: .success(makeInspection()),
            referenceDate: syncDate
        )

        #expect(policy.state == .wrongAccount)
        #expect(policy.isEligible == false)
        #expect(policy.snapshot == nil)
    }

    @Test
    func bootstrapStatusRequiresFailureAndEligibleCacheThenResets() throws {
        let status = RootBootstrapStatus()
        let eligible = try evaluate()
        #expect(status.recordCachedContinuation(policy: eligible) == false)

        let failure = status.recordFailure(NetworkError.noConnection)
        #expect(failure.kind == .offline)
        #expect(status.lastFailure == failure)
        #expect(status.recordCachedContinuation(policy: .unavailable) == false)
        #expect(status.recordCachedContinuation(policy: eligible))
        #expect(status.continuedWithCachedData)

        _ = status.recordFailure(NetworkError.serverError(statusCode: 503))
        #expect(status.lastFailure?.kind == .server(statusCode: 503))
        #expect(status.continuedWithCachedData == false)
        #expect(status.recordCachedContinuation(policy: eligible))
        status.clear()
        #expect(status.lastFailure == nil)
        #expect(status.continuedWithCachedData == false)
        #expect(status.recordCachedContinuation(policy: eligible) == false)
    }

    @Test
    func failureKindsPreserveSettingsAttemptClassification() {
        let cases: [(Error, RootBootstrapFailure.Kind, SettingsSyncAttemptRecord.Failure)] = [
            (NetworkError.noConnection, .offline, .offline),
            (NetworkError.serverError(statusCode: 503), .server(statusCode: 503), .server),
            (NetworkError.rateLimited(retryAfter: 30), .rateLimited(retryAfter: 30), .rateLimited),
            (SyntheticFailure(), .other, .unknown)
        ]
        for (error, kind, settingsFailure) in cases {
            let failure = RootBootstrapFailure(error: error)
            #expect(failure.kind == kind)
            #expect(SettingsSyncAttemptRecord.Failure(failure) == settingsFailure)
        }
        #expect(RootBootstrapFailure(error: SyntheticFailure()).message == "Synthetic bootstrap failure")
    }

    @Test
    func manifestAdapterUsesItsOriginalKeyAndClearsOnlyThatValue() throws {
        try withDefaults { defaults in
            let store = UserDefaultsCachedAccountManifestStore(defaults: defaults)
            let data = try manifestData()
            defaults.set("preserve", forKey: "unrelated-test-value")
            #expect(store.data == nil)
            store.data = data
            #expect(store.data == data)
            #expect(defaults.data(forKey: "WaniKani.Fixture.CachedAccountManifest.v1") == data)
            store.data = nil
            #expect(store.data == nil)
            #expect(defaults.string(forKey: "unrelated-test-value") == "preserve")
        }
    }

    @Test(arguments: [
        SettingsSyncAttemptRecord.Failure.offline, .server, .rateLimited, .unknown
    ])
    func settingsAttemptRoundTripsOnlyForItsAccount(failure: SettingsSyncAttemptRecord.Failure) throws {
        try withDefaults { defaults in
            let store = UserDefaultsSettingsSyncAttemptStore(defaults: defaults, key: "attempt")
            let record = SettingsSyncAttemptRecord(accountScope: scope, failure: failure, attemptedAt: syncDate)
            store.save(record)
            #expect(store.load(accountScope: scope) == record)
            #expect(store.load(accountScope: "another-synthetic-account") == nil)
            #expect(store.load(accountScope: "") == nil)
            #expect(store.load(accountScope: scope) == record)
            store.clear()
            #expect(store.load(accountScope: scope) == nil)
            #expect(defaults.object(forKey: "attempt") == nil)
        }
    }

    @Test
    func emptyScopeSaveCannotCreateOrOverwriteAnAttempt() throws {
        try withDefaults { defaults in
            let store = UserDefaultsSettingsSyncAttemptStore(defaults: defaults, key: "attempt")
            let empty = SettingsSyncAttemptRecord(accountScope: "", failure: .unknown, attemptedAt: syncDate)
            store.save(empty)
            #expect(defaults.object(forKey: "attempt") == nil)
            let valid = SettingsSyncAttemptRecord(accountScope: scope, failure: .offline, attemptedAt: syncDate)
            store.save(valid)
            let savedData = defaults.data(forKey: "attempt")
            store.save(empty)
            #expect(defaults.data(forKey: "attempt") == savedData)
            #expect(store.load(accountScope: scope) == valid)
        }
    }

    @Test
    func unreadableAttemptIsRejectedWithoutDeletingRecoveryEvidence() throws {
        try withDefaults { defaults in
            let store = UserDefaultsSettingsSyncAttemptStore(defaults: defaults, key: "attempt")
            let invalid = Data("not-json".utf8)
            defaults.set(invalid, forKey: "attempt")
            #expect(store.load(accountScope: scope) == nil)
            #expect(defaults.data(forKey: "attempt") == invalid)
        }
    }

    @Test
    func communityPendingPayloadsKeepTheirOriginalCodingAndIdentifiers() throws {
        let cases: [(CommunityMutationAttempt.Payload, Int?, Int?)] = [
            (.reply(topicID: 10, postNumber: 2, raw: "Synthetic reply"), 10, nil),
            (.like(postID: 20), nil, 20),
            (.unlike(postID: 21), nil, 21),
            (.bookmark(postID: 22), nil, 22),
            (.unbookmark(postID: 23, bookmarkID: 30), nil, 23)
        ]
        for (payload, topicID, postID) in cases {
            let original = CommunityMutationAttempt(id: "synthetic-attempt", payload: payload, createdAt: syncDate)
            let decoded = try JSONDecoder().decode(
                CommunityMutationAttempt.self,
                from: JSONEncoder().encode(original)
            )
            #expect(decoded == original)
            #expect(decoded.topicID == topicID)
            #expect(decoded.postID == postID)
        }
    }

    @Test
    func subjectDisplayAndIdentityHashPreserveSourceProjection() {
        let subject = SubjectSnapshot(
            id: 101, object: "radical", characters: "一", slug: "one", level: 1,
            meanings: [.init(meaning: "One", primary: true, acceptedAnswer: true)], readings: []
        )
        #expect(CachedSubjectDisplay(subject: subject) == savedSubject)
        #expect(CachedAccountIdentityHasher.hash("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    private var savedSubject: CachedSubjectDisplay {
        CachedSubjectDisplay(id: 101, object: "radical", characters: "一", primaryMeaning: "One")
    }

    private func makeInspection(userIdentity: String? = nil, pendingCount: Int = 0) -> CachedAccountInspection {
        CachedAccountInspection(
            userIdentityHash: userIdentity ?? identity, currentLevel: 2,
            subjects: [], assignmentCount: 3, pendingMutationCount: pendingCount
        )
    }

    private func manifestData(subjects: [CachedSubjectDisplay]? = nil, subjectCount: Int = 1) throws -> Data {
        try JSONEncoder().encode(CachedAccountManifest(
            accountScope: scope, userIdentityHash: identity, successfulSyncAt: syncDate,
            displaySnapshot: CachedAccountManifestDisplaySnapshot(
                currentLevel: 2, subjectCount: subjectCount, assignmentCount: 3,
                subjects: subjects ?? [savedSubject]
            )
        ))
    }

    private func modifiedManifest(_ modify: (inout [String: Any]) -> Void) throws -> Data {
        var object = try #require(JSONSerialization.jsonObject(with: manifestData()) as? [String: Any])
        modify(&object)
        return try JSONSerialization.data(withJSONObject: object)
    }

    private func evaluate(age: TimeInterval = 0) throws -> CachedContinuationPolicy {
        CachedContinuationEvaluator().evaluate(
            currentAccountScope: scope, manifestData: try manifestData(),
            inspection: .success(makeInspection()), referenceDate: syncDate.addingTimeInterval(age)
        )
    }

    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "com.wanikani.app.tests.cached-state.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    private struct SyntheticFailure: LocalizedError {
        var errorDescription: String? { "Synthetic bootstrap failure" }
    }
}

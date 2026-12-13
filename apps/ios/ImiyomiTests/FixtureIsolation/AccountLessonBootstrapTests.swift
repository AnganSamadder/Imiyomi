import Foundation
import Testing
@testable import WaniKaniCore
@testable import WaniKani

@MainActor
struct AccountLessonBootstrapTests {
    @Test
    func freshStorageDoesNotFetchIdentityOrWriteMetadata() async throws {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        try await verify(storage.defaults, users: [], counts: counts()) {
            Issue.record("Fresh storage must not verify an old identity")
            return "unexpected"
        }
        #expect(storage.defaults.persistentDomain(forName: storage.name)?.isEmpty != false)
    }

    @Test(arguments: AccountPersistenceSchemaFamily.allCases.filter { $0 != .user })
    func noUserWithAnyResidualFamilyIsRejected(family: AccountPersistenceSchemaFamily) async {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        await #expect(throws: AccountRuntime.OwnershipError.unidentifiedStorage) {
            try await verify(storage.defaults, users: [], counts: counts(residual: family)) { "unexpected" }
        }
    }

    @Test(arguments: ["cachedAccountManifest.v1", "lastSyncDate", "lessonSession",
                      "lessonSession.quarantine.v1", "lessonSession.corrupted.v1"])
    func wrongRawTypesCannotCollapseIntoEmptyStorage(key: String) async {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        storage.defaults.set("malformed synthetic metadata", forKey: key)
        await #expect(throws: AccountRuntime.OwnershipError.unreadableMetadata) {
            try await verify(storage.defaults, users: [], counts: counts()) { "unexpected" }
        }
        #expect(storage.defaults.string(forKey: key) == "malformed synthetic metadata")
    }

    @Test
    func malformedRegistryIsRejectedWithoutRemovingIt() async {
        for key in AccountRuntime.accountRegistryKeys {
            let storage = OwnerTestDefaults()
            defer { storage.dispose() }
            storage.defaults.set(Data([1, 2]), forKey: key)
            await #expect(throws: AccountRuntime.OwnershipError.unreadableMetadata) {
                try await verify(storage.defaults, users: ["user"], counts: counts(users: 1)) { "user" }
            }
            #expect(storage.defaults.data(forKey: key) == Data([1, 2]))
        }
    }

    @Test(arguments: [false, true])
    func retainedJournalBytesAreNeverFresh(quarantined: Bool) async {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        let key = quarantined ? "lessonSession.quarantine.v1" : "lessonSession"
        let bytes = Data([0, 255, 8])
        storage.defaults.set(bytes, forKey: key)
        await #expect(throws: AccountRuntime.OwnershipError.unidentifiedStorage) {
            try await verify(storage.defaults, users: [], counts: counts()) { "unexpected" }
        }
        #expect(storage.defaults.data(forKey: key) == bytes)
    }

    @Test
    func numericCorruptionMarkerIsNotABoolean() async {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        storage.defaults.set(2, forKey: "lessonSession.corrupted.v1")
        await #expect(throws: AccountRuntime.OwnershipError.unreadableMetadata) {
            try await verify(storage.defaults, users: ["user"], counts: counts(users: 1)) { "user" }
        }
    }

    @Test
    func matchingManifestAvoidsIdentityRequestAndPreservesJournals() async throws {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        let data = try manifest(user: "user", token: "token")
        storage.defaults.set(data, forKey: "cachedAccountManifest.v1")
        storage.defaults.set(Data([7]), forKey: "lessonSession.quarantine.v1")
        try await verify(storage.defaults, users: ["user"], counts: counts(users: 1)) {
            Issue.record("Matching scope should not fetch identity")
            return "unexpected"
        }
        #expect(storage.defaults.data(forKey: "cachedAccountManifest.v1") == data)
        #expect(storage.defaults.data(forKey: "lessonSession.quarantine.v1") == Data([7]))
    }

    @Test
    func registeredEmptyCommunityJournalDoesNotBlockRetainedAccount() async throws {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        let registry = "WaniKani.Account.Community.PendingMutationKeys.v1"
        let journalKey = "WaniKani.Account.Community.PendingMutations.v1.synthetic-account"
        let data = try manifest(user: "user", token: "token")
        storage.defaults.set(data, forKey: "cachedAccountManifest.v1")
        storage.defaults.set([journalKey], forKey: registry)

        try await verify(storage.defaults, users: ["user"], counts: counts(users: 1)) {
            Issue.record("An unchanged retained account must not fetch identity")
            return "unexpected"
        }

        #expect(storage.defaults.object(forKey: journalKey) == nil)
        #expect(storage.defaults.stringArray(forKey: registry) == [journalKey])
        #expect(storage.defaults.data(forKey: "cachedAccountManifest.v1") == data)
    }

    @Test
    func malformedRegisteredCommunityJournalRemainsRejected() async throws {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        let registry = "WaniKani.Account.Community.PendingMutationKeys.v1"
        let journalKey = "WaniKani.Account.Community.PendingMutations.v1.synthetic-account"
        storage.defaults.set(try manifest(user: "user", token: "token"), forKey: "cachedAccountManifest.v1")
        storage.defaults.set([journalKey], forKey: registry)
        storage.defaults.set("invalid journal", forKey: journalKey)

        await #expect(throws: AccountRuntime.OwnershipError.unreadableMetadata) {
            try await verify(storage.defaults, users: ["user"], counts: counts(users: 1)) { "unexpected" }
        }
        #expect(storage.defaults.string(forKey: journalKey) == "invalid journal")
    }

    @Test(arguments: ["missing", "rotated", "corrupt", "old-version"])
    func retainedUserNeedsReadOnlyIdentityRepair(reason: String) async throws {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        if reason == "rotated" { storage.defaults.set(try manifest(user: "user", token: "old"), forKey: "cachedAccountManifest.v1") }
        if reason == "corrupt" { storage.defaults.set(Data([255]), forKey: "cachedAccountManifest.v1") }
        if reason == "old-version" {
            var json = try #require(JSONSerialization.jsonObject(with: manifest(user: "user", token: "token")) as? [String: Any])
            json["version"] = 1
            storage.defaults.set(try JSONSerialization.data(withJSONObject: json), forKey: "cachedAccountManifest.v1")
        }
        let before = storage.defaults.data(forKey: "cachedAccountManifest.v1")
        var requests = 0
        try await verify(storage.defaults, users: ["user"], counts: counts(users: 1)) { requests += 1; return "user" }
        #expect(requests == 1)
        #expect(storage.defaults.data(forKey: "cachedAccountManifest.v1") == before)
        #expect(storage.defaults.object(forKey: "lastSyncDate") == nil)
    }

    @Test
    func contradictoryOrMultipleUsersCannotAuthorizeRepair() async throws {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        storage.defaults.set(try manifest(user: "other", token: "token"), forKey: "cachedAccountManifest.v1")
        var requests = 0
        await #expect(throws: AccountRuntime.OwnershipError.wrongAccount) {
            try await verify(storage.defaults, users: ["user"], counts: counts(users: 1)) { requests += 1; return "user" }
        }
        await #expect(throws: AccountRuntime.OwnershipError.unidentifiedStorage) {
            try await verify(storage.defaults, users: ["user", "other"], counts: counts(users: 2)) { requests += 1; return "user" }
        }
        #expect(requests == 0)
    }

    @Test(arguments: [false, true])
    func identityResponseCannotAuthorizeWrongOrRetiredOwner(retired: Bool) async {
        let storage = OwnerTestDefaults()
        defer { storage.dispose() }
        let gate = LessonTestGate<String>()
        var current = true
        let task = Task {
            try await AccountRuntime.verifyRetainedAccount(token: "token", defaults: storage.defaults,
                readback: counts(users: 1), inspection: inspection(["user"]), isCurrent: { current },
                fetchUserID: { try await gate.wait() })
        }
        await gate.waitUntilStarted()
        if retired { current = false }
        gate.release(.success(retired ? "user" : "other"))
        await #expect(throws: retired ? AccountRuntime.OwnershipError.retired : .wrongAccount) { try await task.value }
        #expect(storage.defaults.object(forKey: "cachedAccountManifest.v1") == nil)
    }

    @Test(arguments: [AccountFixtureScenario.lessonsReady, .lessonsEmpty])
    func ownerDistinguishesSuccessfulBootstrapFromEmptyQueue(scenario: AccountFixtureScenario) async throws {
        let runtime = fixture(scenario)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        await runtime.openLessons()
        #expect(runtime.bootstrapState == .ready)
        let engine = try #require(runtime.lessonViewModel)
        await engine.load()
        #expect(engine.state == (scenario == .lessonsEmpty ? .empty : .studying))
        let fixture = try #require(runtime.lessonFixture)
        let saved = try #require(fixture.defaults.data(forKey: "cachedAccountManifest.v1"))
        let decoded = try JSONDecoder().decode(CachedAccountManifest.self, from: saved)
        #expect(decoded.accountScope == CachedAccountIdentityHasher.hash("fixture-initial-token"))
        #expect(decoded.displaySnapshot?.subjects.map(\.id) == [101])
        #expect(runtime.currentSettingsSyncAttempt() == nil)
        runtime.closeLessons()
        #expect(engine.isRetired)
        #expect(runtime.lessonViewModel == nil)
    }

    @Test
    func offlineRecoveryKeepsManifestAndUsesReadOnlyOriginalFlow() async throws {
        let runtime = fixture(.lessonsOfflineCache)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let defaults = try #require(runtime.lessonFixture?.defaults)
        let original = defaults.data(forKey: "cachedAccountManifest.v1")
        await runtime.openLessons()
        #expect(runtime.lessonViewModel == nil)
        #expect(defaults.data(forKey: "cachedAccountManifest.v1") == original)
        #expect(runtime.currentSettingsSyncAttempt() != nil)
        runtime.continueWithCachedLessons()
        guard case .cached(let snapshot, _) = runtime.bootstrapState else { Issue.record("Expected original cached flow"); return }
        #expect(snapshot.subjectCount == 1)
        #expect(runtime.lessonViewModel == nil)
    }

    @Test
    func rejectedRawMetadataCannotUseCacheOrRecordFailureAttempt() async throws {
        let runtime = fixture(.lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let defaults = try #require(runtime.lessonFixture?.defaults)
        let original = defaults.data(forKey: "cachedAccountManifest.v1")
        defaults.set("wrong type", forKey: "lastSyncDate")
        await runtime.openLessons()
        guard case .failed(let failure, _) = runtime.bootstrapState else { Issue.record("Expected rejection"); return }
        #expect(!runtime.cachedRecoveryPresentation(failure: failure).recovery.isEligible)
        runtime.continueWithCachedLessons()
        guard case .failed = runtime.bootstrapState else { Issue.record("Rejected ownership became cache access"); return }
        #expect(defaults.data(forKey: "cachedAccountManifest.v1") == original)
        #expect(defaults.object(forKey: "WaniKani.Account.Settings.SyncAttemptKeys.v1") == nil)
    }

    @Test
    func warmCachedAdmissionRejectsMalformedMutationMetadataWithoutRemovingIt() async throws {
        let community = "WaniKani.Account.Community.PendingMutationKeys.v1"
        let materials = "WaniKani.Account.Subject.StudyMaterialMutationKeys.v1"
        let journal = "WaniKani.Account.Community.PendingMutations.v1.synthetic"
        let cases: [[String: Any]] = [
            [community: Data([0, 255])],
            [community: ["valid-key", 7]],
            [materials: "invalid registry"],
            [community: [""]],
            [community: [journal], journal: "invalid journal"],
            [community: [journal], journal: Data([0, 255])]
        ]
        for values in cases {
            let runtime = fixture(.lessonsOfflineCache)
            defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
            let defaults = try #require(runtime.lessonFixture?.defaults)
            await runtime.openLessons()
            #expect(runtime.makeCachedContinuationPolicy().isEligible)
            for (key, value) in values { defaults.set(value, forKey: key) }
            let original = NSDictionary(dictionary: defaults.dictionaryRepresentation())

            #expect(runtime.makeCachedContinuationPolicy().state == .pendingMutation)
            runtime.continueWithCachedLessons()
            guard case .failed = runtime.bootstrapState else {
                Issue.record("Unreadable mutation state must not open cached content")
                continue
            }
            #expect(runtime.lessonViewModel == nil)
            #expect(original.isEqual(to: defaults.dictionaryRepresentation()))
        }
    }

    @Test
    func warmCachedAdmissionRejectsOrphanMutationJournalsWithoutRemovingThem() async throws {
        for key in [
            "WaniKani.Account.Community.PendingMutations.v1.synthetic",
            "WaniKani.Account.Subject.StudyMaterialMutation.v1.synthetic.subject.101"
        ] {
            let runtime = fixture(.lessonsOfflineCache)
            defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
            let defaults = try #require(runtime.lessonFixture?.defaults)
            await runtime.openLessons()
            #expect(runtime.makeCachedContinuationPolicy().isEligible)
            let original = Data([0, 255, 8])
            defaults.set(original, forKey: key)
            #expect(runtime.makeCachedContinuationPolicy().state == .pendingMutation)
            runtime.continueWithCachedLessons()
            guard case .failed = runtime.bootstrapState else {
                Issue.record("An orphan mutation record must not open cached content")
                continue
            }
            #expect(defaults.data(forKey: key) == original)
            #expect(runtime.lessonViewModel == nil)
        }
    }

    @Test
    func warmCachedAdmissionAllowsMissingAndEmptyJournalsAndPreservesDrafts() async throws {
        let runtime = fixture(.lessonsOfflineCache)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let defaults = try #require(runtime.lessonFixture?.defaults)
        await runtime.openLessons()
        let prefix = "WaniKani.Account.Community.PendingMutations.v1."
        defaults.set([prefix + "missing", prefix + "empty"],
                     forKey: "WaniKani.Account.Community.PendingMutationKeys.v1")
        defaults.set(Data("{}".utf8), forKey: prefix + "empty")
        defaults.set(Data("{}".utf8), forKey: prefix + "unregistered-empty")
        defaults.set(Data([0, 255]), forKey: "WaniKani.Account.Community.ReplyDrafts.v1.synthetic")
        let original = NSDictionary(dictionary: defaults.dictionaryRepresentation())

        #expect(runtime.makeCachedContinuationPolicy().isEligible)
        runtime.continueWithCachedLessons()
        guard case .cached = runtime.bootstrapState else {
            Issue.record("Legitimate empty journals must not block read-only cached entry")
            return
        }
        #expect(runtime.lessonViewModel == nil)
        #expect(original.isEqual(to: defaults.dictionaryRepresentation()))
    }

    @Test
    func clearedCurrentCommunityArchiveAllowsCachedEntryWithoutRewritingIt() async throws {
        for registered in [false, true] {
            let runtime = fixture(.lessonsOfflineCache)
            defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
            let defaults = try #require(runtime.lessonFixture?.defaults)
            await runtime.openLessons()
            #expect(runtime.makeCachedContinuationPolicy().isEligible)
            let key = "WaniKani.Account.Community.PendingMutations.v1.synthetic"
            if registered {
                defaults.set([key], forKey: "WaniKani.Account.Community.PendingMutationKeys.v1")
            }
            let store = UserDefaultsCommunityPendingMutationStore(defaults: defaults, key: key)
            let attempt = CommunityMutationAttempt(
                id: "synthetic-attempt", payload: .like(postID: 20), createdAt: Date()
            )
            #expect(await store.savePendingAttempt(attempt) == .stored)
            #expect(runtime.makeCachedContinuationPolicy().state == .pendingMutation)
            #expect(await store.clearPendingAttempt(id: attempt.id) == .stored)
            let bytes = try #require(defaults.data(forKey: key))
            #expect(try JSONDecoder().decode(CommunityPendingMutationArchive.self, from: bytes) == .active([:]))

            #expect(runtime.makeCachedContinuationPolicy().isEligible)
            runtime.continueWithCachedLessons()
            guard case .cached = runtime.bootstrapState else {
                Issue.record("The current store's cleared archive must allow cached entry")
                continue
            }
            #expect(defaults.data(forKey: key) == bytes)
            #expect(runtime.lessonViewModel == nil)
        }
    }

    @Test
    func unresolvedCommunityArchiveFormatsRemainBlockedAndUnchanged() async throws {
        let runtime = fixture(.lessonsOfflineCache)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let defaults = try #require(runtime.lessonFixture?.defaults)
        await runtime.openLessons()
        let key = "WaniKani.Account.Community.PendingMutations.v1.synthetic"
        let attempt = CommunityMutationAttempt(
            id: "synthetic-attempt", payload: .like(postID: 20), createdAt: Date()
        )
        let record = CommunityPendingMutationRecord(attempt: attempt, recovery: .ambiguous)
        let encoder = JSONEncoder()
        let cases = [
            try encoder.encode(CommunityPendingMutationArchive.active([record.id: record])),
            try encoder.encode(CommunityPendingMutationArchive.active(["wrong-identity": record])),
            try encoder.encode(CommunityPendingMutationArchive.quarantined(Data([0, 255]))),
            try encoder.encode(CommunityPendingMutationArchive(version: 99, records: [:], quarantinedPayload: nil)),
            try encoder.encode(CommunityPendingMutationArchive(version: 1, records: [:], quarantinedPayload: Data())),
            try encoder.encode([record.id: record]),
            try encoder.encode([attempt.id: attempt])
        ]
        for bytes in cases {
            defaults.set(bytes, forKey: key)
            #expect(runtime.makeCachedContinuationPolicy().state == .pendingMutation)
            runtime.continueWithCachedLessons()
            guard case .failed = runtime.bootstrapState else {
                Issue.record("Unresolved Community evidence must not open cached content")
                continue
            }
            #expect(defaults.data(forKey: key) == bytes)
            #expect(runtime.lessonViewModel == nil)
        }
    }

    @Test
    func publishedAuthorityGatesLegacyPreviewWithoutRewritingItsManifest() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "NativeReference-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let runtime = referenceFixture(store: store)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        await runtime.openLessons()
        let defaults = try #require(runtime.lessonFixture?.defaults)
        let original = defaults.data(forKey: "cachedAccountManifest.v1")
        #expect(runtime.makeCachedContinuationPolicy().isEligible)
        let firstOfflineAttempt = try store.authority.begin(
            credentialScope: CachedAccountIdentityHasher.hash("fixture-initial-token"))
        try store.authority.finishFailure(firstOfflineAttempt, allowPrevious: true, at: Date())
        #expect(runtime.makeCachedContinuationPolicy().isEligible)
        #expect(defaults.data(forKey: "cachedAccountManifest.v1") == original)
        let attempt = try store.authority.begin(
            credentialScope: CachedAccountIdentityHasher.hash("fixture-initial-token"))
        #expect(runtime.makeCachedContinuationPolicy().state == .accessUnverified)
        try await publishReference(store: store, attempt: attempt)
        #expect(runtime.makeCachedContinuationPolicy().isEligible)
        let reader = try await runtime.openOfflineReference()
        #expect(reader.receipt.downloadedSubjectCount == 1)
        try store.authority.revoke()
        #expect(runtime.makeCachedContinuationPolicy().state == .accessUnverified)
        runtime.continueWithCachedLessons()
        guard case .failed = runtime.bootstrapState else {
            Issue.record("Revoked authority reopened legacy preview"); return
        }
        #expect(defaults.data(forKey: "cachedAccountManifest.v1") == original)
        #expect(runtime.lessonViewModel == nil)
    }

    @Test
    func failedAdditionalCleanupRevokesReferenceBeforeAnyThrowingDeletion() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NativeReference-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let runtime = referenceFixture(store: store)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        await runtime.openLessons()
        let scope = CachedAccountIdentityHasher.hash("fixture-initial-token")
        try await publishReference(store: store, attempt: store.authority.begin(credentialScope: scope))
        let held = try await runtime.openOfflineReference()
        let defaults = try #require(runtime.lessonFixture?.defaults)
        let journal = "WaniKani.Account.Community.PendingMutations.v1.synthetic"
        let bytes = Data([0, 255])
        defaults.set(bytes, forKey: journal)
        runtime.session.additionalCleanup = { throw OfflineReferenceError.storageVerificationFailed }

        #expect(throws: OfflineReferenceError.storageVerificationFailed) { try runtime.session.clearSession() }

        #expect(runtime.session.cleanupIncomplete)
        #expect(runtime.authentication.apiToken == "fixture-initial-token")
        #expect(defaults.data(forKey: journal) == bytes)
        let reconstructed = OfflineReferenceStore(directory: directory)
        #expect(!reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: Date()))
        do {
            _ = try await held.subject(id: 101, at: Date())
            Issue.record("Throwing navigation cleanup left a held reference authorized")
        } catch { /* Revocation must precede the throwing hook. */ }
    }

    @Test
    func heldReferenceLoadCannotEscapeNewPendingWorkOrAccountReplacement() async throws {
        for replaceAccount in [false, true] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
                "NativeReference-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: directory) }
            let files = HeldNativeReferenceFiles(directory: directory)
            let store = OfflineReferenceStore(files: files)
            let runtime = referenceFixture(store: store)
            defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
            await runtime.openLessons()
            let scope = CachedAccountIdentityHasher.hash("fixture-initial-token")
            try await publishReference(store: store, attempt: store.authority.begin(credentialScope: scope))
            files.holdNextGenerationRead()
            let load = Task { try await runtime.openOfflineReference() }
            let held = await files.waitUntilHeld()
            guard held else {
                files.release()
                _ = try? await load.value
                Issue.record("Reference load did not reach the expected held read")
                return
            }
            let defaults = try #require(runtime.lessonFixture?.defaults)
            let journal = "WaniKani.Account.Community.PendingMutations.v1.synthetic"
            if replaceAccount {
                _ = runtime.authentication.login(apiKey: "fixture-replacement-token")
            } else {
                defaults.set(Data([0, 255]), forKey: journal)
            }
            files.release()
            do {
                _ = try await load.value
                Issue.record("A held reference load escaped a changed admission gate")
            } catch {
                if replaceAccount {
                    #expect(error as? AccountRuntime.OwnershipError == .retired)
                } else {
                    #expect(error as? OfflineReferenceError == .pendingMutations)
                }
            }
            if !replaceAccount { #expect(defaults.data(forKey: journal) == Data([0, 255])) }
        }
    }

    @Test(arguments: [false, true])
    func retiredBootstrapCannotPublishSuccessFailureOrProgress(fails: Bool) async throws {
        let runtime = fixture(.lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let held = HeldOwnerBootstrap()
        let controller = try #require(runtime.lessonFixture)
        controller.bootstrapper = held
        let original = controller.defaults.data(forKey: "cachedAccountManifest.v1")
        let task = Task { await runtime.openLessons() }
        await held.gate.waitUntilStarted()
        runtime.closeLessons()
        held.report?("Late synthetic progress")
        held.gate.release(fails ? .failure(NetworkError.noConnection) : .success(()))
        await task.value
        #expect(runtime.bootstrapState == .idle)
        #expect(runtime.lessonViewModel == nil)
        #expect(controller.defaults.data(forKey: "cachedAccountManifest.v1") == original)
        #expect(controller.defaults.object(forKey: "WaniKani.Account.Settings.SyncAttemptKeys.v1") == nil)
    }

    @Test
    func failedCleanupRetiresEngineAndSurvivesDismissalWithRetainedCredential() async throws {
        let clearer = OwnerFailingCleanup()
        let session = AccountSessionState(persistentCleanup: clearer)
        let auth = AuthenticationManager.fixture(sessionManager: session)
        #expect(auth.login(apiKey: "fixture-initial-token") == .authenticated(accountChanged: false))
        let runtime = AccountRuntime(authentication: auth, validator: OwnerValidator(), session: session,
            clock: SystemTodayCountsClock(), summaryRepository: { _ in OwnerUnusedSummary() }, isFixture: true)
        runtime.lessonFixture = LessonFixtureController(scenario: .lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        await runtime.openLessons()
        let engine = try #require(runtime.lessonViewModel)
        let original = runtime.lessonFixture?.defaults.data(forKey: "cachedAccountManifest.v1")
        clearer.onClear = {
            #expect(session.revision == 1)
            #expect(engine.isRetired)
            #expect(runtime.lessonViewModel == nil)
        }
        _ = runtime.coordinator.signOut()
        #expect(session.cleanupIncomplete)
        #expect(auth.apiToken == "fixture-initial-token")
        #expect(runtime.lessonFixture?.defaults.data(forKey: "cachedAccountManifest.v1") == original)
        runtime.coordinator.dismiss()
        #expect(auth.login(apiKey: "fixture-initial-token") == .authenticated(accountChanged: false))
        #expect(session.cleanupIncomplete)
        #expect(session.revision == 1)
        await runtime.openLessons()
        guard case .failed = runtime.bootstrapState else { Issue.record("Incomplete cleanup reopened Lessons"); return }
        clearer.fails = false
        clearer.onClear = nil
        _ = runtime.coordinator.signOut()
        #expect(!session.cleanupIncomplete)
        #expect(!auth.isAuthenticated)
        #expect(session.revision == 2)
        #expect(runtime.lessonFixture?.readback.isEmpty == true)
    }

    @Test
    func successfulRecorderKeepsOriginalSortedTwentyAndDoubleHashedAttemptKey() async throws {
        let runtime = fixture(.lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        await runtime.openLessons()
        let controller = try #require(runtime.lessonFixture)
        let subjects = (1...25).reversed().map { id in
            SubjectSnapshot(id: id, object: "radical", characters: nil, slug: "synthetic-\(id)", level: 1,
                meanings: [.init(meaning: "Synthetic", primary: true, acceptedAnswer: true)], readings: [])
        }
        controller.inspection = CachedAccountPersistenceInspection(userIDs: ["fixture-lesson-user"],
            currentLevels: [1], subjects: subjects, assignmentCount: 25, pendingReviewCount: 0, reviewMutationCount: 0)
        let scope = CachedAccountIdentityHasher.hash("fixture-initial-token")
        runtime.recordFailedSyncAttempt(accountScope: scope, failure: .init(kind: .offline, message: "Synthetic offline"))
        let key = "WaniKani.Account.Settings.SyncAttempt.v1.\(CachedAccountIdentityHasher.hash(scope))"
        #expect(controller.defaults.object(forKey: key) != nil)
        try runtime.recordSuccessfulCacheManifest(accountScope: scope)
        let data = try #require(controller.defaults.data(forKey: "cachedAccountManifest.v1"))
        let saved = try JSONDecoder().decode(CachedAccountManifest.self, from: data)
        #expect(saved.displaySnapshot?.subjectCount == 25)
        #expect(saved.displaySnapshot?.subjects.map(\.id) == Array(1...20))
        #expect(controller.defaults.object(forKey: key) == nil)
        for registry in AccountRuntime.accountRegistryKeys {
            let child = "synthetic.\(registry)"
            controller.defaults.set([child], forKey: registry)
            controller.defaults.set(Data([8]), forKey: child)
        }
        _ = runtime.coordinator.signOut()
        for registry in AccountRuntime.accountRegistryKeys {
            #expect(controller.defaults.object(forKey: registry) == nil)
            #expect(controller.defaults.object(forKey: "synthetic.\(registry)") == nil)
        }
    }

    @Test(arguments: [false, true])
    func credentialFailureAfterSuccessfulClearKeepsTokenButRetiresOldSession(delete: Bool) async throws {
        let session = AccountSessionState()
        let auth = AuthenticationManager.fixture(sessionManager: session,
            credentialFailure: delete ? .deleteOnce : .saveAfterInitialLogin)
        #expect(auth.login(apiKey: "fixture-initial-token") == .authenticated(accountChanged: false))
        let runtime = AccountRuntime(authentication: auth, validator: OwnerValidator(), session: session,
            clock: SystemTodayCountsClock(), summaryRepository: { _ in OwnerUnusedSummary() }, isFixture: true)
        runtime.lessonFixture = LessonFixtureController(scenario: .lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        await runtime.openLessons()
        let old = try #require(runtime.lessonViewModel)
        let outcome = delete ? auth.logout() : auth.login(apiKey: "fixture-replacement-token")
        #expect(outcome == .failed(delete ? .credentialDelete : .credentialSave))
        #expect(auth.apiToken == "fixture-initial-token")
        #expect(session.revision == 1)
        #expect(!session.cleanupIncomplete)
        #expect(old.isRetired)
        #expect(runtime.lessonFixture?.readback.isEmpty == true)
        await runtime.openLessons()
        #expect(runtime.bootstrapState == .ready)
        let replacement = try #require(runtime.lessonViewModel)
        #expect(replacement !== old)
    }

    @Test
    func concurrentEntrySharesOneTaskAndNewAttemptRejectsOldResult() async throws {
        let runtime = fixture(.lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let controller = try #require(runtime.lessonFixture)
        let firstBootstrap = HeldOwnerBootstrap()
        controller.bootstrapper = firstBootstrap
        let first = Task { await runtime.openLessons() }
        await firstBootstrap.gate.waitUntilStarted()
        let secondEntered = LessonTestSignal()
        let second = Task {
            // The second call suspends on the same owner task.
            secondEntered.signal()
            await runtime.openLessons()
        }
        await secondEntered.wait()
        #expect(firstBootstrap.calls == 1)
        runtime.closeLessons()
        let newBootstrap = HeldOwnerBootstrap()
        controller.bootstrapper = newBootstrap
        let replacement = Task { await runtime.openLessons() }
        await newBootstrap.gate.waitUntilStarted()
        newBootstrap.gate.release(.success(()))
        await replacement.value
        let engine = try #require(runtime.lessonViewModel)
        firstBootstrap.report?("Old progress")
        firstBootstrap.gate.release(.failure(NetworkError.noConnection))
        await first.value
        await second.value
        #expect(runtime.bootstrapState == .ready)
        #expect(runtime.lessonViewModel === engine)
        #expect(runtime.currentSettingsSyncAttempt() == nil)
    }

    @Test
    func currentPendingJournalRevokesDisplayedCachedEligibility() async throws {
        let runtime = fixture(.lessonsOfflineCache)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        await runtime.openLessons()
        let defaults = try #require(runtime.lessonFixture?.defaults)
        defaults.set(["synthetic.pending"], forKey: "WaniKani.Account.Community.PendingMutationKeys.v1")
        let bytes = Data([255])
        defaults.set(bytes, forKey: "synthetic.pending")
        runtime.continueWithCachedLessons()
        guard case .failed(_, let presentation) = runtime.bootstrapState else { Issue.record("Pending work entered cache"); return }
        #expect(presentation?.recovery.isEligible == false)
        #expect(defaults.data(forKey: "synthetic.pending") == bytes)
    }

    @Test(arguments: [1, CachedAccountManifest.currentVersion])
    func conflictingDecodedManifestPreservesResidualJournalWithoutSync(version: Int) async throws {
        let runtime = fixture(.lessonsWrongAccount)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let controller = try #require(runtime.lessonFixture)
        let bootstrap = CountingOwnerBootstrap()
        controller.bootstrapper = bootstrap
        var identityReads = 0
        controller.verifyUser = { identityReads += 1; return "fixture-lesson-user" }
        let existing = try #require(controller.defaults.data(forKey: "cachedAccountManifest.v1"))
        var json = try #require(JSONSerialization.jsonObject(with: existing) as? [String: Any])
        json["version"] = version
        let conflicting = try JSONSerialization.data(withJSONObject: json)
        let journal = Data([0, 255, 17])
        controller.defaults.set(conflicting, forKey: "cachedAccountManifest.v1")
        controller.defaults.set(journal, forKey: "lessonSession.quarantine.v1")
        let watermark = controller.defaults.object(forKey: "lastSyncDate") as? Date

        await runtime.openLessons()

        guard case .failed = runtime.bootstrapState else { Issue.record("Conflicting ownership was admitted"); return }
        #expect(bootstrap.calls == 0)
        #expect(identityReads == 0)
        #expect(controller.defaults.data(forKey: "cachedAccountManifest.v1") == conflicting)
        #expect(controller.defaults.data(forKey: "lessonSession.quarantine.v1") == journal)
        #expect(controller.defaults.object(forKey: "lastSyncDate") as? Date == watermark)
        #expect(controller.defaults.object(forKey: "WaniKani.Account.Settings.SyncAttemptKeys.v1") == nil)
    }

    @Test(arguments: [false, true])
    func queuedRetryCannotAcquireRouteAfterCloseOrReplacement(replace: Bool) async throws {
        let runtime = fixture(.lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let bootstrap = CountingOwnerBootstrap()
        bootstrap.failure = .noConnection
        runtime.lessonFixture?.bootstrapper = bootstrap
        await runtime.openLessons()
        #expect(bootstrap.calls == 1)
        let retry = try #require(runtime.retryLessons())
        // No await occurs between scheduling retry and revoking its captured owner.
        if replace { _ = runtime.authentication.login(apiKey: "fixture-replacement-token") }
        else { runtime.closeLessons() }
        await retry.value
        #expect(bootstrap.calls == 1)
        #expect(runtime.bootstrapState == .idle)
        #expect(runtime.lessonViewModel == nil)
    }

    @Test
    func alreadyCancelledEntryDoesNotMintBootstrapOwnership() async throws {
        let runtime = fixture(.lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let bootstrap = CountingOwnerBootstrap()
        let controller = try #require(runtime.lessonFixture)
        controller.bootstrapper = bootstrap
        let manifest = controller.defaults.data(forKey: "cachedAccountManifest.v1")
        let entry = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            await runtime.openLessons()
        }
        await entry.value
        #expect(bootstrap.calls == 0)
        #expect(runtime.bootstrapState == .idle)
        #expect(runtime.lessonViewModel == nil)
        #expect(runtime.retryLessons() == nil)
        #expect(controller.defaults.data(forKey: "cachedAccountManifest.v1") == manifest)
    }

    @Test
    func retryStillWorksWhileCapturedRouteAndRevisionRemainCurrent() async throws {
        let runtime = fixture(.lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let bootstrap = CountingOwnerBootstrap()
        bootstrap.failure = .noConnection
        runtime.lessonFixture?.bootstrapper = bootstrap
        await runtime.openLessons()
        bootstrap.failure = nil
        let retry = try #require(runtime.retryLessons())
        await retry.value
        #expect(bootstrap.calls == 2)
        #expect(runtime.bootstrapState == .ready)
        #expect(runtime.lessonViewModel != nil)
    }

    @Test(arguments: [false, true])
    func actualOwnerSuppressesHeldIdentityAfterClearOrReplacement(replace: Bool) async throws {
        let runtime = fixture(.lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let controller = try #require(runtime.lessonFixture)
        controller.defaults.removeObject(forKey: "cachedAccountManifest.v1")
        let gate = LessonTestGate<String>()
        controller.verifyUser = { try await gate.wait() }
        let bootstrap = CountingOwnerBootstrap()
        controller.bootstrapper = bootstrap
        let entry = Task { await runtime.openLessons() }
        await gate.waitUntilStarted()
        if replace { _ = runtime.authentication.login(apiKey: "fixture-replacement-token") }
        else { try runtime.session.clearSession() }
        #expect(runtime.session.revision == 1)
        #expect(controller.defaults.object(forKey: "lastSyncDate") == nil)
        gate.release(.success("fixture-lesson-user"))
        await entry.value
        #expect(bootstrap.calls == 0)
        #expect(runtime.bootstrapState == .idle)
        #expect(runtime.lessonViewModel == nil)
        #expect(controller.defaults.object(forKey: "cachedAccountManifest.v1") == nil)
        #expect(controller.defaults.object(forKey: "lastSyncDate") == nil)
        #expect(controller.defaults.object(forKey: "WaniKani.Account.Settings.SyncAttemptKeys.v1") == nil)
    }

    @Test(arguments: [false, true])
    func recorderRejectsEmptyOrUnreadableCompletedSync(unreadable: Bool) async throws {
        let runtime = fixture(.lessonsReady)
        defer { runtime.closeLessons(); runtime.lessonFixture?.dispose() }
        let controller = try #require(runtime.lessonFixture)
        let before = controller.defaults.data(forKey: "cachedAccountManifest.v1")
        let bootstrap = CountingOwnerBootstrap()
        bootstrap.didSync = {
            controller.inspection = inspection(unreadable ? ["fixture-lesson-user", "other"] : ["fixture-lesson-user"])
            controller.readback = counts(users: unreadable ? 2 : 1)
        }
        controller.bootstrapper = bootstrap
        await runtime.openLessons()
        #expect(bootstrap.calls == 1)
        guard case .failed = runtime.bootstrapState else { Issue.record("Incomplete sync result became ready"); return }
        #expect(runtime.lessonViewModel == nil)
        #expect(controller.defaults.data(forKey: "cachedAccountManifest.v1") == before)
        #expect(runtime.currentSettingsSyncAttempt() != nil)
    }

    private func fixture(_ scenario: AccountFixtureScenario) -> AccountRuntime {
        AccountRuntime.fixture(arguments: ["WaniKani", "-UITesting", "-FixtureAccountScenario", scenario.rawValue],
            environment: ["WANIKANI_UI_TESTING": "1", "WANIKANI_NETWORK_DENY_ALL": "1", "WANIKANI_UI_TEST_RUN_ID": UUID().uuidString])
    }

    private func referenceFixture(store: OfflineReferenceStore) -> AccountRuntime {
        let session = AccountSessionState(offlineReferenceAuthority: store.authority)
        let auth = AuthenticationManager.fixture(sessionManager: session)
        _ = auth.login(apiKey: "fixture-initial-token")
        let runtime = AccountRuntime(authentication: auth, validator: OwnerValidator(), session: session,
            clock: SystemTodayCountsClock(), summaryRepository: { _ in OwnerUnusedSummary() },
            isFixture: true, offlineReferenceStore: store)
        runtime.lessonFixture = LessonFixtureController(scenario: .lessonsOfflineCache)
        return runtime
    }

    private func publishReference(store: OfflineReferenceStore, attempt: OfflineReferenceAttempt) async throws {
        let now = Date()
        let value = User.mock(id: "fixture-lesson-user", level: 1)
        let user = User(id: value.id, username: "synthetic", level: 1, profileURL: "", startedAt: now,
            subscription: Subscription(active: false, type: .free, maxLevelGranted: 3), preferences: value.preferences)
        let access = try OfflineReferenceAccess(user: user, observedAt: now)
        try store.authority.observeAccess(access, attempt: attempt)
        try store.authority.completeResetScan([], attempt: attempt)
        let source = SubjectData(id: 101, object: "radical", url: "", dataUpdatedAt: now,
            data: .radical(RadicalData(createdAt: now, level: 1, slug: "one", documentURL: "", characters: "一",
                characterImages: [], meanings: [Meaning(meaning: "One", primary: true, acceptedAnswer: true)],
                auxiliaryMeanings: [], amalgamationSubjectIDs: [], meaningMnemonic: "One", lessonPosition: 1,
                spacedRepetitionSystemID: 1)))
        try await store.publish(attempt: attempt, evidence: store.authority.evidence(for: attempt), subjects: [source],
            sourceStartedAt: now, completedAt: now)
    }
    private func verify(_ defaults: UserDefaults, users: [String], counts: AccountPersistenceModelReadback,
                        fetch: @MainActor () async throws -> String) async throws {
        try await AccountRuntime.verifyRetainedAccount(token: "token", defaults: defaults, readback: counts,
            inspection: inspection(users), isCurrent: { true }, fetchUserID: fetch)
    }
    private func inspection(_ users: [String]) -> CachedAccountPersistenceInspection {
        CachedAccountPersistenceInspection(userIDs: users, currentLevels: users.map { _ in 1 }, subjects: [],
            assignmentCount: 0, pendingReviewCount: 0, reviewMutationCount: 0)
    }
    private func counts(users: Int = 0, residual: AccountPersistenceSchemaFamily? = nil) -> AccountPersistenceModelReadback {
        AccountPersistenceModelReadback(userCount: users, subjectCount: residual == .subject ? 1 : 0,
            meaningCount: residual == .meaning ? 1 : 0, assignmentCount: residual == .assignment ? 1 : 0,
            reviewCount: residual == .review ? 1 : 0, pendingReviewCount: residual == .pendingReview ? 1 : 0,
            reviewMutationCount: residual == .reviewMutation ? 1 : 0, reviewSessionCount: residual == .reviewSession ? 1 : 0,
            studyMaterialCount: residual == .studyMaterial ? 1 : 0, companionQueueItemCount: residual == .companionQueueItem ? 1 : 0)
    }
    private func manifest(user: String, token: String) throws -> Data {
        try JSONEncoder().encode(CachedAccountManifest(accountScope: CachedAccountIdentityHasher.hash(token),
            userIdentityHash: CachedAccountIdentityHasher.hash(user), successfulSyncAt: Date(), displaySnapshot: nil))
    }
}

private final class HeldNativeReferenceFiles: OfflineReferenceFiles, @unchecked Sendable {
    private let base: LocalOfflineReferenceFiles
    private let lock = NSLock()
    private var holdsNext = false
    private let entered = DispatchSemaphore(value: 0)
    private let resumed = DispatchSemaphore(value: 0)
    init(directory: URL) { base = LocalOfflineReferenceFiles(directory: directory) }
    func holdNextGenerationRead() { lock.lock(); defer { lock.unlock() }; holdsNext = true }
    func waitUntilHeld() async -> Bool {
        await Task.detached { self.entered.wait(timeout: .now() + 10) == .success }.value
    }
    func release() { resumed.signal() }
    func read(_ name: String) throws -> Data? {
        let bytes = try base.read(name)
        let shouldHold = { () -> Bool in
            lock.lock(); defer { lock.unlock() }
            guard holdsNext, name.hasSuffix(".reference.json") else { return false }
            holdsNext = false
            return true
        }()
        if shouldHold {
            entered.signal()
            guard resumed.wait(timeout: .now() + 10) == .success else {
                throw OfflineReferenceError.storageVerificationFailed
            }
        }
        return bytes
    }
    func write(_ name: String, data: Data) throws { try base.write(name, data: data) }
    func remove(_ name: String) throws { try base.remove(name) }
}

private final class OwnerTestDefaults {
    let name = "com.wanikani.app.tests.owner.\(UUID().uuidString)"
    let defaults: UserDefaults
    init() { defaults = UserDefaults(suiteName: name)! }
    func dispose() { defaults.removePersistentDomain(forName: name) }
}

@MainActor
private final class HeldOwnerBootstrap: RootAppBootstrapping {
    let gate = LessonTestGate<Void>()
    var calls = 0
    var report: (@MainActor (String) -> Void)?
    func bootstrap(apiToken: String, progress: @escaping @MainActor (String) -> Void) async throws {
        calls += 1
        report = progress
        try await gate.wait()
    }
}

@MainActor
private final class OwnerFailingCleanup: SessionClearing {
    func blocksLogin(replacingCredential: Bool) -> Bool { false }

    var fails = true
    var onClear: (() -> Void)?
    func clearSession() throws {
        onClear?()
        if fails { throw NetworkError.noConnection }
    }
}
private struct OwnerValidator: APITokenValidating { func validate(apiToken: String) async throws {} }
private struct OwnerUnusedSummary: SummaryRepositoryProtocol {
    func fetchSummary() async throws -> Summary { throw NetworkError.noConnection }
}

@MainActor
private final class CountingOwnerBootstrap: RootAppBootstrapping {
    var calls = 0
    var failure: NetworkError?
    var didSync: (@MainActor () -> Void)?
    func bootstrap(apiToken: String, progress: @escaping @MainActor (String) -> Void) async throws {
        calls += 1
        if let failure { throw failure }
        didSync?()
    }
}

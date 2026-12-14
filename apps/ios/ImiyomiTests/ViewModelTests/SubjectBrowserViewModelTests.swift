import Combine
import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class SubjectBrowserViewModelTests: XCTestCase {
    func test_subjectNavigationProjectionOwner_whenNewIntentBegins_rejectsLatePriorPublication() {
        let owner = SubjectNavigationProjectionOwner()
        let oldState = SubjectNavigationRestorationState(
            root: .search(query: "room")
        )
        let newState = oldState.applying(
            .subject(
                SubjectNavigationReference(
                    family: .vocabulary,
                    identifier: .id(301)
                )
            )
        )

        let oldTicket = owner.begin(oldState)
        let newTicket = owner.begin(newState)

        XCTAssertFalse(owner.isCurrent(oldTicket, coordinatorState: newState))
        XCTAssertTrue(owner.isCurrent(newTicket, coordinatorState: newState))
        owner.finish(newTicket)
        XCTAssertFalse(owner.hasActiveProjection)
        owner.finish(oldTicket)
        XCTAssertFalse(owner.hasActiveProjection)
    }

    func test_subjectNavigationURLParser_nativeSubject_requiresExplicitFamilyAndPositiveID() throws {
        let parser = SubjectNavigationURLParser()

        XCTAssertEqual(
            parser.parse(try XCTUnwrap(URL(string: "imiyomi://subject/kanji/302"))),
            .subject(
                SubjectNavigationReference(
                    family: .kanji,
                    identifier: .id(302)
                )
            )
        )
        XCTAssertNil(parser.parse(try XCTUnwrap(URL(string: "wanikani://subject/kanji/302"))))
        XCTAssertNil(parser.parse(try XCTUnwrap(URL(string: "imiyomi://subject/302"))))
        XCTAssertNil(parser.parse(try XCTUnwrap(URL(string: "imiyomi://subject/kanji/0"))))
        XCTAssertNil(parser.parse(try XCTUnwrap(URL(string: "imiyomi://subject/kanji/302/extra"))))
        XCTAssertNil(parser.parse(try XCTUnwrap(URL(string: "imiyomi://subject/kanji//302"))))
        XCTAssertNil(parser.parse(try XCTUnwrap(URL(string: "imiyomi://subject/kanji/302/"))))
    }

    func test_subjectNavigationURLParser_officialRoutes_preservesExplicitSemantics() throws {
        let parser = SubjectNavigationURLParser()

        XCTAssertEqual(
            parser.parse(try XCTUnwrap(URL(string: "https://www.wanikani.com/kanji/%E9%83%A8"))),
            .subject(
                SubjectNavigationReference(
                    family: .kanji,
                    identifier: .slug("部")
                )
            )
        )
        XCTAssertEqual(
            parser.parse(try XCTUnwrap(URL(string: "https://www.wanikani.com/radicals"))),
            .catalog(selection: SubjectCatalogNavigationSelection(family: .radical))
        )
        XCTAssertEqual(
            parser.parse(
                try XCTUnwrap(URL(string: "https://www.wanikani.com/vocabulary?difficulty=pleasant"))
            ),
            .catalog(selection: SubjectCatalogNavigationSelection(family: .vocabulary))
        )
        XCTAssertNil(parser.parse(try XCTUnwrap(URL(string: "https://www.wanikani.com/kanji"))))
        XCTAssertNil(parser.parse(try XCTUnwrap(URL(string: "https://www.wanikani.com/vocabulary"))))
        XCTAssertNil(parser.parse(try XCTUnwrap(URL(string: "http://www.wanikani.com/kanji/%E9%83%A8"))))
        XCTAssertNil(parser.parse(try XCTUnwrap(URL(string: "https://example.com/kanji/%E9%83%A8"))))
        XCTAssertNil(
            parser.parse(try XCTUnwrap(URL(string: "https://user@www.wanikani.com/kanji/%E9%83%A8")))
        )
        XCTAssertNil(
            parser.parse(try XCTUnwrap(URL(string: "https://www.wanikani.com:444/kanji/%E9%83%A8")))
        )
        XCTAssertNil(
            parser.parse(
                try XCTUnwrap(
                    URL(string: "https://www.wanikani.com/kanji/%E9%83%A8#similar-subjects")
                )
            )
        )
    }

    func test_subjectNavigationURLParser_officialRadicalCatalogWithSupportedDifficulty_preservesSelection() throws {
        let parser = SubjectNavigationURLParser()

        XCTAssertEqual(
            parser.parse(
                try XCTUnwrap(
                    URL(string: "https://www.wanikani.com/radicals?difficulty=pleasant")
                )
            ),
            .catalog(selection: SubjectCatalogNavigationSelection(family: .radical))
        )
        XCTAssertNil(
            parser.parse(
                try XCTUnwrap(
                    URL(string: "https://www.wanikani.com/radicals?difficulty=unsupported")
                )
            )
        )
    }

    func test_subjectNavigationURLParser_search_preservesQueryAndRejectsAmbiguity() throws {
        let parser = SubjectNavigationURLParser()

        XCTAssertEqual(
            parser.parse(
                try XCTUnwrap(
                    URL(string: "https://www.wanikani.com/search?query=%E3%81%B8%E3%82%84&button=")
                )
            ),
            .search(query: "へや")
        )
        XCTAssertEqual(
            parser.parse(try XCTUnwrap(URL(string: "imiyomi://search"))),
            .search(query: "")
        )
        XCTAssertNil(
            parser.parse(try XCTUnwrap(URL(string: "imiyomi://search?query=room&query=chamber")))
        )
    }

    func test_subjectNavigationActivityParser_versionedPayload_roundTripsAndFailsClosed() throws {
        let parser = SubjectNavigationActivityParser()
        let intent = SubjectNavigationIntent.search(query: "へや")
        let userInfo = try parser.userInfo(for: intent)
        let currentData = try XCTUnwrap(
            userInfo[SubjectNavigationActivityParser.payloadKey] as? Data
        )
        var futurePayload = try XCTUnwrap(
            JSONSerialization.jsonObject(with: currentData) as? [String: Any]
        )
        futurePayload["version"] = 999
        let futureData = try JSONSerialization.data(withJSONObject: futurePayload)

        XCTAssertEqual(
            parser.parse(
                activityType: SubjectNavigationActivityParser.activityType,
                webpageURL: nil,
                userInfo: userInfo
            ),
            intent
        )
        XCTAssertNil(
            parser.parse(
                activityType: "com.example.unrelated",
                webpageURL: try XCTUnwrap(
                    URL(string: "https://www.wanikani.com/vocabulary/%E9%83%A8%E5%B1%8B")
                ),
                userInfo: userInfo
            )
        )
        XCTAssertNil(
            parser.parse(
                activityType: SubjectNavigationActivityParser.activityType,
                webpageURL: nil,
                userInfo: [SubjectNavigationActivityParser.payloadKey: Data("corrupt".utf8)]
            )
        )
        XCTAssertNil(
            parser.parse(
                activityType: SubjectNavigationActivityParser.activityType,
                webpageURL: nil,
                userInfo: [SubjectNavigationActivityParser.payloadKey: futureData]
            )
        )
        XCTAssertNil(
            parser.parse(
                activityType: SubjectNavigationActivityParser.activityType,
                webpageURL: nil,
                userInfo: [
                    SubjectNavigationActivityParser.payloadKey: Data(
                        repeating: 0,
                        count: SubjectNavigationActivityParser.maximumPayloadByteCount + 1
                    )
                ]
            )
        )
        XCTAssertEqual(
            parser.parse(
                activityType: SubjectNavigationActivityParser.universalLinkActivityType,
                webpageURL: try XCTUnwrap(
                    URL(string: "https://www.wanikani.com/vocabulary/%E9%83%A8%E5%B1%8B")
                ),
                userInfo: [:]
            ),
            .subject(
                SubjectNavigationReference(
                    family: .vocabulary,
                    identifier: .slug("部屋")
                )
            )
        )
    }

    func test_subjectNavigationRestorationState_warmSubject_preservesBackRoot() {
        let room = SubjectNavigationReference(family: .vocabulary, identifier: .id(440))
        let searchState = SubjectNavigationRestorationState(
            root: .search(query: "へや")
        )

        let warmDetail = searchState.applying(.subject(room))
        let returnedSearch = warmDetail.applying(.search(query: "へや"))
        let coldDetail = SubjectNavigationRestorationState.coldApplying(.subject(room))

        XCTAssertEqual(warmDetail.root, .search(query: "へや"))
        XCTAssertEqual(warmDetail.presentedSubject, room)
        XCTAssertEqual(returnedSearch.root, .search(query: "へや"))
        XCTAssertNil(returnedSearch.presentedSubject)
        XCTAssertEqual(
            coldDetail,
            SubjectNavigationRestorationState(
                root: .catalog(selection: SubjectCatalogNavigationSelection()),
                presentedSubject: room
            )
        )
    }

    func test_subjectNavigationRestorationCodec_futureVersion_isDistinguishedFromInvalidData() throws {
        let codec = SubjectNavigationRestorationCodec()
        let state = SubjectNavigationRestorationState(root: .search(query: "room"))
        let currentData = try codec.encode(state)
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: currentData) as? [String: Any]
        )
        object["version"] = 999
        let futureData = try JSONSerialization.data(withJSONObject: object)

        XCTAssertEqual(codec.decode(currentData), .restored(state))
        XCTAssertEqual(codec.decode(futureData), .unsupportedFutureVersion(999))
        XCTAssertEqual(codec.decode(Data("not-json".utf8)), .invalid)
        XCTAssertEqual(
            codec.decode(
                Data(
                    repeating: 0,
                    count: SubjectNavigationRestorationCodec.maximumSnapshotByteCount + 1
                )
            ),
            .invalid
        )
        XCTAssertThrowsError(
            try codec.encode(
                SubjectNavigationRestorationState(
                    root: .search(query: String(repeating: "x", count: 4_097))
                )
            )
        )
    }

    func test_subjectNavigationCoordinator_deferredAndRestoredState_isAccountScopedAndCleared() {
        let store = InMemorySubjectNavigationRestorationStore()
        let room = SubjectNavigationReference(family: .vocabulary, identifier: .id(440))
        let deferred = SubjectNavigationIntent.subject(room)
        let sut = SubjectNavigationRestorationCoordinator(store: store)

        sut.receive(deferred)

        XCTAssertEqual(sut.pendingIntent, deferred)
        XCTAssertNil(sut.state)
        XCTAssertNil(store.storedData(accountScope: "account-a"))

        sut.activate(accountScope: "account-a")

        XCTAssertNil(sut.pendingIntent)
        XCTAssertEqual(sut.state?.presentedSubject, room)
        XCTAssertNotNil(store.storedData(accountScope: "account-a"))

        let relaunched = SubjectNavigationRestorationCoordinator(store: store)
        relaunched.activate(accountScope: "account-a")
        XCTAssertEqual(relaunched.state, sut.state)

        relaunched.activate(accountScope: "account-b")
        XCTAssertNil(relaunched.state)

        relaunched.receive(.search(query: "private query"))
        XCTAssertEqual(relaunched.state?.root, .search(query: "private query"))
        relaunched.clearActiveAccount()

        XCTAssertNil(relaunched.state)
        XCTAssertNil(relaunched.pendingIntent)
        XCTAssertNil(store.storedData(accountScope: "account-b"))
        XCTAssertNotNil(store.storedData(accountScope: "account-a"))
    }

    func test_subjectNavigationCoordinator_futureSnapshotAndNoncanonicalAccountScope_failClosedWithoutDestroyingState() throws {
        let store = InMemorySubjectNavigationRestorationStore()
        let codec = SubjectNavigationRestorationCodec()
        let currentData = try codec.encode(
            SubjectNavigationRestorationState(root: .search(query: "room"))
        )
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: currentData) as? [String: Any]
        )
        object["version"] = 2
        let futureData = try JSONSerialization.data(withJSONObject: object)
        store.save(futureData, accountScope: "account-a")
        let sut = SubjectNavigationRestorationCoordinator(store: store)

        sut.activate(accountScope: " account-a ")
        XCTAssertNil(sut.activeAccountScope)
        XCTAssertEqual(store.storedData(accountScope: "account-a"), futureData)

        let activation = try XCTUnwrap(sut.activate(accountScope: "account-a"))
        XCTAssertEqual(sut.activeAccountScope, "account-a")
        XCTAssertNil(sut.state)
        XCTAssertEqual(store.storedData(accountScope: "account-a"), futureData)

        sut.receive(.search(query: "must remain memory only"))
        XCTAssertEqual(sut.pendingIntent, .search(query: "must remain memory only"))
        XCTAssertNil(sut.state)
        XCTAssertEqual(store.storedData(accountScope: "account-a"), futureData)
        sut.update(
            SubjectNavigationRestorationState(root: .search(query: "must not overwrite")),
            activation: activation
        )
        XCTAssertNil(sut.state)
        XCTAssertEqual(store.storedData(accountScope: "account-a"), futureData)
    }

    func test_subjectNavigationCoordinator_lateUpdateFromPriorGeneration_cannotOverwriteReactivatedAccount() throws {
        let store = InMemorySubjectNavigationRestorationStore()
        let sut = SubjectNavigationRestorationCoordinator(store: store)
        let staleAccountA = try XCTUnwrap(sut.activate(accountScope: "account-a"))
        let staleStateA = SubjectNavigationRestorationState(root: .search(query: "stale a"))
        sut.update(staleStateA, activation: staleAccountA)
        _ = try XCTUnwrap(sut.activate(accountScope: "account-b"))
        let currentAccountA = try XCTUnwrap(sut.activate(accountScope: "account-a"))
        let currentStateA = SubjectNavigationRestorationState(root: .search(query: "current a"))
        sut.update(currentStateA, activation: currentAccountA)

        sut.update(staleStateA, activation: staleAccountA)

        XCTAssertEqual(sut.state, currentStateA)
        let persistedA = try XCTUnwrap(store.storedData(accountScope: "account-a"))
        XCTAssertEqual(
            SubjectNavigationRestorationCodec().decode(persistedA),
            .restored(currentStateA)
        )
    }

    func test_subjectNavigationCoordinator_accountSwitch_discardsPendingIntentOwnedByPriorAccount() throws {
        let store = InMemorySubjectNavigationRestorationStore()
        let codec = SubjectNavigationRestorationCodec()
        let currentData = try codec.encode(
            SubjectNavigationRestorationState(root: .search(query: "account a"))
        )
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: currentData) as? [String: Any]
        )
        object["version"] = SubjectNavigationRestorationCodec.currentVersion + 1
        let futureData = try JSONSerialization.data(withJSONObject: object)
        store.save(futureData, accountScope: "account-a")
        let sut = SubjectNavigationRestorationCoordinator(store: store)

        _ = try XCTUnwrap(sut.activate(accountScope: "account-a"))
        sut.receive(.search(query: "private account-a route"))
        XCTAssertEqual(sut.pendingIntent, .search(query: "private account-a route"))

        _ = try XCTUnwrap(sut.activate(accountScope: "account-b"))

        XCTAssertNil(sut.pendingIntent)
        XCTAssertNil(sut.state)
        XCTAssertNil(store.storedData(accountScope: "account-b"))
        XCTAssertEqual(store.storedData(accountScope: "account-a"), futureData)
    }

    func test_subjectNavigationReferenceResolver_localCandidates_resolveExplicitIDAndCanonicalSlug() {
        let resolver = SubjectNavigationReferenceResolver()
        let candidates = [
            SubjectNavigationCandidate(id: 301, object: "vocabulary", slug: "部屋"),
            SubjectNavigationCandidate(id: 302, object: "kanji", slug: "部"),
            SubjectNavigationCandidate(id: 303, object: "kana_vocabulary", slug: "おはよう")
        ].compactMap { $0 }

        XCTAssertEqual(
            resolver.resolve(
                SubjectNavigationReference(family: .vocabulary, identifier: .id(301)),
                among: candidates
            ),
            301
        )
        XCTAssertEqual(
            resolver.resolve(
                SubjectNavigationReference(
                    family: .vocabulary,
                    identifier: .slug("おはよう".decomposedStringWithCanonicalMapping)
                ),
                among: candidates
            ),
            303
        )
        XCTAssertNil(
            resolver.resolve(
                SubjectNavigationReference(family: .kanji, identifier: .id(301)),
                among: candidates
            )
        )
    }

    func test_subjectNavigationReferenceResolver_ambiguousOrInvalidCandidates_failClosed() {
        let resolver = SubjectNavigationReferenceResolver()
        let duplicateSlugCandidates = [
            SubjectNavigationCandidate(id: 301, object: "vocabulary", slug: "room"),
            SubjectNavigationCandidate(id: 304, object: "vocabulary", slug: "room")
        ].compactMap { $0 }

        XCTAssertNil(SubjectNavigationCandidate(id: 0, object: "kanji", slug: "部"))
        XCTAssertNil(SubjectNavigationCandidate(id: 302, object: "unknown", slug: "部"))
        XCTAssertNil(SubjectNavigationCandidate(id: 302, object: "kanji", slug: ""))
        XCTAssertNil(
            resolver.resolve(
                SubjectNavigationReference(family: .vocabulary, identifier: .slug("room")),
                among: duplicateSlugCandidates
            )
        )
    }

    func test_subjectNavigationReferenceResolver_projection_preservesRootAndSurfacesUnresolvedDetail() {
        let resolver = SubjectNavigationReferenceResolver()
        let room = SubjectNavigationReference(family: .vocabulary, identifier: .slug("部屋"))
        let state = SubjectNavigationRestorationState(
            root: .search(query: "room"),
            presentedSubject: room
        )
        let resolvedCandidates = [
            SubjectNavigationCandidate(id: 301, object: "vocabulary", slug: "部屋")
        ].compactMap { $0 }

        XCTAssertEqual(
            resolver.project(state, among: resolvedCandidates),
            SubjectNavigationProjection(
                root: .search(query: "room"),
                presentedSubjectID: 301,
                unresolvedSubject: nil
            )
        )
        XCTAssertEqual(
            resolver.project(state, among: []),
            SubjectNavigationProjection(
                root: .search(query: "room"),
                presentedSubjectID: nil,
                unresolvedSubject: room
            )
        )
    }

    func test_subjectNavigationState_invalidLevel_doesNotWidenCatalogSelection() {
        let initial = SubjectNavigationRestorationState(root: .search(query: "room"))
        let invalidSelection = SubjectCatalogNavigationSelection(family: .kanji, level: 61)

        let result = initial.applying(.catalog(selection: invalidSelection))

        XCTAssertEqual(result, initial)
        XCTAssertEqual(invalidSelection.level, 61)
    }

    func test_contextualHelpContext_routesExposeDistinctGuidancePolicy() {
        XCTAssertFalse(SubjectContextualHelpContext.browse.includesSearchGuidance)
        XCTAssertTrue(SubjectContextualHelpContext.search.includesSearchGuidance)
        XCTAssertEqual(SubjectContextualHelpContext.browse.accessibilityIdentifier, "subject-help-browse")
        XCTAssertEqual(SubjectContextualHelpContext.search.accessibilityIdentifier, "subject-help-search")
    }

    func test_detailIdentityPresentation_allDetailFamilies_exposesVisibleAndAccessibleLevel() {
        let subjects = [
            makeIdentitySubject(object: "radical", meaning: "Beggar", level: 4),
            makeIdentitySubject(object: "kanji", meaning: "Part", level: 12),
            makeIdentitySubject(object: "vocabulary", meaning: "Room", level: 23),
            makeIdentitySubject(object: "kana_vocabulary", meaning: "Good Morning", level: 2)
        ]

        let presentations = subjects.map { SubjectDetailIdentityPresentation(subject: $0) }

        XCTAssertEqual(presentations.map(\.levelText), ["Level 4", "Level 12", "Level 23", "Level 2"])
        XCTAssertEqual(
            presentations.map(\.contextText),
            [
                "Level 4 · Radical",
                "Level 12 · Kanji",
                "Level 23 · Vocabulary",
                "Level 2 · Kana Vocabulary"
            ]
        )
        XCTAssertEqual(
            presentations.map(\.accessibilityLabel),
            [
                "Beggar, Radical, Level 4",
                "Part, Kanji, Level 12",
                "Room, Vocabulary, Level 23",
                "Good Morning, Kana Vocabulary, Level 2"
            ]
        )
    }

    func test_detailPrimaryContentPresentation_radicalUsesOfficialNameHierarchy() {
        let radical = makeIdentitySubject(object: "radical", meaning: "Beggar", level: 4)
        let kanji = makeIdentitySubject(object: "kanji", meaning: "Part", level: 9)

        let radicalPresentation = SubjectDetailPrimaryContentPresentation(subject: radical)
        let kanjiPresentation = SubjectDetailPrimaryContentPresentation(subject: kanji)

        XCTAssertEqual(radicalPresentation.sectionTitle, "Name")
        XCTAssertEqual(radicalPresentation.primaryRoleLabel, "Primary")
        XCTAssertEqual(radicalPresentation.mnemonicTitle, "Mnemonic")
        XCTAssertTrue(radicalPresentation.embedsMnemonicInPrimarySection)
        XCTAssertEqual(kanjiPresentation.sectionTitle, "Meanings")
        XCTAssertNil(kanjiPresentation.primaryRoleLabel)
        XCTAssertEqual(kanjiPresentation.mnemonicTitle, "Meaning Mnemonic")
        XCTAssertFalse(kanjiPresentation.embedsMnemonicInPrimarySection)
    }

    func test_activeFixture_partKanjiRepresentsObservedWebsiteSections() throws {
        let runID = "subject-browser-\(UUID().uuidString)"
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let container = UITestDashboardFixture.makeContainer(
            for: .activeMidLevel,
            fixtureRunID: runID,
            arguments: []
        )
        let part = try XCTUnwrap(container.browserSubjects.first { $0.id == 302 })
        let relations = Dictionary(uniqueKeysWithValues: container.browserSubjects.map { ($0.id, $0) })

        XCTAssertEqual(part.readings.map(\.reading), ["ぶ", "へ", "None"])
        XCTAssertEqual(part.componentSubjectIDs.compactMap { relations[$0]?.primaryMeaning }, ["Clown", "Building"])
        XCTAssertEqual(
            part.visuallySimilarSubjectIDs.compactMap { relations[$0]?.primaryMeaning },
            ["Metropolis", "Accompany"]
        )
        XCTAssertEqual(part.amalgamationSubjectIDs.compactMap { relations[$0]?.primaryMeaning }, ["Room", "Radical"])
    }

    func test_studyMaterialReconciliation_whenAccountGenerationInvalidatesDuringSync_neverFetchesOrAcceptsOldSnapshot() async {
        let generation = SubjectStudyMaterialMutationGeneration()
        let repository = GenerationInvalidatingStudyMaterialRepository(
            generation: generation
        )
        let gateway = RepositorySubjectStudyMaterialMutationGateway(
            repository: repository,
            generation: generation
        )
        let attempt = SubjectStudyMaterialMutationAttempt(
            id: "subject-044-stale-reconciliation",
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: 301,
                meaningNote: "Old account",
                readingNote: nil,
                meaningSynonyms: []
            ),
            createdAt: Date(timeIntervalSince1970: 1_800_044_900)
        )

        do {
            _ = try await gateway.reconcileStudyMaterialMutation(attempt)
            XCTFail("A stale account generation must not reconcile or fetch old data.")
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            let didFetch = await repository.didFetchStudyMaterial()
            XCTAssertFalse(didFetch)
        } catch {
            XCTFail("Expected account-generation invalidation, received \(error).")
        }
    }

    func test_studyMaterialSubmission_whenAccountGenerationIsAlreadyInvalid_neverStartsWrite() async {
        let generation = SubjectStudyMaterialMutationGeneration()
        let repository = GenerationInvalidatingStudyMaterialRepository(
            generation: generation
        )
        let gateway = RepositorySubjectStudyMaterialMutationGateway(
            repository: repository,
            generation: generation
        )
        let attempt = SubjectStudyMaterialMutationAttempt(
            id: "subject-044-invalid-generation",
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: 301,
                meaningNote: "Old account",
                readingNote: nil,
                meaningSynonyms: []
            ),
            createdAt: Date(timeIntervalSince1970: 1_800_044_902)
        )
        generation.invalidate()

        do {
            _ = try await gateway.submitStudyMaterialMutation(attempt)
            XCTFail("An invalidated account generation must block the write preflight.")
        } catch SubjectStudyMaterialMutationLocalError.invalidatedAccountGeneration {
            let didUpsert = await repository.didUpsertStudyMaterial()
            XCTAssertFalse(didUpsert)
        } catch {
            XCTFail("Expected account-generation invalidation, received \(error).")
        }
    }

    func test_saveStudyMaterial_whenAccountInvalidatesAfterUpsertStarts_preservesAmbiguousWithoutPublishingOrRetry() async throws {
        let suiteName = "SubjectStudyMaterialMutationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.removePersistentDomain(forName: suiteName)
        let generation = SubjectStudyMaterialMutationGeneration()
        let repository = HeldStudyMaterialUpsertRepository()
        let gateway = RepositorySubjectStudyMaterialMutationGateway(
            repository: repository,
            generation: generation
        )
        let store = UserDefaultsSubjectStudyMaterialMutationStore(
            defaults: defaults,
            key: "subject-044-held-postflight",
            generation: generation
        )
        let now = Date(timeIntervalSince1970: 1_800_044_903)
        let sut = await makeStudyMaterialMutationViewModel(
            writer: gateway,
            store: store,
            reconciler: gateway,
            mutationID: "subject-044-held-postflight",
            now: now
        )
        let save = Task { @MainActor in
            await sut.saveStudyMaterial(
                meaningNote: "Possibly accepted on old account",
                readingNote: nil,
                meaningSynonyms: ["Old"]
            )
        }
        try await repository.waitUntilUpsertStarts()

        generation.invalidate()
        defaults.removePersistentDomain(forName: suiteName)
        await repository.finishUpsert()
        await save.value

        guard case .ambiguous(let attempt) = sut.studyMaterialMutationState else {
            return XCTFail("A postflight account switch must preserve possibly-accepted ambiguity.")
        }
        XCTAssertEqual(attempt.id, "subject-044-held-postflight")
        XCTAssertFalse(sut.canRetryStudyMaterialMutation)
        XCTAssertFalse(sut.canCancelStudyMaterialMutation)
        XCTAssertNil(sut.studyMaterial, "The old-account response must not publish after invalidation.")

        await sut.reconcileStudyMaterialMutation()

        XCTAssertEqual(
            sut.studyMaterialMutationState,
            .ambiguous(attempt),
            "The invalidated old partition cannot reconcile, but it must retain response-loss semantics."
        )
        await sut.retryStudyMaterialMutation()
        XCTAssertEqual(sut.studyMaterialMutationState, .ambiguous(attempt))
        XCTAssertFalse(sut.canRetryStudyMaterialMutation)
        XCTAssertFalse(sut.canCancelStudyMaterialMutation)
        XCTAssertNil(sut.studyMaterial)

        let upsertCount = await repository.recordedUpsertCount()
        XCTAssertEqual(upsertCount, 1, "Possibly accepted work must never be submitted again.")
        let replacementStore = UserDefaultsSubjectStudyMaterialMutationStore(
            defaults: defaults,
            key: "subject-044-held-postflight"
        )
        let replacementTransaction = try await replacementStore.loadTransaction()
        XCTAssertNil(
            replacementTransaction,
            "The invalidated attempt must not enter the replacement account partition."
        )
    }

    func test_catalogLoad_exposesRepositorySubjects() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeRoomSubject()]
        let sut = SubjectCatalogViewModel(repository: repository)

        await sut.load(level: 1)

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.subjects.map(\.id), [3])
        XCTAssertEqual(repository.requestedLevels, [1])
    }

    func test_catalogLoad_emptyRepository_exposesEmptyState() async {
        let sut = SubjectCatalogViewModel(repository: MockSubjectBrowserRepository())

        await sut.load(level: 12)

        XCTAssertEqual(sut.state, .empty)
        XCTAssertEqual(sut.selectedLevel, 12)
        XCTAssertTrue(sut.subjects.isEmpty)
    }

    func test_catalogLoad_failureThenRetry_recoversAtSelectedLevel() async {
        let repository = MockSubjectBrowserRepository()
        repository.error = TestError.failed
        let sut = SubjectCatalogViewModel(repository: repository)

        await sut.load(level: 4)
        guard case .failed = sut.state else {
            return XCTFail("Expected the first catalog load to fail")
        }

        repository.error = nil
        repository.subjects = [makeRoomSubject()]
        await sut.load()

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.selectedLevel, 4)
        XCTAssertEqual(repository.requestedLevels, [4, 4])
    }

    func test_catalogLoad_withOldSuccessfulSync_exposesStaleCache() async {
        let now = Date(timeIntervalSince1970: 2_000_000)
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeRoomSubject()]
        repository.lastSyncDate = now.addingTimeInterval(-172_800)
        let sut = SubjectCatalogViewModel(
            repository: repository,
            clock: FixedDashboardClock(date: now)
        )

        await sut.load(level: 1)

        XCTAssertTrue(sut.isShowingStaleData)
        XCTAssertEqual(sut.lastSyncDate, now.addingTimeInterval(-172_800))
    }

    func test_catalogLoad_oldSuccessAfterNewSuccess_preservesNewestLevelOutputs() async throws {
        let oldSyncDate = Date(timeIntervalSince1970: 100)
        let newSyncDate = Date(timeIntervalSince1970: 200)
        let repository = ControllableSubjectCatalogRepository(syncDate: oldSyncDate)
        let sut = SubjectCatalogViewModel(repository: repository)
        let oldSubject = makeCatalogSubject(id: 1, object: "kanji", level: 1, state: .burned)
        let newSubject = makeCatalogSubject(id: 2, object: "kanji", level: 2, state: .inReviews)

        let oldLoad = Task { await sut.load(level: 1) }
        try await repository.waitUntilFetchStarts(level: 1)
        try await repository.waitUntilSyncReadCount(1)

        await repository.setSyncDate(newSyncDate)
        let newLoad = Task { await sut.load(level: 2) }
        try await repository.waitUntilFetchStarts(level: 2)
        try await repository.waitUntilSyncReadCount(2)
        await repository.finishFetch(level: 2, with: [newSubject])
        await newLoad.value

        XCTAssertEqual(sut.selectedLevel, 2)
        XCTAssertEqual(sut.subjects.map(\.id), [2])
        XCTAssertEqual(sut.lastSyncDate, newSyncDate)
        XCTAssertEqual(sut.state, .loaded)

        await repository.setSyncDate(oldSyncDate)
        await repository.finishFetch(level: 1, with: [oldSubject])
        await oldLoad.value

        XCTAssertEqual(sut.selectedLevel, 2)
        XCTAssertEqual(sut.subjects.map(\.id), [2])
        XCTAssertEqual(sut.lastSyncDate, newSyncDate)
        XCTAssertEqual(sut.state, .loaded)
    }

    func test_catalogLoad_oldSuccessAfterNewFailure_preservesNewestErrorOutputs() async throws {
        let oldSyncDate = Date(timeIntervalSince1970: 100)
        let newSyncDate = Date(timeIntervalSince1970: 200)
        let repository = ControllableSubjectCatalogRepository(syncDate: oldSyncDate)
        let sut = SubjectCatalogViewModel(repository: repository)
        let oldSubject = makeCatalogSubject(id: 1, object: "kanji", level: 1, state: .burned)

        let oldLoad = Task { await sut.load(level: 1) }
        try await repository.waitUntilFetchStarts(level: 1)
        try await repository.waitUntilSyncReadCount(1)

        await repository.setSyncDate(newSyncDate)
        let newLoad = Task { await sut.load(level: 2) }
        try await repository.waitUntilFetchStarts(level: 2)
        try await repository.waitUntilSyncReadCount(2)
        await repository.failFetch(level: 2)
        await newLoad.value

        let newestFailure = sut.state
        guard case .failed = newestFailure else {
            return XCTFail("Expected the newest level request to fail")
        }
        XCTAssertEqual(sut.selectedLevel, 2)
        XCTAssertTrue(sut.subjects.isEmpty)
        XCTAssertEqual(sut.lastSyncDate, newSyncDate)

        await repository.setSyncDate(oldSyncDate)
        await repository.finishFetch(level: 1, with: [oldSubject])
        await oldLoad.value

        XCTAssertEqual(sut.selectedLevel, 2)
        XCTAssertTrue(sut.subjects.isEmpty)
        XCTAssertEqual(sut.lastSyncDate, newSyncDate)
        XCTAssertEqual(sut.state, newestFailure)
    }

    func test_catalogTypeSelection_filtersLoadedSubjectsWithoutRefetching() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [
            SubjectSnapshot(
                id: 1,
                object: "radical",
                characters: "一",
                slug: "ground",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            SubjectSnapshot(
                id: 2,
                object: "kanji",
                characters: "一",
                slug: "one",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "One", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            makeRoomSubject()
        ]
        let sut = SubjectCatalogViewModel(repository: repository)

        await sut.load(level: 1)
        sut.selectedType = .kanji

        XCTAssertEqual(sut.visibleSubjects.map(\.id), [2])
        XCTAssertEqual(repository.requestedLevels, [1])

        sut.selectedType = .vocabulary

        XCTAssertEqual(sut.visibleSubjects.map(\.id), [3])
        XCTAssertEqual(repository.requestedLevels, [1])
    }

    func test_catalogTypeSelection_vocabularyIncludesKanaVocabulary() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [
            makeRoomSubject(id: 3),
            SubjectSnapshot(
                id: 4,
                object: "kana_vocabulary",
                characters: "こんにちは",
                slug: "こんにちは",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "Hello", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "こんにちは", primary: true, acceptedAnswer: true)]
            )
        ]
        let sut = SubjectCatalogViewModel(repository: repository)

        await sut.load(level: 1)
        sut.selectedType = .vocabulary

        XCTAssertEqual(sut.visibleSubjects.map(\.id), [3, 4])
    }

    func test_selectedLevelProgress_selectedType_countsOnlyUnlockedAssignments() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [
            makeCatalogSubject(id: 1, object: "kanji", state: .locked),
            makeCatalogSubject(id: 2, object: "kanji", state: .inLessons),
            makeCatalogSubject(id: 3, object: "kanji", state: .inReviews),
            makeCatalogSubject(id: 4, object: "kanji", state: .burned),
            makeCatalogSubject(id: 5, object: "kanji", state: nil),
            makeCatalogSubject(id: 6, object: "radical", state: .inReviews)
        ]
        let sut = SubjectCatalogViewModel(repository: repository)

        await sut.load(level: 7)
        sut.selectedType = .kanji

        XCTAssertEqual(
            sut.selectedLevelProgress,
            SubjectCatalogViewModel.LevelProgress(
                level: 7,
                subjectTypeName: "Kanji",
                unlockedCount: 3,
                totalCount: 5
            )
        )
        XCTAssertEqual(sut.selectedLevelProgress?.summary, "3 of 5 unlocked")
        XCTAssertEqual(
            sut.selectedLevelProgress?.accessibilityLabel,
            "Level 7, Kanji, 3 of 5 unlocked"
        )
    }

    func test_selectedLevelProgress_vocabulary_countsKanaVocabularyWithoutOtherFamilies() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [
            makeCatalogSubject(id: 1, object: "vocabulary", level: 2, state: .locked),
            makeCatalogSubject(id: 2, object: "kana_vocabulary", level: 2, state: .inReviews),
            makeCatalogSubject(id: 3, object: "kanji", level: 2, state: .burned)
        ]
        let sut = SubjectCatalogViewModel(repository: repository)

        await sut.load(level: 2)
        sut.selectedType = .vocabulary

        XCTAssertEqual(sut.visibleSubjects.map(\.id), [1, 2])
        XCTAssertEqual(
            sut.selectedLevelProgress,
            SubjectCatalogViewModel.LevelProgress(
                level: 2,
                subjectTypeName: "Vocabulary",
                unlockedCount: 1,
                totalCount: 2
            )
        )
    }

    func test_catalogCardReading_forReadableSubjectTypes_exposesOnlyPrimaryReading() {
        let sut = SubjectCatalogViewModel(repository: MockSubjectBrowserRepository())
        let radical = SubjectSnapshot(
            id: 1,
            object: "radical",
            characters: "一",
            slug: "ground",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let kanji = SubjectSnapshot(
            id: 2,
            object: "kanji",
            characters: "上",
            slug: "above",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Above", primary: true, acceptedAnswer: true)],
            readings: [
                ReadingSnapshot(reading: "うえ", primary: false, acceptedAnswer: true),
                ReadingSnapshot(reading: "じょう", primary: true, acceptedAnswer: true)
            ]
        )
        let vocabulary = makeRoomSubject(id: 3)
        let secondaryOnlyKanji = SubjectSnapshot(
            id: 5,
            object: "kanji",
            characters: "川",
            slug: "river",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "River", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "かわ", primary: false, acceptedAnswer: true)]
        )
        let kanaVocabulary = SubjectSnapshot(
            id: 4,
            object: "kana_vocabulary",
            characters: "おはよう",
            slug: "おはよう",
            level: 2,
            meanings: [MeaningSnapshot(meaning: "Good Morning", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "おはよう", primary: true, acceptedAnswer: true)]
        )

        XCTAssertNil(sut.catalogCardReading(for: radical))
        XCTAssertEqual(sut.catalogCardReading(for: kanji), "じょう")
        XCTAssertEqual(sut.catalogCardReading(for: vocabulary), "へや")
        XCTAssertNil(sut.catalogCardReading(for: secondaryOnlyKanji))
        XCTAssertEqual(sut.catalogCardReading(for: kanaVocabulary), "おはよう")
    }

    func test_searchImmediately_exposesMatchingResults() async {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject()]
        let sut = SubjectSearchViewModel(repository: repository)

        await sut.searchImmediately(query: "room")

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.results.map(\.id), [3])
        XCTAssertEqual(repository.queries, ["room"])
    }

    func test_filterEditsDoNotReadUntilExplicitSubmission() async {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject()]
        let sut = SubjectSearchViewModel(repository: repository)
        sut.updateQuery("room")
        sut.updateFilter(SubjectSearchFilter(type: .vocabulary, level: 1))
        XCTAssertTrue(repository.queries.isEmpty)
        await sut.submitCurrentQuery()
        XCTAssertEqual(sut.results.map(\.id), [3])
        XCTAssertEqual(sut.submittedFilter, SubjectSearchFilter(type: .vocabulary, level: 1))
        sut.updateFilter(SubjectSearchFilter(type: .kanji, level: 2))
        XCTAssertEqual(sut.results.map(\.id), [3], "A filter draft must not relabel completed results.")
        XCTAssertEqual(repository.queries, ["room"])
        await sut.submitCurrentQuery()
        XCTAssertEqual(sut.state, .empty)
        XCTAssertEqual(sut.submittedFilter, SubjectSearchFilter(type: .kanji, level: 2))
    }

    func test_filterDraftRelaunchRestoresTheCompletedSubmittedOwner() async throws {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject()]
        let sut = SubjectSearchViewModel(repository: repository)
        sut.updateFilter(SubjectSearchFilter(type: .vocabulary, level: 1))
        await sut.searchImmediately(query: "room")
        sut.updateFilter(SubjectSearchFilter(type: .kanji, level: 2))
        let snapshot = try XCTUnwrap(sut.recoverySnapshot)
        let decoded = try JSONDecoder().decode(SubjectSearchRecoverySnapshot.self,
            from: JSONEncoder().encode(snapshot))
        let restored = SubjectSearchViewModel(repository: repository, recoverySnapshot: decoded)
        await restored.resumeRecoveredSearchIfNeeded()
        XCTAssertEqual(restored.filter, SubjectSearchFilter(type: .kanji, level: 2))
        XCTAssertEqual(restored.submittedFilter, SubjectSearchFilter(type: .vocabulary, level: 1))
        XCTAssertEqual(restored.results.map(\.id), [3])
    }

    func test_filterChangeRetiresHeldSearchWithoutStartingAnotherRead() async throws {
        let repository = ControllableSubjectSearchRepository()
        let sut = SubjectSearchViewModel(repository: repository)
        let held = Task { await sut.searchImmediately(query: "room") }
        try await repository.waitUntilSearchStarts("room")
        sut.updateFilter(SubjectSearchFilter(type: .kanji))
        await repository.finishSearch("room", with: [makeRoomSubject()])
        await held.value
        XCTAssertTrue(sut.results.isEmpty)
        XCTAssertEqual(sut.state, .idle)
        let count = await repository.requestCount(for: "room")
        XCTAssertEqual(count, 1)
    }

    func test_filterChangesAndInvalidRestoredLevelCannotBypassRateDeadline() async throws {
        let repository = MockSubjectBrowserRepository()
        let delay = ControllableSubjectSearchRetryDelay()
        let now = Date(timeIntervalSince1970: 1_000)
        let deadline = now.addingTimeInterval(20)
        let sut = SubjectSearchViewModel(repository: repository, retryDelay: delay,
            dateProvider: FixedSubjectSearchDateProvider(now: now),
            recoverySnapshot: SubjectSearchRecoverySnapshot(query: "room", submittedQuery: "room",
                failure: .rateLimited(retryAfter: 20), retryAt: deadline,
                filter: SubjectSearchFilter(level: 0)))
        try await delay.waitUntilDelayStarts(seconds: 20)
        sut.updateFilter(SubjectSearchFilter(type: .radical, level: 1))
        XCTAssertEqual(sut.recoverySnapshot?.retryAt, deadline)
        XCTAssertFalse(sut.isRetryAvailable)
        await sut.submitCurrentQuery()
        XCTAssertTrue(repository.queries.isEmpty)
        await delay.finishDelay()
    }

    func test_versionOneSearchRecoveryKeepsQueryAndDefaultsToAllFilters() async {
        let sut = SubjectSearchViewModel(repository: MockSubjectBrowserRepository(),
            recoverySnapshot: SubjectSearchRecoverySnapshot(version: 1, query: "room", submittedQuery: "",
                failure: nil, retryAt: nil))
        XCTAssertEqual(sut.query, "room")
        XCTAssertEqual(sut.filter, .all)
    }

    func test_guidanceMessage_idle_matchesOfficialBlankSearchSemantics() {
        let sut = SubjectSearchViewModel(repository: MockSubjectBrowserRepository())

        XCTAssertEqual(sut.state, .idle)
        XCTAssertEqual(
            sut.guidanceMessage,
            "Use the search bar to perform a search."
        )
    }

    func test_canSubmitCurrentQuery_requiresNonblankRetainedQuery() {
        let sut = SubjectSearchViewModel(repository: MockSubjectBrowserRepository())
        let cases = [
            (query: "", expected: false),
            (query: "   ", expected: false),
            (query: " a ", expected: true),
            (query: " 部 ", expected: true),
            (query: " room ", expected: true)
        ]

        for testCase in cases {
            sut.query = testCase.query

            XCTAssertEqual(
                sut.canSubmitCurrentQuery,
                testCase.expected,
                "Unexpected submission availability for \(testCase.query.debugDescription)"
            )
        }
    }

    func test_submitCurrentQuery_oneLatinDraft_publishesRestorableGuidanceWithoutRepositoryRequest() async {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject()]
        let sut = SubjectSearchViewModel(repository: repository)

        await sut.searchImmediately(query: "room")
        sut.updateQuery(" a ")

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.results.map(\.id), [3])
        XCTAssertEqual(sut.resultSummary, "1 result found for room")
        XCTAssertEqual(sut.query, "a")
        XCTAssertTrue(sut.canSubmitCurrentQuery)
        XCTAssertEqual(repository.queries, ["room"])

        let restoredDraftRepository = MockSubjectBrowserRepository()
        restoredDraftRepository.searchResults = [makeRoomSubject()]
        let restoredDraft = SubjectSearchViewModel(
            repository: restoredDraftRepository,
            recoverySnapshot: sut.recoverySnapshot
        )

        XCTAssertEqual(restoredDraft.state, .searching)
        XCTAssertEqual(restoredDraft.query, "a")
        XCTAssertEqual(restoredDraft.submittedQuery, "room")
        XCTAssertTrue(restoredDraftRepository.queries.isEmpty)

        await restoredDraft.resumeRecoveredSearchIfNeeded()

        XCTAssertEqual(restoredDraft.state, .loaded)
        XCTAssertEqual(restoredDraft.query, "a")
        XCTAssertEqual(restoredDraft.resultSummary, "1 result found for room")
        XCTAssertEqual(restoredDraftRepository.queries, ["room"])

        await sut.submitCurrentQuery()

        XCTAssertEqual(sut.state, .shortQuery)
        XCTAssertTrue(sut.results.isEmpty)
        XCTAssertEqual(sut.query, "a")
        XCTAssertEqual(sut.submittedQuery, "a")
        XCTAssertEqual(
            sut.guidanceMessage,
            "Enter at least two Latin characters, or use a Japanese character."
        )
        XCTAssertNil(sut.resultSummary)
        XCTAssertEqual(repository.queries, ["room"])

        let restoredRepository = MockSubjectBrowserRepository()
        let restored = SubjectSearchViewModel(
            repository: restoredRepository,
            recoverySnapshot: sut.recoverySnapshot
        )

        XCTAssertEqual(restored.state, .shortQuery)
        XCTAssertEqual(restored.query, "a")
        XCTAssertEqual(restored.submittedQuery, "a")
        XCTAssertEqual(restored.guidanceMessage, sut.guidanceMessage)
        XCTAssertTrue(restoredRepository.queries.isEmpty)
    }

    func test_searchImmediately_exposesOfficialResultAndEmptySummaries() async {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject()]
        let sut = SubjectSearchViewModel(repository: repository)

        await sut.searchImmediately(query: " room ")

        XCTAssertEqual(sut.resultSummary, "1 result found for room")
        XCTAssertEqual(sut.recoverySnapshot?.completedState, .loaded)

        repository.searchResults = []
        await sut.searchImmediately(query: "unknown")

        XCTAssertEqual(sut.resultSummary, "Nothing was found for unknown")
        XCTAssertEqual(sut.recoverySnapshot?.completedState, .empty)
    }

    func test_resumeRecoveredSearch_whenCompletedLoaded_resumesExactlyOnceThroughRepository() async {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject()]
        let sut = SubjectSearchViewModel(
            repository: repository,
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                query: " room ",
                submittedQuery: "room",
                failure: nil,
                retryAt: nil,
                completedState: .loaded
            )
        )

        XCTAssertEqual(sut.state, .searching)
        XCTAssertTrue(repository.queries.isEmpty)

        sut.updateQuery(" room ")
        await sut.resumeRecoveredSearchIfNeeded()
        await sut.resumeRecoveredSearchIfNeeded()

        XCTAssertEqual(repository.queries, ["room"])
        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.results.map(\.id), [3])
        XCTAssertEqual(sut.resultSummary, "1 result found for room")
        XCTAssertEqual(sut.recoverySnapshot?.completedState, .loaded)
    }

    func test_resumeRecoveredSearch_whenCompletedEmpty_restoresRetainedEmptySummary() async {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = []
        let sut = SubjectSearchViewModel(
            repository: repository,
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                query: "unknown",
                submittedQuery: "unknown",
                failure: nil,
                retryAt: nil,
                completedState: .empty
            )
        )

        await sut.resumeRecoveredSearchIfNeeded()

        XCTAssertEqual(repository.queries, ["unknown"])
        XCTAssertEqual(sut.state, .empty)
        XCTAssertEqual(sut.resultSummary, "Nothing was found for unknown")
        XCTAssertEqual(sut.recoverySnapshot?.completedState, .empty)
    }

    func test_init_recoverySnapshot_incoherentCompletedQueries_failClosedWithoutRequest() async {
        let repository = MockSubjectBrowserRepository()
        var observedSnapshots: [SubjectSearchRecoverySnapshot?] = []
        let sut = SubjectSearchViewModel(
            repository: repository,
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                query: " newest ",
                submittedQuery: "older",
                failure: nil,
                retryAt: nil,
                completedState: .loaded
            ),
            recoveryDidChange: { observedSnapshots.append($0) }
        )

        await sut.resumeRecoveredSearchIfNeeded()

        XCTAssertEqual(sut.state, .idle)
        XCTAssertEqual(sut.query, " newest ")
        XCTAssertEqual(sut.submittedQuery, "")
        XCTAssertTrue(sut.results.isEmpty)
        XCTAssertTrue(repository.queries.isEmpty)
        XCTAssertEqual(
            sut.recoverySnapshot,
            SubjectSearchRecoverySnapshot(
                query: " newest ",
                submittedQuery: "",
                failure: nil,
                retryAt: nil
            )
        )
        XCTAssertEqual(observedSnapshots.compactMap { $0 }.last, sut.recoverySnapshot)
    }

    func test_resumeRecoveredSearch_whileRequestIsHeld_keepsCompletedMarkerForAnotherInterruption() async throws {
        let repository = ControllableSubjectSearchRepository()
        let sut = SubjectSearchViewModel(
            repository: repository,
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                query: "room",
                submittedQuery: "room",
                failure: nil,
                retryAt: nil,
                completedState: .loaded
            )
        )

        let resume = Task { await sut.resumeRecoveredSearchIfNeeded() }
        try await repository.waitUntilSearchStarts("room")

        XCTAssertEqual(sut.state, .searching)
        XCTAssertEqual(sut.recoverySnapshot?.completedState, .loaded)

        await repository.finishSearch("room", with: [makeRoomSubject()])
        await resume.value

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.recoverySnapshot?.completedState, .loaded)
    }

    func test_resumeRecoveredSearch_reconstructingExactHeldSnapshot_resumesOnceWithIndependentResult() async throws {
        let heldRepository = ControllableSubjectSearchRepository()
        let held = SubjectSearchViewModel(
            repository: heldRepository,
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                query: " room ",
                submittedQuery: "room",
                failure: nil,
                retryAt: nil,
                completedState: .loaded
            )
        )
        let heldResume = Task { await held.resumeRecoveredSearchIfNeeded() }
        try await heldRepository.waitUntilSearchStarts("room")
        let heldSnapshot = try XCTUnwrap(held.recoverySnapshot)
        let encodedSnapshot = try JSONEncoder().encode(heldSnapshot)
        let reconstructedSnapshot = try JSONDecoder().decode(
            SubjectSearchRecoverySnapshot.self,
            from: encodedSnapshot
        )

        let reconstructedRepository = MockSubjectBrowserRepository()
        let reconstructedResult = makeRoomSubject(id: 4, slug: "reconstructed-room")
        reconstructedRepository.searchResults = [reconstructedResult]
        let reconstructed = SubjectSearchViewModel(
            repository: reconstructedRepository,
            recoverySnapshot: reconstructedSnapshot
        )

        XCTAssertEqual(reconstructed.state, .searching)
        XCTAssertTrue(reconstructedRepository.queries.isEmpty)
        XCTAssertEqual(reconstructed.recoverySnapshot?.query, " room ")
        XCTAssertEqual(reconstructed.recoverySnapshot?.submittedQuery, "room")
        XCTAssertEqual(reconstructed.recoverySnapshot?.completedState, .loaded)

        await reconstructed.resumeRecoveredSearchIfNeeded()
        await reconstructed.resumeRecoveredSearchIfNeeded()

        XCTAssertEqual(reconstructedRepository.queries, ["room"])
        XCTAssertEqual(reconstructed.state, .loaded)
        XCTAssertEqual(reconstructed.results.map(\.id), [reconstructedResult.id])
        XCTAssertEqual(reconstructed.recoverySnapshot?.completedState, .loaded)

        await heldRepository.finishSearch("room", with: [makeRoomSubject()])
        await heldResume.value

        XCTAssertEqual(reconstructed.results.map(\.id), [reconstructedResult.id])
        XCTAssertEqual(reconstructedRepository.queries, ["room"])
    }

    func test_resumeRecoveredSearch_whenNewerQuerySubmitted_doesNotRequestRecoveredQuery() async {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject(id: 4, slug: "newest-room")]
        let sut = SubjectSearchViewModel(
            repository: repository,
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                query: "older",
                submittedQuery: "older",
                failure: nil,
                retryAt: nil,
                completedState: .loaded
            )
        )

        await sut.searchImmediately(query: "newest")
        await sut.resumeRecoveredSearchIfNeeded()

        XCTAssertEqual(repository.queries, ["newest"])
        XCTAssertEqual(sut.query, "newest")
        XCTAssertEqual(sut.submittedQuery, "newest")
        XCTAssertEqual(sut.results.map(\.id), [4])
    }

    func test_updateQuery_beforeRecoveredResume_invalidatesMarkerAndWaitsForExplicitSubmission() async throws {
        let repository = ControllableSubjectSearchRepository()
        var observedSnapshots: [SubjectSearchRecoverySnapshot?] = []
        let sut = SubjectSearchViewModel(
            repository: repository,
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                query: "older",
                submittedQuery: "older",
                failure: nil,
                retryAt: nil,
                completedState: .loaded
            ),
            recoveryDidChange: { observedSnapshots.append($0) }
        )
        let newestResult = makeRoomSubject(id: 4, slug: "newest-room")

        XCTAssertEqual(sut.state, .searching)
        XCTAssertEqual(sut.recoverySnapshot?.completedState, .loaded)

        sut.updateQuery("newest")
        let resumeProbe = SubjectSearchResumeProbe()
        let recoveredResume = Task {
            await sut.resumeRecoveredSearchIfNeeded()
            await resumeProbe.markFinished()
        }

        var olderRequestCount = 0
        for _ in 0..<1_000 {
            olderRequestCount = await repository.requestCount(for: "older")
            let resumeFinished = await resumeProbe.isFinished()
            if olderRequestCount > 0 || resumeFinished { break }
            await Task.yield()
        }
        if olderRequestCount > 0 {
            await repository.finishSearch("older", with: [])
        }
        await recoveredResume.value

        XCTAssertEqual(sut.query, "newest")
        XCTAssertEqual(sut.state, .idle)
        XCTAssertTrue(sut.results.isEmpty)
        XCTAssertNil(sut.recoverySnapshot?.completedState)
        XCTAssertEqual(observedSnapshots.compactMap { $0 }.last?.query, "newest")
        XCTAssertNil(observedSnapshots.compactMap { $0 }.last?.completedState)
        XCTAssertEqual(olderRequestCount, 0)

        let newestSearch = Task { await sut.submitCurrentQuery() }
        try await repository.waitUntilSearchStarts("newest")
        var newestRequestCount = await repository.requestCount(for: "newest")
        XCTAssertEqual(newestRequestCount, 1)
        await repository.finishSearch("newest", with: [newestResult])
        await newestSearch.value

        await sut.resumeRecoveredSearchIfNeeded()

        XCTAssertEqual(sut.query, "newest")
        XCTAssertEqual(sut.submittedQuery, "newest")
        XCTAssertEqual(sut.results.map(\.id), [newestResult.id])
        XCTAssertEqual(sut.state, .loaded)
        olderRequestCount = await repository.requestCount(for: "older")
        newestRequestCount = await repository.requestCount(for: "newest")
        XCTAssertEqual(olderRequestCount, 0)
        XCTAssertEqual(newestRequestCount, 1)
    }

    func test_updateQuery_afterPublishedBindingWrite_invalidatesRecoveredOwnerBeforeResume() async {
        let repository = MockSubjectBrowserRepository()
        var observedSnapshots: [SubjectSearchRecoverySnapshot?] = []
        let sut = SubjectSearchViewModel(
            repository: repository,
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                query: "older",
                submittedQuery: "older",
                failure: nil,
                retryAt: nil,
                completedState: .loaded
            ),
            recoveryDidChange: { observedSnapshots.append($0) }
        )

        // A TextField binding writes its published value before onChange runs.
        sut.query = "newest"
        sut.updateQuery("newest")

        XCTAssertEqual(sut.query, "newest")
        XCTAssertEqual(sut.state, .idle)
        XCTAssertNil(sut.recoverySnapshot?.completedState)
        XCTAssertEqual(observedSnapshots.compactMap { $0 }.last?.query, "newest")
        XCTAssertNil(observedSnapshots.compactMap { $0 }.last?.completedState)

        await sut.resumeRecoveredSearchIfNeeded()

        XCTAssertFalse(repository.queries.contains("older"))
        XCTAssertEqual(sut.query, "newest")

        sut.updateQuery("")
    }

    func test_searchImmediately_truncatedResults_preservesFullTotalAndDisclosesVisibleLimit() async {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = (0..<500).map { makeRoomSubject(id: 10_000 + $0) }
        repository.searchTotalCount = 1_722
        let sut = SubjectSearchViewModel(repository: repository)

        await sut.searchImmediately(query: "to")

        XCTAssertEqual(sut.resultSummary, "1722 results found for to")
        XCTAssertEqual(sut.resultLimitSummary, "Showing the first 500 results.")
        XCTAssertEqual(sut.results.count, 500)
        XCTAssertEqual(sut.totalResultCount, 1_722)
    }

    func test_searchImmediately_oneLatinCharacter_returnsShortQueryGuidanceWithoutRepositoryRequest() async {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject()]
        let sut = SubjectSearchViewModel(repository: repository)

        await sut.searchImmediately(query: "room")
        await sut.searchImmediately(query: " a ")

        XCTAssertEqual(sut.state, .shortQuery)
        XCTAssertEqual(sut.query, "a")
        XCTAssertEqual(sut.submittedQuery, "a")
        XCTAssertEqual(
            sut.guidanceMessage,
            "Enter at least two Latin characters, or use a Japanese character."
        )
        XCTAssertTrue(sut.results.isEmpty)
        XCTAssertEqual(repository.queries, ["room"])
    }

    func test_searchImmediately_oneJapaneseCharacter_requestsRepository() async {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject()]
        let sut = SubjectSearchViewModel(repository: repository)

        await sut.searchImmediately(query: "部")

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(repository.queries, ["部"])
    }

    func test_searchImmediately_failureThenRetry_recoversWithoutLosingQuery() async {
        let repository = MockSubjectBrowserRepository()
        repository.error = TestError.failed
        let sut = SubjectSearchViewModel(repository: repository)

        await sut.searchImmediately(query: "room")
        guard case .failed = sut.state else {
            return XCTFail("Expected the first search to fail")
        }

        repository.error = nil
        repository.searchResults = [makeRoomSubject()]
        await sut.searchImmediately(query: sut.query)

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.query, "room")
        XCTAssertEqual(sut.results.map(\.id), [3])
        XCTAssertEqual(repository.queries, ["room", "room"])
    }

    func test_searchImmediately_typedTransportFailures_preserveQueryAndTypedState() async {
        let repository = MockSubjectBrowserRepository()
        let sut = SubjectSearchViewModel(repository: repository)
        let cases: [(NetworkError, SubjectSearchFailure)] = [
            (.noConnection, .offline),
            (.serverError(statusCode: 503), .serverError(statusCode: 503))
        ]

        for (error, expectedFailure) in cases {
            repository.error = error

            await sut.searchImmediately(query: " room ")

            XCTAssertEqual(sut.state, .failed(expectedFailure))
            XCTAssertEqual(sut.query, "room")
            XCTAssertEqual(sut.submittedQuery, "room")
            XCTAssertTrue(sut.isRetryAvailable)
        }

        XCTAssertEqual(repository.queries, ["room", "room"])
    }

    func test_rateLimitMessage_distinguishesOneSecondFromLongerAndElapsedWaits() {
        XCTAssertTrue(SubjectSearchFailure.rateLimited(retryAfter: 1).message.contains("1 second."))
        XCTAssertTrue(SubjectSearchFailure.rateLimited(retryAfter: 2).message.contains("2 seconds."))
        XCTAssertTrue(SubjectSearchFailure.rateLimited(retryAfter: 0).message.contains("now"))
    }

    func test_retrySubmittedQuery_rateLimited_waitsThenRecoversExactlyOnce() async throws {
        let repository = MockSubjectBrowserRepository()
        repository.error = NetworkError.rateLimited(retryAfter: 20)
        let retryDelay = ControllableSubjectSearchRetryDelay()
        let sut = SubjectSearchViewModel(
            repository: repository,
            retryDelay: retryDelay
        )

        await sut.searchImmediately(query: "room")
        try await retryDelay.waitUntilDelayStarts(seconds: 20)

        XCTAssertEqual(sut.state, .failed(.rateLimited(retryAfter: 20)))
        XCTAssertFalse(sut.isRetryAvailable)
        XCTAssertFalse(sut.canSubmitCurrentQuery)
        await sut.retrySubmittedQuery()
        await sut.submitCurrentQuery()
        await sut.searchImmediately(query: " room ")
        sut.updateQuery("newest")
        XCTAssertEqual(repository.queries, ["room"])
        XCTAssertEqual(sut.query, "newest")
        XCTAssertEqual(sut.submittedQuery, "room")

        repository.error = nil
        repository.searchResults = [makeRoomSubject()]
        await retryDelay.finishDelay()
        for _ in 0..<1_000 where !sut.isRetryAvailable {
            await Task.yield()
        }

        XCTAssertEqual(sut.state, .failed(.rateLimited(retryAfter: 0)))
        XCTAssertTrue(sut.isRetryAvailable)
        XCTAssertTrue(sut.canSubmitCurrentQuery)

        await sut.retrySubmittedQuery()

        XCTAssertEqual(repository.queries, ["room", "newest"])
        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.results.map(\.id), [3])
    }

    func test_updateQuery_duringRateLimit_retainsNewestTextWithoutBypassingWait() async throws {
        let repository = MockSubjectBrowserRepository()
        repository.error = NetworkError.rateLimited(retryAfter: 20)
        let retryDelay = ControllableSubjectSearchRetryDelay()
        let sut = SubjectSearchViewModel(
            repository: repository,
            retryDelay: retryDelay
        )

        await sut.searchImmediately(query: "older")
        try await retryDelay.waitUntilDelayStarts(seconds: 20)

        sut.updateQuery("newest")

        XCTAssertEqual(sut.query, "newest")
        XCTAssertEqual(sut.submittedQuery, "older")
        XCTAssertEqual(sut.state, .failed(.rateLimited(retryAfter: 20)))
        XCTAssertEqual(repository.queries, ["older"])

        repository.error = nil
        repository.searchResults = [makeRoomSubject(id: 4, slug: "newest-room")]
        await retryDelay.finishDelay()
        for _ in 0..<1_000 where !sut.isRetryAvailable {
            await Task.yield()
        }
        await sut.submitCurrentQuery()

        XCTAssertEqual(sut.query, "newest")
        XCTAssertEqual(sut.submittedQuery, "newest")
        XCTAssertEqual(sut.results.map(\.id), [4])
        XCTAssertEqual(sut.state, .loaded)
        XCTAssertTrue(sut.isRetryAvailable)
    }

    func test_init_recoverySnapshot_typedFailuresRestoreRetainedQueryWithoutRequest() async {
        let repository = MockSubjectBrowserRepository()
        let failures: [SubjectSearchFailure] = [
            .offline,
            .serverError(statusCode: 503)
        ]

        for failure in failures {
            let snapshot = SubjectSearchRecoverySnapshot(
                query: " room ",
                submittedQuery: "room",
                failure: failure,
                retryAt: nil
            )
            let sut = SubjectSearchViewModel(
                repository: repository,
                recoverySnapshot: snapshot
            )

            XCTAssertEqual(sut.query, " room ")
            XCTAssertEqual(sut.submittedQuery, "room")
            XCTAssertEqual(sut.state, .failed(failure))
            XCTAssertTrue(sut.isRetryAvailable)
            XCTAssertEqual(sut.recoverySnapshot, snapshot)
        }
        XCTAssertTrue(repository.queries.isEmpty)
    }

    func test_init_recoverySnapshot_interruptedLoadingRestoresQueryToIdleWithoutRequest() async {
        let repository = MockSubjectBrowserRepository()
        let snapshot = SubjectSearchRecoverySnapshot(
            query: "newest",
            submittedQuery: "older",
            failure: nil,
            retryAt: nil
        )

        let sut = SubjectSearchViewModel(
            repository: repository,
            recoverySnapshot: snapshot
        )

        XCTAssertEqual(sut.query, "newest")
        XCTAssertEqual(sut.submittedQuery, "older")
        XCTAssertEqual(sut.state, .idle)
        XCTAssertTrue(sut.results.isEmpty)
        XCTAssertTrue(repository.queries.isEmpty)
    }

    func test_searchImmediately_rateLimitPublishesAbsoluteDeadlineForRootPersistence() async throws {
        let repository = MockSubjectBrowserRepository()
        repository.error = NetworkError.rateLimited(retryAfter: 20)
        let retryDelay = ControllableSubjectSearchRetryDelay()
        let now = Date(timeIntervalSince1970: 1_000)
        var observedSnapshots: [SubjectSearchRecoverySnapshot?] = []
        let sut = SubjectSearchViewModel(
            repository: repository,
            retryDelay: retryDelay,
            dateProvider: FixedSubjectSearchDateProvider(now: now),
            recoveryDidChange: { observedSnapshots.append($0) }
        )

        await sut.searchImmediately(query: "room")
        try await retryDelay.waitUntilDelayStarts(seconds: 20)

        let expected = SubjectSearchRecoverySnapshot(
            query: "room",
            submittedQuery: "room",
            failure: .rateLimited(retryAfter: 20),
            retryAt: now.addingTimeInterval(20)
        )
        XCTAssertEqual(sut.recoverySnapshot, expected)
        XCTAssertEqual(observedSnapshots.compactMap { $0 }.last, expected)
    }

    func test_init_recoverySnapshot_activeRateLimitPreservesDeadlineAndBlocksEarlyRequests() async throws {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject()]
        let retryDelay = ControllableSubjectSearchRetryDelay()
        let snapshot = SubjectSearchRecoverySnapshot(
            query: "newest",
            submittedQuery: "older",
            failure: .rateLimited(retryAfter: 20),
            retryAt: Date(timeIntervalSince1970: 1_020)
        )
        let sut = SubjectSearchViewModel(
            repository: repository,
            retryDelay: retryDelay,
            dateProvider: FixedSubjectSearchDateProvider(
                now: Date(timeIntervalSince1970: 1_005)
            ),
            recoverySnapshot: snapshot
        )
        try await retryDelay.waitUntilDelayStarts(seconds: 15)

        XCTAssertEqual(sut.state, .failed(.rateLimited(retryAfter: 15)))
        XCTAssertFalse(sut.isRetryAvailable)
        await sut.retrySubmittedQuery()
        await sut.submitCurrentQuery()
        XCTAssertTrue(repository.queries.isEmpty)

        await retryDelay.finishDelay()
        for _ in 0..<1_000 where !sut.isRetryAvailable {
            await Task.yield()
        }
        await sut.retrySubmittedQuery()

        XCTAssertEqual(repository.queries, ["newest"])
        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.results.map(\.id), [3])
    }

    func test_init_recoverySnapshot_rateLimitWithoutDeadlineRestartsConservativeWait() async throws {
        let repository = MockSubjectBrowserRepository()
        let retryDelay = ControllableSubjectSearchRetryDelay()
        let now = Date(timeIntervalSince1970: 1_000)
        let sut = SubjectSearchViewModel(
            repository: repository,
            retryDelay: retryDelay,
            dateProvider: FixedSubjectSearchDateProvider(now: now),
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                query: "room",
                submittedQuery: "room",
                failure: .rateLimited(retryAfter: 20),
                retryAt: nil
            )
        )
        try await retryDelay.waitUntilDelayStarts(seconds: 20)

        XCTAssertEqual(
            sut.recoverySnapshot?.retryAt,
            now.addingTimeInterval(20)
        )
        XCTAssertFalse(sut.isRetryAvailable)
        await sut.retrySubmittedQuery()
        XCTAssertTrue(repository.queries.isEmpty)
    }

    func test_init_recoverySnapshot_rateLimitWithBlankQueryCannotBypassDeadline() async throws {
        let repository = MockSubjectBrowserRepository()
        let retryDelay = ControllableSubjectSearchRetryDelay()
        let sut = SubjectSearchViewModel(
            repository: repository,
            retryDelay: retryDelay,
            dateProvider: FixedSubjectSearchDateProvider(
                now: Date(timeIntervalSince1970: 1_005)
            ),
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                query: "",
                submittedQuery: "older",
                failure: .rateLimited(retryAfter: 20),
                retryAt: Date(timeIntervalSince1970: 1_020)
            )
        )
        try await retryDelay.waitUntilDelayStarts(seconds: 15)

        XCTAssertEqual(sut.query, "")
        XCTAssertEqual(sut.submittedQuery, "older")
        XCTAssertEqual(sut.state, .failed(.rateLimited(retryAfter: 15)))
        XCTAssertFalse(sut.isRetryAvailable)
        await sut.submitCurrentQuery()
        XCTAssertTrue(repository.queries.isEmpty)

        await retryDelay.finishDelay()
        for _ in 0..<1_000 where !sut.isRetryAvailable {
            await Task.yield()
        }
        XCTAssertEqual(sut.state, .failed(.rateLimited(retryAfter: 0)))
        XCTAssertFalse(sut.canSubmitCurrentQuery)
        XCTAssertTrue(repository.queries.isEmpty)

        sut.updateQuery("room")
        XCTAssertTrue(sut.canSubmitCurrentQuery)
        await sut.submitCurrentQuery()
        XCTAssertEqual(repository.queries, ["room"])
    }

    func test_recoverySnapshot_codableRoundTripPreservesVersionFailureAndDeadline() throws {
        let snapshot = SubjectSearchRecoverySnapshot(
            query: "newest",
            submittedQuery: "older",
            failure: .rateLimited(retryAfter: 12),
            retryAt: Date(timeIntervalSince1970: 1_012)
        )

        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(
            SubjectSearchRecoverySnapshot.self,
            from: data
        )

        XCTAssertEqual(decoded, snapshot)
        XCTAssertEqual(decoded.version, SubjectSearchRecoverySnapshot.currentVersion)
    }

    func test_recoverySnapshot_legacyVersionOneBytes_decodeWithoutCompletedState() throws {
        let data = Data(
            #"{"version":1,"query":"room","submittedQuery":"room","failure":null,"retryAt":null}"#.utf8
        )

        let decoded = try JSONDecoder().decode(SubjectSearchRecoverySnapshot.self, from: data)

        XCTAssertEqual(decoded.version, 1)
        XCTAssertEqual(decoded.query, "room")
        XCTAssertNil(decoded.completedState)
        XCTAssertNil(decoded.draftPreservesSubmittedOwner)
    }

    func test_init_recoverySnapshot_unknownVersionClearsWithoutRequest() async {
        let repository = MockSubjectBrowserRepository()
        var observedSnapshots: [SubjectSearchRecoverySnapshot?] = []
        let sut = SubjectSearchViewModel(
            repository: repository,
            recoverySnapshot: SubjectSearchRecoverySnapshot(
                version: SubjectSearchRecoverySnapshot.currentVersion + 1,
                query: "room",
                submittedQuery: "room",
                failure: .offline,
                retryAt: nil
            ),
            recoveryDidChange: { observedSnapshots.append($0) }
        )

        XCTAssertEqual(sut.state, .idle)
        XCTAssertTrue(sut.query.isEmpty)
        XCTAssertNil(sut.recoverySnapshot)
        XCTAssertTrue(repository.queries.isEmpty)
        XCTAssertEqual(observedSnapshots.count, 1)
        XCTAssertNil(observedSnapshots[0])
    }

    func test_submitCurrentQuery_sameQueryAlreadyInFlight_suppressesDuplicateRequest() async throws {
        let repository = ControllableSubjectSearchRepository()
        let sut = SubjectSearchViewModel(repository: repository)
        sut.query = " room "

        let authoritativeSearch = Task { await sut.submitCurrentQuery() }
        try await repository.waitUntilSearchStarts("room")

        sut.updateQuery("room")
        await sut.submitCurrentQuery()

        let requestCount = await repository.requestCount(for: "room")
        XCTAssertEqual(requestCount, 1)
        XCTAssertEqual(sut.recoverySnapshot?.query, "room")
        await repository.finishSearch("room", with: [makeRoomSubject()])
        await authoritativeSearch.value

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.submittedQuery, "room")
        XCTAssertEqual(sut.results.map(\.id), [3])
    }

    func test_updateQuery_supportedDraft_preservesSubmittedOwnerUntilExplicitSubmission() async throws {
        let repository = MockSubjectBrowserRepository()
        repository.searchResults = [makeRoomSubject()]
        let sut = SubjectSearchViewModel(repository: repository)

        await sut.searchImmediately(query: "room")
        sut.updateQuery(" chamber ")
        try await Task.sleep(for: .milliseconds(400))

        XCTAssertEqual(sut.query, " chamber ")
        XCTAssertEqual(sut.submittedQuery, "room")
        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.resultSummary, "1 result found for room")
        XCTAssertEqual(sut.results.map(\.id), [3])
        XCTAssertEqual(repository.queries, ["room"])
        XCTAssertEqual(sut.recoverySnapshot?.draftPreservesSubmittedOwner, true)

        let persistedData = try JSONEncoder().encode(try XCTUnwrap(sut.recoverySnapshot))
        let persistedSnapshot = try JSONDecoder().decode(
            SubjectSearchRecoverySnapshot.self,
            from: persistedData
        )

        let restoredRepository = MockSubjectBrowserRepository()
        restoredRepository.searchResults = [makeRoomSubject()]
        let restored = SubjectSearchViewModel(
            repository: restoredRepository,
            recoverySnapshot: persistedSnapshot
        )

        XCTAssertEqual(restored.state, .searching)
        XCTAssertEqual(restored.query, " chamber ")
        XCTAssertEqual(restored.submittedQuery, "room")
        await restored.resumeRecoveredSearchIfNeeded()
        XCTAssertEqual(restored.state, .loaded)
        XCTAssertEqual(restored.query, " chamber ")
        XCTAssertEqual(restored.resultSummary, "1 result found for room")
        XCTAssertEqual(restoredRepository.queries, ["room"])

        await sut.submitCurrentQuery()

        XCTAssertEqual(sut.query, " chamber ")
        XCTAssertEqual(sut.submittedQuery, "chamber")
        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(repository.queries, ["room", "chamber"])
    }

    func test_updateQuery_replacingInFlightResult_waitsForExplicitNewestSubmission() async throws {
        let repository = ControllableSubjectSearchRepository()
        let sut = SubjectSearchViewModel(repository: repository)
        let olderResult = makeRoomSubject(id: 3, slug: "older-room")
        let newestResult = makeRoomSubject(id: 4, slug: "newest-room")

        let olderSearch = Task { await sut.searchImmediately(query: "older") }
        try await repository.waitUntilSearchStarts("older")

        sut.updateQuery("newest")
        await repository.finishSearch("older", with: [olderResult])
        await olderSearch.value

        XCTAssertEqual(sut.query, "newest")
        XCTAssertTrue(sut.results.isEmpty)
        XCTAssertEqual(sut.state, .idle)
        let draftRequestCount = await repository.requestCount(for: "newest")
        XCTAssertEqual(draftRequestCount, 0)

        let newestSearch = Task { await sut.submitCurrentQuery() }
        try await repository.waitUntilSearchStarts("newest")
        await repository.finishSearch("newest", with: [newestResult])
        await newestSearch.value

        XCTAssertEqual(sut.query, "newest")
        XCTAssertEqual(sut.results.map(\.id), [newestResult.id])
        XCTAssertEqual(sut.state, .loaded)
    }

    func test_updateQuery_replacingExplicitSearch_cancelsOlderRepositoryRequest() async throws {
        let repository = CancellationObservingSubjectSearchRepository()
        let sut = SubjectSearchViewModel(repository: repository)

        let olderSearch = Task { await sut.searchImmediately(query: "older") }
        try await repository.waitUntilSearchStarts("older")

        sut.updateQuery("newest")

        do {
            try await repository.waitUntilSearchIsCancelled("older")
        } catch {
            sut.updateQuery("")
            olderSearch.cancel()
            await repository.cancelPendingSearchForCleanup("older")
            await olderSearch.value
            throw error
        }
        await olderSearch.value
        sut.updateQuery("")
        let cancelledQueries = await repository.cancelledQueries()

        XCTAssertTrue(cancelledQueries.contains("older"))
        XCTAssertEqual(sut.state, .idle)
        XCTAssertTrue(sut.results.isEmpty)
    }

    func test_searchImmediately_olderFailureFinishesLast_keepsNewestLoadedState() async throws {
        let repository = ControllableSubjectSearchRepository()
        var observedSnapshots: [SubjectSearchRecoverySnapshot?] = []
        let sut = SubjectSearchViewModel(
            repository: repository,
            recoveryDidChange: { observedSnapshots.append($0) }
        )
        let newestResult = makeRoomSubject(id: 4, slug: "newest-room")

        let olderSearch = Task { await sut.searchImmediately(query: "older") }
        try await repository.waitUntilSearchStarts("older")

        let newestSearch = Task { await sut.searchImmediately(query: "newest") }
        try await repository.waitUntilSearchStarts("newest")
        await repository.finishSearch("newest", with: [newestResult])
        await newestSearch.value

        await repository.failSearch("older")
        await olderSearch.value

        XCTAssertEqual(sut.query, "newest")
        XCTAssertEqual(sut.results.map(\.id), [newestResult.id])
        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.recoverySnapshot?.query, "newest")
        XCTAssertEqual(sut.recoverySnapshot?.submittedQuery, "newest")
        XCTAssertNil(sut.recoverySnapshot?.failure)
        XCTAssertFalse(
            observedSnapshots.compactMap { $0 }.contains { $0.failure != nil }
        )
    }

    func test_detailLoad_exposesTypedRelationsWithIndependentFamilyRequests() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [
            SubjectSnapshot(
                id: 10,
                object: "kanji",
                characters: "一",
                slug: "one",
                level: 1,
                meanings: [MeaningSnapshot(meaning: "One", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "いち", primary: true, acceptedAnswer: true, type: "onyomi")],
                componentSubjectIDs: [11],
                amalgamationSubjectIDs: [12],
                visuallySimilarSubjectIDs: [13]
            )
        ]
        let relationsRepository = SelectiveSubjectRelationsRepository(subjectsByID: [
            11: SubjectSnapshot(id: 11, object: "radical", characters: "一", slug: "ground", level: 1, meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)], readings: []),
            12: SubjectSnapshot(id: 12, object: "vocabulary", characters: "一つ", slug: "one-thing", level: 1, meanings: [MeaningSnapshot(meaning: "One Thing", primary: true, acceptedAnswer: true)], readings: []),
            13: SubjectSnapshot(id: 13, object: "kanji", characters: "二", slug: "two", level: 1, meanings: [MeaningSnapshot(meaning: "Two", primary: true, acceptedAnswer: true)], readings: [])
        ])
        let sut = SubjectDetailViewModel(
            subjectID: 10,
            repository: repository,
            relationsRepository: relationsRepository,
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository()
        )

        await sut.load()

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.componentSubjects.map(\.id), [11])
        XCTAssertEqual(sut.amalgamationSubjects.map(\.id), [12])
        XCTAssertEqual(sut.visuallySimilarSubjects.map(\.id), [13])
        let recordedRequests = await relationsRepository.recordedRequests()
        XCTAssertEqual(recordedRequests.sorted(by: requestOrder), [[11], [12], [13]])
    }

    func test_detailLoad_missingRelations_preservesUnavailableItemsInFamilyOrder() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [
            SubjectSnapshot(
                id: 10,
                object: "kanji",
                characters: "部",
                slug: "part",
                level: 9,
                meanings: [MeaningSnapshot(meaning: "Part", primary: true, acceptedAnswer: true)],
                readings: [],
                componentSubjectIDs: [11, 91],
                amalgamationSubjectIDs: [12, 92],
                visuallySimilarSubjectIDs: [13, 93]
            )
        ]
        let relationsRepository = SelectiveSubjectRelationsRepository(subjectsByID: [
            11: SubjectSnapshot(
                id: 11,
                object: "radical",
                characters: "音",
                slug: "clown",
                level: 9,
                meanings: [MeaningSnapshot(meaning: "Clown", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            12: SubjectSnapshot(
                id: 12,
                object: "vocabulary",
                characters: "部屋",
                slug: "room",
                level: 9,
                meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            13: SubjectSnapshot(
                id: 13,
                object: "kanji",
                characters: "都",
                slug: "metropolis",
                level: 9,
                meanings: [MeaningSnapshot(meaning: "Metropolis", primary: true, acceptedAnswer: true)],
                readings: []
            )
        ])
        let sut = SubjectDetailViewModel(
            subjectID: 10,
            repository: repository,
            relationsRepository: relationsRepository,
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository()
        )

        await sut.load()

        XCTAssertEqual(sut.componentRelatedItems.map(\.id), [11, 91])
        XCTAssertEqual(sut.componentRelatedItems.map(\.isAvailable), [true, false])
        XCTAssertEqual(sut.amalgamationRelatedItems.map(\.id), [12, 92])
        XCTAssertEqual(sut.amalgamationRelatedItems.map(\.isAvailable), [true, false])
        XCTAssertEqual(sut.visuallySimilarRelatedItems.map(\.id), [13, 93])
        XCTAssertEqual(sut.visuallySimilarRelatedItems.map(\.isAvailable), [true, false])
        let recordedRequests = await relationsRepository.recordedRequests()
        XCTAssertEqual(
            recordedRequests.sorted(by: requestOrder),
            [[11, 91], [12, 92], [13, 93]]
        )
    }

    func test_detailLoad_duplicateRelationIDs_publishesOneNavigableCardPerSubject() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [
            SubjectSnapshot(
                id: 10,
                object: "kanji",
                characters: "部",
                slug: "part",
                level: 9,
                meanings: [
                    MeaningSnapshot(
                        meaning: "Part",
                        primary: true,
                        acceptedAnswer: true
                    )
                ],
                readings: [],
                componentSubjectIDs: [11, 11]
            )
        ]
        let relatedSubject = SubjectSnapshot(
            id: 11,
            object: "radical",
            characters: "音",
            slug: "clown",
            level: 9,
            meanings: [
                MeaningSnapshot(
                    meaning: "Clown",
                    primary: true,
                    acceptedAnswer: true
                )
            ],
            readings: []
        )
        let relationsRepository = SelectiveSubjectRelationsRepository(
            subjectsByID: [11: relatedSubject]
        )
        let sut = SubjectDetailViewModel(
            subjectID: 10,
            repository: repository,
            relationsRepository: relationsRepository,
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository()
        )

        await sut.load()

        XCTAssertEqual(sut.componentRelatedItems.map(\.id), [11])
        XCTAssertEqual(sut.componentSubjects.map(\.id), [11])
        let recordedRequests = await relationsRepository.recordedRequests()
        XCTAssertEqual(recordedRequests, [[11]])
    }

    func test_detailRetry_afterFailure_loadsSubjectAndRelations() async {
        let repository = MockSubjectBrowserRepository()
        let relationsRepository = MockSubjectRelationsRepository()
        repository.error = TestError.failed
        let sut = SubjectDetailViewModel(
            subjectID: 3,
            repository: repository,
            relationsRepository: relationsRepository,
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository()
        )

        await sut.load()
        guard case .failed = sut.state else {
            return XCTFail("Expected the initial load to fail")
        }

        repository.error = nil
        repository.subjects = [makeRoomSubject()]
        await sut.retry()

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.subject?.id, 3)
    }

    func test_detailLoad_withOldSuccessfulSync_exposesStaleCache() async {
        let now = Date(timeIntervalSince1970: 2_000_000)
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeRoomSubject()]
        repository.lastSyncDate = now.addingTimeInterval(-172_800)
        let sut = SubjectDetailViewModel(
            subjectID: 3,
            repository: repository,
            catalogRepository: repository,
            relationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository(),
            clock: FixedDashboardClock(date: now)
        )

        await sut.load()

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertTrue(sut.isShowingStaleData)
        XCTAssertEqual(sut.lastSyncDate, now.addingTimeInterval(-172_800))
    }

    func test_retryRelatedContent_afterFailure_recoversRelations() async {
        let repository = MockSubjectBrowserRepository()
        let subject = SubjectSnapshot(
            id: 10,
            object: "kanji",
            characters: "一",
            slug: "one",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "One", primary: true, acceptedAnswer: true)],
            readings: [],
            componentSubjectIDs: [11]
        )
        repository.subjects = [subject]
        let relatedSubject = SubjectSnapshot(
            id: 11,
            object: "radical",
            characters: "一",
            slug: "ground",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let relationsRepository = SelectiveSubjectRelationsRepository(
            subjectsByID: [11: relatedSubject],
            failingSubjectIDs: [11]
        )
        let sut = SubjectDetailViewModel(
            subjectID: subject.id,
            repository: repository,
            relationsRepository: relationsRepository,
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository()
        )

        await sut.load()
        XCTAssertNotNil(sut.relatedContentError)

        await relationsRepository.setFailure(for: 11, enabled: false)
        await sut.retryRelatedContent(.components)

        XCTAssertNil(sut.relatedContentError)
        XCTAssertEqual(sut.componentSubjects.map(\.id), [11])
    }

    func test_retryRelatedContent_failedFamily_preservesSiblingsAndRetriesOnlyFailure() async {
        let repository = MockSubjectBrowserRepository()
        let subject = SubjectSnapshot(
            id: 10,
            object: "kanji",
            characters: "部",
            slug: "part",
            level: 9,
            meanings: [MeaningSnapshot(meaning: "Part", primary: true, acceptedAnswer: true)],
            readings: [],
            componentSubjectIDs: [11],
            amalgamationSubjectIDs: [12],
            visuallySimilarSubjectIDs: [13]
        )
        repository.subjects = [subject]
        let relationsRepository = SelectiveSubjectRelationsRepository(
            subjectsByID: [
                11: SubjectSnapshot(
                    id: 11,
                    object: "radical",
                    characters: "音",
                    slug: "clown",
                    level: 9,
                    meanings: [MeaningSnapshot(meaning: "Clown", primary: true, acceptedAnswer: true)],
                    readings: []
                ),
                12: makeRoomSubject(id: 12),
                13: SubjectSnapshot(
                    id: 13,
                    object: "kanji",
                    characters: "都",
                    slug: "metropolis",
                    level: 9,
                    meanings: [MeaningSnapshot(meaning: "Metropolis", primary: true, acceptedAnswer: true)],
                    readings: []
                )
            ],
            failingSubjectIDs: [12]
        )
        let sut = SubjectDetailViewModel(
            subjectID: subject.id,
            repository: repository,
            relationsRepository: relationsRepository,
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository()
        )

        await sut.load()

        XCTAssertEqual(sut.componentRelatedState.items.map(\.id), [11])
        XCTAssertEqual(sut.visuallySimilarRelatedState.items.map(\.id), [13])
        guard case .failed = sut.amalgamationRelatedState else {
            return XCTFail("Expected only amalgamations to fail")
        }

        await relationsRepository.setFailure(for: 12, enabled: false)
        await sut.retryRelatedContent(.amalgamations)

        XCTAssertEqual(sut.componentRelatedState.items.map(\.id), [11])
        XCTAssertEqual(sut.visuallySimilarRelatedState.items.map(\.id), [13])
        XCTAssertEqual(sut.amalgamationRelatedState.items.map(\.id), [12])
        let recordedRequests = await relationsRepository.recordedRequests()
        XCTAssertEqual(recordedRequests.filter { $0 == [11] }.count, 1)
        XCTAssertEqual(recordedRequests.filter { $0 == [13] }.count, 1)
        XCTAssertEqual(recordedRequests.filter { $0 == [12] }.count, 2)
    }

    func test_detailLoad_heldComponents_doesNotBlockSiblingRelationshipResults() async throws {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeIndependentRelationsSubject()]
        let relationsRepository = ControlledSubjectRelationsRepository(
            subjectsByID: makeIndependentRelationSnapshots()
        )
        let sut = makeRelationshipViewModel(
            repository: repository,
            relationsRepository: relationsRepository
        )

        let loadTask = Task { await sut.load() }
        let componentsRequest = try await relationsRepository.waitForRequest(
            ids: [11],
            occurrence: 1
        )
        let similarRequest = try await relationsRepository.waitForRequest(
            ids: [13],
            occurrence: 1
        )
        let amalgamationsRequest = try await relationsRepository.waitForRequest(
            ids: [12],
            occurrence: 1
        )

        await relationsRepository.complete(similarRequest, with: .success)
        await relationsRepository.complete(amalgamationsRequest, with: .success)
        for _ in 0..<1_000 {
            if sut.visuallySimilarRelatedState.items.map(\.id) == [13],
               sut.amalgamationRelatedState.items.map(\.id) == [12] {
                break
            }
            await Task.yield()
        }

        XCTAssertEqual(sut.componentRelatedState, .loading)
        XCTAssertEqual(sut.visuallySimilarRelatedState.items.map(\.id), [13])
        XCTAssertEqual(sut.amalgamationRelatedState.items.map(\.id), [12])

        await relationsRepository.complete(componentsRequest, with: .success)
        await loadTask.value
        XCTAssertEqual(sut.componentRelatedState.items.map(\.id), [11])
    }

    func test_relatedRequests_reverseCompletionAndDuplicateRetry_publishOnlyNewestOwner() async throws {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeIndependentRelationsSubject()]
        let relationsRepository = ControlledSubjectRelationsRepository(
            subjectsByID: makeIndependentRelationSnapshots()
        )
        let sut = makeRelationshipViewModel(
            repository: repository,
            relationsRepository: relationsRepository
        )

        let initialLoad = Task { await sut.load() }
        for ids in [[11], [13], [12]] {
            let request = try await relationsRepository.waitForRequest(ids: ids, occurrence: 1)
            await relationsRepository.complete(request, with: .success)
        }
        await initialLoad.value

        let olderRetry = Task { await sut.retryRelatedContent(.amalgamations) }
        let olderRequest = try await relationsRepository.waitForRequest(
            ids: [12],
            occurrence: 2
        )
        await sut.retryRelatedContent(.amalgamations)
        var recordedRequests = await relationsRepository.recordedRequests()
        XCTAssertEqual(recordedRequests.filter { $0 == [12] }.count, 2)

        let reload = Task { await sut.retry() }
        let newestComponents = try await relationsRepository.waitForRequest(
            ids: [11],
            occurrence: 2
        )
        let newestSimilar = try await relationsRepository.waitForRequest(
            ids: [13],
            occurrence: 2
        )
        let newestAmalgamations = try await relationsRepository.waitForRequest(
            ids: [12],
            occurrence: 3
        )
        await relationsRepository.complete(newestComponents, with: .success)
        await relationsRepository.complete(newestSimilar, with: .success)
        await relationsRepository.complete(newestAmalgamations, with: .success)
        await reload.value

        await relationsRepository.complete(olderRequest, with: .failure)
        await olderRetry.value

        XCTAssertEqual(sut.amalgamationRelatedState.items.map(\.id), [12])
        XCTAssertNil(sut.relatedContentError)
        recordedRequests = await relationsRepository.recordedRequests()
        XCTAssertEqual(recordedRequests.filter { $0 == [11] }.count, 2)
        XCTAssertEqual(recordedRequests.filter { $0 == [13] }.count, 2)
        XCTAssertEqual(recordedRequests.filter { $0 == [12] }.count, 3)
    }

    func test_detailLoad_relationCancellation_restoresStatesAndDoesNotPublishFailure() async throws {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeIndependentRelationsSubject()]
        let relationsRepository = ControlledSubjectRelationsRepository(
            subjectsByID: makeIndependentRelationSnapshots()
        )
        let sut = makeRelationshipViewModel(
            repository: repository,
            relationsRepository: relationsRepository
        )

        let loadTask = Task { await sut.load() }
        let componentsRequest = try await relationsRepository.waitForRequest(
            ids: [11],
            occurrence: 1
        )
        _ = try await relationsRepository.waitForRequest(
            ids: [13],
            occurrence: 1
        )
        _ = try await relationsRepository.waitForRequest(
            ids: [12],
            occurrence: 1
        )

        await relationsRepository.complete(componentsRequest, with: .cancellation)
        await loadTask.value

        XCTAssertEqual(sut.componentRelatedState, .empty)
        XCTAssertEqual(sut.visuallySimilarRelatedState, .empty)
        XCTAssertEqual(sut.amalgamationRelatedState, .empty)
        XCTAssertNil(sut.relatedContentError)
    }

    func test_detailLoad_keepsOfficialLinkAndAPIContextWithoutLoadingUsagePatternsByDefault() async throws {
        let repository = MockSubjectBrowserRepository()
        let sentence = ContextSentence(en: "Good morning.", ja: "おはよう。")
        let page = "https://www.wanikani.com/vocabulary/%E3%81%8A%E3%81%AF%E3%82%88%E3%81%86"
        repository.subjects = [SubjectSnapshot(
            id: 3, object: "kana_vocabulary", characters: "おはよう", slug: "おはよう", level: 1,
            documentURL: page, meanings: [], readings: [], contextSentences: [sentence],
            partsOfSpeech: ["expression"]
        )]
        let sut = SubjectDetailViewModel(
            subjectID: 3,
            repository: repository,
            relationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: MockStudyMaterialRepository(),
            progressRepository: MockSubjectProgressRepository()
        )
        let observation = sut.$isUsagePatternsLoading.sink { XCTAssertFalse($0) }
        await sut.load()
        await sut.retryUsagePatterns()
        observation.cancel()

        XCTAssertTrue(sut.usagePatterns.isEmpty)
        XCTAssertNil(sut.selectedUsagePattern)
        XCTAssertNil(sut.usagePatternsError)
        XCTAssertEqual(sut.subject?.contextSentences, [sentence])
        XCTAssertEqual(sut.subject?.partsOfSpeech, ["expression"])
        let documentURL = try XCTUnwrap(sut.subject?.documentURL)
        XCTAssertEqual(documentURL, page)
        XCTAssertTrue(SubjectExternalHandoffPolicy.isAllowed(try XCTUnwrap(URL(string: documentURL))))
    }

    func test_detailLoad_exposesStudyMaterialAndVocabularyUsagePatterns() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeRoomSubject()]
        let studyMaterialRepository = MockStudyMaterialRepository()
        studyMaterialRepository.materialsBySubjectID[3] = StudyMaterialSnapshot(
            subjectID: 3,
            meaningNote: "Picture the room.",
            readingNote: "Say へや.",
            meaningSynonyms: ["Chamber"],
            updatedAt: Date(timeIntervalSince1970: 1)
        )
        let usagePatternRepository = MockUsagePatternRepository()
        usagePatternRepository.patternsBySubjectID[3] = [
            UsagePattern(
                name: "〜の部屋",
                combinations: [UsageCombination(japanese: "私の部屋", meaning: "my room")]
            )
        ]
        let sut = SubjectDetailViewModel(
            subjectID: 3,
            repository: repository,
            relationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: studyMaterialRepository,
            usagePatternRepository: usagePatternRepository,
            progressRepository: MockSubjectProgressRepository()
        )

        await sut.load()

        XCTAssertEqual(sut.studyMaterial?.meaningSynonyms, ["Chamber"])
        XCTAssertEqual(sut.usagePatterns.map(\.name), ["〜の部屋"])
        XCTAssertNil(sut.studyMaterialError)
        XCTAssertNil(sut.usagePatternsError)
    }

    func test_saveStudyMaterial_normalizesAndPublishesValues() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeRoomSubject()]
        let studyMaterialRepository = MockStudyMaterialRepository()
        let sut = SubjectDetailViewModel(
            subjectID: 3,
            repository: repository,
            relationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: studyMaterialRepository,
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository()
        )
        await sut.load()

        await sut.saveStudyMaterial(
            meaningNote: "  Picture the room.  ",
            readingNote: "   ",
            meaningSynonyms: ["Chamber", " chamber ", "  Suite  "]
        )

        XCTAssertEqual(studyMaterialRepository.upsertedSubjectIDs, [3])
        XCTAssertEqual(sut.studyMaterial?.meaningNote, "Picture the room.")
        XCTAssertNil(sut.studyMaterial?.readingNote)
        XCTAssertEqual(sut.studyMaterial?.meaningSynonyms, ["Chamber", "Suite"])
    }

    func test_saveStudyMaterial_whenRequestWasNotSent_retriesExactFrozenAttemptOnce() async throws {
        let now = Date(timeIntervalSince1970: 1_800_044_000)
        let store = InMemorySubjectStudyMaterialMutationStore()
        let expectedPayload = SubjectStudyMaterialMutationPayload(
            subjectID: 3,
            meaningNote: "Picture the room.",
            readingNote: nil,
            meaningSynonyms: ["Chamber", "Suite"]
        )
        let accepted = SubjectStudyMaterialMutationResult(
            payload: expectedPayload,
            updatedAt: now.addingTimeInterval(1)
        )
        let writer = ScriptedSubjectStudyMaterialMutationWriter(
            outcomes: [
                .failure(.requestNotSent),
                .success(accepted)
            ]
        )
        let sut = await makeStudyMaterialMutationViewModel(
            writer: writer,
            store: store,
            mutationID: "subject-044-retry",
            now: now
        )

        await sut.saveStudyMaterial(
            meaningNote: "  Picture the room.  ",
            readingNote: "   ",
            meaningSynonyms: ["Chamber", " chamber ", "  Suite  "]
        )

        guard case .offline(let frozen) = sut.studyMaterialMutationState else {
            return XCTFail("A request proven unsent must remain safely retryable.")
        }
        XCTAssertEqual(frozen.id, "subject-044-retry")
        XCTAssertEqual(frozen.createdAt, now)
        XCTAssertEqual(frozen.payload, expectedPayload)
        let storedAttempt = try await store.loadTransaction()?.attempt
        XCTAssertEqual(storedAttempt, frozen)
        XCTAssertTrue(sut.canRetryStudyMaterialMutation)
        XCTAssertTrue(sut.canCancelStudyMaterialMutation)

        await sut.retryStudyMaterialMutation()

        XCTAssertEqual(sut.studyMaterialMutationState, .succeeded(frozen))
        XCTAssertEqual(sut.studyMaterial?.meaningNote, "Picture the room.")
        XCTAssertNil(sut.studyMaterial?.readingNote)
        XCTAssertEqual(sut.studyMaterial?.meaningSynonyms, ["Chamber", "Suite"])
        let retryAttempts = await writer.recordedAttempts()
        let transactionAfterRetry = try await store.loadTransaction()
        XCTAssertEqual(retryAttempts, [frozen, frozen])
        XCTAssertNil(transactionAfterRetry)
    }

    func test_load_whenPendingStudyMaterialMutationExists_restoresAmbiguousAndReconcilesAccepted() async throws {
        let suiteName = "SubjectStudyMaterialMutationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.removePersistentDomain(forName: suiteName)
        let key = "subject-044.pending"
        let now = Date(timeIntervalSince1970: 1_800_044_100)
        let attempt = SubjectStudyMaterialMutationAttempt(
            id: "subject-044-pending",
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: 3,
                meaningNote: "Durable meaning note",
                readingNote: "Durable reading note",
                meaningSynonyms: ["Chamber"]
            ),
            createdAt: now
        )
        let firstStore = UserDefaultsSubjectStudyMaterialMutationStore(
            defaults: defaults,
            key: key
        )
        try await firstStore.saveTransaction(
            SubjectStudyMaterialMutationTransaction(attempt: attempt, phase: .pending)
        )
        let reconstructedStore = UserDefaultsSubjectStudyMaterialMutationStore(
            defaults: defaults,
            key: key
        )
        let accepted = SubjectStudyMaterialMutationResult(
            payload: attempt.payload,
            updatedAt: now.addingTimeInterval(1)
        )
        let writer = ScriptedSubjectStudyMaterialMutationWriter(outcomes: [])
        let reconciler = ScriptedSubjectStudyMaterialMutationReconciler(
            outcomes: [.accepted(accepted)]
        )
        let sut = await makeStudyMaterialMutationViewModel(
            writer: writer,
            store: reconstructedStore,
            reconciler: reconciler,
            mutationID: "must-not-replace-frozen-id",
            now: now
        )

        guard case .ambiguous(let restored) = sut.studyMaterialMutationState else {
            return XCTFail("An interrupted pending request must restore as ambiguous.")
        }
        XCTAssertEqual(restored, attempt)
        let restoredTransaction = try await reconstructedStore.loadTransaction()
        XCTAssertEqual(
            restoredTransaction,
            SubjectStudyMaterialMutationTransaction(attempt: attempt, phase: .ambiguous)
        )

        await sut.saveStudyMaterial(
            meaningNote: "Replacement must be ignored",
            readingNote: nil,
            meaningSynonyms: []
        )
        let attemptsAfterBlockedReplacement = await writer.recordedAttempts()
        XCTAssertTrue(attemptsAfterBlockedReplacement.isEmpty)

        await sut.reconcileStudyMaterialMutation()

        XCTAssertEqual(sut.studyMaterialMutationState, .succeeded(attempt))
        XCTAssertEqual(sut.studyMaterial?.meaningNote, "Durable meaning note")
        XCTAssertEqual(sut.studyMaterial?.readingNote, "Durable reading note")
        XCTAssertEqual(sut.studyMaterial?.meaningSynonyms, ["Chamber"])
        let reconciliationAttempts = await reconciler.recordedAttempts()
        let writerAttemptsAfterReconciliation = await writer.recordedAttempts()
        let transactionAfterReconciliation = try await reconstructedStore.loadTransaction()
        XCTAssertEqual(reconciliationAttempts, [attempt])
        XCTAssertTrue(writerAttemptsAfterReconciliation.isEmpty)
        XCTAssertNil(transactionAfterReconciliation)
    }

    func test_reconcileStudyMaterialMutation_whenNotAccepted_retriesSameFrozenAttempt() async throws {
        let now = Date(timeIntervalSince1970: 1_800_044_200)
        let attempt = SubjectStudyMaterialMutationAttempt(
            id: "subject-044-not-accepted",
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: 3,
                meaningNote: nil,
                readingNote: "Say へや.",
                meaningSynonyms: ["Chamber"]
            ),
            createdAt: now
        )
        let store = InMemorySubjectStudyMaterialMutationStore(
            transaction: SubjectStudyMaterialMutationTransaction(
                attempt: attempt,
                phase: .ambiguous
            )
        )
        let writer = ScriptedSubjectStudyMaterialMutationWriter(
            outcomes: [
                .success(
                    SubjectStudyMaterialMutationResult(
                        payload: attempt.payload,
                        updatedAt: now.addingTimeInterval(1)
                    )
                )
            ]
        )
        let reconciler = ScriptedSubjectStudyMaterialMutationReconciler(
            outcomes: [.notAccepted]
        )
        let sut = await makeStudyMaterialMutationViewModel(
            writer: writer,
            store: store,
            reconciler: reconciler,
            mutationID: "must-not-replace-retry-id",
            now: now
        )

        await sut.reconcileStudyMaterialMutation()

        guard case .retryable(let retryable, _) = sut.studyMaterialMutationState else {
            return XCTFail("Read-only reconciliation must make a rejected attempt retryable.")
        }
        XCTAssertEqual(retryable, attempt)

        await sut.retryStudyMaterialMutation()

        XCTAssertEqual(sut.studyMaterialMutationState, .succeeded(attempt))
        let retryAttempts = await writer.recordedAttempts()
        let reconciliationAttempts = await reconciler.recordedAttempts()
        let transactionAfterRetry = try await store.loadTransaction()
        XCTAssertEqual(retryAttempts, [attempt])
        XCTAssertEqual(reconciliationAttempts, [attempt])
        XCTAssertNil(transactionAfterRetry)
    }

    func test_reconcileStudyMaterialMutation_whenAccountInvalidatesBeforeRetryLedgerWrite_failsClosed() async throws {
        let suiteName = "SubjectStudyMaterialMutationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.removePersistentDomain(forName: suiteName)
        let generation = SubjectStudyMaterialMutationGeneration()
        let attempt = SubjectStudyMaterialMutationAttempt(
            id: "subject-044-invalidated-reconciliation",
            payload: SubjectStudyMaterialMutationPayload(
                subjectID: 3,
                meaningNote: "Frozen old-account note",
                readingNote: nil,
                meaningSynonyms: []
            ),
            createdAt: Date(timeIntervalSince1970: 1_800_044_250)
        )
        let store = UserDefaultsSubjectStudyMaterialMutationStore(
            defaults: defaults,
            key: "subject-044.invalidated-reconciliation",
            generation: generation
        )
        try await store.saveTransaction(
            SubjectStudyMaterialMutationTransaction(
                attempt: attempt,
                phase: .ambiguous
            )
        )
        let writer = ScriptedSubjectStudyMaterialMutationWriter(outcomes: [])
        let reconciler = ScriptedSubjectStudyMaterialMutationReconciler(
            outcomes: [.notAccepted]
        )
        let sut = await makeStudyMaterialMutationViewModel(
            writer: writer,
            store: store,
            reconciler: reconciler,
            mutationID: "must-not-replace-invalidated-id",
            now: attempt.createdAt
        )
        generation.invalidate()

        await sut.reconcileStudyMaterialMutation()

        XCTAssertEqual(sut.studyMaterialMutationState, .corruptLedger)
        let writerAttempts = await writer.recordedAttempts()
        let reconciliationAttempts = await reconciler.recordedAttempts()
        XCTAssertTrue(writerAttempts.isEmpty)
        XCTAssertTrue(reconciliationAttempts.isEmpty, "An invalidated ledger must block reconciliation preflight.")
        XCTAssertFalse(sut.canRetryStudyMaterialMutation)
        XCTAssertFalse(sut.canCancelStudyMaterialMutation)
        XCTAssertNil(sut.studyMaterial)
    }

    func test_saveStudyMaterial_whenResponseIsLost_blocksRetryAndUnsafeCancellation() async throws {
        let now = Date(timeIntervalSince1970: 1_800_044_300)
        let store = InMemorySubjectStudyMaterialMutationStore()
        let writer = ScriptedSubjectStudyMaterialMutationWriter(
            outcomes: [.failure(.responseLost)]
        )
        let sut = await makeStudyMaterialMutationViewModel(
            writer: writer,
            store: store,
            mutationID: "subject-044-response-lost",
            now: now
        )

        await sut.saveStudyMaterial(
            meaningNote: "Frozen",
            readingNote: nil,
            meaningSynonyms: ["Chamber"]
        )

        guard case .ambiguous(let ambiguous) = sut.studyMaterialMutationState else {
            return XCTFail("A lost response must remain ambiguous.")
        }
        XCTAssertFalse(sut.canRetryStudyMaterialMutation)
        XCTAssertFalse(sut.canCancelStudyMaterialMutation)

        await sut.retryStudyMaterialMutation()
        await sut.cancelStudyMaterialMutation()

        XCTAssertEqual(sut.studyMaterialMutationState, .ambiguous(ambiguous))
        let writerAttempts = await writer.recordedAttempts()
        let storedTransaction = try await store.loadTransaction()
        XCTAssertEqual(writerAttempts, [ambiguous])
        XCTAssertEqual(
            storedTransaction,
            SubjectStudyMaterialMutationTransaction(attempt: ambiguous, phase: .ambiguous)
        )
    }

    func test_detailLoad_exposesSubjectProgression() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeRoomSubject()]
        let progressRepository = MockSubjectProgressRepository()
        progressRepository.assignment = AssignmentSnapshot(
            id: 30,
            subjectID: 3,
            subjectType: .vocabulary,
            srsStage: 5,
            availableAt: Date(timeIntervalSince1970: 500),
            unlockedAt: Date(timeIntervalSince1970: 100),
            startedAt: Date(timeIntervalSince1970: 200),
            passedAt: Date(timeIntervalSince1970: 300),
            burnedAt: nil,
            hidden: false
        )
        let sut = SubjectDetailViewModel(
            subjectID: 3,
            repository: repository,
            relationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: progressRepository
        )

        await sut.load()

        XCTAssertEqual(sut.assignment?.id, 30)
        XCTAssertEqual(sut.assignment?.srsStageName, "Guru")
        XCTAssertEqual(progressRepository.requestedSubjectIDs, [3])
        XCTAssertNil(sut.progressError)
    }

    func test_detailLoad_exposesAnswerAccuracyAndStreaks() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeRoomSubject()]
        let statisticsRepository = MockSubjectStatisticsRepository()
        statisticsRepository.statistic = ReviewStatisticData(
            createdAt: Date(timeIntervalSince1970: 1),
            subjectID: 3,
            subjectType: .vocabulary,
            meaningCorrect: 12,
            meaningIncorrect: 3,
            meaningMaxStreak: 8,
            meaningCurrentStreak: 5,
            readingCorrect: 9,
            readingIncorrect: 1,
            readingMaxStreak: 7,
            readingCurrentStreak: 6,
            percentageCorrect: 84,
            hidden: false
        )
        let sut = SubjectDetailViewModel(
            subjectID: 3,
            repository: repository,
            relationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository(),
            statisticsRepository: statisticsRepository
        )

        await sut.load()

        XCTAssertEqual(sut.reviewStatistic?.percentageCorrect, 84)
        XCTAssertEqual(sut.reviewStatistic?.meaningPercentageCorrect, 80)
        XCTAssertEqual(sut.reviewStatistic?.readingPercentageCorrect, 90)
        XCTAssertEqual(sut.reviewStatistic?.meaningCurrentStreak, 5)
        XCTAssertEqual(sut.reviewStatistic?.meaningMaxStreak, 8)
        XCTAssertEqual(sut.reviewStatistic?.readingCurrentStreak, 6)
        XCTAssertEqual(sut.reviewStatistic?.readingMaxStreak, 7)
        XCTAssertEqual(statisticsRepository.requestedSubjectIDs, [3])
        XCTAssertNil(sut.statisticsError)
    }

    func test_detailLoad_exposesSameTypeNeighborsInLessonOrder() async {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [
            makeRoomSubject(id: 4, slug: "later", lessonPosition: 3),
            makeRoomSubject(id: 3, slug: "current", lessonPosition: 2),
            makeRoomSubject(id: 2, slug: "earlier", lessonPosition: 1),
            SubjectSnapshot(
                id: 1,
                object: "kanji",
                characters: "部",
                slug: "other-type",
                level: 1,
                lessonPosition: 1,
                meanings: [MeaningSnapshot(meaning: "Part", primary: true, acceptedAnswer: true)],
                readings: []
            )
        ]
        let sut = SubjectDetailViewModel(
            subjectID: 3,
            repository: repository,
            catalogRepository: repository,
            relationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository()
        )

        await sut.load()

        XCTAssertEqual(sut.previousSubject?.id, 2)
        XCTAssertEqual(sut.nextSubject?.id, 4)
        XCTAssertEqual(repository.requestedLevels, [1])
    }

    private func makeStudyMaterialMutationViewModel(
        writer: any SubjectStudyMaterialMutationWriterProtocol,
        store: any SubjectStudyMaterialMutationStoreProtocol,
        reconciler: (any SubjectStudyMaterialMutationReconcilerProtocol)? = nil,
        mutationID: String,
        now: Date
    ) async -> SubjectDetailViewModel {
        let repository = MockSubjectBrowserRepository()
        repository.subjects = [makeRoomSubject()]
        let viewModel = SubjectDetailViewModel(
            subjectID: 3,
            repository: repository,
            relationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository(),
            clock: FixedDashboardClock(date: now),
            studyMaterialMutationWriter: writer,
            studyMaterialMutationStore: store,
            studyMaterialMutationReconciler: reconciler,
            studyMaterialMutationIDProvider: { mutationID }
        )
        await viewModel.load()
        return viewModel
    }

    private func requestOrder(_ lhs: [Int], _ rhs: [Int]) -> Bool {
        (lhs.first ?? .max) < (rhs.first ?? .max)
    }

    private func makeRelationshipViewModel(
        repository: MockSubjectBrowserRepository,
        relationsRepository: any SubjectRelationsRepositoryProtocol
    ) -> SubjectDetailViewModel {
        SubjectDetailViewModel(
            subjectID: 10,
            repository: repository,
            relationsRepository: relationsRepository,
            studyMaterialRepository: MockStudyMaterialRepository(),
            usagePatternRepository: MockUsagePatternRepository(),
            progressRepository: MockSubjectProgressRepository()
        )
    }

    private func makeIndependentRelationsSubject() -> SubjectSnapshot {
        SubjectSnapshot(
            id: 10,
            object: "kanji",
            characters: "部",
            slug: "part",
            level: 9,
            meanings: [MeaningSnapshot(meaning: "Part", primary: true, acceptedAnswer: true)],
            readings: [],
            componentSubjectIDs: [11],
            amalgamationSubjectIDs: [12],
            visuallySimilarSubjectIDs: [13]
        )
    }

    private func makeIndependentRelationSnapshots() -> [Int: SubjectSnapshot] {
        [
            11: SubjectSnapshot(
                id: 11,
                object: "radical",
                characters: "音",
                slug: "clown",
                level: 9,
                meanings: [MeaningSnapshot(meaning: "Clown", primary: true, acceptedAnswer: true)],
                readings: []
            ),
            12: makeRoomSubject(id: 12),
            13: SubjectSnapshot(
                id: 13,
                object: "kanji",
                characters: "都",
                slug: "metropolis",
                level: 9,
                meanings: [MeaningSnapshot(meaning: "Metropolis", primary: true, acceptedAnswer: true)],
                readings: []
            )
        ]
    }

    private func makeRoomSubject(
        id: Int = 3,
        slug: String = "部屋",
        lessonPosition: Int? = nil
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: "vocabulary",
            characters: "部屋",
            slug: slug,
            level: 1,
            lessonPosition: lessonPosition,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
    }

    private func makeCatalogSubject(
        id: Int,
        object: String,
        level: Int = 7,
        state: SubjectCatalogState?
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: object,
            characters: object == "radical" ? "一" : "上",
            slug: "subject-\(id)",
            level: level,
            meanings: [
                MeaningSnapshot(
                    meaning: "Subject \(id)",
                    primary: true,
                    acceptedAnswer: true
                )
            ],
            readings: [],
            catalogState: state
        )
    }

    private func makeIdentitySubject(
        object: String,
        meaning: String,
        level: Int
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: level,
            object: object,
            characters: object == "radical" ? nil : meaning,
            slug: meaning.lowercased().replacingOccurrences(of: " ", with: "-"),
            level: level,
            meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)],
            readings: []
        )
    }

    private enum TestError: Error {
        case failed
    }
}

private actor ControllableSubjectCatalogRepository: SubjectCatalogRepositoryProtocol {
    private enum ControlError: Error {
        case requestDidNotStart(Int)
        case syncWasNotRead(Int)
        case forcedFailure
    }

    private var pendingFetches: [Int: CheckedContinuation<[SubjectSnapshot], Error>] = [:]
    private var syncDate: Date?
    private var syncReadCount = 0

    init(syncDate: Date?) {
        self.syncDate = syncDate
    }

    func fetchSubjects(level: Int?) async throws -> [SubjectSnapshot] {
        let requestedLevel = level ?? 0
        return try await withCheckedThrowingContinuation { continuation in
            pendingFetches[requestedLevel] = continuation
        }
    }

    func fetchLastSuccessfulSyncDate() async -> Date? {
        syncReadCount += 1
        return syncDate
    }

    func setSyncDate(_ date: Date?) {
        syncDate = date
    }

    func waitUntilFetchStarts(level: Int) async throws {
        for _ in 0..<1_000 {
            if pendingFetches[level] != nil {
                return
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw ControlError.requestDidNotStart(level)
    }

    func waitUntilSyncReadCount(_ expectedCount: Int) async throws {
        for _ in 0..<1_000 {
            if syncReadCount >= expectedCount {
                return
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw ControlError.syncWasNotRead(expectedCount)
    }

    func finishFetch(level: Int, with subjects: [SubjectSnapshot]) {
        pendingFetches.removeValue(forKey: level)?.resume(returning: subjects)
    }

    func failFetch(level: Int) {
        pendingFetches.removeValue(forKey: level)?.resume(throwing: ControlError.forcedFailure)
    }
}

@MainActor
private final class MockSubjectProgressRepository: SubjectProgressRepositoryProtocol, @unchecked Sendable {
    var assignment: AssignmentSnapshot?
    var requestedSubjectIDs: [Int] = []

    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? {
        requestedSubjectIDs.append(subjectID)
        return assignment
    }
}

@MainActor
private final class MockSubjectStatisticsRepository: SubjectStatisticsRepositoryProtocol, @unchecked Sendable {
    var statistic: ReviewStatisticData?
    var requestedSubjectIDs: [Int] = []

    func fetchReviewStatistic(subjectID: Int) async throws -> ReviewStatisticData? {
        requestedSubjectIDs.append(subjectID)
        return statistic
    }
}

@MainActor
private final class MockSubjectBrowserRepository: SubjectCatalogRepositoryProtocol,
    SearchRepositoryProtocol,
    SubjectDetailRepositoryProtocol,
    @unchecked Sendable {
    var subjects: [SubjectSnapshot] = []
    var searchResults: [SubjectSnapshot] = []
    var requestedLevels: [Int?] = []
    var queries: [String] = []
    var error: Error?
    var lastSyncDate: Date?
    var searchTotalCount: Int?

    func fetchSubjects(level: Int?) async throws -> [SubjectSnapshot] {
        requestedLevels.append(level)
        if let error { throw error }
        return subjects
    }

    func fetchLastSuccessfulSyncDate() async -> Date? {
        lastSyncDate
    }

    func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        queries.append(query)
        if let error { throw error }
        return searchResults
    }

    func searchSubjectResults(query: String) async throws -> SubjectSearchResults {
        let subjects = try await searchSubjects(query: query)
        return SubjectSearchResults(
            subjects: subjects,
            totalCount: searchTotalCount ?? subjects.count
        )
    }

    func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot? {
        if let error { throw error }
        return (subjects + searchResults).first { $0.id == id }
    }
}

private actor ControllableSubjectSearchRepository: SearchRepositoryProtocol {
    private enum ControlError: Error {
        case requestDidNotStart(String)
        case forcedFailure
    }

    private var pendingSearches: [String: [CheckedContinuation<[SubjectSnapshot], Error>]] = [:]
    private var requestCounts: [String: Int] = [:]

    func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        requestCounts[query, default: 0] += 1
        return try await withCheckedThrowingContinuation { continuation in
            pendingSearches[query, default: []].append(continuation)
        }
    }

    func waitUntilSearchStarts(_ query: String) async throws {
        for _ in 0..<1_000 {
            if pendingSearches[query]?.isEmpty == false {
                return
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw ControlError.requestDidNotStart(query)
    }

    func finishSearch(_ query: String, with subjects: [SubjectSnapshot]) {
        guard var searches = pendingSearches[query], !searches.isEmpty else { return }
        let search = searches.removeFirst()
        pendingSearches[query] = searches.isEmpty ? nil : searches
        search.resume(returning: subjects)
    }

    func failSearch(_ query: String) {
        guard var searches = pendingSearches[query], !searches.isEmpty else { return }
        let search = searches.removeFirst()
        pendingSearches[query] = searches.isEmpty ? nil : searches
        search.resume(throwing: ControlError.forcedFailure)
    }

    func requestCount(for query: String) -> Int {
        requestCounts[query, default: 0]
    }
}

private actor CancellationObservingSubjectSearchRepository: SearchRepositoryProtocol {
    private enum ControlError: Error {
        case requestDidNotStart(String)
        case requestWasNotCancelled(String)
    }

    private var observedCancelledQueries: [String] = []
    private var pendingSearches: [String: CheckedContinuation<[SubjectSnapshot], Error>] = [:]

    func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pendingSearches[query] = continuation
            }
        } onCancel: {
            Task { await self.cancel(query) }
        }
    }

    func waitUntilSearchStarts(_ query: String) async throws {
        for _ in 0..<1_000 {
            if pendingSearches[query] != nil {
                return
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw ControlError.requestDidNotStart(query)
    }

    func waitUntilSearchIsCancelled(_ query: String) async throws {
        for _ in 0..<1_000 {
            if observedCancelledQueries.contains(query) {
                return
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw ControlError.requestWasNotCancelled(query)
    }

    func cancelledQueries() -> [String] {
        observedCancelledQueries
    }

    func cancelPendingSearchForCleanup(_ query: String) {
        cancel(query)
    }

    private func cancel(_ query: String) {
        guard let continuation = pendingSearches.removeValue(forKey: query) else { return }
        observedCancelledQueries.append(query)
        continuation.resume(throwing: CancellationError())
    }
}

private actor SubjectSearchResumeProbe {
    private var finished = false

    func markFinished() {
        finished = true
    }

    func isFinished() -> Bool {
        finished
    }
}

private actor ControllableSubjectSearchRetryDelay: SubjectSearchRetryDelaying {
    private enum ControlError: Error {
        case delayDidNotStart(Int)
    }

    private var requestedSeconds: [Int] = []
    private var continuation: CheckedContinuation<Void, Error>?

    func wait(seconds: Int) async throws {
        requestedSeconds.append(seconds)
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
        }
    }

    func waitUntilDelayStarts(seconds: Int) async throws {
        for _ in 0..<1_000 {
            if requestedSeconds.contains(seconds) {
                return
            }
            await Task.yield()
        }
        throw ControlError.delayDidNotStart(seconds)
    }

    func finishDelay() {
        continuation?.resume()
        continuation = nil
    }
}

private struct FixedSubjectSearchDateProvider: SubjectSearchDateProviding {
    let now: Date

    func currentDate() -> Date {
        now
    }
}

private enum ScriptedSubjectStudyMaterialMutationOutcome: Sendable {
    case success(SubjectStudyMaterialMutationResult)
    case failure(SubjectStudyMaterialMutationError)
}

private actor ScriptedSubjectStudyMaterialMutationWriter:
    SubjectStudyMaterialMutationWriterProtocol
{
    private var outcomes: [ScriptedSubjectStudyMaterialMutationOutcome]
    private var attempts: [SubjectStudyMaterialMutationAttempt] = []

    init(outcomes: [ScriptedSubjectStudyMaterialMutationOutcome]) {
        self.outcomes = outcomes
    }

    func submitStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) throws -> SubjectStudyMaterialMutationResult {
        attempts.append(attempt)
        guard !outcomes.isEmpty else {
            throw SubjectStudyMaterialMutationError.invalidResponse
        }
        switch outcomes.removeFirst() {
        case .success(let result):
            return result
        case .failure(let error):
            throw error
        }
    }

    func recordedAttempts() -> [SubjectStudyMaterialMutationAttempt] { attempts }
}

private actor ScriptedSubjectStudyMaterialMutationReconciler:
    SubjectStudyMaterialMutationReconcilerProtocol
{
    private var outcomes: [SubjectStudyMaterialMutationReconciliation]
    private var attempts: [SubjectStudyMaterialMutationAttempt] = []

    init(outcomes: [SubjectStudyMaterialMutationReconciliation]) {
        self.outcomes = outcomes
    }

    func reconcileStudyMaterialMutation(
        _ attempt: SubjectStudyMaterialMutationAttempt
    ) throws -> SubjectStudyMaterialMutationReconciliation {
        attempts.append(attempt)
        guard !outcomes.isEmpty else { return .unknown }
        return outcomes.removeFirst()
    }

    func recordedAttempts() -> [SubjectStudyMaterialMutationAttempt] { attempts }
}

private actor GenerationInvalidatingStudyMaterialRepository:
    StudyMaterialRepositoryProtocol
{
    private let generation: SubjectStudyMaterialMutationGeneration
    private var didFetch = false
    private var didUpsert = false

    init(generation: SubjectStudyMaterialMutationGeneration) {
        self.generation = generation
    }

    func syncStudyMaterials(subjectIDs _: [Int]?) async throws {
        generation.invalidate()
    }

    func fetchStudyMaterial(subjectID _: Int) async throws -> StudyMaterialSnapshot? {
        didFetch = true
        return nil
    }

    func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        didUpsert = true
        return StudyMaterialSnapshot(
            subjectID: subjectID,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms,
            updatedAt: Date(timeIntervalSince1970: 1_800_044_901)
        )
    }

    func didFetchStudyMaterial() -> Bool {
        didFetch
    }

    func didUpsertStudyMaterial() -> Bool {
        didUpsert
    }
}

private actor HeldStudyMaterialUpsertRepository: StudyMaterialRepositoryProtocol {
    private enum ControlError: Error {
        case upsertDidNotStart
    }

    private var upsertCount = 0
    private var continuation: CheckedContinuation<Void, Never>?

    func syncStudyMaterials(subjectIDs _: [Int]?) async throws {}

    func fetchStudyMaterial(subjectID _: Int) async throws -> StudyMaterialSnapshot? {
        nil
    }

    func upsertStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        upsertCount += 1
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
        return StudyMaterialSnapshot(
            subjectID: subjectID,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms,
            updatedAt: Date(timeIntervalSince1970: 1_800_044_904)
        )
    }

    func waitUntilUpsertStarts() async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while continuation == nil {
            guard clock.now < deadline else { throw ControlError.upsertDidNotStart }
            try await Task.sleep(for: .milliseconds(1))
        }
    }

    func finishUpsert() {
        continuation?.resume()
        continuation = nil
    }

    func recordedUpsertCount() -> Int {
        upsertCount
    }
}

private actor SelectiveSubjectRelationsRepository: SubjectRelationsRepositoryProtocol {
    private enum RepositoryError: Error {
        case forcedFailure
    }

    private let subjectsByID: [Int: SubjectSnapshot]
    private var failingSubjectIDs: Set<Int>
    private var requests: [[Int]] = []

    init(
        subjectsByID: [Int: SubjectSnapshot],
        failingSubjectIDs: Set<Int> = []
    ) {
        self.subjectsByID = subjectsByID
        self.failingSubjectIDs = failingSubjectIDs
    }

    func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        requests.append(ids)
        if ids.contains(where: failingSubjectIDs.contains) {
            throw RepositoryError.forcedFailure
        }
        return ids.compactMap { subjectsByID[$0] }
    }

    func setFailure(for subjectID: Int, enabled: Bool) {
        if enabled {
            failingSubjectIDs.insert(subjectID)
        } else {
            failingSubjectIDs.remove(subjectID)
        }
    }

    func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        ids.compactMap { subjectsByID[$0] }
    }

    func recordedRequests() -> [[Int]] {
        requests
    }
}

private enum ControlledRelationOutcome: Sendable {
    case success
    case failure
    case cancellation
}

private enum ControlledRelationError: Error, Sendable {
    case forcedFailure
    case requestDidNotStart([Int], occurrence: Int)
}

private actor ControlledSubjectRelationsRepository: SubjectRelationsRepositoryProtocol {
    private struct PendingRequest {
        let ids: [Int]
        let continuation: CheckedContinuation<[SubjectSnapshot], Error>
    }

    private let subjectsByID: [Int: SubjectSnapshot]
    private var nextRequestID = 0
    private var requestLog: [(id: Int, ids: [Int])] = []
    private var pendingRequests: [Int: PendingRequest] = [:]

    init(subjectsByID: [Int: SubjectSnapshot]) {
        self.subjectsByID = subjectsByID
    }

    func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        ids.compactMap { subjectsByID[$0] }
    }

    func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] {
        let requestID = nextRequestID
        nextRequestID += 1
        requestLog.append((requestID, ids))
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pendingRequests[requestID] = PendingRequest(
                    ids: ids,
                    continuation: continuation
                )
            }
        } onCancel: {
            Task { await self.cancel(requestID) }
        }
    }

    func waitForRequest(ids: [Int], occurrence: Int) async throws -> Int {
        for _ in 0..<2_000 {
            let matches = requestLog.filter { $0.ids == ids }
            if matches.count >= occurrence {
                return matches[occurrence - 1].id
            }
            await Task.yield()
        }
        throw ControlledRelationError.requestDidNotStart(ids, occurrence: occurrence)
    }

    func complete(_ requestID: Int, with outcome: ControlledRelationOutcome) {
        guard let request = pendingRequests.removeValue(forKey: requestID) else { return }
        switch outcome {
        case .success:
            request.continuation.resume(
                returning: request.ids.compactMap { subjectsByID[$0] }
            )
        case .failure:
            request.continuation.resume(throwing: ControlledRelationError.forcedFailure)
        case .cancellation:
            request.continuation.resume(throwing: CancellationError())
        }
    }

    private func cancel(_ requestID: Int) {
        pendingRequests.removeValue(forKey: requestID)?.continuation.resume(
            throwing: CancellationError()
        )
    }

    func recordedRequests() -> [[Int]] {
        requestLog.map(\.ids)
    }
}

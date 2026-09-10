import XCTest
@testable import WaniKani
@testable import WaniKaniCore

final class HermeticFixturePlatformTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "HermeticFixturePlatformTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        try super.tearDownWithError()
    }

    func test_scenarioContract_matchesRootCatalogAndDescribesEveryRequiredBehavior() throws {
        XCTAssertEqual(
            Set(HermeticFixtureScenario.allCases.map(\.rawValue)),
            Set(FixtureAccountScenario.allCases.map(\.rawValue)),
            "The root scenario parser and the hermetic platform contract must evolve together."
        )

        for scenario in HermeticFixtureScenario.allCases {
            XCTAssertFalse(
                scenario.requirements.isEmpty,
                "Every fixture scenario needs an explicit behavioral contract: \(scenario.rawValue)"
            )
        }

        XCTAssertTrue(HermeticFixtureScenario.newUser.requirements.contains(.newUserAccount))
        XCTAssertTrue(HermeticFixtureScenario.activeMidLevel.requirements.contains(.activeAccount))
        XCTAssertTrue(HermeticFixtureScenario.highWorkload.requirements.contains(.highWorkload))
        XCTAssertTrue(HermeticFixtureScenario.emptyQueues.requirements.contains(.emptyQueues))
        XCTAssertTrue(HermeticFixtureScenario.lessons.requirements.contains(.lessonQueue))
        XCTAssertTrue(HermeticFixtureScenario.reviews.requirements.contains(.reviewQueue))
        XCTAssertTrue(HermeticFixtureScenario.burnedSubjects.requirements.contains(.burnedSubjects))
        XCTAssertTrue(HermeticFixtureScenario.criticalItems.requirements.contains(.criticalItems))
        XCTAssertTrue(HermeticFixtureScenario.loading.requirements.contains(.loading))
        XCTAssertTrue(HermeticFixtureScenario.offline.requirements.contains(.offline))
        XCTAssertTrue(HermeticFixtureScenario.serverError.requirements.contains(.serverError))
        XCTAssertTrue(HermeticFixtureScenario.rateLimited.requirements.contains(.rateLimited))
        XCTAssertTrue(
            HermeticFixtureScenario.submissionFailsOnce.requirements.contains(.submissionFailsOnce)
        )
        XCTAssertTrue(
            HermeticFixtureScenario.pendingMutation.requirements.contains(.pendingMutation)
        )
        XCTAssertTrue(
            HermeticFixtureScenario.interruptedSession.requirements.contains(.relaunchRestoration)
        )
        XCTAssertTrue(
            HermeticFixtureScenario.communityLoaded.requirements.contains(.community)
        )
    }

    func test_communityAccessScenario_keepsSignedOutSessionIndependentFromPublicReadFailure()
        throws
    {
        let signedOut = HermeticCommunityFixtureAccessScenario.signedOutPublicReads.composition
        XCTAssertEqual(signedOut.sessionAuthentication, .signedOut)
        XCTAssertEqual(signedOut.publicRead, .serveLocalFixtureContent)
        XCTAssertEqual(signedOut.mutationAccess, .deniedSignedOut)
        XCTAssertEqual(signedOut.networkRequestPolicy, .denyAll)
        XCTAssertEqual(
            HermeticFixtureScenario.communitySignedOut.communityAccessScenario,
            .signedOutPublicReads
        )

        let unauthorized = HermeticCommunityFixtureAccessScenario.publicReadUnauthorized
            .composition
        XCTAssertEqual(unauthorized.sessionAuthentication, .localFixtureCredential)
        XCTAssertEqual(unauthorized.publicRead, .httpUnauthorized401)
        XCTAssertEqual(unauthorized.mutationAccess, .localFixtureRecorderOnly)
        XCTAssertEqual(unauthorized.networkRequestPolicy, .denyAll)
        XCTAssertEqual(
            HermeticFixtureScenario.communityPublicReadUnauthorized.communityAccessScenario,
            .publicReadUnauthorized
        )

        XCTAssertNotEqual(signedOut.sessionAuthentication, unauthorized.sessionAuthentication)
        XCTAssertNotEqual(signedOut.publicRead, unauthorized.publicRead)
        XCTAssertTrue(
            HermeticFixtureParityContract.required.readStatesByRoute[.community, default: []]
                .isSuperset(of: [.signedOut, .unauthorized])
        )

        let fixtureArguments = ["-FixtureAccount", "-FixtureAccountAuthenticated"]
        let blockedCommunityDependencies: [ProductionDependencyKind] = [
            .defaultCommunityAuthSessionStore,
            .communityRepository,
            .communityMutationRepository,
            .discourseReadAPIClient,
            .discourseAPIClient,
            .communityActionService
        ]
        for dependency in blockedCommunityDependencies {
            XCTAssertEqual(
                ProductionDependencyConstructionAudit.disposition(
                    for: dependency,
                    arguments: fixtureArguments,
                    environment: [:]
                ),
                .blocked
            )
        }

        let externalRequest = URLRequest(url: try XCTUnwrap(
            URL(string: "https://community.wanikani.com/latest")
        ))
        for composition in [signedOut, unauthorized] {
            XCTAssertThrowsError(try composition.networkRequestPolicy.validate(
                externalRequest,
                arguments: fixtureArguments,
                environment: [:]
            )) { error in
                XCTAssertEqual(error as? NetworkError, .requestBlockedByPolicy)
            }
        }
    }

    func test_wave85Foundation_whenCommunityAccessProfilesAreRootAdopted_removesTheirBlockers()
    {
        let blocked = HermeticFixtureScriptCatalog.wave85Foundation.blockedRequirements

        XCTAssertFalse(blocked.contains(.communitySignedOutPublicReads))
        XCTAssertFalse(blocked.contains(.communityPublicReadUnauthorized))
    }

    func test_wave85Foundation_whenAuthDurabilityProfilesAreRootAdopted_keepsOnlyFullTransitionCompositionBlocked()
    {
        let blocked = HermeticFixtureScriptCatalog.wave85Foundation.blockedRequirements

        XCTAssertFalse(blocked.contains(.durableOnboarding))
        XCTAssertFalse(blocked.contains(.fixedFreshness))
        XCTAssertFalse(blocked.contains(.accountSwitchIsolation))
        XCTAssertTrue(blocked.contains(.completeAccountTransitionComposition))
    }

    func test_wave85Foundation_whenReviewLifecycleScriptsAreRootAdopted_removesBlockers()
    {
        let catalog = HermeticFixtureScriptCatalog.wave85Foundation

        XCTAssertEqual(
            catalog.reviewLifecycleScripts,
            Set(HermeticFixtureReviewLifecycleScript.allCases)
        )
        XCTAssertFalse(
            catalog.blockedRequirements.contains(.reviewAcceptedFinalizationWriteFailure)
        )
        XCTAssertFalse(
            catalog.blockedRequirements.contains(.reviewGenerationTransitionBinding)
        )
    }

    func test_parityContract_containsEveryStructuralKeyAndRequiredState() throws {
        let contract = HermeticFixtureParityContract.required
        XCTAssertEqual(Set(contract.readStatesByRoute.keys), Set(HermeticFixtureRoute.allCases))
        XCTAssertTrue(contract.readStatesByRoute.values.allSatisfy { !$0.isEmpty })
        XCTAssertEqual(
            Set(contract.mutationScriptsByCapability.keys),
            Set(HermeticFixtureMutationCapability.allCases)
        )
        XCTAssertTrue(contract.mutationScriptsByCapability.values.allSatisfy { !$0.isEmpty })
        XCTAssertEqual(
            Set(contract.persistenceStatesBySurface.keys),
            Set(HermeticFixturePersistenceSurface.allCases)
        )
        XCTAssertTrue(contract.persistenceStatesBySurface.values.allSatisfy { !$0.isEmpty })
        XCTAssertEqual(
            contract.authenticationStates,
            Set(HermeticFixtureAuthenticationState.allCases)
        )
        XCTAssertTrue(
            contract.readStatesByRoute[.settings, default: []].contains(.permissionDenied)
        )
        XCTAssertTrue(
            contract.mutationScriptsByCapability[.lessonCompletion, default: []]
                .contains(.preAcceptanceFailsOnce)
        )
        XCTAssertTrue(
            contract.mutationScriptsByCapability[.studyMaterialUpdate, default: []]
                .isSuperset(of: [
                    .preAcceptanceFailsOnce, .acceptedResponseLostOnce, .rateLimitedOnce,
                    .reconciliationAccepted, .reconciliationNotAccepted,
                    .reconciliationUnknown
                ])
        )
        XCTAssertTrue(
            contract.mutationScriptsByCapability[.assignmentResurrection, default: []]
                .contains(.rateLimitedOnce)
        )
        XCTAssertEqual(
            contract.mutationScriptsByCapability[.communityEditPost, default: []],
            [
                .accepted, .preAcceptanceFailsOnce, .acceptedResponseLostOnce,
                .rateLimitedOnce, .permissionDenied, .reconciliationAccepted,
                .reconciliationNotAccepted, .reconciliationUnknown
            ]
        )
        XCTAssertEqual(
            contract.mutationScriptsByCapability[.communityEditTopic, default: []],
            contract.mutationScriptsByCapability[.communityEditPost, default: []]
        )
        XCTAssertTrue(
            contract.mutationScriptsByCapability[.communityCreateTopic, default: []]
                .isSuperset(of: [.preAcceptanceFailsOnce, .rateLimitedOnce])
        )
        for capability in [
            HermeticFixtureMutationCapability.communityReply,
            .communityLike,
            .communityBookmark
        ] {
            XCTAssertTrue(
                contract.mutationScriptsByCapability[capability, default: []]
                    .isSuperset(of: [.preAcceptanceFailsOnce, .permissionDenied]),
                "\(capability.rawValue) must model retry-safe and authorization failures."
            )
        }
        XCTAssertEqual(
            contract.persistenceStatesBySurface[.extraStudySession, default: []],
            [.clean, .pending, .interruptedRelaunch, .writeFailsOnce, .corrupted]
        )
        XCTAssertTrue(
            contract.persistenceStatesBySurface[.mutationLedger, default: []]
                .contains(.corrupted)
        )
    }

    func test_parityContract_everyResponseLostScriptRequiresEveryReconciliationOutcome() {
        let contract = HermeticFixtureParityContract.required
        let requiredReconciliation: Set<HermeticFixtureMutationScript> = [
            .reconciliationAccepted,
            .reconciliationNotAccepted,
            .reconciliationUnknown
        ]

        for (capability, scripts) in contract.mutationScriptsByCapability
            where scripts.contains(.acceptedResponseLostOnce) {
            XCTAssertTrue(
                scripts.isSuperset(of: requiredReconciliation),
                "\(capability.rawValue) can lose an accepted response but lacks a reconciliation outcome"
            )
        }
    }

    func test_parityContract_everyInterruptedRouteHasMatchingRelaunchPersistence() {
        let contract = HermeticFixtureParityContract.required
        let matchingPersistence: [HermeticFixtureRoute: HermeticFixturePersistenceSurface] = [
            .lessons: .lessonSession,
            .reviews: .reviewSession,
            .extraStudy: .extraStudySession
        ]
        let interruptedRoutes = Set(contract.readStatesByRoute.compactMap { route, states in
            states.contains(.interrupted) ? route : nil
        })

        XCTAssertEqual(interruptedRoutes, Set(matchingPersistence.keys))
        for (route, surface) in matchingPersistence {
            XCTAssertTrue(
                contract.persistenceStatesBySurface[surface, default: []]
                    .contains(.interruptedRelaunch),
                "\(route.rawValue) interruption lacks durable relaunch coverage"
            )
        }
    }

    func test_parityContract_routeRecoveryStatesMatchExecutableExtraStudyAndSettingsFixtures() {
        let contract = HermeticFixtureParityContract.required

        XCTAssertTrue(
            contract.readStatesByRoute[.extraStudy, default: []]
                .isSuperset(of: [.rateLimited, .staleCache]),
            "Extra Study fixtures retain a saved session through typed 429 and stale recovery."
        )
        XCTAssertTrue(
            contract.readStatesByRoute[.settings, default: []]
                .isSuperset(of: [.rateLimited, .staleCache]),
            "Settings fixtures expose typed 429 recovery and verified stale sync state."
        )
    }

    func test_wave85Foundation_exposesImplementedFamiliesAndAuthoritativeBlockedQueue() throws {
        let catalog = HermeticFixtureScriptCatalog.wave85Foundation
        try catalog.validateUniqueIdentities()

        XCTAssertEqual(
            Set(catalog.readScriptsBySurface.keys),
            Set(HermeticFixtureReadSurface.allCases)
        )
        XCTAssertTrue(catalog.readScriptsBySurface.values.allSatisfy { !$0.isEmpty })
        XCTAssertEqual(
            Set(catalog.validationScriptsBySurface.keys),
            Set(HermeticFixtureValidationSurface.allCases)
        )
        XCTAssertTrue(catalog.validationScriptsBySurface.values.allSatisfy { !$0.isEmpty })
        XCTAssertEqual(
            catalog.notificationLifecycleScripts,
            Set(HermeticFixtureNotificationLifecycleScript.allCases)
        )
        XCTAssertEqual(
            catalog.reviewRecoveryScripts,
            Set(HermeticFixtureReviewRecoveryScript.allCases)
        )
        XCTAssertEqual(
            catalog.reviewLifecycleScripts,
            Set(HermeticFixtureReviewLifecycleScript.allCases)
        )
        XCTAssertEqual(
            catalog.lessonInitialSessionScripts,
            Set(HermeticFixtureLessonInitialSessionScript.allCases)
        )
        XCTAssertEqual(
            catalog.lessonQueueReadScripts,
            Set(HermeticFixtureLessonQueueReadScript.allCases)
        )
        XCTAssertEqual(catalog.persistence.scope, .runAndAccount)
        XCTAssertTrue(catalog.persistence.preservesConsumedFailOnceAcrossRelaunch)
        XCTAssertTrue(catalog.persistence.resetRequiresExplicitRunScopedAction)
        XCTAssertEqual(catalog.blockedRequirements.count, 21)
        XCTAssertEqual(catalog.blockedRequirements, [
            .foundationCatalogRootAdoption,
            .dashboardExtraStudyUnavailable,
            .dashboardPriorityReviewProfiles,
            .progressHeatMapProfile,
            .progressStudyStreakProfile,
            .lessonConsumedPairRestoration,
            .lessonPrimaryReadingVariants,
            .lessonHighWorkloadPickerConfirmation,
            .subjectDetailSubresourceEmpty,
            .subjectRelationshipsOfficialDense,
            .completeAccountTransitionComposition,
            .extraStudyStrictNoMatchingVoice,
            .extraStudyFinalIntegratedIsolation,
            .communitySessionInvalidationProfiles,
            .communityPurposeSpecificEmptyStates,
            .communityLoadedMalformed,
            .communityLoadedPermission,
            .communityLoadedTimeout,
            .communitySnapshotPaginationComposition,
            .communityAccountTransitionCleanup,
            .communityAuthorizationCoordinator
        ])

        let progressScripts = catalog.readScriptsBySurface[.progress, default: []]
        XCTAssertTrue(progressScripts.contains { script in
            script.phase == .initial &&
                script.gate == .heldUntilReleased &&
                script.outcome == .succeeds &&
                script.dataPolicy == .noPriorData
        })
        XCTAssertTrue(progressScripts.contains { script in
            script.phase == .refresh &&
                script.gate == .heldUntilReleased &&
                script.outcome == .succeeds &&
                script.dataPolicy == .retainLoadedData
        })
        for failure in [
            HermeticFixtureTransientFailure.offline,
            .serverUnavailable(statusCode: 503),
            .rateLimited(retryAfterSeconds: 3)
        ] {
            XCTAssertTrue(progressScripts.contains { script in
                script.phase == .initial &&
                    script.outcome == .failsOnce(failure) &&
                    script.dataPolicy == .noPriorData
            })
            XCTAssertTrue(progressScripts.contains { script in
                script.phase == .refresh &&
                    script.outcome == .failsOnce(failure) &&
                    script.dataPolicy == .retainLoadedData
            })
            XCTAssertTrue(progressScripts.contains { script in
                script.phase == .initial &&
                    script.gate == .heldUntilReleased &&
                    script.outcome == .failsOnce(failure) &&
                    script.dataPolicy == .noPriorData
            })
            XCTAssertTrue(progressScripts.contains { script in
                script.phase == .refresh &&
                    script.gate == .heldUntilReleased &&
                    script.outcome == .failsOnce(failure) &&
                    script.dataPolicy == .retainLoadedData
            })
        }

        for surface in [
            HermeticFixtureReadSurface.subjectDetailAdjacent,
            .subjectDetailStudyMaterial,
            .subjectDetailPatterns,
            .subjectDetailProgress,
            .subjectDetailStatistics
        ] {
            let scripts = catalog.readScriptsBySurface[surface, default: []]
            XCTAssertTrue(scripts.contains { $0.gate == .heldUntilReleased })
            XCTAssertTrue(scripts.contains { script in
                script.outcome == .failsOnce(.serverUnavailable(statusCode: 503))
            })
        }
        for surface in HermeticFixtureReadSurface.allCases {
            XCTAssertTrue(
                catalog.readScriptsBySurface[surface, default: []].contains { script in
                    script.gate == .heldUntilReleased &&
                        script.outcome == .failsOnce(.serverUnavailable(statusCode: 503))
                },
                "\(surface.rawValue) must support held-then-503 staging."
            )
        }

        for surface in HermeticFixtureValidationSurface.allCases {
            let scripts = catalog.validationScriptsBySurface[surface, default: []]
            XCTAssertTrue(scripts.contains { $0.gate == .heldUntilReleased })
            XCTAssertTrue(scripts.contains { script in
                script.outcome == .failsOnce(.offline, then: .accepted)
            })
            XCTAssertTrue(scripts.contains { script in
                script.outcome == .failsOnce(
                    .serverUnavailable(statusCode: 503),
                    then: .accepted
                )
            })
            XCTAssertTrue(scripts.contains { script in
                script.outcome == .failsOnce(
                    .rateLimited(retryAfterSeconds: 3),
                    then: .accepted
                )
            })
            XCTAssertTrue(scripts.contains { script in
                script.gate == .heldUntilReleased &&
                    script.outcome == .failsOnce(
                        .serverUnavailable(statusCode: 503),
                        then: .accepted
                    )
            })
        }
        XCTAssertTrue(
            catalog.validationScriptsBySurface[.lessonCompletionStatus, default: []]
                .contains { $0.outcome == .resolves(.unknown) }
        )
        let lessonStatusScripts = catalog.validationScriptsBySurface[
            .lessonCompletionStatus,
            default: []
        ]
        for resolution in [
            HermeticFixtureValidationResult.accepted,
            .rejected,
            .unknown
        ] {
            XCTAssertTrue(lessonStatusScripts.contains { script in
                script.gate == .heldUntilReleased &&
                    script.outcome == .failsOnce(
                        .serverUnavailable(statusCode: 503),
                        then: resolution
                    )
            })
        }

        for operation in HermeticFixtureSessionStoreOperation.allCases {
            XCTAssertTrue(catalog.sessionStoreScripts.contains(
                HermeticFixtureSessionStoreScript(operation: operation, outcome: .succeeds)
            ))
            XCTAssertTrue(catalog.sessionStoreScripts.contains(
                HermeticFixtureSessionStoreScript(operation: operation, outcome: .failsOnce)
            ))
        }

        let genericCapabilities: Set<HermeticFixtureGenericMutationCapability> = [
            .communityReply,
            .communityLike,
            .communityBookmark
        ]
        XCTAssertEqual(
            Set(catalog.genericMutationScripts.map(\.capability)),
            genericCapabilities
        )
        for capability in genericCapabilities {
            let behaviors = Set(catalog.genericMutationScripts.compactMap { script in
                script.capability == capability ? script.behavior : nil
            })
            XCTAssertEqual(behaviors, Set(HermeticFixtureGenericMutationBehavior.allCases))
            XCTAssertTrue(behaviors.isSuperset(of: [
                .holdFirstRequest,
                .server503Once,
                .responseLostNotAcceptedOnce
            ]))
        }
    }

    func test_scriptStorageCapability_requiresFixtureModeRunIDAndFixtureSuite() async throws {
        XCTAssertThrowsError(try HermeticFixtureScriptStorageCapability.testingFixtureProcess(
            arguments: [],
            environment: [:],
            boundaryIsActive: true,
            accountID: "active"
        )) { error in
            XCTAssertEqual(error as? HermeticFixtureScriptContractError, .fixtureModeRequired)
        }
        XCTAssertThrowsError(try HermeticFixtureScriptStorageCapability.testingFixtureProcess(
            arguments: ["-FixtureAccount"],
            environment: [:],
            boundaryIsActive: true,
            accountID: "active"
        )) { error in
            XCTAssertEqual(error as? HermeticFixtureScriptContractError, .missingFixtureRunID)
        }
        XCTAssertThrowsError(try HermeticFixtureScriptStorageCapability.testingFixtureProcess(
            arguments: ["-FixtureAccount"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": "invalid run id"],
            boundaryIsActive: true,
            accountID: "active"
        )) { error in
            XCTAssertEqual(error as? FixtureAccountScopeError, .invalidIdentifier)
        }

        let capability = try HermeticFixtureScriptStorageCapability.testingFixtureProcess(
            arguments: ["-FixtureAccount"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": "wave85-capability"],
            boundaryIsActive: true,
            accountID: "active"
        )
        XCTAssertTrue(capability.suiteName.hasPrefix("WaniKani.Fixtures."))
        XCTAssertEqual(capability.scope.runID, "wave85-capability")
        XCTAssertEqual(capability.scope.accountID, "active")
        defer {
            UserDefaults(suiteName: capability.suiteName)?
                .removePersistentDomain(forName: capability.suiteName)
        }

        let store = UserDefaultsHermeticFixtureScriptStateStore(capability: capability)
        let key = HermeticFixtureScriptStateKey.notification(.notRequested)
        let attempt = try await store.recordAttempt(for: key)
        XCTAssertEqual(attempt, 1)
    }

    func test_scriptStorageCapability_forgedFixtureArgumentsCannotReplaceBoundaryAuthority() {
        XCTAssertThrowsError(try HermeticFixtureScriptStorageCapability.testingFixtureProcess(
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
            environment: [
                "WANIKANI_UI_TESTING": "1",
                "WANIKANI_UI_TEST_RUN_ID": "forged-fixture"
            ],
            boundaryIsActive: false,
            accountID: "active"
        )) { error in
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .fixtureBoundaryInactive
            )
        }
    }

    func test_scriptStorageCapability_publicIssuerRequiresActualActivatedBoundary() throws {
        try XCTSkipIf(
            ProductionDependencyConstructionAudit.isFixtureBoundaryActive,
            "A dedicated strict fixture-audit process has already activated the one-way boundary."
        )
        XCTAssertThrowsError(try HermeticFixtureScriptStorageCapability.fixtureProcess(
            accountID: "active"
        )) { error in
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .fixtureBoundaryInactive
            )
        }
    }

    func test_scriptContract_rejectsInvalidFailureAndRetentionCombinations() throws {
        XCTAssertThrowsError(try HermeticFixtureReadScript(
            phase: .initial,
            gate: .immediate,
            outcome: .succeeds,
            dataPolicy: .retainLoadedData
        )) { error in
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .initialReadCannotRetainLoadedData
            )
        }
        XCTAssertThrowsError(try HermeticFixtureReadScript(
            phase: .initial,
            gate: .immediate,
            outcome: .failsOnce(.serverUnavailable(statusCode: 499)),
            dataPolicy: .noPriorData
        )) { error in
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .invalidTransientFailure
            )
        }
        XCTAssertThrowsError(try HermeticFixtureValidationScript(
            gate: .immediate,
            outcome: .failsOnce(.rateLimited(retryAfterSeconds: 0), then: .accepted)
        )) { error in
            XCTAssertEqual(
                error as? HermeticFixtureScriptContractError,
                .invalidTransientFailure
            )
        }
    }

    func test_scriptStateStore_consumptionSurvivesRelaunchAndNeverCrossesRunOrAccount() async throws {
        let firstScope = try FixtureAccountScope(runID: "wave85-a", accountID: "active")
        let otherRunScope = try FixtureAccountScope(runID: "wave85-b", accountID: "active")
        let otherAccountScope = try FixtureAccountScope(runID: "wave85-a", accountID: "new")
        let script = HermeticFixtureGenericMutationScript(
            capability: .communityReply,
            behavior: .responseLostNotAcceptedOnce
        )
        let key = HermeticFixtureScriptStateKey.genericMutation(script)
        let first = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: firstScope
        )

        let firstAttempt = try await first.recordAttempt(for: key)
        XCTAssertEqual(firstAttempt, 1)

        let relaunched = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: firstScope
        )
        let restoredAttemptCount = try await relaunched.attemptCount(for: key)
        let secondAttempt = try await relaunched.recordAttempt(for: key)
        XCTAssertEqual(restoredAttemptCount, 1)
        XCTAssertEqual(secondAttempt, 2)

        let otherRun = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: otherRunScope
        )
        let otherAccount = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: otherAccountScope
        )
        let otherRunAttemptCount = try await otherRun.attemptCount(for: key)
        let otherAccountAttemptCount = try await otherAccount.attemptCount(for: key)
        XCTAssertEqual(otherRunAttemptCount, 0)
        XCTAssertEqual(otherAccountAttemptCount, 0)
    }

    func test_scriptStateStore_explicitResetClearsOnlySelectedRunPartition() async throws {
        let firstScope = try FixtureAccountScope(runID: "wave85-reset-a", accountID: "active")
        let secondScope = try FixtureAccountScope(runID: "wave85-reset-b", accountID: "active")
        let readScript = try HermeticFixtureReadScript(
            phase: .refresh,
            gate: .immediate,
            outcome: .failsOnce(.serverUnavailable(statusCode: 503)),
            dataPolicy: .retainLoadedData
        )
        let key = HermeticFixtureScriptStateKey.read(surface: .progress, script: readScript)
        let first = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: firstScope
        )
        let second = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: secondScope
        )
        try await first.recordAttempt(for: key)
        try await second.recordAttempt(for: key)

        await first.resetRunScopedState()

        let resetAttemptCount = try await first.attemptCount(for: key)
        let preservedAttemptCount = try await second.attemptCount(for: key)
        XCTAssertEqual(resetAttemptCount, 0)
        XCTAssertEqual(preservedAttemptCount, 1)
    }

    func test_scriptStateStore_corruptStateFailsClosedAcrossReconstruction() async throws {
        let scope = try FixtureAccountScope(runID: "wave85-corrupt", accountID: "active")
        let first = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: scope
        )
        let keys = first.storageKeys
        defaults.set(Data([0xFF, 0x00]), forKey: keys.active)
        let key = HermeticFixtureScriptStateKey.notification(.authorizedThenRevoked)

        do {
            _ = try await first.attemptCount(for: key)
            XCTFail("Malformed fixture script state must fail closed.")
        } catch let error as HermeticFixtureScriptContractError {
            XCTAssertEqual(error, .corruptRunState)
        }
        XCTAssertNil(defaults.object(forKey: keys.active))
        XCTAssertNotNil(defaults.object(forKey: keys.corruptionMarker))

        let relaunched = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: scope
        )
        do {
            _ = try await relaunched.recordAttempt(for: key)
            XCTFail("A corruption marker must block silent fail-once replay after relaunch.")
        } catch let error as HermeticFixtureScriptContractError {
            XCTAssertEqual(error, .corruptRunState)
        }
    }

    func test_scriptStateStore_intMaxAttemptCountFailsClosedBeforeIncrement() async throws {
        let scope = try FixtureAccountScope(runID: "wave85-overflow", accountID: "active")
        let store = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: scope
        )
        let key = HermeticFixtureScriptStateKey.notification(.requestFailsOnceThenAuthorized)
        try await store.recordAttempt(for: key)
        let keys = store.storageKeys
        let encoded = try XCTUnwrap(defaults.data(forKey: keys.active))
        let json = try XCTUnwrap(String(data: encoded, encoding: .utf8))
        let overflowJSON = json.replacingOccurrences(
            of: "\"attemptCount\":1",
            with: "\"attemptCount\":\(Int.max)"
        )
        XCTAssertNotEqual(overflowJSON, json)
        defaults.set(Data(overflowJSON.utf8), forKey: keys.active)

        let relaunched = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: scope
        )
        do {
            _ = try await relaunched.recordAttempt(for: key)
            XCTFail("A non-incrementable attempt count must fail before arithmetic overflow.")
        } catch let error as HermeticFixtureScriptContractError {
            XCTAssertEqual(error, .corruptRunState)
        }
        XCTAssertNil(defaults.object(forKey: keys.active))
        XCTAssertNotNil(defaults.object(forKey: keys.corruptionMarker))
    }

    func test_scriptStateStore_decodedUnsupportedGenericCapabilityFailsClosed() async throws {
        let scope = try FixtureAccountScope(runID: "wave85-capability-decode", accountID: "active")
        let store = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: scope
        )
        let script = HermeticFixtureGenericMutationScript(
            capability: .communityReply,
            behavior: .holdFirstRequest
        )
        let key = HermeticFixtureScriptStateKey.genericMutation(script)
        try await store.recordAttempt(for: key)
        let keys = store.storageKeys
        let encoded = try XCTUnwrap(defaults.data(forKey: keys.active))
        let json = try XCTUnwrap(String(data: encoded, encoding: .utf8))
        let unsupportedJSON = json.replacingOccurrences(
            of: "communityReply",
            with: "assignmentResurrection"
        )
        XCTAssertNotEqual(unsupportedJSON, json)
        defaults.set(Data(unsupportedJSON.utf8), forKey: keys.active)

        let relaunched = UserDefaultsHermeticFixtureScriptStateStore(
            testingDefaults: defaults,
            scope: scope
        )
        do {
            _ = try await relaunched.attemptCount(for: key)
            XCTFail("A decoded non-generic capability must never enter generic mutation state.")
        } catch let error as HermeticFixtureScriptContractError {
            XCTAssertEqual(error, .corruptRunState)
        }
        XCTAssertNil(defaults.object(forKey: keys.active))
        XCTAssertNotNil(defaults.object(forKey: keys.corruptionMarker))
    }

    func test_denyAllTransport_recordsExactRequestAndAlwaysRejects() async throws {
        let audit = HermeticFixtureTransportAudit()
        let client = HermeticFixtureNetworkClient(audit: audit)
        let endpoint = Endpoint(path: "/subjects", method: .post)

        do {
            let _: ResourceEnvelope<User> = try await client.request(endpoint)
            XCTFail("Hermetic fixture transport must reject every outbound request.")
        } catch let error as NetworkError {
            XCTAssertEqual(error, .requestBlockedByPolicy)
        }

        let blockedRequests = await audit.blockedRequests()
        XCTAssertEqual(
            blockedRequests,
            [HermeticFixtureBlockedRequest(method: "POST", path: "/subjects")]
        )
    }

    func test_networkOnlyBoundary_overridesExplicitAllowAllWithoutMutatingProcessState() throws {
        let request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.invalid")))
        let environment = ["WANIKANI_NETWORK_DENY_ALL": "1"]

        XCTAssertThrowsError(
            try NetworkRequestPolicy.currentProcess.validate(
                request,
                arguments: [],
                environment: environment
            )
        ) { error in
            XCTAssertEqual(error as? NetworkError, .requestBlockedByPolicy)
        }
        XCTAssertThrowsError(
            try NetworkRequestPolicy.allowAll.validate(
                request,
                arguments: [],
                environment: environment
            )
        ) { error in
            XCTAssertEqual(error as? NetworkError, .requestBlockedByPolicy)
        }
    }

    @MainActor
    func test_strictFixtureAuditProcess_activatesOneWayConstructionBoundary() throws {
        try XCTSkipUnless(
            ProductionDependencyConstructionAudit.dedicatedStrictAuditBuildEnabled,
            "Run only in the dedicated nonparallel strict fixture-audit process."
        )
        let runID = "strict-boundary-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        _ = RootAppRuntime.make(
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )

        XCTAssertTrue(ProductionDependencyConstructionAudit.isFixtureBoundaryActive)
    }

    func test_fixtureBoundaryPredicate_coversEveryRegisteredProductionDependencyKind() throws {
        let fixtureArguments = ["-FixtureAccount", "-FixtureAccountAuthenticated"]
        let fixtureEnvironment = ["WANIKANI_UI_TEST_RUN_ID": "closed-world-audit"]
        let request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.invalid")))

        XCTAssertTrue(
            HermeticFixtureProcessBoundary.isFixtureMode(
                arguments: fixtureArguments,
                environment: fixtureEnvironment
            )
        )
        XCTAssertThrowsError(
            try NetworkRequestPolicy.allowAll.validate(
                request,
                arguments: fixtureArguments,
                environment: fixtureEnvironment
            )
        ) { error in
            XCTAssertEqual(error as? NetworkError, .requestBlockedByPolicy)
        }

        for dependency in ProductionDependencyKind.allCases {
            XCTAssertEqual(
                ProductionDependencyConstructionAudit.disposition(
                    for: dependency,
                    arguments: fixtureArguments,
                    environment: fixtureEnvironment
                ),
                .blocked,
                "\(dependency.rawValue) must be classified as blocked in fixture mode."
            )
        }

        XCTAssertTrue(
            HermeticFixtureProcessBoundary.isFixtureMode(
                arguments: [],
                environment: ["WANIKANI_UI_TESTING": "1"]
            )
        )
        XCTAssertFalse(
            HermeticFixtureProcessBoundary.isFixtureMode(
                arguments: ["-darkModeEnabled", "YES"],
                environment: [:]
            )
        )
    }

    func test_accountScopedLedger_sameDefaultsNeverLeaksAcrossRunsOrAccounts() async throws {
        let firstScope = try FixtureAccountScope(runID: "run-a", accountID: "active")
        let secondRunScope = try FixtureAccountScope(runID: "run-b", accountID: "active")
        let secondAccountScope = try FixtureAccountScope(runID: "run-a", accountID: "new-user")
        let receipt = makeReceipt(id: "scope-one")
        let first = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: firstScope)

        try await first.register(receipt)

        let firstReceipts = try await first.receipts()
        let secondRunReceipts = try await UserDefaultsFixtureMutationLedger(
            defaults: defaults,
            scope: secondRunScope
        ).receipts()
        let secondAccountReceipts = try await UserDefaultsFixtureMutationLedger(
            defaults: defaults,
            scope: secondAccountScope
        ).receipts()
        XCTAssertEqual(firstReceipts, [receipt])
        XCTAssertTrue(secondRunReceipts.isEmpty)
        XCTAssertTrue(secondAccountReceipts.isEmpty)
    }

    func test_accountScope_dotContainingComponentsNeverCollide() async throws {
        let firstScope = try FixtureAccountScope(runID: "a.b", accountID: "c")
        let secondScope = try FixtureAccountScope(runID: "a", accountID: "b.c")
        XCTAssertNotEqual(firstScope.storagePartition, secondScope.storagePartition)

        let first = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: firstScope)
        let second = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: secondScope)
        try await first.register(makeReceipt(id: "first-partition"))

        let firstIDs = try await first.receipts().map(\.id)
        let secondIDs = try await second.receipts().map(\.id)
        XCTAssertEqual(firstIDs, ["first-partition"])
        XCTAssertTrue(secondIDs.isEmpty)
    }

    func test_mutationLedger_twoInstancesRegisterConcurrentlyWithoutLostUpdate() async throws {
        let scope = try FixtureAccountScope(runID: "shared-storage", accountID: "active")
        let first = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        let second = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        let firstReceipt = makeReceipt(id: "concurrent-first")
        let secondReceipt = makeReceipt(id: "concurrent-second")

        async let firstRegistration: FixtureMutationReceipt = first.register(firstReceipt)
        async let secondRegistration: FixtureMutationReceipt = second.register(secondReceipt)
        _ = try await (firstRegistration, secondRegistration)

        let firstIDs = try await first.receipts().map(\.id)
        let secondIDs = try await second.receipts().map(\.id)
        XCTAssertEqual(firstIDs, ["concurrent-first", "concurrent-second"])
        XCTAssertEqual(secondIDs, firstIDs)
    }

    func test_mutationLedger_exactDuplicateReturnsDurableStateAfterRelaunch() async throws {
        let scope = try FixtureAccountScope(runID: "duplicate", accountID: "active")
        let accepted = makeReceipt(id: "accepted-duplicate")
        let retried = makeReceipt(id: "retried-duplicate")
        let first = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        try await first.register(accepted)
        try await first.recordOutcome(.accepted(reference: "server-1"), for: accepted.id)
        try await first.register(retried)
        try await first.recordOutcome(.retryable(reason: "not accepted"), for: retried.id)
        _ = try await first.redispatch(id: retried.id, now: Date())
        try await first.recordOutcome(.retryable(reason: "still not accepted"), for: retried.id)

        let relaunched = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        let restoredAccepted = try await relaunched.register(accepted)
        let restoredRetried = try await relaunched.register(retried)

        XCTAssertEqual(restoredAccepted.state, .accepted(reference: "server-1"))
        XCTAssertEqual(restoredAccepted.dispatchCount, 1)
        XCTAssertEqual(restoredRetried.state, .retryable(reason: "still not accepted"))
        XCTAssertEqual(restoredRetried.dispatchCount, 2)
        let durableReceiptCount = try await relaunched.receipts().count
        XCTAssertEqual(durableReceiptCount, 2)
    }

    func test_mutationLedger_rateLimitPersistsDeadlineAndOnlyRedispatchesExactReceiptAfterIt() async throws {
        let scope = try FixtureAccountScope(runID: "rate-limit", accountID: "active")
        let now = Date(timeIntervalSince1970: 10_000)
        let deadline = now.addingTimeInterval(30)
        let receipt = makeReceipt(id: "rate-limited", createdAt: now)
        let first = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        try await first.register(receipt)
        try await first.recordOutcome(.rateLimited(retryAt: deadline), for: receipt.id)

        let relaunched = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        let beforeDeadline = try await relaunched.recoveryDirective(
            for: receipt.id,
            now: now.addingTimeInterval(29)
        )
        XCTAssertEqual(beforeDeadline, .wait(until: deadline))
        do {
            _ = try await relaunched.redispatch(id: receipt.id, now: now.addingTimeInterval(29))
            XCTFail("A rate-limited mutation must not retry before its durable deadline.")
        } catch let error as FixtureMutationLedgerError {
            XCTAssertEqual(error, .retryNotReady(id: receipt.id, retryAt: deadline))
        }

        let atDeadline = try await relaunched.recoveryDirective(for: receipt.id, now: deadline)
        XCTAssertEqual(atDeadline, .retryExact)
        let redispatched = try await relaunched.redispatch(id: receipt.id, now: deadline)
        XCTAssertEqual(redispatched.id, receipt.id)
        XCTAssertEqual(redispatched.payload, receipt.payload)
        XCTAssertEqual(redispatched.dispatchCount, 2)
        XCTAssertEqual(redispatched.state, .pending)
    }

    func test_mutationLedger_ambiguousReceiptSurvivesRelaunchAndBlocksBlindRetry() async throws {
        let scope = try FixtureAccountScope(runID: "ambiguous", accountID: "active")
        let receipt = makeReceipt(id: "response-lost")
        let first = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        try await first.register(receipt)
        try await first.recordOutcome(.ambiguous, for: receipt.id)

        let relaunched = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        let recovery = try await relaunched.recoveryDirective(for: receipt.id, now: Date())
        XCTAssertEqual(recovery, .reconcile)
        do {
            _ = try await relaunched.redispatch(id: receipt.id, now: Date())
            XCTFail("An ambiguous mutation must reconcile before any retry.")
        } catch let error as FixtureMutationLedgerError {
            XCTAssertEqual(error, .reconciliationRequired(id: receipt.id))
        }
        let restoredReceipts = try await relaunched.receipts()
        XCTAssertEqual(restoredReceipts.first?.id, receipt.id)
    }

    func test_mutationLedger_ambiguousReconciliationOutcomesPersistAcrossReconstruction() async throws {
        let scope = try FixtureAccountScope(runID: "reconciliation", accountID: "active")
        let accepted = makeReceipt(id: "reconcile-accepted")
        let notAccepted = makeReceipt(id: "reconcile-not-accepted")
        let unknown = makeReceipt(id: "reconcile-unknown")
        let first = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        for receipt in [accepted, notAccepted, unknown] {
            try await first.register(receipt)
            try await first.recordOutcome(.ambiguous, for: receipt.id)
        }

        let reconciler = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        let acceptedResult = try await reconciler.reconcile(
            id: accepted.id,
            outcome: .accepted(reference: "server-accepted")
        )
        let notAcceptedResult = try await reconciler.reconcile(
            id: notAccepted.id,
            outcome: .notAccepted(reason: "read proved absent")
        )
        let unknownResult = try await reconciler.reconcile(id: unknown.id, outcome: .unknown)
        XCTAssertEqual(acceptedResult.state, .accepted(reference: "server-accepted"))
        XCTAssertEqual(notAcceptedResult.state, .retryable(reason: "read proved absent"))
        XCTAssertEqual(unknownResult.state, .ambiguous)

        let relaunched = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        let acceptedRecovery = try await relaunched.recoveryDirective(
            for: accepted.id,
            now: Date()
        )
        let notAcceptedRecovery = try await relaunched.recoveryDirective(
            for: notAccepted.id,
            now: Date()
        )
        let unknownRecovery = try await relaunched.recoveryDirective(
            for: unknown.id,
            now: Date()
        )
        XCTAssertEqual(acceptedRecovery, .finished)
        XCTAssertEqual(notAcceptedRecovery, .retryExact)
        XCTAssertEqual(unknownRecovery, .reconcile)

        let retry = try await relaunched.redispatch(id: notAccepted.id, now: Date())
        XCTAssertEqual(retry.id, notAccepted.id)
        XCTAssertEqual(retry.payload, notAccepted.payload)
        do {
            _ = try await relaunched.redispatch(id: unknown.id, now: Date())
            XCTFail("Unknown reconciliation must remain blocked across reconstruction.")
        } catch let error as FixtureMutationLedgerError {
            XCTAssertEqual(error, .reconciliationRequired(id: unknown.id))
        }
    }

    func test_mutationLedger_reusedIdentityWithDifferentFrozenPayloadFailsClosed() async throws {
        let scope = try FixtureAccountScope(runID: "identity", accountID: "active")
        let first = makeReceipt(id: "stable-id", payload: ["raw": "first"])
        let conflicting = makeReceipt(id: "stable-id", payload: ["raw": "second"])
        let ledger = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        try await ledger.register(first)

        do {
            try await ledger.register(conflicting)
            XCTFail("A local mutation identity must remain bound to one frozen payload.")
        } catch let error as FixtureMutationLedgerError {
            XCTAssertEqual(error, .identityConflict(id: first.id))
        }
        let receipts = try await ledger.receipts()
        XCTAssertEqual(receipts, [first])
    }

    func test_mutationLedger_corruptStateIsQuarantinedAndBlocksWritesUntilExplicitReset() async throws {
        let scope = try FixtureAccountScope(runID: "corruption", accountID: "active")
        let ledger = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        let keys = ledger.storageKeys
        defaults.set(Data([0xFF, 0x00]), forKey: keys.active)

        do {
            _ = try await ledger.receipts()
            XCTFail("Malformed durable fixture state must fail closed.")
        } catch let error as FixtureMutationLedgerError {
            XCTAssertEqual(error, .corruptLedger(quarantineKey: keys.quarantine))
        }
        XCTAssertNil(defaults.data(forKey: keys.active))
        XCTAssertEqual(defaults.data(forKey: keys.quarantine), Data([0xFF, 0x00]))
        XCTAssertTrue(defaults.bool(forKey: keys.corruptionMarker))

        let relaunched = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        do {
            try await relaunched.register(makeReceipt(id: "must-not-dispatch"))
            XCTFail("Relaunch must not silently replace a quarantined ledger.")
        } catch let error as FixtureMutationLedgerError {
            XCTAssertEqual(error, .corruptLedger(quarantineKey: keys.quarantine))
        }

        await relaunched.resetCorruptedLedger()
        try await relaunched.register(makeReceipt(id: "after-explicit-reset"))
        let resetReceiptIDs = try await relaunched.receipts().map(\.id)
        XCTAssertEqual(resetReceiptIDs, ["after-explicit-reset"])
    }

    func test_mutationLedger_nonDataActiveValueIsQuarantinedAndBlocksRelaunch() async throws {
        let scope = try FixtureAccountScope(runID: "wrong-active-type", accountID: "active")
        let first = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        let keys = first.storageKeys
        defaults.set(["unexpected": "dictionary"], forKey: keys.active)

        do {
            _ = try await first.receipts()
            XCTFail("A present non-Data ledger value must not be interpreted as an empty ledger.")
        } catch let error as FixtureMutationLedgerError {
            XCTAssertEqual(error, .corruptLedger(quarantineKey: keys.quarantine))
        }
        XCTAssertNil(defaults.object(forKey: keys.active))
        XCTAssertNotNil(defaults.data(forKey: keys.quarantine))
        XCTAssertNotNil(defaults.object(forKey: keys.corruptionMarker))

        let relaunched = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        do {
            try await relaunched.register(makeReceipt(id: "blocked-after-wrong-type"))
            XCTFail("A quarantined non-Data ledger must remain blocked across relaunch.")
        } catch let error as FixtureMutationLedgerError {
            XCTAssertEqual(error, .corruptLedger(quarantineKey: keys.quarantine))
        }
    }

    func test_mutationLedger_anyCorruptionMarkerValueBlocksRelaunch() async throws {
        let scope = try FixtureAccountScope(runID: "malformed-marker", accountID: "active")
        let first = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        try await first.register(makeReceipt(id: "before-marker"))
        let keys = first.storageKeys
        defaults.set("not-a-boolean", forKey: keys.corruptionMarker)

        let relaunched = UserDefaultsFixtureMutationLedger(defaults: defaults, scope: scope)
        do {
            _ = try await relaunched.receipts()
            XCTFail("Marker presence must fail closed regardless of its encoded type or value.")
        } catch let error as FixtureMutationLedgerError {
            XCTAssertEqual(error, .corruptLedger(quarantineKey: keys.quarantine))
        }
        do {
            try await relaunched.register(makeReceipt(id: "blocked-after-marker"))
            XCTFail("A malformed marker must block new dispatch across relaunch.")
        } catch let error as FixtureMutationLedgerError {
            XCTAssertEqual(error, .corruptLedger(quarantineKey: keys.quarantine))
        }
    }

    func test_progressActivityProfile_spansFixedYearsAndIncludesEmptyDenseLeapAndDSTStates() throws {
        let profile = FixtureProgressActivityProfile.longHistory
        let reviews = profile.reviews(subjectIDs: [101, 102, 103])
        let repeatedReviews = profile.reviews(subjectIDs: [101, 102, 103])
        let dailyCounts = Dictionary(grouping: reviews) { review in
            profile.calendar.startOfDay(for: review.createdAt)
        }.mapValues(\.count)

        XCTAssertEqual(reviews, repeatedReviews, "Manual fixtures must be byte-for-byte deterministic.")
        XCTAssertGreaterThanOrEqual(profile.historyDayCount, 900)
        XCTAssertEqual(profile.calendar.timeZone.identifier, "America/New_York")
        XCTAssertEqual(profile.calendar.locale?.identifier, "en_US_POSIX")
        XCTAssertEqual(
            Set(reviews.map { profile.calendar.component(.year, from: $0.createdAt) }),
            [2024, 2025, 2026]
        )

        let emptyMonth = try XCTUnwrap(
            profile.calendar.date(from: DateComponents(year: 2025, month: 2, day: 1))
        )
        let denseMonth = try XCTUnwrap(
            profile.calendar.date(from: DateComponents(year: 2025, month: 1, day: 1))
        )
        let leapDay = try XCTUnwrap(
            profile.calendar.date(from: DateComponents(year: 2024, month: 2, day: 29))
        )
        let springDST = try XCTUnwrap(
            profile.calendar.date(from: DateComponents(year: 2026, month: 3, day: 8))
        )
        let fallDST = try XCTUnwrap(
            profile.calendar.date(from: DateComponents(year: 2025, month: 11, day: 2))
        )

        XCTAssertEqual(profile.explicitEmptyMonth, emptyMonth)
        XCTAssertEqual(profile.denseMonth, denseMonth)
        XCTAssertEqual(dailyCounts[leapDay, default: 0], profile.reviewCount(on: leapDay))
        XCTAssertGreaterThan(dailyCounts[leapDay, default: 0], 0)
        XCTAssertGreaterThan(dailyCounts[springDST, default: 0], 0)
        XCTAssertGreaterThan(dailyCounts[fallDST, default: 0], 0)

        let emptyMonthDays = profile.days(inMonthContaining: emptyMonth)
        XCTAssertTrue(emptyMonthDays.allSatisfy { dailyCounts[$0, default: 0] == 0 })
        let denseMonthDays = profile.days(inMonthContaining: denseMonth)
        XCTAssertTrue(denseMonthDays.allSatisfy { dailyCounts[$0, default: 0] >= 64 })
        XCTAssertGreaterThanOrEqual(denseMonthDays.map { dailyCounts[$0, default: 0] }.max() ?? 0, 96)

        let lessonDates = profile.lessonStartDates(count: 40)
        XCTAssertEqual(lessonDates, profile.lessonStartDates(count: 40))
        XCTAssertEqual(lessonDates.count, 40)
        XCTAssertTrue(lessonDates.allSatisfy { date in
            profile.calendar.startOfDay(for: date) >= profile.startDate &&
                profile.calendar.startOfDay(for: date) <= profile.referenceDate
        })
        let lessonCounts = Dictionary(grouping: lessonDates) { date in
            profile.calendar.startOfDay(for: date)
        }.mapValues(\.count)
        XCTAssertTrue(emptyMonthDays.allSatisfy { day in
            dailyCounts[day, default: 0] + lessonCounts[day, default: 0] == 0
        })
    }

    private func makeReceipt(
        id: String,
        payload: [String: String] = ["raw": "frozen fixture payload"],
        createdAt: Date = Date(timeIntervalSince1970: 1_000)
    ) -> FixtureMutationReceipt {
        FixtureMutationReceipt(
            id: id,
            kind: "community.reply",
            targetID: "topic-42/post-3",
            payload: payload,
            createdAt: createdAt
        )
    }
}

import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct AuthenticationFixtureRootStateTests {
    @Test("A lesson probe and signed-out launch can share the network guard without sharing storage")
    func independentAppearanceProbesUseSeparateAccounts() {
        let parent = "appearance-\(UUID().uuidString)"
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": parent,
            "WANIKANI_NETWORK_DENY_ALL": "1",
            "IMIYOMI_EPHEMERAL_FIXTURE": "1"
        ]
        let lesson = RootAppRuntime.fixture(
            scenario: .activeMidLevel,
            arguments: [
                "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario", "activeMidLevel", "-UITestingInitialLessons"
            ],
            environment: environment
        )
        defer { lesson.disposeFixtureState() }
        #expect(lesson.container.runtimeDependencyMode != .fixture(runID: parent))
        let launch = RootAppRuntime.fixture(
            scenario: .activeMidLevel, arguments: ["-UITesting"], environment: environment
        )
        defer { launch.disposeFixtureState() }
        #expect(launch.container.runtimeDependencyMode != .fixture(runID: parent))
        #expect(launch.container.runtimeDependencyMode != lesson.container.runtimeDependencyMode)
        #expect(lesson.fixtureAuthenticationState == .loaded)
        #expect(launch.fixtureAuthenticationState == .signedOut)
    }

    @Test(
        "Every authentication selector stays hermetic and maps to its root dependencies",
        arguments: HermeticFixtureAuthenticationState.allCases
    )
    func explicitSelectorBuildsExpectedFixtureRuntime(
        state: HermeticFixtureAuthenticationState
    ) throws {
        let runID = "wave33-auth-\(state.rawValue)-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }

        var productionRuntimeBuildCount = 0
        let runtime = RootAppRuntime.make(
            arguments: [
                "-FixtureAccount",
                "-FixtureAuthenticationState", state.rawValue,
                "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                productionRuntimeBuildCount += 1
                return RootAppRuntime.fixture(
                    scenario: .activeMidLevel,
                    arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
                    environment: ["WANIKANI_UI_TEST_RUN_ID": "forbidden-production-fallback"]
                )
            }
        )

        #expect(productionRuntimeBuildCount == 0)
        #expect(runtime.isFixture)
        #expect(runtime.fixtureAuthenticationState == state)
        #expect(runtime.container.runtimeDependencyMode == .fixture(runID: runID))
        let themeDefaults = try #require(
            UserDefaults(suiteName: "WaniKani.Fixtures.Theme.\(runID)")
        )
        runtime.themeController.themeMode = .dark
        #expect(themeDefaults.integer(forKey: "fixtureThemeMode") == ThemeMode.dark.rawValue)
        #expect(runtime.authentication.isAuthenticated == state.startsAuthenticated)
        #expect(
            runtime.onboardingProgressStore.loadSnapshot()?.firstLaunchOutcome ==
                state.expectedFirstLaunchOutcome
        )

        let validator = try #require(runtime.tokenValidator as? UITestAPITokenValidator)
        #expect(validator.behavior == state.expectedValidatorBehavior)
        let bootstrapper = try #require(runtime.bootstrapper as? FixtureRootAppBootstrapper)
        #expect(bootstrapper.behavior == state.expectedBootstrapBehavior)
        #expect(bootstrapper.holdsAfterProgress == (state == .verified))
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test("Legacy authentication flags remain exact aliases")
    func legacySelectorsResolveWithoutAmbiguity() {
        let expectations: [([String], HermeticFixtureAuthenticationState)] = [
            (["-FixtureAccount"], .signedOut),
            (["-FixtureAccount", "-FixtureFirstLaunchOnboarding"], .onboarding),
            (["-FixtureAccount", "-FixtureAccountAuthenticated"], .loaded),
            (["-UITesting", "-UITestingAuthenticated"], .loaded)
        ]

        for (arguments, expected) in expectations {
            #expect(FixtureAuthenticationStateResolver.resolve(arguments: arguments) == .state(expected))
        }
    }

    @Test("The authentication selector alone still selects fixture composition")
    func explicitSelectorNeverFallsThroughToProduction() {
        let runID = "wave33-auth-selector-only-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var productionRuntimeBuildCount = 0

        let runtime = RootAppRuntime.make(
            arguments: ["-FixtureAuthenticationState", "loaded"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
            makeProductionRuntime: {
                productionRuntimeBuildCount += 1
                return RootAppRuntime.fixture(
                    scenario: .activeMidLevel,
                    arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
                    environment: ["WANIKANI_UI_TEST_RUN_ID": "forbidden-production-fallback"]
                )
            }
        )

        #expect(productionRuntimeBuildCount == 0)
        #expect(runtime.isFixture)
        #expect(runtime.fixtureAuthenticationState == .loaded)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test("The fixture process environment cannot fall through to production composition")
    func fixtureEnvironmentNeverBuildsProductionRuntime() {
        let runID = "wave47-environment-only-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var productionRuntimeBuildCount = 0

        let runtime = RootAppRuntime.make(
            arguments: [],
            environment: [
                "WANIKANI_UI_TESTING": "1",
                "WANIKANI_UI_TEST_RUN_ID": runID
            ],
            makeProductionRuntime: {
                productionRuntimeBuildCount += 1
                return RootAppRuntime.fixture(
                    scenario: .activeMidLevel,
                    arguments: ["-FixtureAccount"],
                    environment: ["WANIKANI_UI_TEST_RUN_ID": "forbidden-production-fallback"]
                )
            }
        )

        #expect(productionRuntimeBuildCount == 0)
        #expect(runtime.isFixture)
        #expect(runtime.container.runtimeDependencyMode == .fixture(runID: runID))
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test("Every fixture-auth-only launch argument prevents production fallback")
    func fixtureAuthenticationArgumentsNeverBuildProductionRuntime() {
        let argumentCases = [
            "-FixtureAuthenticationAutoRelease",
            "-FixtureFirstLaunchOnboarding",
            "-FixtureAccountAuthenticated",
            "-UITestingAuthenticated"
        ]

        for argument in argumentCases {
            let runID = "wave33-auth-only-\(UUID().uuidString)"
            defer { RootAppRuntime.disposeFixtureState(runID: runID) }
            var productionRuntimeBuildCount = 0
            let runtime = RootAppRuntime.make(
                arguments: [argument],
                environment: ["WANIKANI_UI_TEST_RUN_ID": runID],
                makeProductionRuntime: {
                    productionRuntimeBuildCount += 1
                    return RootAppRuntime.fixture(
                        scenario: .activeMidLevel,
                        arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated"],
                        environment: ["WANIKANI_UI_TEST_RUN_ID": "forbidden-production-fallback"]
                    )
                }
            )

            #expect(productionRuntimeBuildCount == 0)
            #expect(runtime.isFixture)
            #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
        }
    }

    @Test("Unknown, missing, or contradictory authentication selectors are rejected")
    func invalidSelectorsFailClosed() {
        let invalidArguments = [
            ["-FixtureAccount", "-FixtureAuthenticationState"],
            ["-FixtureAccount", "-FixtureAuthenticationState", "unknown"],
            [
                "-FixtureAccount", "-FixtureAuthenticationState", "signedOut",
                "-FixtureAuthenticationState", "loaded"
            ],
            [
                "-FixtureAccount", "-FixtureAuthenticationState", "loaded",
                "-FixtureAccountAuthenticated"
            ],
            [
                "-FixtureAccount", "-FixtureFirstLaunchOnboarding",
                "-FixtureAccountAuthenticated"
            ]
        ]

        for arguments in invalidArguments {
            guard case .invalid = FixtureAuthenticationStateResolver.resolve(arguments: arguments) else {
                Issue.record("Expected the fixture authentication arguments to fail closed.")
                continue
            }
        }
    }

    @Test("Invalid-token validation fails locally without an external request")
    func invalidTokenValidatorRejectsLocally() async throws {
        let runtime = makeRuntime(state: .invalidToken)
        defer { RootAppRuntime.disposeFixtureState(runID: runtime.runID) }

        do {
            try await runtime.value.tokenValidator.validate(apiToken: "fixture-sample")
            Issue.record("Expected the invalid-token fixture validator to reject the sample.")
        } catch NetworkError.unauthorized {
            #expect(runtime.value.authentication.isAuthenticated == false)
            #expect(runtime.value.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
        } catch {
            Issue.record("Unexpected fixture validation error: \(error)")
        }
    }

    @Test("Fixture onboarding progress survives process reconstruction inside one run scope")
    func onboardingProgressRestoresAcrossFixtureRuntimeReconstruction() throws {
        let runID = "wave85-onboarding-relaunch-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = [
            "-FixtureAccount",
            "-FixtureAuthenticationState", "onboarding",
            "-FixtureAccountScenario", FixtureAccountScenario.newUser.rawValue
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]

        let firstRuntime = RootAppRuntime.make(
            arguments: arguments + ["-FixtureResetPersistentState"],
            environment: environment
        )
        #expect(!(firstRuntime.onboardingProgressStore is InMemoryOnboardingProgressStore))
        #expect(!(firstRuntime.onboardingProgressStore is UserDefaultsOnboardingProgressStore))
        let firstFlow = OnboardingFlowViewModel(
            entryPoint: .firstLaunch,
            progressStore: firstRuntime.onboardingProgressStore
        )
        #expect(firstFlow.currentStep == .learningLoop)
        #expect(firstFlow.performPrimaryAction() == nil)
        #expect(firstFlow.currentStep == .memorySystem)

        let reconstructedRuntime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment
        )
        let reconstructedFlow = OnboardingFlowViewModel(
            entryPoint: .firstLaunch,
            progressStore: reconstructedRuntime.onboardingProgressStore
        )

        #expect(reconstructedFlow.currentStep == .memorySystem)
        #expect(reconstructedRuntime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)

        let resetRuntime = RootAppRuntime.make(
            arguments: arguments + ["-FixtureResetPersistentState"],
            environment: environment
        )
        let resetFlow = OnboardingFlowViewModel(
            entryPoint: .firstLaunch,
            progressStore: resetRuntime.onboardingProgressStore
        )
        #expect(resetFlow.currentStep == .learningLoop)
    }

    @Test("Corrupt fixture onboarding progress is marked and repaired durably")
    func onboardingCorruptionIsMarkedAndRepaired() throws {
        let runID = "wave85-onboarding-corrupt-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.set(
            Data([0xFF, 0x00]),
            forKey: FixtureRunScopedOnboardingProgressStore.storageKey
        )
        let arguments = [
            "-FixtureAccount",
            "-FixtureAuthenticationState", "onboarding",
            "-FixtureAccountScenario", FixtureAccountScenario.newUser.rawValue
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]

        let runtime = RootAppRuntime.make(arguments: arguments, environment: environment)
        #expect(
            defaults.bool(
                forKey: FixtureRunScopedOnboardingProgressStore.corruptionMarkerKey
            )
        )
        #expect(runtime.onboardingProgressStore.loadSnapshot() == .fresh)

        let reconstructed = RootAppRuntime.make(arguments: arguments, environment: environment)
        #expect(reconstructed.onboardingProgressStore.loadSnapshot() == .fresh)
        #expect(
            defaults.data(forKey: FixtureRunScopedOnboardingProgressStore.storageKey) != nil
        )
    }

    @Test(
        "Typed token-validator fixture failures fail once locally and recover",
        arguments: [
            ("offline", UITestAPITokenValidator.Behavior.offlineOnce),
            ("serverError", .serverErrorOnce(statusCode: 503)),
            ("rateLimited", .rateLimitedOnce(retryAfter: 3))
        ]
    )
    func typedValidatorFailureRecoversWithoutExternalTransport(
        selectorValue: String,
        expectedBehavior: UITestAPITokenValidator.Behavior
    ) async throws {
        let runID = "wave85-token-validator-\(selectorValue)-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = [
            "-FixtureAccount",
            "-FixtureAuthenticationState", "tokenEntry",
            "-FixtureTokenValidatorFailureOnce", selectorValue
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        let runtime = RootAppRuntime.make(
            arguments: arguments + ["-FixtureResetPersistentState"],
            environment: environment
        )
        let validator = try #require(runtime.tokenValidator as? UITestAPITokenValidator)
        #expect(validator.behavior == expectedBehavior)

        do {
            try await validator.validate(apiToken: "fixture-sample")
            Issue.record("Expected the first fixture token-validation attempt to fail.")
        } catch let error as NetworkError {
            assertValidationError(error, matches: expectedBehavior)
        }

        let reconstructedRuntime = RootAppRuntime.make(
            arguments: arguments,
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let reconstructedValidator = try #require(
            reconstructedRuntime.tokenValidator as? UITestAPITokenValidator
        )
        try await reconstructedValidator.validate(apiToken: "fixture-sample")
        #expect(reconstructedRuntime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
        #expect(reconstructedRuntime.authentication.isAuthenticated == false)

        let resetRuntime = RootAppRuntime.make(
            arguments: arguments + ["-FixtureResetPersistentState"],
            environment: environment
        )
        let resetValidator = try #require(
            resetRuntime.tokenValidator as? UITestAPITokenValidator
        )
        do {
            try await resetValidator.validate(apiToken: "fixture-sample")
            Issue.record("Explicit fixture reset must restore the fail-once attempt.")
        } catch let error as NetworkError {
            assertValidationError(error, matches: expectedBehavior)
        }
    }

    @Test("Reconstructed token validators atomically share the fail-once attempt")
    func reconstructedValidatorsConsumeOnlyOneFirstAttempt() async throws {
        let runID = "wave85-token-validator-concurrent-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = [
            "-FixtureAccount",
            "-FixtureAuthenticationState", "tokenEntry",
            "-FixtureTokenValidatorFailureOnce", "offline"
        ]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID]
        let firstRuntime = RootAppRuntime.make(
            arguments: arguments + ["-FixtureResetPersistentState"],
            environment: environment
        )
        let secondRuntime = RootAppRuntime.make(
            arguments: arguments,
            environment: environment
        )
        let firstValidator = try #require(
            firstRuntime.tokenValidator as? UITestAPITokenValidator
        )
        let secondValidator = try #require(
            secondRuntime.tokenValidator as? UITestAPITokenValidator
        )

        async let firstWasOffline = validationWasOffline(firstValidator)
        async let secondWasOffline = validationWasOffline(secondValidator)
        let outcomes = await [firstWasOffline, secondWasOffline]

        #expect(outcomes.filter { $0 }.count == 1)
        #expect(firstRuntime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
        #expect(secondRuntime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test("Corrupt token-attempt state fails closed and is durably marked")
    func corruptTokenAttemptStateFailsClosed() async throws {
        let runID = "wave85-token-validator-corrupt-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let suiteName = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let storageKey = "fixtureTokenValidationAttempt.offline"
        let corruptionMarkerKey = "\(storageKey).corrupt"
        defaults.set("malformed", forKey: storageKey)

        let runtime = RootAppRuntime.make(
            arguments: [
                "-FixtureAccount",
                "-FixtureAuthenticationState", "tokenEntry",
                "-FixtureTokenValidatorFailureOnce", "offline"
            ],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
        )
        let validator = try #require(runtime.tokenValidator as? UITestAPITokenValidator)

        do {
            try await validator.validate(apiToken: "fixture-sample")
            Issue.record("Corrupt fixture attempt state must fail closed.")
        } catch {
            #expect(defaults.bool(forKey: corruptionMarkerKey))
            #expect(defaults.object(forKey: storageKey) == nil)
        }
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test("Transient token validation preserves the invalid-token terminal result")
    func transientValidationCannotAcceptInvalidFixtureToken() async throws {
        let validator = UITestAPITokenValidator(behavior: .offlineOnce)

        do {
            try await validator.validate(apiToken: "invalid-token")
            Issue.record("Expected the first decorated validation attempt to be offline.")
        } catch let error as NetworkError {
            #expect(error == .noConnection)
        }
        do {
            try await validator.validate(apiToken: "invalid-token")
            Issue.record("A transient script must not bypass invalid-token rejection.")
        } catch let error as NetworkError {
            #expect(error == .unauthorized)
        }
    }

    @Test("Verification and verified-sync states suspend locally until cancelled")
    func suspendedAuthenticationStatesRemainLocalAndCancellable() async throws {
        let verifying = makeRuntime(state: .verifying)
        defer { RootAppRuntime.disposeFixtureState(runID: verifying.runID) }
        let validationTask = Task {
            try await verifying.value.tokenValidator.validate(apiToken: "fixture-sample")
        }
        await Task.yield()
        #expect(validationTask.isCancelled == false)
        validationTask.cancel()
        do {
            try await validationTask.value
            Issue.record("Expected suspended fixture validation to cancel.")
        } catch is CancellationError {
            #expect(verifying.value.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
        } catch {
            Issue.record("Unexpected suspended validation error: \(error)")
        }

        let verified = makeRuntime(state: .verified)
        defer { RootAppRuntime.disposeFixtureState(runID: verified.runID) }
        var progress: [String] = []
        let bootstrapTask = Task {
            try await verified.value.bootstrapper.bootstrap(apiToken: "fixture-sentinel") {
                progress.append($0)
            }
        }
        for _ in 0..<20 where progress.isEmpty {
            await Task.yield()
        }
        #expect(progress == ["Fixture token verified. Preparing account data..."])
        bootstrapTask.cancel()
        do {
            try await bootstrapTask.value
            Issue.record("Expected verified fixture synchronization to cancel.")
        } catch is CancellationError {
            #expect(verified.value.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
        } catch {
            Issue.record("Unexpected suspended bootstrap error: \(error)")
        }
    }

    private func makeRuntime(
        state: HermeticFixtureAuthenticationState
    ) -> (value: RootAppRuntime, runID: String) {
        let runID = "wave33-auth-behavior-\(state.rawValue)-\(UUID().uuidString)"
        return (
            RootAppRuntime.make(
                arguments: [
                    "-FixtureAccount",
                    "-FixtureAuthenticationState", state.rawValue
                ],
                environment: ["WANIKANI_UI_TEST_RUN_ID": runID]
            ),
            runID
        )
    }

    private func assertValidationError(
        _ error: NetworkError,
        matches behavior: UITestAPITokenValidator.Behavior
    ) {
        switch behavior {
        case .offlineOnce:
            #expect(error == .noConnection)
        case .serverErrorOnce(let statusCode):
            #expect(error == .serverError(statusCode: statusCode))
        case .rateLimitedOnce(let retryAfter):
            #expect(error == .rateLimited(retryAfter: retryAfter))
        case .accept, .unauthorized, .suspended:
            Issue.record("The parameterized case must be a typed failure-once behavior.")
        }
    }

    private func validationWasOffline(_ validator: UITestAPITokenValidator) async -> Bool {
        do {
            try await validator.validate(apiToken: "fixture-sample")
            return false
        } catch let error as NetworkError {
            #expect(error == .noConnection)
            return true
        } catch {
            Issue.record("Unexpected token-validation error: \(error)")
            return false
        }
    }
}

private extension HermeticFixtureAuthenticationState {
    var startsAuthenticated: Bool {
        self == .verified || self == .loaded
    }

    var expectedFirstLaunchOutcome: OnboardingFirstLaunchOutcome? {
        self == .onboarding ? nil : .completed
    }

    var expectedValidatorBehavior: UITestAPITokenValidator.Behavior {
        switch self {
        case .invalidToken:
            .unauthorized
        case .verifying:
            .suspended
        case .onboarding, .signedOut, .tokenEntry, .verified, .loaded:
            .accept
        }
    }

    var expectedBootstrapBehavior: FixtureBootstrapBehavior {
        self == .verified ? .loading : .ready
    }
}

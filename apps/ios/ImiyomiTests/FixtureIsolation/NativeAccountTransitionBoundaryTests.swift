import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct NativeAccountTransitionBoundaryTests {
    @Test
    func successfulReplacementDrainsAndClearsTheBoundReviewScope() async throws {
        let runID = "native-account-replace-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = try await readyFixture(runID: runID)
        let auth = runtime.authentication
        let effects = runtime.reviewEffectCoordinator
        let original = try #require(effects.activeScope)
        let revision = auth.accountRevision
        var commits = 0
        try #require(original.viewModel.timerModeEnabled == false)

        let result = await auth.performAccountTransition {
            commits += 1
            #expect(effects.activeScope === original)
            #expect(original.effectSnapshot.isDrained)
            #expect(auth.accountRevision == revision)
            return auth.login(apiKey: "fixture-replacement-token")
        }

        #expect(result == .authenticated(accountChanged: true))
        #expect(commits == 1)
        #expect(auth.apiToken == "fixture-replacement-token")
        #expect(auth.accountRevision == revision + 1)
        #expect(effects.activeScope == nil)
        #expect(effects.activeGeneration == nil)
        #expect(effects.isActiveAccount(revision: auth.accountRevision) == false)
        await original.viewModel.setTimerModeEnabled(true)
        #expect(original.viewModel.timerModeEnabled == false)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test(arguments: [false, true])
    func unchangedTokenOrFailedTransactionReplacesDrainedScopeAtCurrentRevision(
        fails: Bool
    ) async throws {
        let runID = "native-account-retain-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = try await readyFixture(
            runID: runID,
            extraArguments: fails
                ? ["-FixtureAuthenticationLoginFailureOnce", "credentialRead"] : []
        )
        let auth = runtime.authentication
        let effects = runtime.reviewEffectCoordinator
        let original = try #require(effects.activeScope)
        let token = try #require(auth.apiToken)
        let revision = auth.accountRevision
        try #require(original.viewModel.timerModeEnabled == false)

        let result = await auth.performAccountTransition {
            #expect(original.effectSnapshot.isDrained)
            return auth.login(apiKey: fails ? "fixture-replacement-token" : token)
        }

        #expect(result == (fails ? .failed(.credentialRead) : .authenticated(accountChanged: false)))
        #expect(auth.apiToken == token)
        #expect(auth.accountRevision == revision)
        #expect(auth.isAuthenticated)
        let replacement = try #require(effects.activeScope)
        #expect(replacement !== original)
        #expect(replacement.generation != original.generation)
        #expect(effects.isActiveAccount(revision: auth.accountRevision))
        #expect(replacement.viewModel.accountEffectGeneration == replacement.generation)
        await original.viewModel.setTimerModeEnabled(true)
        #expect(original.viewModel.timerModeEnabled == false)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test(arguments: ["accountClear", "credentialSave"], [false, true])
    func rootRecoversVerifiedReplacementAfterAccountRebuild(failure: String, retry: Bool) async throws {
        let runID = "native-account-recovery-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = try await readyFixture(
            runID: runID, extraArguments: ["-FixtureAuthenticationLoginFailureOnce", failure]
        )
        let auth = runtime.authentication
        let original = try #require(auth.apiToken)
        let revision = auth.accountRevision
        let coordinator = auth.signInCoordinator(validator: runtime.tokenValidator)
        coordinator.replaceToken(with: "fixture-replacement-token")
        #expect(await coordinator.submit(using: auth.performAccountTransition) == nil)
        try #require(coordinator.needsReplacementConfirmation)
        let result = await coordinator.confirmReplacement(using: auth.performAccountTransition)
        #expect(result == .failed(failure == "accountClear" ? .accountClear : .credentialSave))
        #expect(auth.accountRevision == revision + 1)
        #expect(runtime.reviewEffectCoordinator.activeScope == nil)
        #expect(auth.apiToken == original)
        auth.authenticationFormDidDisappear()
        #expect(coordinator.draft.token.isEmpty)
        #expect(auth.needsAccountRecovery)
        #expect(coordinator.recoveryPresentation?.operation == .login)
        if retry {
            let retried = await coordinator.retryTransaction(using: auth.performAccountTransition)
            #expect(retried == .authenticated(accountChanged: true))
            #expect(auth.apiToken == "fixture-replacement-token")
        } else {
            auth.cancelAccountRecovery()
            #expect(await coordinator.retryTransaction(using: auth.performAccountTransition) == nil)
            #expect(auth.apiToken == original)
        }
        #expect(!auth.needsAccountRecovery)
        #expect(coordinator.recoveryPresentation == nil)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test
    func revisionChangeAfterUncommittedTransitionClearsScopeUntilReadmission() async throws {
        let runID = "native-account-revision-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = try await readyFixture(runID: runID)
        let effects = runtime.reviewEffectCoordinator
        let original = try #require(effects.activeScope)
        let admittedRevision = runtime.authentication.accountRevision
        var currentRevision = admittedRevision
        try #require(original.viewModel.timerModeEnabled == false)

        // A failed transition can advance cleanup authority without committing credentials.
        // Exercise that coordinator contract without fabricating an authentication result.
        let result = await effects.performAfterDraining(
            expectedGeneration: original.generation,
            accountRevisionAfterTransition: { currentRevision }
        ) {
            #expect(original.effectSnapshot.isDrained)
            currentRevision += 1
            return false
        }

        #expect(result == .performed(false))
        #expect(currentRevision == admittedRevision + 1)
        #expect(original.effectSnapshot.isDrained)
        #expect(effects.activeScope == nil)
        #expect(effects.isActiveAccount(revision: admittedRevision) == false)
        #expect(effects.isActiveAccount(revision: currentRevision) == false)
        await original.viewModel.setTimerModeEnabled(true)
        #expect(original.viewModel.timerModeEnabled == false)
    }

    @Test
    func cancellationBeforeTransitionEntryDoesNotCommitOrReplaceScope() async throws {
        let runID = "native-account-cancel-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = try await readyFixture(runID: runID)
        let auth = runtime.authentication
        let effects = runtime.reviewEffectCoordinator
        let original = try #require(effects.activeScope)
        let token = auth.apiToken
        let revision = auth.accountRevision
        var commits = 0

        // The main actor cannot enter this task until the test yields below.
        let transition = Task { @MainActor in
            await auth.performAccountTransition {
                commits += 1
                return auth.login(apiKey: "fixture-replacement-token")
            }
        }
        transition.cancel()

        #expect(await transition.value == nil)
        #expect(commits == 0)
        #expect(auth.apiToken == token)
        #expect(auth.accountRevision == revision)
        #expect(effects.activeScope === original)
    }

    @Test
    func externalLogoutInvalidatesHeldTokenVerification() async throws {
        let runID = "native-account-verification-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = try await readyFixture(runID: runID)
        let auth = runtime.authentication
        let revision = auth.accountRevision
        let validator = NativeAccountHeldValidator()
        let coordinator = auth.signInCoordinator(validator: validator)
        coordinator.replaceToken(with: "fixture-late-token")
        let verification = Task { await coordinator.submit() }
        await validator.waitUntilStarted()

        let logout = await auth.performAccountTransition { auth.logout() }
        #expect(logout == .signedOut)
        #expect(auth.accountRevision == revision + 1)
        #expect(coordinator.isSubmitting == false)
        #expect(coordinator.draft.token.isEmpty)
        #expect(runtime.reviewEffectCoordinator.activeScope == nil)

        await validator.complete()
        #expect(await verification.value == nil)
        #expect(auth.isAuthenticated == false)
        #expect(auth.apiToken == nil)
        #expect(coordinator.draft.verificationError == nil)
        #expect(coordinator.recoveryPresentation == nil)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    func readyFixture(
        runID: String,
        extraArguments: [String] = [],
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws -> RootAppRuntime {
        let runtime = RootAppRuntime.make(
            arguments: [
                "-FixtureAccount",
                "-FixtureAuthenticationState", "loaded",
                "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue
            ] + extraArguments,
            environment: [
                "WANIKANI_UI_TEST_RUN_ID": runID,
                "WANIKANI_NETWORK_DENY_ALL": "1"
            ],
            makeProductionRuntime: {
                preconditionFailure("Native account boundary tests require fixture composition")
            }
        )
        try #require(runtime.isFixture, sourceLocation: sourceLocation)
        try #require(
            runtime.authentication.reviewEffectCoordinator === runtime.reviewEffectCoordinator,
            sourceLocation: sourceLocation
        )
        try #require(runtime.reviewEffectCoordinator.activeScope == nil, sourceLocation: sourceLocation)
        let token = try #require(runtime.authentication.apiToken, sourceLocation: sourceLocation)
        try await runtime.bootstrapper.bootstrap(apiToken: token) { _ in }
        // This exercises the adapter after fixture bootstrap, not SwiftUI activation.
        runtime.reviewEffectCoordinator.activateAccount(revision: runtime.authentication.accountRevision)
        return runtime
    }
}

/// Deliberately completes after logout so cancellation alone cannot hide a stale commit.
private actor NativeAccountHeldValidator: APITokenValidating {
    private var request: CheckedContinuation<Void, Error>?
    private var started: CheckedContinuation<Void, Never>?

    func validate(apiToken: String) async throws {
        try await withCheckedThrowingContinuation { continuation in
            request = continuation
            started?.resume()
            started = nil
        }
    }

    func waitUntilStarted() async {
        guard request == nil else { return }
        await withCheckedContinuation { started = $0 }
    }

    func complete() {
        guard let request else {
            Issue.record("No held token verification to complete")
            return
        }
        self.request = nil
        request.resume()
    }
}

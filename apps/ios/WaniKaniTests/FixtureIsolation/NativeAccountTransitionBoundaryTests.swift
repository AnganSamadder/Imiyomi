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
                ? ["-FixtureAuthenticationLoginFailureOnce", "credentialSave"] : []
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

        #expect(result == (fails ? .failed(.credentialSave) : .authenticated(accountChanged: false)))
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

    @Test(arguments: [false, true])
    func cancelledHeldDrainCannotConsumeNextVerifiedAttempt(dismissesForm: Bool) async throws {
        let runID = "native-account-cancel-reconnect-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = try await readyFixture(runID: runID)
        let auth = runtime.authentication
        let held = NativeAccountEffectCapture()
        let effects = RootReviewAccountEffectCoordinator(container: NativeAccountEffectContainer(
            base: runtime.container, capture: held
        ))
        auth.reviewEffectCoordinator = effects
        effects.activateAccount(revision: auth.accountRevision)
        let original = try #require(effects.activeScope)
        let lifecycle = try #require(held.lifecycle)
        // Hold a real lease in the lifecycle passed to the retained native Review VM.
        let lease = try #require(lifecycle.acquire(.submission))
        defer { lifecycle.release(lease) }
        let originalToken = auth.apiToken
        let revision = auth.accountRevision
        let coordinator = auth.signInCoordinator(validator: runtime.tokenValidator)
        var firstBoundaryReturned = false
        var secondBoundaryEntered = false
        var firstCommits = 0
        var secondCommits = 0
        coordinator.replaceToken(with: "fixture-cancelled-token")
        let first = Task { @MainActor in
            await coordinator.submit { transaction in
                let result = await auth.performAccountTransition {
                    firstCommits += 1
                    return transaction()
                }
                firstBoundaryReturned = true
                return result
            }
        }
        defer { first.cancel() }
        await waitUntil { original.viewModel.areAccountEffectsClosed }
        #expect(original.effectSnapshot.activeEffects[.submission] == 1)
        // Mirrors task cancellation plus immediate draft invalidation in the form.
        first.cancel()
        if dismissesForm { coordinator.dismiss() } else { coordinator.cancelVerification() }
        #expect(coordinator.draft.token.isEmpty)
        #expect(coordinator.isSubmitting == false)
        #expect(auth.apiToken == originalToken)
        #expect(auth.accountRevision == revision)
        #expect(auth.signInCoordinator(validator: runtime.tokenValidator) === coordinator)

        coordinator.replaceToken(with: "fixture-next-token")
        let second = Task { @MainActor in
            await coordinator.submit { transaction in
                // Validation has finished while the cancelled native drain is still held.
                secondBoundaryEntered = true
                return await auth.performAccountTransition {
                    #expect(firstBoundaryReturned)
                    #expect(effects.activeScope !== original)
                    secondCommits += 1
                    return transaction()
                }
            }
        }
        defer { second.cancel() }
        await waitUntil { secondBoundaryEntered }
        #expect(firstBoundaryReturned == false)
        #expect(coordinator.isSubmitting)
        #expect(secondCommits == 0)
        #expect(effects.activeScope === original)
        lifecycle.release(lease)

        #expect(await first.value == nil)
        #expect(await second.value == .authenticated(accountChanged: true))
        #expect(firstCommits == 0)
        #expect(secondCommits == 1)
        #expect(auth.apiToken == "fixture-next-token")
        #expect(auth.accountRevision == revision + 1)
        #expect(original.effectSnapshot.isDrained)
        #expect(effects.activeScope == nil)
        #expect(coordinator.isSubmitting == false)
        #expect(coordinator.draft.verificationError == nil)
        #expect(coordinator.recoveryPresentation == nil)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    @Test(arguments: [false, true])
    func queuedTransitionRechecksCancellationAndAccountRevision(changesAccount: Bool) async throws {
        let runID = "native-account-queued-invalidation-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = try await readyFixture(runID: runID)
        let auth = runtime.authentication
        let held = NativeAccountEffectCapture()
        let effects = RootReviewAccountEffectCoordinator(container: NativeAccountEffectContainer(
            base: runtime.container, capture: held
        ))
        auth.reviewEffectCoordinator = effects
        effects.activateAccount(revision: auth.accountRevision)
        let original = try #require(effects.activeScope)
        let lifecycle = try #require(held.lifecycle)
        let lease = try #require(lifecycle.acquire(.submission))
        defer { lifecycle.release(lease) }
        var commits = 0
        var secondEntered = false
        let first = Task { @MainActor in
            await auth.performAccountTransition { nil }
        }
        defer { first.cancel() }
        await waitUntil { original.viewModel.areAccountEffectsClosed }
        let second = Task { @MainActor in
            secondEntered = true
            return await auth.performAccountTransition {
                commits += 1
                return auth.login(apiKey: "fixture-obsolete-token")
            }
        }
        defer { second.cancel() }
        await waitUntil { secondEntered }
        first.cancel()
        if changesAccount {
            #expect(auth.logout() == .signedOut)
        } else {
            second.cancel()
        }
        let tokenAfterInvalidation = auth.apiToken
        let revisionAfterInvalidation = auth.accountRevision
        lifecycle.release(lease)
        #expect(await first.value == nil)
        #expect(await second.value == nil)
        #expect(commits == 0)
        #expect(auth.apiToken == tokenAfterInvalidation)
        #expect(auth.accountRevision == revisionAfterInvalidation)
        if changesAccount {
            #expect(effects.activeScope == nil)
        } else {
            #expect(effects.activeScope !== original)
            #expect(effects.activeScope?.viewModel.areAccountEffectsClosed == false)
        }
        // A cancelled/stale queued owner must release its slot for a fresh request.
        let next = await auth.performAccountTransition {
            commits += 1
            return auth.login(apiKey: "fixture-fresh-token")
        }
        #expect(next == .authenticated(accountChanged: true))
        #expect(commits == 1)
        #expect(auth.accountRevision == revisionAfterInvalidation + 1)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }

    private func waitUntil(
        sourceLocation: SourceLocation = #_sourceLocation,
        _ condition: @MainActor () -> Bool
    ) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while !condition(), clock.now < deadline { await Task.yield() }
        #expect(condition(), "Timed out waiting for the native transition boundary.", sourceLocation: sourceLocation)
    }

    private func readyFixture(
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

/// Captures the exact lifecycle injected into the native scope, without exposing
/// a production testing API or substituting a Boolean drain/barrier result.
@MainActor
private final class NativeAccountEffectCapture {
    var lifecycle: ReviewSessionEffectLifecycle?
}

private struct NativeAccountEffectContainer: AppContainerProtocol {
    let base: any AppContainerProtocol
    let capture: NativeAccountEffectCapture

    var routeCatalog: [AppRouteDescriptor] { base.routeCatalog }
    var runtimeDependencyMode: RuntimeDependencyMode { base.runtimeDependencyMode }

    @MainActor
    func makeDashboardViewModel() -> DashboardHomeViewModel {
        return base.makeDashboardViewModel()
    }

    @MainActor
    func makeReviewsViewModel(
        effectLifecycle: ReviewSessionEffectLifecycle
    ) -> ReviewSessionViewModel {
        capture.lifecycle = effectLifecycle
        return base.makeReviewsViewModel(effectLifecycle: effectLifecycle)
    }

    @MainActor
    func makeLessonsViewModel() -> LessonSessionViewModel {
        return base.makeLessonsViewModel()
    }

    @MainActor
    func makeLessonContentReplayViewModel(
        request: LessonContentReplayRequest
    ) -> LessonSessionViewModel {
        return base.makeLessonContentReplayViewModel(request: request)
    }

    @MainActor
    func restoredLessonContentReplaySubjectID(orderedSubjectIDs: [Int]) -> Int? {
        base.restoredLessonContentReplaySubjectID(orderedSubjectIDs: orderedSubjectIDs)
    }

    @MainActor
    func saveLessonContentReplayPosition(
        subjectID: Int?,
        orderedSubjectIDs: [Int]
    ) {
        base.saveLessonContentReplayPosition(
            subjectID: subjectID,
            orderedSubjectIDs: orderedSubjectIDs
        )
    }

    @MainActor
    func makeProgressOverviewViewModel() -> ProgressOverviewViewModel {
        return base.makeProgressOverviewViewModel()
    }

    @MainActor
    func makeSettingsHubViewModel() -> SettingsHubViewModel {
        return base.makeSettingsHubViewModel()
    }

    @MainActor
    func currentSettingsEntitlementSourceState() -> WaniKaniEntitlementSourceState? {
        base.currentSettingsEntitlementSourceState()
    }

    @MainActor
    func makeExtraStudyViewModel() -> ExtraStudyViewModel {
        return base.makeExtraStudyViewModel()
    }

    @MainActor
    func makeSubjectCatalogViewModel() -> SubjectCatalogViewModel {
        return base.makeSubjectCatalogViewModel()
    }

    @MainActor
    func makeSubjectSearchViewModel() -> SubjectSearchViewModel {
        return base.makeSubjectSearchViewModel()
    }

    @MainActor
    func makeSubjectDetailViewModel(subjectID: Int) -> SubjectDetailViewModel {
        return base.makeSubjectDetailViewModel(subjectID: subjectID)
    }

    @MainActor
    func makeCommunityRepository() -> CommunityRepositoryProtocol {
        return base.makeCommunityRepository()
    }

    @MainActor
    func makeCommunityViewModel() -> CommunityHubViewModel {
        return base.makeCommunityViewModel()
    }

    @MainActor
    func makeCommunitySessionViewModel() -> CommunitySessionViewModel {
        return base.makeCommunitySessionViewModel()
    }

    @MainActor
    func handleCommunityAuthorizationBoundary(
        _ intent: CommunityAuthorizationBoundaryIntent
    ) {
        base.handleCommunityAuthorizationBoundary(intent)
    }

    @MainActor
    func handleCommunityRevocationBoundary(
        _ intent: CommunityRevocationBoundaryIntent
    ) {
        base.handleCommunityRevocationBoundary(intent)
    }

    @MainActor
    func makeReviewPresentationDependencies() -> ReviewPresentationDependencies {
        return base.makeReviewPresentationDependencies()
    }

    @MainActor
    func makeAudioPlaybackService() -> AudioPlaybackService {
        return base.makeAudioPlaybackService()
    }

    @MainActor
    func makeExternalEffectsNetworkClient() -> NetworkClient {
        return base.makeExternalEffectsNetworkClient()
    }
}

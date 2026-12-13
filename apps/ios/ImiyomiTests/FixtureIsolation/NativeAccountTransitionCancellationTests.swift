import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
extension NativeAccountTransitionBoundaryTests {
    @Test(arguments: [false, true])
    func cancelledHeldDrainCannotConsumeNextVerifiedAttempt(dismissesForm: Bool) async throws {
        let runID = "native-account-cancel-reconnect-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let context = try await heldFixture(runID: runID)
        let auth = context.runtime.authentication
        defer { context.lifecycle.release(context.lease) }
        let originalToken = auth.apiToken
        let revision = auth.accountRevision
        let coordinator = auth.signInCoordinator(validator: context.runtime.tokenValidator)
        var firstBoundaryReturned = false
        var secondBoundaryEntered = false
        var firstCommits = 0
        var secondCommits = 0
        coordinator.replaceToken(with: "fixture-cancelled-token")
        let first = heldSubmission(coordinator, auth: auth,
                                   onCommit: { firstCommits += 1 },
                                   onReturn: { firstBoundaryReturned = true })
        defer { first.cancel() }
        await waitUntil { context.original.viewModel.areAccountEffectsClosed }
        #expect(context.original.effectSnapshot.activeEffects[.submission] == 1)
        // Mirrors task cancellation plus immediate draft invalidation in the form.
        first.cancel()
        if dismissesForm { coordinator.dismiss() } else { coordinator.cancelVerification() }
        #expect(coordinator.draft.token.isEmpty)
        #expect(coordinator.isSubmitting == false)
        #expect(auth.apiToken == originalToken)
        #expect(auth.accountRevision == revision)
        #expect(auth.signInCoordinator(validator: context.runtime.tokenValidator) === coordinator)

        coordinator.replaceToken(with: "fixture-next-token")
        let second = Task { @MainActor in
            #expect(await coordinator.submit() == nil)
            #expect(coordinator.needsReplacementConfirmation)
            return await coordinator.confirmReplacement { transaction in
                // Validation has finished while the cancelled native drain is still held.
                secondBoundaryEntered = true
                return await auth.performAccountTransition {
                    #expect(firstBoundaryReturned)
                    #expect(context.effects.activeScope !== context.original)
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
        #expect(context.effects.activeScope === context.original)
        context.lifecycle.release(context.lease)

        #expect(await first.value == nil)
        #expect(await second.value == .authenticated(accountChanged: true))
        #expect(firstCommits == 0)
        #expect(secondCommits == 1)
        assertReconnected(context, coordinator, revision: revision)
    }

    @Test(arguments: [false, true])
    func queuedTransitionRechecksCancellationAndAccountRevision(changesAccount: Bool) async throws {
        let runID = "native-account-queued-invalidation-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let context = try await heldFixture(runID: runID)
        let auth = context.runtime.authentication
        defer { context.lifecycle.release(context.lease) }
        var commits = 0
        var secondEntered = false
        let first = Task { @MainActor in
            await auth.performAccountTransition { nil }
        }
        defer { first.cancel() }
        await waitUntil { context.original.viewModel.areAccountEffectsClosed }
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
        context.lifecycle.release(context.lease)
        #expect(await first.value == nil)
        #expect(await second.value == nil)
        #expect(commits == 0)
        #expect(auth.apiToken == tokenAfterInvalidation)
        #expect(auth.accountRevision == revisionAfterInvalidation)
        if changesAccount {
            #expect(context.effects.activeScope == nil)
        } else {
            #expect(context.effects.activeScope !== context.original)
            #expect(context.effects.activeScope?.viewModel.areAccountEffectsClosed == false)
        }
        // A cancelled/stale queued owner must release its slot for a fresh request.
        let next = await auth.performAccountTransition {
            commits += 1
            return auth.login(apiKey: "fixture-fresh-token")
        }
        #expect(next == .authenticated(accountChanged: !changesAccount))
        #expect(commits == 1)
        #expect(auth.accountRevision == revisionAfterInvalidation + (changesAccount ? 0 : 1))
        #expect(auth.isAuthenticated && auth.apiToken == "fixture-fresh-token")
        #expect(context.runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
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

    private func heldSubmission(
        _ coordinator: AuthenticationSignInCoordinator,
        auth: AppAuthenticationSession,
        onCommit: @escaping @MainActor () -> Void,
        onReturn: @escaping @MainActor () -> Void
    ) -> Task<AuthenticationTransactionResult?, Never> {
        Task { @MainActor in
            #expect(await coordinator.submit() == nil)
            #expect(coordinator.needsReplacementConfirmation)
            return await coordinator.confirmReplacement { transaction in
                let result = await auth.performAccountTransition {
                    onCommit()
                    return transaction()
                }
                onReturn()
                return result
            }
        }
    }

    private func heldFixture(runID: String) async throws -> NativeHeldAccountFixture {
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
        return NativeHeldAccountFixture(
            runtime: runtime, effects: effects, original: original, lifecycle: lifecycle, lease: lease
        )
    }

    private func assertReconnected(
        _ context: NativeHeldAccountFixture,
        _ coordinator: AuthenticationSignInCoordinator,
        revision: Int
    ) {
        let auth = context.runtime.authentication
        let effects = context.effects
        let original = context.original
        let runtime = context.runtime
        #expect(auth.apiToken == "fixture-next-token")
        #expect(auth.accountRevision == revision + 1)
        #expect(original.effectSnapshot.isDrained)
        #expect(effects.activeScope == nil)
        #expect(coordinator.isSubmitting == false)
        #expect(coordinator.draft.verificationError == nil)
        #expect(coordinator.recoveryPresentation == nil)
        #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
    }
}

@MainActor
private struct NativeHeldAccountFixture {
    let runtime: RootAppRuntime
    let effects: RootReviewAccountEffectCoordinator
    let original: RootReviewAccountEffectScope
    let lifecycle: ReviewSessionEffectLifecycle
    let lease: ReviewSessionEffectLifecycle.Lease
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

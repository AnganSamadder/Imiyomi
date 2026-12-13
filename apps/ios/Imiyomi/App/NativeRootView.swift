import Network
import SwiftUI
import UIKit
import WaniKaniCore

struct NativeRootView: View {
    private struct AccountTaskID: Equatable {
        let isAuthenticated: Bool
        let revision: Int
        let needsRecovery: Bool
    }

    private struct ReviewConnectionTaskID: Equatable {
        let revision: Int
        let generation: ReviewSessionEffectGeneration?
        let inOfflineReviews: Bool
    }

    @ObservedObject private var authSession: AppAuthenticationSession
    @StateObject private var offlineReferenceBrowser: OfflineReferenceBrowserModel
    @StateObject private var signOutRecoveryController: RootSignOutRecoveryController
    @StateObject private var reviewEffectCoordinator: RootReviewAccountEffectCoordinator
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @ObservedObject private var themeController: ThemeController
    @State private var sceneScheme: ColorScheme?
    @ObservedObject private var subjectNavigationCoordinator: SubjectNavigationRestorationCoordinator
    private let runtime: RootAppRuntime
    @State private var bootstrapState: BootstrapState = .idle
    @State private var showsFirstLaunchOnboarding: Bool
    @State private var subjectNavigationActivation: SubjectNavigationActivation?
    @State private var activatedSubjectAccountScope: String?
    @State private var subjectNavigationRecoveryMessage: String?
    @State private var isPreparingSignOut = false
    @State private var reviewEffectPreparationMessage: String?
    @State private var offlineReviewAdmissionMessage: String?
    @State private var offlineReviewReconnectFailure: String?
    @State private var reviewNetworkReachable = false
    @State private var observedOfflineReviewOutage = false
    @State private var isReconnectingOfflineReviews = false
    @State private var bootstrapAttempt: UUID?
    @State private var preparedAccountRevision: Int?

    private var effectiveScheme: ColorScheme {
        themeController.preferredColorScheme ?? sceneScheme ?? colorScheme
    }

    private enum BootstrapState: Equatable {
        case idle
        case syncing(String)
        case ready
        case cached(CachedReadOnlyAccountSnapshot, CachedContinuationRootPresentation)
        case offlineReviews
        case failed(RootBootstrapFailure, CachedContinuationRootPresentation?)

    }

    @MainActor
    init(runtime: RootAppRuntime) {
        self.runtime = runtime
        _authSession = ObservedObject(wrappedValue: runtime.authentication)
        let authentication = runtime.authentication
        _offlineReferenceBrowser = StateObject(wrappedValue: OfflineReferenceBrowserModel(
            access: runtime.offlineReferenceBrowserAccess,
            accountScope: runtime.subjectNavigationAccountScope,
            accountRevision: { authentication.accountRevision },
            navigation: runtime.subjectNavigationCoordinator
        ))
        _signOutRecoveryController = StateObject(
            wrappedValue: RootSignOutRecoveryController(
                authentication: runtime.authentication,
                pendingIntentStore: runtime.pendingAuthenticationIntentStore
            )
        )
        _reviewEffectCoordinator = StateObject(
            wrappedValue: runtime.reviewEffectCoordinator
        )
        _themeController = ObservedObject(wrappedValue: runtime.themeController)
        _subjectNavigationCoordinator = ObservedObject(
            wrappedValue: runtime.subjectNavigationCoordinator
        )
        _showsFirstLaunchOnboarding = State(
            initialValue: runtime.onboardingProgressStore.loadSnapshot()?.firstLaunchOutcome == nil
        )
    }

    var body: some View {
        Group {
            if authSession.needsAccountRecovery {
                NavigationStack {
                    AuthTokenView(authSession: authSession, tokenValidator: runtime.tokenValidator)
                }
            } else if authSession.isAuthenticated {
                authenticatedRoot
            } else if reviewEffectCoordinator.activeScope != nil {
                closingAccountView
            } else {
                NavigationStack {
                    authenticationView
                }
            }
        }
        // Propagate live scene changes to the palette without pinning the window
        // to the last observed System value. Only explicit modes override UIKit.
        .environment(\.colorScheme, effectiveScheme)
        .background(SceneAppearanceReader(scheme: $sceneScheme))
        .preferredColorScheme(themeController.preferredColorScheme)
        .buttonBorderShape(.roundedRectangle(radius: AppTheme.cardRadius))
        .environment(\.appColorTheme, themeController.colorTheme)
        .tint(themeController.colorTheme.palette(
            for: effectiveScheme,
            contrast: colorSchemeContrast
        ).accent)
        .transformEnvironment(\.secureExternalHandoffURLResolver) { resolveURL in
            guard runtime.fixtureExternalHandoffDisposition == .rejected else { return }
            resolveURL = { _ in URL(string: "https://rejected.invalid/") }
        }
        .transformEnvironment(\.openURL) { openURL in
            guard let isolation = runtime.fixtureIsolation,
                  let disposition = runtime.fixtureExternalHandoffDisposition else { return }
            openURL = OpenURLAction { url in
                precondition(
                    disposition != .rejected,
                    "Rejected fixture handoffs must fail before the opener is invoked."
                )
                isolation.recordEvent(FixtureIsolationEvent(
                    kind: .externalHandoffDenied,
                    resource: url.absoluteString
                ))
                return disposition == .discarded ? .discarded : .handled
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else {
                reviewEffectCoordinator.activeScope?.viewModel.updateOfflineSyncConnection(reachable: false)
                return
            }
            if bootstrapState != .offlineReviews {
                Task { await runtime.container.studyReminders?.foreground() }
            }
        }
        .onOpenURL(perform: receiveSubjectNavigationURL)
        .onContinueUserActivity(SubjectNavigationActivityParser.activityType) {
            receiveSubjectNavigationActivity($0)
        }
        .onContinueUserActivity(SubjectNavigationActivityParser.universalLinkActivityType) {
            receiveSubjectNavigationActivity($0)
        }
        .alert(
            "Unable to Open Subject",
            isPresented: Binding(
                get: { subjectNavigationRecoveryMessage != nil },
                set: { isPresented in
                    if !isPresented { subjectNavigationRecoveryMessage = nil }
                }
            )
        ) {
            Button("OK") { subjectNavigationRecoveryMessage = nil }
        } message: {
            Text(subjectNavigationRecoveryMessage ?? "The route could not be opened.")
        }
        .alert("Offline reviews unavailable", isPresented: Binding(
            get: { bootstrapState == .ready && offlineReviewAdmissionMessage != nil },
            set: { if !$0 { offlineReviewAdmissionMessage = nil } }
        )) {
            Button("OK") { offlineReviewAdmissionMessage = nil }
        } message: {
            Text(offlineReviewAdmissionMessage ?? "Reconnect to WaniKani to prepare offline reviews.")
        }
        .alert(
            signOutRecoveryController.presentation?.title ?? "Couldn’t Sign Out",
            isPresented: Binding(
                get: { signOutRecoveryController.presentation != nil },
                set: { isPresented in
                    signOutRecoveryController.updateAlertVisibility(isPresented)
                }
            )
        ) {
            Button(
                signOutRecoveryController.presentation?.retryTitle ?? "Retry Sign Out"
            ) {
                retrySignOut()
            }
            Button("Cancel", role: .cancel) {
                signOutRecoveryController.cancel()
            }
        } message: {
            Text(
                signOutRecoveryController.presentation?.message
                    ?? "The local sign-out transaction did not finish."
            )
        }
        .alert(
            "Couldn’t Prepare Sign Out",
            isPresented: Binding(
                get: { reviewEffectPreparationMessage != nil },
                set: { isPresented in
                    if !isPresented { reviewEffectPreparationMessage = nil }
                }
            )
        ) {
            Button("OK") { reviewEffectPreparationMessage = nil }
        } message: {
            Text(
                reviewEffectPreparationMessage
                    ?? "The active study work could not be closed safely. Please try again."
            )
        }
        .task(id: reviewConnectionTaskID) {
            if let id = reviewConnectionTaskID { await monitorReviewConnection(id: id) }
        }
        .task(
            id: AccountTaskID(
                isAuthenticated: authSession.isAuthenticated,
                revision: authSession.accountRevision,
                needsRecovery: authSession.needsAccountRecovery
            )
        ) {
            runtime.container.studyReminders?.invalidateAccount()
            offlineReferenceBrowser.invalidateAccount()
            bootstrapAttempt = nil
            preparedAccountRevision = nil
            reviewNetworkReachable = false
            offlineReviewReconnectFailure = nil
            suspendSubjectNavigation()
            guard !authSession.needsAccountRecovery else {
                bootstrapState = .idle
                return
            }
            if authSession.isAuthenticated {
                bootstrapState = .idle
                await bootstrapIfNeeded()
            } else {
                await reviewEffectCoordinator.cancelAndClearAccountScope()
                if activatedSubjectAccountScope != nil {
                    subjectNavigationCoordinator.clearActiveAccount()
                    subjectNavigationActivation = nil
                    activatedSubjectAccountScope = nil
                }
                bootstrapState = .idle
            }
        }
    }

    @ViewBuilder
    private var authenticationView: some View {
        if showsFirstLaunchOnboarding {
            OnboardingFlowView(
                entryPoint: .firstLaunch,
                progressStore: runtime.onboardingProgressStore
            ) { exit in
                switch exit {
                case .completed, .skipped:
                    showsFirstLaunchOnboarding = false
                case .dismissed:
                    break
                }
            }
        } else {
            AuthTokenView(
                authSession: authSession,
                tokenValidator: runtime.tokenValidator,
                focusTokenFieldOnAppear: runtime.fixtureAuthenticationState == .tokenEntry
            )
        }
    }

    private var closingAccountView: some View {
        NavigationStack {
            AppScreen(title: "Closing Account", subtitle: "Finishing local Review work") {
                AppCard {
                    ProgressView()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("Waiting for active Review work to finish safely…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityIdentifier("account-review-effect-drain")
    }

    @ViewBuilder
    private var authenticatedRoot: some View {
        switch bootstrapState {
        case .ready:
            if preparedAccountRevision == authSession.accountRevision,
               reviewEffectCoordinator.isActiveAccount(revision: authSession.accountRevision) {
            RootAppFlowView(
                container: appContainer,
                initialTab: startupPolicy.initialTab,
                initialLessonContentReplayRequest: runtime.initialLessonContentReplayRequest,
                initialLessonPronunciationVerificationScenario:
                    runtime.initialLessonPronunciationVerificationScenario,
                shouldPrefetchQueues: startupPolicy.shouldPrefetchQueues,
                themeController: themeController,
                authSession: authSession,
                tokenValidator: runtime.tokenValidator,
                onboardingProgressStore: runtime.onboardingProgressStore,
                subjectNavigationCoordinator: subjectNavigationCoordinator,
                subjectNavigationActivation: subjectNavigationActivation,
                subjectNavigationCandidates: runtime.subjectNavigationCandidates,
                onSubjectNavigationFailure: { subjectNavigationRecoveryMessage = $0 },
                reviewEffectCoordinator: reviewEffectCoordinator,
                notificationSettingsRecoveryRecorder:
                    runtime.notificationSettingsRecoveryRecorder,
                fixtureManualLoadingController: runtime.fixtureManualLoadingController,
                onSignOut: signOut,
                onRetrySync: {
                    await bootstrapIfNeeded(force: true)
                },
                onReviewOffline: runtime.permitsOfflineReviews ? openOfflineReviews : nil
            )
            .id(authSession.accountRevision)
            } else {
                closingAccountView
            }
        case .cached(let snapshot, _):
            if preparedAccountRevision == authSession.accountRevision {
            OfflineReferenceBrowserView(
                model: offlineReferenceBrowser, preview: snapshot,
                onRetrySync: retrySynchronization, onSignOut: signOut
            )
            } else {
                closingAccountView
            }
        case .offlineReviews:
            if preparedAccountRevision == authSession.accountRevision,
               let scope = reviewEffectCoordinator.activeScope {
                NavigationStack {
                    ReviewSessionView(
                        windowMidX: nil, viewModel: scope.viewModel,
                        presentationDependencies: appContainer.makeReviewPresentationDependencies(),
                        onNavigateToTab: { _ in closeOfflineReviews() }
                    )
                    .disabled(isReconnectingOfflineReviews)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            OfflineReviewToolbarButton(
                                viewModel: scope.viewModel, isReconnecting: isReconnectingOfflineReviews,
                                title: "Reconnect", identifier: "review-offline-reconnect"
                            ) { Task { await reconnectOfflineReviews() } }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            OfflineReviewToolbarButton(
                                viewModel: scope.viewModel, isReconnecting: isReconnectingOfflineReviews,
                                title: "Close", identifier: "review-offline-close", action: closeOfflineReviews
                            )
                        }
                    }
                }
                .alert("Couldn’t reconnect", isPresented: Binding(
                    get: { offlineReviewReconnectFailure != nil },
                    set: { if !$0 { offlineReviewReconnectFailure = nil } }
                )) {
                    Button("Continue offline", role: .cancel) { offlineReviewReconnectFailure = nil }
                } message: {
                    Text(offlineReviewReconnectFailure ?? "Your progress is saved.")
                }
                .onReceive(scope.viewModel.$state) { state in
                    automaticReconnectIfFinished(state)
                }
                .onReceive(scope.viewModel.$isSubmitting) { submitting in
                    if !submitting { automaticReconnectIfFinished(scope.viewModel.state) }
                }
                .onReceive(scope.viewModel.$isLoadingReviewSession) { loading in
                    if !loading { automaticReconnectIfFinished(scope.viewModel.state) }
                }
            } else {
                closingAccountView
            }
        case .idle, .syncing:
            NavigationStack {
                AppScreen(title: "Preparing Your Data", subtitle: "Syncing with WaniKani") {
                    RootSyncStatusCard(message: syncStatusText)
                        .id(bootstrapAttempt)
                }
                .navigationBarTitleDisplayMode(.inline)
            }
        case .failed(let failure, let retainedPresentation):
            let recoveryPresentation = retainedPresentation ?? {
                let cachedContinuation = runtime.offlineStudyAvailability == .enabled
                    ? runtime.cachedContinuationPolicy() : .unavailable
                return CachedContinuationRootPresentation(
                    syncFailure: failure,
                    policy: cachedContinuation,
                    referenceDate: Date()
                )
            }()
            NavigationStack {
                AppScreen(title: "Sync Failed", subtitle: "Couldn’t prepare your study data") {
                    if failure.offersTokenEntry {
                        NavigationLink {
                            AuthTokenView(authSession: authSession, tokenValidator: runtime.tokenValidator)
                        } label: {
                            Label("Enter a Replacement Token", systemImage: "key.fill")
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("authentication-sync-replace-token")
                    }
                    if runtime.permitsOfflineReviews && failure.kind == .offline {
                        Button("Review offline", action: openOfflineReviews)
                            .accessibilityIdentifier("review-offline-entry")
                        if let offlineReviewAdmissionMessage {
                            Text(offlineReviewAdmissionMessage)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    CachedContinuationRecoveryView(
                        syncFailureMessage: failure.message,
                        presentation: recoveryPresentation.recovery,
                        onRetrySync: retrySynchronization,
                        onContinueWithCachedData: cachedContinuationAction(after: failure),
                        onSignOut: {
                            signOut()
                        }
                    )
                }
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func cachedContinuationAction(after failure: RootBootstrapFailure) -> (@MainActor () -> Void)? {
        guard runtime.offlineStudyAvailability == .enabled else { return nil }
        return {
            switch CachedContinuationTransitionResolver.reevaluate(
                syncFailure: failure,
                referenceDate: Date(),
                policyProvider: runtime.cachedContinuationPolicy,
                authorize: runtime.bootstrapStatus.recordCachedContinuation
            ) {
            case .unavailable(let presentation):
                bootstrapState = .failed(failure, presentation)
            case .available(let snapshot, let presentation):
                preparedAccountRevision = authSession.accountRevision
                bootstrapState = .cached(snapshot, presentation)
            }
        }
    }

    @MainActor
    private func openOfflineReviews() {
        guard runtime.permitsOfflineReviews else { return }
        do {
            let authorization = try runtime.makeOfflineReviewAuthorization()
            let revision = authSession.accountRevision
            runtime.container.studyReminders?.suspend()
            suspendSubjectNavigation()
            reviewEffectCoordinator.activateAccount(revision: revision)
            let review = reviewEffectCoordinator.activeScope?.viewModel
            let shouldSetAsideCurrentReview = bootstrapState == .ready && review?.canContinuePastUnconfirmedReview == true
            review?.updateOfflineSyncConnection(reachable: false)
            review?.setOfflineReviewAuthorization(authorization)
            preparedAccountRevision = revision
            offlineReviewAdmissionMessage = nil
            offlineReviewReconnectFailure = nil
            observedOfflineReviewOutage = !reviewNetworkReachable
            bootstrapState = .offlineReviews
            if let review {
                let finished = review.state == .complete || review.state == .empty
                Task {
                    if shouldSetAsideCurrentReview {
                        await review.continuePastUnconfirmedReview()
                    } else {
                        await review.load(restoreSavedSession: !finished)
                    }
                }
            }
        } catch {
            offlineReviewAdmissionMessage = "Connect to WaniKani to prepare offline reviews for this account."
        }
    }

    private var reviewConnectionTaskID: ReviewConnectionTaskID? {
        guard runtime.permitsOfflineReviews, authSession.isAuthenticated,
              scenePhase == .active, !isPreparingSignOut else { return nil }
        switch bootstrapState {
        case .ready, .offlineReviews, .cached: break
        case .failed(let failure, _) where failure.kind == .offline: break
        default: return nil
        }
        return ReviewConnectionTaskID(revision: authSession.accountRevision,
                                      generation: reviewEffectCoordinator.activeGeneration,
                                      inOfflineReviews: bootstrapState == .offlineReviews)
    }

    private func monitorReviewConnection(id: ReviewConnectionTaskID) async {
        if runtime.isFixture {
            if bootstrapState == .ready {
                reviewEffectCoordinator.activeScope?.viewModel.updateOfflineSyncConnection(reachable: true)
            }
            return
        }
        for await reachable in Self.networkAvailability() {
            guard !Task.isCancelled, reviewConnectionTaskID == id else { return }
            reviewNetworkReachable = reachable
            if reviewEffectCoordinator.activeScope == nil, reachable,
               (try? runtime.makeOfflineReviewAuthorization()) != nil {
                reviewEffectCoordinator.activateAccount(revision: id.revision)
            }
            guard let review = reviewEffectCoordinator.activeScope?.viewModel else { continue }
            review.updateOfflineSyncConnection(
                reachable: reachable,
                authorizeCompletionDuringOutage: bootstrapState == .ready ? runtime.makeOfflineReviewAuthorization : nil
            )
            if bootstrapState == .offlineReviews {
                if !reachable { observedOfflineReviewOutage = true }
                automaticReconnectIfFinished(review.state)
            }
        }
    }

    nonisolated private static func networkAvailability() -> AsyncStream<Bool> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in continuation.yield(path.status == .satisfied) }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "WaniKani.OfflineReviewConnection"))
        }
    }

    private func automaticReconnectIfFinished(_ state: ReviewSessionViewModel.State) {
        guard bootstrapState == .offlineReviews, observedOfflineReviewOutage, reviewNetworkReachable,
              scenePhase == .active,
              state == .complete || state == .empty else { return }
        Task { await reconnectOfflineReviews() }
    }

    private func closeOfflineReviews() {
        if reviewNetworkReachable {
            Task { await reconnectOfflineReviews() }
        } else {
            bootstrapState = .failed(.init(error: NetworkError.noConnection), nil)
        }
    }

    @MainActor
    private func reconnectOfflineReviews() async {
        guard bootstrapState == .offlineReviews, !isReconnectingOfflineReviews,
              let scope = reviewEffectCoordinator.activeScope, scope.viewModel.canReconnectOfflineReviews else { return }
        isReconnectingOfflineReviews = true
        defer { isReconnectingOfflineReviews = false }
        offlineReviewReconnectFailure = nil
        let flushed = await scope.viewModel.prepareForOfflineReconnect()
        guard !Task.isCancelled, reviewEffectCoordinator.activeScope === scope, authSession.isAuthenticated,
              scope.viewModel.canReconnectOfflineReviews else { return }
        guard flushed else {
            offlineReviewReconnectFailure = "Your answer is still open. Tap Reconnect again to retry saving it."
            return
        }
        await bootstrapIfNeeded(force: true)
    }

    private var syncStatusText: String {
        if case .syncing(let message) = bootstrapState {
            return message
        }
        return RootSyncStatus.checkingAccount
    }

    private var startupPolicy: RootAppStartupPolicy {
        runtime.startupPolicy
    }

    private var appContainer: any AppContainerProtocol { runtime.container }

    @MainActor
    private func activateSubjectNavigation() {
        guard let accountScope = runtime.subjectNavigationAccountScope() else {
            subjectNavigationRecoveryMessage =
                "Your account route could not be restored. Sign in again and retry."
            return
        }
        subjectNavigationActivation = subjectNavigationCoordinator.activate(
            accountScope: accountScope
        )
        activatedSubjectAccountScope = accountScope
    }

    @MainActor
    private func receiveSubjectNavigationURL(_ url: URL) {
        guard let intent = SubjectNavigationURLParser().parse(url) else {
            subjectNavigationRecoveryMessage =
                "This subject or search link is invalid or unsupported."
            return
        }
        if preparedAccountRevision != authSession.accountRevision { suspendSubjectNavigation() }
        subjectNavigationCoordinator.receive(intent)
    }

    @MainActor
    private func receiveSubjectNavigationActivity(_ activity: NSUserActivity) {
        guard let intent = SubjectNavigationActivityParser().parse(
            activityType: activity.activityType,
            webpageURL: activity.webpageURL,
            userInfo: activity.userInfo ?? [:]
        ) else {
            subjectNavigationRecoveryMessage =
                "This subject or search activity is invalid or unsupported."
            return
        }
        if preparedAccountRevision != authSession.accountRevision { suspendSubjectNavigation() }
        subjectNavigationCoordinator.receive(intent)
    }

    private func suspendSubjectNavigation() {
        subjectNavigationCoordinator.suspendActiveAccount()
        subjectNavigationActivation = nil
        activatedSubjectAccountScope = nil
    }

    @MainActor
    private func signOut() {
        beginSignOut(retry: false)
    }

    @MainActor
    private func retrySignOut() {
        beginSignOut(retry: true)
    }

    @MainActor
    private func beginSignOut(retry: Bool) {
        guard !isPreparingSignOut else { return }
        guard let expectedGeneration = reviewEffectCoordinator.activeGeneration else {
            // No Review factory has been admitted before successful bootstrap,
            // so startup/cached recovery has no Review effects to drain.
            let didSignOut = retry
                ? signOutRecoveryController.retry()
                : signOutRecoveryController.requestSignOut()
            if didSignOut { completeSignOutCleanup() }
            return
        }
        isPreparingSignOut = true
        reviewEffectPreparationMessage = nil

        Task { @MainActor in
            let result = await reviewEffectCoordinator.performAfterDraining(
                expectedGeneration: expectedGeneration,
                accountRevisionAfterTransition: { authSession.accountRevision }
            ) {
                retry
                    ? signOutRecoveryController.retry()
                    : signOutRecoveryController.requestSignOut()
            }
            isPreparingSignOut = false
            switch result {
            case .performed(true):
                completeSignOutCleanup()
            case .performed(false):
                break
            case .blocked:
                reviewEffectPreparationMessage =
                    "The active Review session could not be closed safely. Please try again."
            }
        }
    }

    @MainActor
    private func completeSignOutCleanup() {
        subjectNavigationCoordinator.clearActiveAccount()
        subjectNavigationActivation = nil
        activatedSubjectAccountScope = nil
    }

    @MainActor
    private func retrySynchronization() {
        let revision = authSession.accountRevision
        Task { @MainActor in
            guard authSession.isAuthenticated, authSession.accountRevision == revision else { return }
            await bootstrapIfNeeded(force: true)
        }
    }

    @MainActor
    private func bootstrapIfNeeded(force: Bool = false) async {
        guard !Task.isCancelled else { return }
        if case .syncing = bootstrapState {
            return
        }
        if !force {
            switch bootstrapState {
            case .ready, .cached, .offlineReviews:
                return
            case .idle, .syncing, .failed:
                break
            }
        }

        guard let apiToken = authSession.apiToken, !apiToken.isEmpty else {
            bootstrapState = .failed(RootBootstrapFailure(
                kind: .other,
                message: "Missing API token. Please sign in again."
            ), nil)
            return
        }

        runtime.container.studyReminders?.suspend()
        reviewEffectCoordinator.activeScope?.viewModel.updateOfflineSyncConnection(reachable: false)
        offlineReferenceBrowser.prepareForBootstrap()
        let wasReviewingOffline = bootstrapState == .offlineReviews
        bootstrapState = .syncing(RootSyncStatus.checkingAccount)
        let attempt = UUID()
        let revision = authSession.accountRevision
        bootstrapAttempt = attempt
        defer {
            if bootstrapAttempt == attempt { bootstrapAttempt = nil }
        }
        let isCurrent: @MainActor () -> Bool = {
            !Task.isCancelled && bootstrapAttempt == attempt
                && authSession.accountRevision == revision && authSession.isAuthenticated
        }

        do {
            runtime.bootstrapStatus.clear()
            try await runtime.bootstrapper.bootstrap(apiToken: apiToken) { progressText in
                guard isCurrent(), case .syncing = bootstrapState else { return }
                bootstrapState = .syncing(progressText)
            }
            guard isCurrent() else { return }
            reviewEffectCoordinator.activateAccount(revision: revision)
            if let scope = reviewEffectCoordinator.activeScope, scope.viewModel.isReviewingOffline {
                let finished = scope.viewModel.state == .complete || scope.viewModel.state == .empty
                scope.viewModel.setOfflineReviewAuthorization(nil)
                await scope.viewModel.load(restoreSavedSession: !finished)
                guard isCurrent() else { return }
            }
            offlineReferenceBrowser.leaveCachedMode()
            activateSubjectNavigation()
            preparedAccountRevision = revision
            await runtime.container.studyReminders?.bootstrapSucceeded()
            guard isCurrent() else { return }
            bootstrapState = .ready
        } catch {
            guard isCurrent() else { return }
            _ = runtime.bootstrapStatus.recordFailure(error)
            let failure = RootSyncStatus.failure(for: error)
            if wasReviewingOffline, let authorization = try? runtime.makeOfflineReviewAuthorization() {
                reviewEffectCoordinator.activeScope?.viewModel.setOfflineReviewAuthorization(authorization)
                observedOfflineReviewOutage = false
                offlineReviewReconnectFailure = "\(failure.message) Your Review progress is saved on this device."
                bootstrapState = .offlineReviews
                return
            }
            bootstrapState = .failed(failure, nil)
        }
    }
}

private struct OfflineReviewToolbarButton: View {
    @ObservedObject var viewModel: ReviewSessionViewModel
    let isReconnecting: Bool
    let title: LocalizedStringKey
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .disabled(isReconnecting || !viewModel.canReconnectOfflineReviews)
            .accessibilityIdentifier(identifier)
    }
}

#if DEBUG
struct FixtureManualLoadingControlView: View {
    @ObservedObject var controller: FixtureManualLoadingController

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            Button(controller.didRelease ? "Release Next Fixture Load" : "Release Fixture Loads") {
                Task { await controller.releaseHeldLoads() }
            }
            .appProminentButtonStyle()
            .accessibilityIdentifier("fixture-release-held-loads")
            FixturePermissionControlButton(controller: controller)
        }
        .frame(maxWidth: 280)
        .padding()
        .padding(.bottom, 80)
    }
}
#endif

/// Read the owning scene above the window's light/dark override. Keep observing
/// while an explicit mode is active so returning to System uses the latest trait.
private struct SceneAppearanceReader: UIViewRepresentable {
    @Binding var scheme: ColorScheme?

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.didChange = { scheme = $0 }
        return view
    }

    func updateUIView(_ uiView: Probe, context: Context) {}

    final class Probe: UIView {
        var didChange: ((ColorScheme?) -> Void)?
        private weak var observedScene: UIWindowScene?
        private var registration: (any UITraitChangeRegistration)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let registration { observedScene?.unregisterForTraitChanges(registration) }
            observedScene = window?.windowScene
            registration = observedScene?.registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
                [weak self] (_: UIWindowScene, _: UITraitCollection) in
                self?.refresh()
            }
            refresh()
        }

        private func refresh() {
            Task { @MainActor [weak self] in
                guard let self, let scene = observedScene else { return }
                didChange?(ColorScheme(scene.traitCollection.userInterfaceStyle))
            }
        }
    }
}

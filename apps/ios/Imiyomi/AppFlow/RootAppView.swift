import SwiftUI
import WaniKaniCore

enum CommunityBannerNavigationCatalog {
    private static let studyJournalsURL = URL(
        string: "https://community.wanikani.com/c/japanese-language/study-log/75"
    )
    private static let bookClubsURL = URL(
        string: "https://community.wanikani.com/c/japanese-language/book-clubs/73"
    )

    static func request(
        for destination: DashboardCommunityDestination,
        id: Int
    ) -> CommunityNativeNavigationRequest? {
        switch destination {
        case .forums:
            return CommunityNativeNavigationRequest(id: id, destination: .forums)
        case .studyJournals:
            return promotedRequest(
                id: id,
                kind: .studyJournals,
                url: studyJournalsURL
            )
        case .bookClubs:
            return promotedRequest(id: id, kind: .bookClubs, url: bookClubsURL)
        }
    }

    private static func promotedRequest(
        id: Int,
        kind: CommunityPromotedCategory,
        url: URL?
    ) -> CommunityNativeNavigationRequest? {
        guard let url,
              let destination = CommunityPromotedCategoryDestination(
                  kind: kind,
                  canonicalURL: url
              ) else {
            return nil
        }
        return CommunityNativeNavigationRequest(id: id, destination: .promoted(destination))
    }
}

enum UITestScenario: String, Equatable {
    case activeMidLevel
    case lessonReadingHierarchy
    case newFreeUser
    case reviewVocabulary
    case reviewSmallKana
    case reviewVerb
    case reviewSubmissionRetry
    case reviewRateLimited
    case reviewQueueRetry
    case reviewKanjiAlternatives
    case subjectRecovery
    case subjectUnavailable
    case progressRecovery
}

struct RootAppStartupPolicy: Equatable {
    let initialTab: AppRoute
    let shouldPrefetchQueues: Bool
    let usesFixtureProgressRepository: Bool
    let dashboardScenario: UITestScenario?
    let presentsLessonPronunciationReplay: Bool

    init(arguments: [String]) {
        #if DEBUG
        let isUITesting = arguments.contains("-UITesting")
        let isFixtureAccount = arguments.contains("-FixtureAccount")
        let opensProgressFixture = arguments.contains("-UITestingInitialProgress") ||
            (isFixtureAccount && arguments.contains("-FixtureInitialProgress"))
        let opensSettingsFixture = arguments.contains("-UITestingInitialSettings")
        let opensReviewsFixture = arguments.contains("-UITestingInitialReviews")
        let opensLessonsFixture = arguments.contains("-UITestingInitialLessons")
        let opensExtraStudyFixture = arguments.contains("-UITestingInitialExtraStudy")
        let opensLessonPronunciationReplay = isFixtureAccount && arguments.contains(
            "-FixtureLessonPronunciationReplay"
        )
        let scenario: UITestScenario?
        if isUITesting,
           let scenarioFlagIndex = arguments.firstIndex(of: "-UITestScenario"),
           arguments.indices.contains(scenarioFlagIndex + 1) {
            scenario = UITestScenario(rawValue: arguments[scenarioFlagIndex + 1])
        } else {
            scenario = nil
        }
        let fixtureScenario = FixtureAccountScenario.resolve(arguments: arguments)
        #else
        let isUITesting = false
        let isFixtureAccount = false
        let opensProgressFixture = false
        let opensSettingsFixture = false
        let opensReviewsFixture = false
        let opensLessonsFixture = false
        let opensExtraStudyFixture = false
        let opensLessonPronunciationReplay = false
        let scenario: UITestScenario? = nil
        let fixtureScenario: FixtureAccountScenario = .activeMidLevel
        #endif

        if opensLessonPronunciationReplay {
            initialTab = .lessons
        } else if isUITesting, opensExtraStudyFixture {
            initialTab = .extraStudy
        } else if isUITesting, opensSettingsFixture {
            initialTab = .settings
        } else if isUITesting, opensReviewsFixture {
            initialTab = .reviews
        } else if isUITesting, opensLessonsFixture {
            initialTab = .lessons
        } else if opensProgressFixture {
            initialTab = .statistics
        } else if isFixtureAccount {
            switch fixtureScenario {
            case .lessons, .interruptedSession:
                initialTab = .lessons
            case .reviews, .submissionFailsOnce, .submissionResponseLostOnce,
                 .pendingMutation, .rateLimited:
                initialTab = .reviews
            case .communitySignedOut, .communityPublicReadUnauthorized,
                 .communityLoading, .communityLoaded, .communityTopicPaged,
                 .communityEmpty,
                 .communityOffline, .communityServerError, .communityRateLimited,
                 .communityPermissionDenied, .communityMalformed:
                initialTab = .community
            default:
                initialTab = .dashboard
            }
        } else if scenario != nil {
            initialTab = .dashboard
        } else if isUITesting {
            initialTab = .settings
        } else {
            initialTab = .dashboard
        }
        shouldPrefetchQueues = !isUITesting && !isFixtureAccount && !opensProgressFixture && scenario == nil
        usesFixtureProgressRepository = opensProgressFixture
        dashboardScenario = scenario
        presentsLessonPronunciationReplay = opensLessonPronunciationReplay
    }
}

@MainActor
enum RootLessonPronunciationPresentationPolicy {
    static func scenario(
        for request: LessonContentReplayRequest?,
        selectedScenario: LessonPronunciationVerificationScenario
    ) -> LessonPronunciationVerificationScenario {
        request == nil ? .live : selectedScenario
    }
}

@MainActor
struct RootAppFlowView: View {
    @AppAppearance private var appearance
    private struct PresentedRoute: Identifiable {
        let route: AppRoute

        var id: AppRoute { route }
    }

    private struct LessonContentReplayPresentation: Identifiable {
        let id = UUID()
        let orderedSubjectIDs: [Int]
        let viewModel: LessonSessionViewModel
        let pronunciationVerificationScenario: LessonPronunciationVerificationScenario
    }

    private let container: AppContainerProtocol
    private let shouldPrefetchQueues: Bool
    private let onSignOut: @MainActor () -> Void
    private let onRetrySync: @MainActor () async -> Void
    private let onReviewOffline: (@MainActor () -> Void)?
    @ObservedObject private var themeController: ThemeController
    @ObservedObject private var authSession: AppAuthenticationSession
    @ObservedObject private var subjectNavigationCoordinator: SubjectNavigationRestorationCoordinator
    private let tokenValidator: any APITokenValidating
    private let onboardingProgressStore: OnboardingProgressStoring
    private let subjectNavigationActivation: SubjectNavigationActivation?
    private let subjectNavigationCandidates: @MainActor () -> [SubjectNavigationCandidate]
    private let onSubjectNavigationFailure: @MainActor (String) -> Void
    private let notificationSettingsRecoveryRecorder: (any NotificationSettingsRecoveryRecording)?
    private let fixtureManualLoadingController: FixtureManualLoadingController?
    @ObservedObject private var reviewEffectCoordinator: RootReviewAccountEffectCoordinator
    @StateObject private var dashboardViewModel: DashboardHomeViewModel
    @StateObject private var lessonsViewModel: LessonSessionViewModel
    @StateObject private var progressViewModel: ProgressOverviewViewModel
    @StateObject private var settingsViewModel: SettingsHubViewModel
    @StateObject private var settingsLoadTaskOwner = SettingsLoadTaskOwner()
    @StateObject private var extraStudyViewModel: ExtraStudyViewModel
    @StateObject private var subjectCatalogViewModel: SubjectCatalogViewModel
    @StateObject private var subjectSearchViewModel: SubjectSearchViewModel
    @StateObject private var community: CommunityPresentation
    @StateObject private var sharedAudioService: AudioPlaybackService
    @StateObject private var subjectNavigationProjectionOwner: SubjectNavigationProjectionOwner
    private let reviewPresentationDependencies: ReviewPresentationDependencies
    @State private var reviewWindowMidX: CGFloat?
    @State private var selectedTab: AppRoute
    @State private var presentedRoute: PresentedRoute?
    @State private var requestedProgressDestination: ProgressDestination?
    @State private var lessonContentReplayPresentation: LessonContentReplayPresentation?
    @State private var communityNavigationRequest: CommunityNativeNavigationRequest?
    @State private var nextCommunityNavigationRequestID = 0
    @State private var didPrefetchQueues = false
    @State private var subjectNavigationPath: [Int] = []
    @State private var lastProjectedSubjectNavigationState: SubjectNavigationRestorationState?
    @Environment(\.colorScheme) private var colorScheme

    init(
        container: AppContainerProtocol,
        initialTab: AppRoute = .dashboard,
        initialLessonContentReplayRequest: LessonContentReplayRequest? = nil,
        initialLessonPronunciationVerificationScenario: LessonPronunciationVerificationScenario = .live,
        shouldPrefetchQueues: Bool = true,
        themeController: ThemeController,
        authSession: AppAuthenticationSession,
        tokenValidator: any APITokenValidating,
        onboardingProgressStore: OnboardingProgressStoring,
        subjectNavigationCoordinator: SubjectNavigationRestorationCoordinator,
        subjectNavigationActivation: SubjectNavigationActivation?,
        subjectNavigationCandidates: @escaping @MainActor () -> [SubjectNavigationCandidate],
        onSubjectNavigationFailure: @escaping @MainActor (String) -> Void,
        reviewEffectCoordinator: RootReviewAccountEffectCoordinator,
        notificationSettingsRecoveryRecorder: (any NotificationSettingsRecoveryRecording)? = nil,
        fixtureManualLoadingController: FixtureManualLoadingController? = nil,
        onSignOut: @escaping @MainActor () -> Void,
        onRetrySync: @escaping @MainActor () async -> Void = {},
        onReviewOffline: (@MainActor () -> Void)? = nil
    ) {
        self.container = container
        self.shouldPrefetchQueues = shouldPrefetchQueues
        self.themeController = themeController
        self.authSession = authSession
        self.tokenValidator = tokenValidator
        self.onboardingProgressStore = onboardingProgressStore
        self.subjectNavigationCoordinator = subjectNavigationCoordinator
        self.subjectNavigationActivation = subjectNavigationActivation
        self.subjectNavigationCandidates = subjectNavigationCandidates
        self.onSubjectNavigationFailure = onSubjectNavigationFailure
        self.reviewEffectCoordinator = reviewEffectCoordinator
        self.notificationSettingsRecoveryRecorder = notificationSettingsRecoveryRecorder
        self.fixtureManualLoadingController = fixtureManualLoadingController
        self.onSignOut = onSignOut
        self.onRetrySync = onRetrySync
        self.onReviewOffline = onReviewOffline
        let initialRouteIsPrimary = container.routeCatalog.contains {
            $0.route == initialTab && $0.isPrimaryTab
        }
        _selectedTab = State(initialValue: initialRouteIsPrimary ? initialTab : .dashboard)
        _presentedRoute = State(
            initialValue: initialRouteIsPrimary ? nil : PresentedRoute(route: initialTab)
        )
        let initialPronunciationScenario = RootLessonPronunciationPresentationPolicy.scenario(
            for: initialLessonContentReplayRequest,
            selectedScenario: initialLessonPronunciationVerificationScenario
        )
        _lessonContentReplayPresentation = State(
            initialValue: initialLessonContentReplayRequest.map { request in
                LessonContentReplayPresentation(
                    orderedSubjectIDs: request.orderedSubjectIDs,
                    viewModel: container.makeLessonContentReplayViewModel(request: request),
                    pronunciationVerificationScenario: initialPronunciationScenario
                )
            }
        )
        _dashboardViewModel = StateObject(wrappedValue: container.makeDashboardViewModel())
        _lessonsViewModel = StateObject(wrappedValue: container.makeLessonsViewModel())
        _progressViewModel = StateObject(wrappedValue: container.makeProgressOverviewViewModel())
        _settingsViewModel = StateObject(wrappedValue: container.makeSettingsHubViewModel())
        _extraStudyViewModel = StateObject(wrappedValue: container.makeExtraStudyViewModel())
        _subjectCatalogViewModel = StateObject(wrappedValue: container.makeSubjectCatalogViewModel())
        _subjectSearchViewModel = StateObject(wrappedValue: container.makeSubjectSearchViewModel())
        _community = StateObject(
            wrappedValue: CommunityPresentation(mode: container.runtimeDependencyMode, initialTab: initialTab) {
                CommunityPresentation.Reader(
                    hub: container.makeCommunityViewModel(),
                    session: container.makeCommunitySessionViewModel()
                )
            }
        )
        _sharedAudioService = StateObject(wrappedValue: container.makeAudioPlaybackService())
        _subjectNavigationProjectionOwner = StateObject(
            wrappedValue: SubjectNavigationProjectionOwner()
        )
        reviewPresentationDependencies = container.makeReviewPresentationDependencies()
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(container.routeCatalog.filter(\.isPrimaryTab), id: \.route) { descriptor in
                Group {
                    if descriptor.route == .community, let reader = community.reader {
                        CommunityNavigationStack(hub: reader.hub) {
                            primaryRootView(for: descriptor.route)
                        }
                    } else {
                        NavigationStack {
                            primaryRootView(for: descriptor.route)
                        }
                    }
                }
                .toolbarBackground(appearance.screenBackground, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(colorScheme, for: .navigationBar)
                .tabItem {
                    Label(descriptor.label, systemImage: descriptor.systemImage)
                }
                .tag(descriptor.route)
            }
        }
        .background {
            // Measure outside the tab and navigation containers that reserve space for side controls.
            Color.clear
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: {
                    reviewWindowMidX = $0
                }
                .ignoresSafeArea(.container, edges: .horizontal)
        }
        .tint(appearance.accent)
        .environmentObject(sharedAudioService)
        .task(id: subjectNavigationCoordinator.state) {
            guard let state = subjectNavigationCoordinator.state,
                  state != lastProjectedSubjectNavigationState else { return }
            await applySubjectNavigation(state)
        }
        .task {
            guard shouldPrefetchQueues else { return }
            await prefetchQueuesIfNeeded()
        }
        .onChange(of: selectedTab) { oldTab, newTab in
            if oldTab == .settings, newTab != .settings {
                settingsLoadTaskOwner.cancel()
            }
        }
        .onChange(of: subjectNavigationPath) { _, path in
            persistSubjectNavigationPath(path)
        }
        .onChange(of: subjectSearchViewModel.query) { _, query in
            persistSubjectSearchRoot(query: query)
        }
        .onChange(of: subjectCatalogViewModel.selectedType) { _, _ in
            persistSubjectCatalogRoot()
        }
        .onChange(of: subjectCatalogViewModel.selectedLevel) { _, _ in
            persistSubjectCatalogRoot()
        }
        #if DEBUG
            // Keep the fixture release control off the quiz retry button above the keyboard.
            .overlay(alignment: selectedTab == .lessons ? .topTrailing : .bottomTrailing) {
                if presentedRoute == nil,
                   lessonContentReplayPresentation == nil,
                   let controller = fixtureManualLoadingController {
                    FixtureManualLoadingControlView(controller: controller)
                }
            }
        #endif
        .sheet(item: presentedRouteBinding) { destination in
            Group {
                if destination.route == .subjects || destination.route == .search {
                    NavigationStack(path: $subjectNavigationPath) {
                        presentedRouteContent(for: destination.route)
                    }
                } else if destination.route == .community, let reader = community.reader {
                    CommunityNavigationStack(hub: reader.hub) {
                        primaryRootView(
                            for: destination.route,
                            onCommunityDismiss: { presentedRoute = nil }
                        )
                    }
                } else {
                    NavigationStack {
                        presentedRouteContent(for: destination.route)
                    }
                }
            }
            .environmentObject(sharedAudioService)
            #if DEBUG
                .overlay(alignment: .bottomTrailing) {
                    if let controller = fixtureManualLoadingController {
                        FixtureManualLoadingControlView(controller: controller)
                    }
                }
            #endif
        }
        .sheet(item: $lessonContentReplayPresentation) { presentation in
            NavigationStack {
                LessonSessionView(
                    viewModel: presentation.viewModel,
                    onReturnToToday: {
                        lessonContentReplayPresentation = nil
                        returnToToday()
                    },
                    onContentReplayPositionChanged: { subjectID in
                        container.saveLessonContentReplayPosition(
                            subjectID: subjectID,
                            orderedSubjectIDs: presentation.orderedSubjectIDs
                        )
                    },
                    makeSubjectDetailViewModel: container.makeSubjectDetailViewModel,
                    pronunciationVerificationScenario:
                        presentation.pronunciationVerificationScenario
                )
            }
            .environmentObject(sharedAudioService)
            .presentationDetents([.large])
            #if DEBUG
                .overlay(alignment: .bottomTrailing) {
                    if let controller = fixtureManualLoadingController {
                        FixtureManualLoadingControlView(controller: controller)
                    }
                }
            #endif
        }
    }

    @ViewBuilder
    private func presentedRouteContent(for route: AppRoute) -> some View {
        primaryRootView(for: route)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    let close = {
                        dismissPresentedRoute(
                            for: route,
                            request: subjectDismissalRequest(for: route)
                        )
                    }
                    if route == .extraStudy {
                        Button("Done", systemImage: "xmark", action: close)
                            .labelStyle(.iconOnly)
                            .tint(Color.primary)
                            .accessibilityIdentifier("presented-route-dismiss")
                    } else {
                        Button("Done", action: close)
                            .accessibilityIdentifier("presented-route-dismiss")
                    }
                }
            }
    }

    private var presentedRouteBinding: Binding<PresentedRoute?> {
        // Capture the current transition state, not the initial sheet state.
        // SwiftUI can retain this setter after a newer explicit opening.
        let route = presentedRoute?.route
        let request = route.flatMap { subjectDismissalRequest(for: $0) }
        return Binding(
            get: { presentedRoute },
            set: { destination in
                if let destination {
                    presentedRoute = destination
                } else if let route {
                    dismissPresentedRoute(for: route, request: request)
                }
            }
        )
    }

    private func subjectDismissalRequest(for route: AppRoute) -> SubjectNavigationDismissalRequest? {
        guard route == .subjects || route == .search,
              let state = subjectNavigationCoordinator.state,
              let activation = subjectNavigationActivation else { return nil }
        return subjectNavigationCoordinator.makeDismissalRequest(
            expectedState: state, activation: activation
        )
    }

    private func dismissPresentedRoute(
        for route: AppRoute,
        request: SubjectNavigationDismissalRequest?
    ) {
        guard presentedRoute?.route == route else { return }
        if route == .subjects || route == .search {
            if let request {
                guard subjectNavigationCoordinator.dismissPresentation(request) else { return }
            } else {
                // A stale callback without an admitted request cannot dismiss
                // a route that has since acquired a durable navigation state.
                guard subjectNavigationCoordinator.state == nil else { return }
            }
            lastProjectedSubjectNavigationState = nil
        }
        presentedRoute = nil
        if route == .extraStudy {
            // Today stays mounted under the practice sheet. Re-read the saved draft on return.
            dashboardViewModel.refreshSavedExtraStudySession()
        }
    }

    private var dashboardCommunityAction: ((DashboardCommunityDestination) -> Void)? {
        guard community.reader != nil else { return nil }
        return { destination in openCommunity(destination) }
    }

    private var settingsCommunityAction: (@MainActor () -> Void)? {
        guard community.reader != nil else { return nil }
        return { navigate(to: .community) }
    }

    @ViewBuilder
    private func primaryRootView(
        for route: AppRoute,
        onCommunityDismiss: (@MainActor () -> Void)? = nil
    ) -> some View {
        switch route {
        case .dashboard:
            DashboardHomeView(
                viewModel: dashboardViewModel,
                onNavigateToTab: openDashboardRoute,
                onNavigateToProgress: { destination in
                    navigate(to: .statistics)
                    Task { @MainActor in
                        await Task.yield()
                        requestedProgressDestination = destination
                    }
                },
                onNavigateToExtraStudyMode: { mode in
                    Task { @MainActor in
                        await openExtraStudy(mode: mode)
                    }
                },
                onPresentLessonContentReplay: presentLessonContentReplay,
                onNavigateToSubject: openSubject,
                onNavigateToCommunity: dashboardCommunityAction
            )
        case .reviews:
            // SwiftUI may reevaluate this tab while the signed-out parent is
            // removing it. A drained scope must not be required or recreated.
            if let reviewScope = reviewEffectCoordinator.activeScope {
                ReviewSessionView(
                    windowMidX: reviewWindowMidX,
                    viewModel: reviewScope.viewModel,
                    presentationDependencies: reviewPresentationDependencies,
                    makeSubjectDetailViewModel: container.makeSubjectDetailViewModel,
                    historyLessonReplayRouting: ReviewHistoryLessonReplayRouting(
                        generation: reviewScope.generation,
                        isGenerationOpen: {
                            reviewEffectCoordinator.activeScope?.generation == reviewScope.generation
                                && !reviewScope.viewModel.areAccountEffectsClosed
                        },
                        makeViewModel: { request in
                            container.makeLessonContentReplayViewModel(request: request)
                        },
                        restoredSubjectID: { subjectIDs in
                            container.restoredLessonContentReplaySubjectID(orderedSubjectIDs: subjectIDs)
                        },
                        savePosition: { subjectID, subjectIDs in
                            container.saveLessonContentReplayPosition(
                                subjectID: subjectID,
                                orderedSubjectIDs: subjectIDs
                            )
                        },
                        makeSubjectDetailViewModel: container.makeSubjectDetailViewModel,
                        observeGenerationClosure: reviewScope.viewModel.observeAccountEffectClosure
                    ),
                    onNavigateToTab: { route in
                        navigate(to: route)
                    },
                    onReviewOffline: onReviewOffline
                )
                .id(reviewScope.generation.rawValue)
            } else {
                ProgressView("Closing Account")
            }
        case .lessons:
            LessonSessionView(
                viewModel: lessonsViewModel,
                onReturnToToday: { navigate(to: .dashboard) },
                isRouteActive: selectedTab == .lessons,
                makeSubjectDetailViewModel: container.makeSubjectDetailViewModel
            )
        case .statistics:
            ProgressOverviewView(
                viewModel: progressViewModel,
                makeSubjectDetailViewModel: container.makeSubjectDetailViewModel,
                onOpenSubjects: openSubjectCatalog,
                requestedDestination: $requestedProgressDestination,
                isRouteActive: selectedTab == .statistics
            )
        case .settings:
            SettingsHubView(
                viewModel: settingsViewModel,
                loadTaskOwner: settingsLoadTaskOwner,
                themeController: themeController,
                authSession: authSession,
                tokenValidator: tokenValidator,
                onboardingProgressStore: onboardingProgressStore,
                entitlementSourceState: container.currentSettingsEntitlementSourceState,
                onOpenCommunity: settingsCommunityAction,
                onSignOut: onSignOut,
                notificationSettingsRecoveryRecorder: notificationSettingsRecoveryRecorder,
                onRetrySync: onRetrySync
            )
        case .subjects:
            SubjectCatalogView(
                viewModel: subjectCatalogViewModel,
                makeDetailViewModel: container.makeSubjectDetailViewModel
            )
        case .search:
            NativeSubjectSearchView(
                viewModel: subjectSearchViewModel,
                makeDetailViewModel: container.makeSubjectDetailViewModel
            )
        case .extraStudy:
            ExtraStudyView(
                viewModel: extraStudyViewModel,
                lessonReplayRouting: lessonReplayRouting
            )
        case .community:
            if let reader = community.reader {
                CommunityHubView(
                    viewModel: reader.hub,
                    sessionViewModel: reader.session,
                    onAuthorizationBoundary: container.handleCommunityAuthorizationBoundary,
                    onRevocationBoundary: container.handleCommunityRevocationBoundary,
                    navigationRequest: communityNavigationRequest,
                    onNavigationRequestHandled: handleCommunityNavigationRequest,
                    onDismiss: onCommunityDismiss
                )
            } else {
                SecureExternalHandoffButton(destination: .community)
                    .padding()
                    .navigationTitle("Community")
            }
        }
    }

    private func openDashboardRoute(_ route: AppRoute) {
        switch route {
        case .subjects:
            openSubjectCatalog()
        case .search:
            openSubjectSearch()
        default:
            navigate(to: route)
        }
    }

    private func navigate(to route: AppRoute) {
        if container.routeCatalog.contains(where: { $0.route == route && $0.isPrimaryTab }) {
            subjectNavigationPath = []
            selectedTab = route
        } else {
            if route != .subjects && route != .search {
                subjectNavigationPath = []
            }
            presentedRoute = PresentedRoute(route: route)
        }
    }

    private var lessonReplayRouting: ExtraStudyLessonReplayRouting {
        ExtraStudyLessonReplayRouting(
            makeViewModel: { request in
                container.makeLessonContentReplayViewModel(request: request)
            },
            restoredSubjectID: { orderedSubjectIDs in
                container.restoredLessonContentReplaySubjectID(
                    orderedSubjectIDs: orderedSubjectIDs
                )
            },
            savePosition: { subjectID, orderedSubjectIDs in
                container.saveLessonContentReplayPosition(
                    subjectID: subjectID,
                    orderedSubjectIDs: orderedSubjectIDs
                )
            },
            onReturnToToday: returnToToday,
            makeSubjectDetailViewModel: container.makeSubjectDetailViewModel
        )
    }

    private func presentLessonContentReplay(_ unresolvedRequest: LessonContentReplayRequest) {
        let orderedSubjects = unresolvedRequest.orderedSubjects
        let orderedSubjectIDs = orderedSubjects.map(\.id)
        guard !orderedSubjectIDs.isEmpty else { return }
        let request = LessonContentReplayRequest(
            orderedSubjectIDs: orderedSubjectIDs,
            subjects: orderedSubjects,
            restoredSubjectID: container.restoredLessonContentReplaySubjectID(
                orderedSubjectIDs: orderedSubjectIDs
            )
        )
        lessonContentReplayPresentation = LessonContentReplayPresentation(
            orderedSubjectIDs: orderedSubjectIDs,
            viewModel: container.makeLessonContentReplayViewModel(request: request),
            pronunciationVerificationScenario: .live
        )
    }

    private func returnToToday() {
        subjectNavigationPath = []
        presentedRoute = nil
        selectedTab = .dashboard
    }

    private func openCommunity(_ destination: DashboardCommunityDestination) {
        nextCommunityNavigationRequestID += 1
        guard let request = CommunityBannerNavigationCatalog.request(
            for: destination,
            id: nextCommunityNavigationRequestID
        ) else {
            return
        }
        communityNavigationRequest = request
        navigate(to: .community)
    }

    private func handleCommunityNavigationRequest(_ id: Int) {
        guard communityNavigationRequest?.id == id else { return }
        communityNavigationRequest = nil
    }

    private func openSubjectCatalog() {
        // Explicit entry must work even when the saved navigation state is unchanged.
        presentedRoute = PresentedRoute(route: .subjects)
        subjectNavigationCoordinator.receive(
            .catalog(
                selection: SubjectCatalogNavigationSelection(
                    family: navigationFamily(for: subjectCatalogViewModel.selectedType),
                    level: subjectCatalogViewModel.selectedLevel
                )
            )
        )
    }

    private func openSubjectSearch() {
        presentedRoute = PresentedRoute(route: .search)
        subjectNavigationCoordinator.receive(.search(query: subjectSearchViewModel.query))
    }

    private func openSubject(_ subject: SubjectSnapshot) {
        guard let candidate = SubjectNavigationCandidate(
            id: subject.id,
            object: subject.object,
            slug: subject.slug
        ) else {
            openSubjectCatalog()
            return
        }
        subjectNavigationCoordinator.receive(
            .catalog(
                selection: SubjectCatalogNavigationSelection(
                    family: candidate.family,
                    level: subject.level
                )
            )
        )
        subjectNavigationCoordinator.receive(
            .subject(
                SubjectNavigationReference(
                    family: candidate.family,
                    identifier: .id(candidate.id)
                )
            )
        )
    }

    @MainActor
    private func applySubjectNavigation(_ state: SubjectNavigationRestorationState) async {
        let ticket = subjectNavigationProjectionOwner.begin(state)
        defer { subjectNavigationProjectionOwner.finish(ticket) }

        let projection = SubjectNavigationReferenceResolver().project(
            state,
            among: subjectNavigationCandidates()
        )
        switch projection.root {
        case .catalog(let selection):
            subjectCatalogViewModel.selectedType = catalogType(for: selection.family)
            let level = selection.level ?? 1
            subjectCatalogViewModel.selectedLevel = level
            presentedRoute = PresentedRoute(route: .subjects)
            await subjectCatalogViewModel.load(level: level)
        case .search(let query):
            presentedRoute = PresentedRoute(route: .search)
            if subjectSearchViewModel.recoverySnapshot?.query != query {
                await subjectSearchViewModel.searchImmediately(query: query)
            }
        }

        guard !Task.isCancelled,
              subjectNavigationProjectionOwner.isCurrent(
                  ticket,
                  coordinatorState: subjectNavigationCoordinator.state
              ) else { return }
        await Task.yield()
        guard !Task.isCancelled,
              subjectNavigationProjectionOwner.isCurrent(
                  ticket,
                  coordinatorState: subjectNavigationCoordinator.state
              ) else { return }
        subjectNavigationPath = projection.presentedSubjectID.map { [$0] } ?? []
        lastProjectedSubjectNavigationState = state
        if projection.unresolvedSubject != nil {
            onSubjectNavigationFailure(
                "That subject is not available in the synchronized catalog. The original list or search has been restored."
            )
        }
    }

    private func catalogType(
        for family: SubjectNavigationFamily?
    ) -> SubjectCatalogViewModel.SubjectType {
        switch family {
        case .radical: .radical
        case .kanji: .kanji
        case .vocabulary: .vocabulary
        case nil: .all
        }
    }

    private func navigationFamily(
        for type: SubjectCatalogViewModel.SubjectType
    ) -> SubjectNavigationFamily? {
        switch type {
        case .radical: .radical
        case .kanji: .kanji
        case .vocabulary: .vocabulary
        case .all: nil
        }
    }

    private func persistSubjectNavigationPath(_ path: [Int]) {
        guard !subjectNavigationProjectionOwner.hasActiveProjection,
              let activation = subjectNavigationActivation,
              let state = subjectNavigationCoordinator.state else { return }
        let presentedSubject = path.last.flatMap { subjectReference(for: $0) }
        persistSubjectNavigationState(
            SubjectNavigationRestorationState(
                root: state.root,
                presentedSubject: presentedSubject
            ),
            activation: activation
        )
    }

    private func persistSubjectSearchRoot(query: String) {
        guard !subjectNavigationProjectionOwner.hasActiveProjection,
              presentedRoute?.route == .search,
              let activation = subjectNavigationActivation else { return }
        persistSubjectNavigationState(
            SubjectNavigationRestorationState(
                root: .search(query: query),
                presentedSubject: subjectNavigationPath.last.flatMap { subjectReference(for: $0) }
            ),
            activation: activation
        )
    }

    private func persistSubjectCatalogRoot() {
        guard !subjectNavigationProjectionOwner.hasActiveProjection,
              presentedRoute?.route == .subjects,
              let activation = subjectNavigationActivation else { return }
        persistSubjectNavigationState(
            SubjectNavigationRestorationState(
                root: .catalog(
                    selection: SubjectCatalogNavigationSelection(
                        family: navigationFamily(for: subjectCatalogViewModel.selectedType),
                        level: subjectCatalogViewModel.selectedLevel
                    )
                ),
                presentedSubject: subjectNavigationPath.last.flatMap { subjectReference(for: $0) }
            ),
            activation: activation
        )
    }

    private func persistSubjectNavigationState(
        _ state: SubjectNavigationRestorationState,
        activation: SubjectNavigationActivation
    ) {
        lastProjectedSubjectNavigationState = state
        subjectNavigationCoordinator.update(state, activation: activation)
    }

    private func subjectReference(for subjectID: Int) -> SubjectNavigationReference? {
        guard let candidate = subjectNavigationCandidates().first(where: { $0.id == subjectID })
        else { return nil }
        return SubjectNavigationReference(family: candidate.family, identifier: .id(subjectID))
    }

    @MainActor
    private func openExtraStudy(mode: ExtraStudyMode) async {
        switch await extraStudyViewModel.prepareForDirectNavigation(to: mode) {
        case .resumedExistingSession, .startedRequestedMode, .unavailable, .failed:
            navigate(to: .extraStudy)
        }
    }

    private func prefetchQueuesIfNeeded() async {
        guard !didPrefetchQueues,
              !Task.isCancelled,
              let reviewScope = reviewEffectCoordinator.activeScope else { return }
        didPrefetchQueues = true

        async let reviewsPrefetch: Void = reviewScope.viewModel.prefetchIfNeeded()
        async let lessonsPrefetch: Void = lessonsViewModel.prefetchIfNeeded()
        _ = await (reviewsPrefetch, lessonsPrefetch)
    }

}

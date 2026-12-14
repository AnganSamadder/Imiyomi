import Foundation
import WaniKaniCore

/// One lifetime, one set of examples. None of the app's signed-in dependencies are used here.
@MainActor
final class SampleAccountContainer: AppContainerProtocol {
    nonisolated let routeCatalog = AppRouteCatalog.all
    nonisolated let runtimeDependencyMode = RuntimeDependencyMode.sample

    let study = SampleAccountStore()
    private lazy var reviews = SampleReviewRepository(store: study)
    private let practice = SamplePracticeSession()
    private let community = SampleCommunityRepository()
    private let notes = SubjectStudyMaterialMutationGeneration()
    private var journals: [Int: InMemorySubjectStudyMaterialMutationStore] = [:]
    private var replayPosition: (orderedIDs: [Int], currentID: Int)?

    func makeDashboardViewModel() -> DashboardHomeViewModel {
        DashboardHomeViewModel(
            repository: study,
            lessonRepository: study,
            extraStudyRepository: study,
            savedExtraStudySessionProvider: { [practice] in
                practice.loadSession()?.savedSessionProjection
            }
        )
    }

    func makeReviewsViewModel(effectLifecycle: ReviewSessionEffectLifecycle) -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: reviews,
            subjectDetailRepository: study,
            subjectRelationsRepository: study,
            studyMaterialRepository: study,
            settingsRepository: study,
            shufflesInitialQueue: false,
            effectLifecycle: effectLifecycle,
            offlineStudyAvailability: .onlineOnly
        )
    }

    func makeLessonsViewModel() -> LessonSessionViewModel {
        LessonSessionViewModel(repository: study, studyMaterialRepository: study)
    }

    func makeLessonContentReplayViewModel(request: LessonContentReplayRequest) -> LessonSessionViewModel {
        LessonSessionViewModel(repository: study, studyMaterialRepository: study, contentReplayRequest: request)
    }

    func restoredLessonContentReplaySubjectID(orderedSubjectIDs: [Int]) -> Int? {
        replayPosition?.orderedIDs == orderedSubjectIDs ? replayPosition?.currentID : nil
    }

    func saveLessonContentReplayPosition(subjectID: Int?, orderedSubjectIDs: [Int]) {
        replayPosition = subjectID.flatMap { orderedSubjectIDs.contains($0) ? (orderedSubjectIDs, $0) : nil }
    }

    func makeExtraStudyViewModel() -> ExtraStudyViewModel {
        ExtraStudyViewModel(
            repository: study,
            settingsRepository: study,
            sessionStore: practice,
            maximumSubjectLevel: { 3 }
        )
    }

    func makeProgressOverviewViewModel() -> ProgressOverviewViewModel {
        ProgressOverviewViewModel(repository: study)
    }

    func makeSettingsHubViewModel() -> SettingsHubViewModel {
        SettingsHubViewModel(repository: study, notificationManager: SampleNotifications())
    }

    func currentSettingsEntitlementSourceState() -> WaniKaniEntitlementSourceState? { nil }

    func makeSubjectCatalogViewModel() -> SubjectCatalogViewModel {
        SubjectCatalogViewModel(repository: study)
    }

    func makeSubjectSearchViewModel() -> SubjectSearchViewModel {
        SubjectSearchViewModel(repository: study)
    }

    func makeSubjectDetailViewModel(subjectID: Int) -> SubjectDetailViewModel {
        let gateway = RepositorySubjectStudyMaterialMutationGateway(repository: study, generation: notes)
        let journal = journals[subjectID] ?? InMemorySubjectStudyMaterialMutationStore()
        journals[subjectID] = journal
        return SubjectDetailViewModel(
            subjectID: subjectID,
            repository: study,
            catalogRepository: study,
            relationsRepository: study,
            studyMaterialRepository: study,
            progressRepository: study,
            studyMaterialMutationWriter: gateway,
            studyMaterialMutationStore: journal,
            studyMaterialMutationReconciler: gateway,
            studyMaterialSaveCoordinator: notes.saveCoordinator(subjectID: subjectID)
        )
    }

    func subjectNavigationCandidates() -> [SubjectNavigationCandidate] {
        study.subjects.compactMap {
            SubjectNavigationCandidate(id: $0.id, object: $0.object, slug: $0.slug)
        }
    }

    func makeCommunityRepository() -> CommunityRepositoryProtocol { community }

    func makeCommunityViewModel() -> CommunityHubViewModel { community.makeViewModel() }

    func makeCommunitySessionViewModel() -> CommunitySessionViewModel {
        CommunitySessionViewModel(sessionStore: InMemoryCommunityAuthSessionStore())
    }

    func handleCommunityAuthorizationBoundary(_: CommunityAuthorizationBoundaryIntent) {}
    func handleCommunityRevocationBoundary(_: CommunityRevocationBoundaryIntent) {}

    func makeReviewPresentationDependencies() -> ReviewPresentationDependencies {
        ReviewPresentationDependencies(audioService: makeAudioPlaybackService(), enrichmentProvider: SampleEnrichment())
    }

    func makeAudioPlaybackService() -> AudioPlaybackService {
        AudioPlaybackService(
            requestPolicy: .denyAll,
            playerFactory: { _, _ in throw NetworkError.requestBlockedByPolicy }
        )
    }

    func makeExternalEffectsNetworkClient() -> NetworkClient { SampleAccountTransport() }

    func close() {
        notes.invalidate()
        journals.removeAll()
        practice.clearSession()
        replayPosition = nil
    }
}

struct SampleAccountTransport: NetworkClient, APITokenValidating {
    func request<T: Decodable>(_: Endpoint) async throws -> T {
        throw NetworkError.requestBlockedByPolicy
    }

    func validate(apiToken _: String) async throws {
        throw NetworkError.requestBlockedByPolicy
    }
}

@MainActor
private final class SamplePracticeSession: ExtraStudySessionStoring {
    private var progress: ExtraStudySessionSnapshot?
    func loadSession() -> ExtraStudySessionSnapshot? { progress }
    func saveSession(_ session: ExtraStudySessionSnapshot) { progress = session }
    func clearSession() { progress = nil }
}

@MainActor
private struct SampleNotifications: NotificationPermissionManaging {
    func currentState() async -> NotificationPermissionState { .notRequested }
    func requestAuthorization() async throws -> Bool { false }
    func cancelAllNotifications() {}
}

@MainActor
private final class SampleEnrichment: LinguisticEnrichmentProviding {
    func enrich(subject _: SubjectSnapshot) async -> EnrichedDetail { .empty }
}

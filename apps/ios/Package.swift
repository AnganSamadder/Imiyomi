// swift-tools-version: 6.0
import PackageDescription

// SwiftPM runs Core contracts on macOS and cannot import the iOS app, UIKit, or
// SwiftUI presentation code. Keep membership explicit: when adding a test or
// helper, list it in exactly one of these arrays after checking its dependencies.
// Xcode's canonical ImiyomiTests target still compiles the entire directory via
// project.yml (sources: [ImiyomiTests]), including every native-only file below.
let coreTestSources: [String] = [
    // FixtureIsolation
    "FixtureIsolation/HermeticFixtureLessonInitialSessionScriptTests.swift",
    "FixtureIsolation/HermeticFixtureReviewRecoveryScriptTests.swift",
    "FixtureIsolation/HermeticFixtureRootAdmissionTests.swift",
    "FixtureIsolation/HermeticFixtureScriptExecutionTests.swift",

    // FixtureSupport
    "FixtureSupport/HermeticActiveAccountFutureSubjectCatalogTests.swift",
    "FixtureSupport/HermeticEmptyQueueAccountSeedTests.swift",
    "FixtureSupport/HermeticFirstLessonsGroundContentSupplementTests.swift",
    "FixtureSupport/HermeticFirstLessonsInitialAccountSeedTests.swift",
    "FixtureSupport/HermeticFixtureAccountProjectionTests.swift",
    "FixtureSupport/HermeticFixtureAccountScenarioSelectorTests.swift",
    "FixtureSupport/HermeticHighWorkloadSubjectCatalogTests.swift",

    // Helpers
    "Helpers/JSONDecoder+WaniKani.swift",
    "Helpers/MockDashboardRepository.swift",
    "Helpers/MockLessonSessionRepository.swift",
    "Helpers/MockNetworkClient.swift",
    "Helpers/MockReviewEngineDependencies.swift",
    "Helpers/MockReviewSessionDependencies.swift",
    "Helpers/MockStudyMaterialRepository.swift",
    "Helpers/MockSubjectRepository.swift",
    "Helpers/MockUsagePatternRepository.swift",
    "Helpers/Mocks.swift",
    "Helpers/OfflineReferenceTestFiles.swift",
    "Helpers/ReminderTestFixture.swift",
    "Helpers/RepositoryReadMockClient.swift",
    "Helpers/User+Mock.swift",

    // LogicTests
    "LogicTests/AnswerCheckerContractTests.swift",
    "LogicTests/AnswerCheckerKanaTests.swift",
    "LogicTests/AnswerCheckerTests.swift",
    "LogicTests/RomajiKanaConverterTests.swift",

    // ManagersTests
    "ManagersTests/NotificationManagerTests.swift",
    "ManagersTests/StrokeOrderProviderTests.swift",
    "ManagersTests/StudyReminderCoordinatorTests.swift",
    "ManagersTests/StudyReminderPolicyTests.swift",
    "ManagersTests/SyncManagerTests.swift",

    // ModelsTests
    "ModelsTests/AssignmentReviewForecastTests.swift",
    "ModelsTests/AssignmentTests.swift",
    "ModelsTests/DashboardForecastTests.swift",
    "ModelsTests/ProgressSnapshotTests.swift",
    "ModelsTests/PronunciationAudioSelectorTests.swift",
    "ModelsTests/ResourceEnvelopeTests.swift",
    "ModelsTests/ReviewPresentationOrderTests.swift",
    "ModelsTests/ReviewTests.swift",
    "ModelsTests/SubjectDecodingTests.swift",
    "ModelsTests/SubjectSnapshotTests.swift",
    "ModelsTests/SubjectTests.swift",
    "ModelsTests/SummaryTests.swift",
    "ModelsTests/UserTests.swift",

    // NetworkingTests
    "NetworkingTests/AccountResetReadTests.swift",
    "NetworkingTests/CommunityAuthSessionStoreTests.swift",
    "NetworkingTests/CommunityRelatedTopicStatusAPIContractTests.swift",
    "NetworkingTests/CommunityRelatedTopicViewsAPIContractTests.swift",
    "NetworkingTests/CommunitySessionCoordinatorTests.swift",
    "NetworkingTests/DiscourseClientContractTests.swift",
    "NetworkingTests/NetworkClientTests.swift",
    "NetworkingTests/OfficialReadGuardTests.swift",
    "NetworkingTests/OfficialReadTests.swift",
    "NetworkingTests/OfficialUsageLoaderTests.swift",
    "NetworkingTests/ReviewSubmissionAPITests.swift",
    "NetworkingTests/StudyMaterialUpsertAPITests.swift",
    "NetworkingTests/SubjectReadTests.swift",
    "NetworkingTests/SubjectReadTransportTests.swift",
    "NetworkingTests/TokenVerificationTests.swift",
    "NetworkingTests/WaniKaniAPITests.swift",

    // PersistenceTests
    "PersistenceTests/OfflineReferenceStoreTests.swift",
    "PersistenceTests/OfflineReferenceRetentionTests.swift",
    "PersistenceTests/OfflineReferenceAdmissionTests.swift",
    "PersistenceTests/CatalogResponsivenessTests.swift",
    "PersistenceTests/PersistenceManagerTests.swift",
    "PersistenceTests/ProgressCommittedHistoryTests.swift",
    "PersistenceTests/ReviewDraftResponsivenessTests.swift",
    "PersistenceTests/ReviewRecoveryPretransportProofTests.swift",
    "PersistenceTests/ReviewRecoveryQuarantineContractTests.swift",
    "PersistenceTests/ReviewRecoveryQuarantineMockTests.swift",
    "PersistenceTests/ReviewRecoveryQuarantinePersistenceTests.swift",
    "PersistenceTests/ReviewStorageTestCase.swift",
    "PersistenceTests/SyncPersistenceTests.swift",

    // RepositoryTests
    "RepositoryTests/DashboardLocalActivityRepositoryTests.swift",
    "RepositoryTests/ExtraStudyRepositoryTests.swift",
    "RepositoryTests/LessonSessionRepositoryTests.swift",
    "RepositoryTests/PendingReviewIntervalPersistenceTests.swift",
    "RepositoryTests/ProgressLocalActivityRepositoryTests.swift",
    "RepositoryTests/ReviewAnswerPersistenceRepositoryTests.swift",
    "RepositoryTests/ReviewAnswerPersistenceRepositoryTests+SessionSize.swift",
    "RepositoryTests/ReviewHistoryRepositoryTests.swift",
    "RepositoryTests/ReviewMutationRepositoryTests.swift",
    "RepositoryTests/ReviewSessionRepositoryTests.swift",
    "RepositoryTests/StudyMaterialPreflightAccountTests.swift",
    "RepositoryTests/StudyMaterialRepositoryTests.swift",
    "RepositoryTests/SubjectBrowserRepositoryTests.swift",
    "RepositoryTests/SubjectSearchRefinementRepositoryTests.swift",
    "RepositoryTests/SubjectRepositoryTests.swift",
    "RepositoryTests/SummaryRepositoryTests.swift",
    "RepositoryTests/UsagePatternRepositoryTests.swift",

    // SearchTests
    "SearchTests/SubjectSearchMatcherTests.swift",
    "SearchTests/SubjectSearchPaginationTests.swift",
    "SearchTests/SubjectSearchModelTests.swift",
    "SearchTests/SubjectSearchRepositoryTests.swift",
    "SearchTests/SubjectSearchTestData.swift",

    // SecurityTests
    "SecurityTests/AuthenticationManagerTests.swift",
    "SecurityTests/AuthenticationRecoveryStateTests.swift",
    "SecurityTests/AuthenticationSignInCoordinatorTests.swift",
    "SecurityTests/AuthenticationTransactionBoundaryTests.swift",
    "SecurityTests/FixtureCredentialFailureTests.swift",
    "SecurityTests/KeychainWrapperTests.swift",
    "SecurityTests/SessionManagerCompositionTests.swift",

    // StorageTests
    "StorageTests/PreferencesManagerTests.swift",

    // TodayTests
    "TodayTests/SummaryReadTests.swift",
    "TodayTests/TodayCountsModelTests.swift",

    // Target root
    "ImiyomiTests.swift"
]

// Exclude the native-only files from SwiftPM to avoid unhandled-source warnings.
// These exclusions apply only to this package, never to the Xcode test target.
let nativeTestSources: [String] = [
    "FixtureIsolation/CommunityReaderFactoryTransport.swift",
    // FixtureIsolation
    "FixtureIsolation/AccountLessonBootstrapTests.swift",
    "FixtureIsolation/OfflineReferenceBrowserTests.swift",
    "FixtureIsolation/OfflineReferencePagingTests.swift",
    "FixtureIsolation/OfflineReferenceRecoveryTests.swift",
    "FixtureIsolation/OfflineReferenceNavigationTests.swift",
    "FixtureIsolation/OfflineReferenceBrowserFixtures.swift",
    "FixtureIsolation/AuthenticationFixtureRootStateTests.swift",
    "FixtureIsolation/CachedAccountStateTests.swift",
    "FixtureIsolation/CanonicalActiveAccountAdmissionTests.swift",
    "FixtureIsolation/CommonNamedAccountReaderContractTests.swift",
    "FixtureIsolation/CommunityOrdinaryBaseAccountAdmissionTests.swift",
    "FixtureIsolation/CommunityRelatedParticipantRootProfileTests.swift",
    "FixtureIsolation/CommunitySpoilerFixtureAdmissionTests.swift",
    "FixtureIsolation/CoreAccountProfileBehaviorIsolationTests.swift",
    "FixtureIsolation/FixtureActiveLessonAllowanceRestorationTests.swift",
    "FixtureIsolation/FixtureCanonicalReviewQueueBootstrapTests.swift",
    "FixtureIsolation/FixtureCanonicalReviewQueueRateLimitAdmissionTests.swift",
    "FixtureIsolation/FixtureCanonicalReviewQueueRateLimitTests.swift",
    "FixtureIsolation/FixtureCriticalAccountCoherenceTests.swift",
    "FixtureIsolation/FixtureCriticalStatisticsAdmissionTests.swift",
    "FixtureIsolation/FixtureCriticalStudyRefusalTests.swift",
    "FixtureIsolation/FixtureEmptyQueueAccountProjectionTests.swift",
    "FixtureIsolation/FixtureEmptyQueueEnvelopeLossTests.swift",
    "FixtureIsolation/FixtureEmptyQueueSeedAdmissionTests.swift",
    "FixtureIsolation/FixtureEmptyQueuesAgreementTests.swift",
    "FixtureIsolation/FixtureExtraStudyAccountTests.swift",
    "FixtureIsolation/FixtureExtraStudyAdoptionTests.swift",
    "FixtureIsolation/FixtureFirstLessonsAccountCoherenceTests.swift",
    "FixtureIsolation/FixtureInitialPassedCreditTests.swift",
    "FixtureIsolation/FixtureLessonMaterialRouteEntryTests.swift",
    "FixtureIsolation/FixtureNewUserAccountCoherenceTests.swift",
    "FixtureIsolation/FixturePassedCreditRevisionAdmissionTests.swift",
    "FixtureIsolation/FixtureProgressRetainedActivityTests.swift",
    "FixtureIsolation/FixtureStudyMaterialReaderTests.swift",
    "FixtureIsolation/FixtureStudyProfileAdmissionTests.swift",
    "FixtureIsolation/HeaderProgressFixtureRefreshTests.swift",
    "FixtureIsolation/HermeticFixturePlatformTests.swift",
    "FixtureIsolation/HermeticFixtureScriptRootAdoptionTests.swift",
    "FixtureIsolation/NativeAccountTransitionBoundaryTests.swift",
    "FixtureIsolation/NativeAccountTransitionCancellationTests.swift",
    "FixtureIsolation/ReviewArchiveFixtureCASTests.swift",
    "FixtureIsolation/ReviewBatchFixtureAdmissionTests.swift",
    "FixtureIsolation/RootFactoryScenarioIsolationTests.swift",
    "FixtureIsolation/RootSyncStatusTests.swift",
    "FixtureIsolation/SubjectAdjacentHeldRootTests.swift",

    // FixtureSupport
    "FixtureSupport/HermeticExtraStudyEligibilityTests.swift",

    // LogicTests
    "LogicTests/RomajiTextFieldCompositionTests.swift",

    // PresentationTests
    "PresentationTests/AdaptiveForegroundTests.swift",
    "PresentationTests/SubjectArtworkTests.swift",
    "PresentationTests/AppForegroundRefreshIntentTests.swift",
    "PresentationTests/AppScreenRefreshTests.swift",
    "PresentationTests/DashboardRecoveryRefreshControlTests.swift",
    "PresentationTests/JapaneseTypographyTests.swift",
    "PresentationTests/ProgressNativeRefreshControlTests.swift",
    "PresentationTests/ReviewStudyColumnTests.swift",

    // RepositoryTests
    "RepositoryTests/CommunityEditingReadbackAdmissionTests.swift",
    "RepositoryTests/CommunityEditingReadbackTests.swift",
    "RepositoryTests/CommunityParticipantAccessibilityPresentationTests.swift",
    "RepositoryTests/CommunityRelatedParticipantFixtureProfileTests.swift",
    "RepositoryTests/CommunityRelatedTopicParticipantPresentationTests.swift",
    "RepositoryTests/CommunityRelatedTopicPresentationTests.swift",
    "RepositoryTests/CommunityRelatedTopicStatusPresentationTests.swift",
    "RepositoryTests/CommunityRepositoryTests.swift",
    "RepositoryTests/CommunityRichContentTests.swift",
    "RepositoryTests/CommunitySpoilerContentTests.swift",
    "RepositoryTests/CommunitySpoilerInsertionTests.swift",

    // SecurityTests
    "SecurityTests/SecureExternalHandoffPolicyTests.swift",

    // ViewModelTests
    "ViewModelTests/RetiredDefinitionMutationSupport.swift",
    "ViewModelTests/RetiredDefinitionMutationTests.swift",
    "ViewModelTests/HistoryReplayHeldDefinitionSupport.swift",
    "ViewModelTests/ReviewHistoryDefinitionRetirementTests.swift",
    "ViewModelTests/ReviewHistoryLessonReplayLifecycleTests.swift",
    "ViewModelTests/ReviewHistoryLessonReplayTests.swift",
    "ViewModelTests/ReviewHistoryLessonReplayTestSupport.swift",
    "ViewModelTests/FixtureHistoryLessonReplayAdmissionTests.swift",
    "ViewModelTests/FixtureHistoryLessonReplayTests.swift",
    "ViewModelTests/AccountSessionCleanupTests.swift",
    "ViewModelTests/AppColorThemeTests.swift",
    "ViewModelTests/AppContainerTests.swift",
    "ViewModelTests/AppStudyReminderTests.swift",
    "ViewModelTests/AudioPlaybackServiceTests.swift",
    "ViewModelTests/AuthenticationRecoveryViewModelTests.swift",
    "ViewModelTests/CommunityAuthorizationSessionViewModelTests.swift",
    "ViewModelTests/CommunityEditingReadbackRefreshTests.swift",
    "ViewModelTests/CommunityNavigationStorageBoundaryTests.swift",
    "ViewModelTests/CommunitySessionBoundaryAvailabilityTests.swift",
    "ViewModelTests/CommunitySessionViewModelTests.swift",
    "ViewModelTests/CommunityTopicCategoryRestorationTests.swift",
    "ViewModelTests/DashboardForecastConfigurationTests.swift",
    "ViewModelTests/DashboardHomeViewModelTests.swift",
    "ViewModelTests/DashboardRefreshOwnershipTests.swift",
    "ViewModelTests/DashboardWidgetPresentationTests.swift",
    "ViewModelTests/ExtraStudyDisplayValueTests.swift",
    "ViewModelTests/ExtraStudyKanaChartTests.swift",
    "ViewModelTests/ExtraStudySavedSessionProjectionTests.swift",
    "ViewModelTests/ForecastPresentationTests.swift",
    "ViewModelTests/ImiyomiSupportInfoTests.swift",
    "ViewModelTests/LessonMaterialRouteEntryTests.swift",
    "ViewModelTests/LessonQuizReferencePresentationPolicyTests.swift",
    "ViewModelTests/LessonSessionPresentationPolicyTests.swift",
    "ViewModelTests/LessonSessionRetirementTests.swift",
    "ViewModelTests/LessonSessionViewModelTests.swift",
    "ViewModelTests/LessonStudyClockTests.swift",
    "ViewModelTests/OnboardingFlowViewModelTests.swift",
    "ViewModelTests/ProgressOverviewViewModelTests.swift",
    "ViewModelTests/ProgressRouteEntryTests.swift",
    "ViewModelTests/ReviewArchivedBoundaryTests.swift",
    "ViewModelTests/ReviewCooldownPersistenceRecoveryTests.swift",
    "ViewModelTests/ReviewDetailsPronunciationTests.swift",
    "ViewModelTests/ReviewLegacyWrapUpMigrationTests.swift",
    "ViewModelTests/ReviewRemainingQuestionCountTests.swift",
    "ViewModelTests/ReadingSubmissionTests.swift",
    "ViewModelTests/ReviewServingPolicyTests.swift",
    "ViewModelTests/ReviewSessionAccessibilityFocusPolicyTests.swift",
    "ViewModelTests/ReviewSessionCooldownIntervalRecoveryTests.swift",
    "ViewModelTests/ReviewSessionEffectLifecycleTests.swift",
    "ViewModelTests/ReviewSessionFilterTests.swift",
    "ViewModelTests/ReviewSessionIntervalRecoveryTests.swift",
    "ViewModelTests/ReviewSessionLoadRefusalTests.swift",
    "ViewModelTests/ReviewSessionPaceTests.swift",
    "ViewModelTests/ReviewSessionQueueTests.swift",
    "ViewModelTests/ReviewSessionSizeTests.swift",
    "ViewModelTests/ReviewSessionViewModelTests.swift",
    "ViewModelTests/ReviewStaleWorkRecoveryTests.swift",
    "ViewModelTests/ReviewStudyClockBoundaryTests.swift",
    "ViewModelTests/ReviewStudyMaterialConcurrencyTests.swift",
    "ViewModelTests/ReviewStudyMaterialEditorTests.swift",
    "ViewModelTests/ReviewWrapUpBatchTests.swift",
    "ViewModelTests/ReviewWrapUpRecoveryTests.swift",
    "ViewModelTests/ReviewWrapUpTransitionTests.swift",
    "ViewModelTests/RootReviewAccountEffectScopeTests.swift",
    "ViewModelTests/SettingsHubSaveStateTests.swift",
    "ViewModelTests/StudyContentPresentationTests.swift",
    "ViewModelTests/StudyHubViewModelTests.swift",
    "ViewModelTests/SubjectAdjacentLoadingTests.swift",
    "ViewModelTests/SubjectBrowserViewModelTests.swift",
    "ViewModelTests/SubjectSearchPaginationViewModelTests.swift",
    "ViewModelTests/SubjectNavigationDismissalTests.swift",
    "ViewModelTests/SubjectNavigationSuspensionTests.swift",
    "ViewModelTests/SubjectReadingPitchPresentationTests.swift",
    "ViewModelTests/ThemeControllerTests.swift",
]

let package = Package(
    name: "ImiyomiCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "ImiyomiCore", targets: ["WaniKaniCore"])],
    targets: [
        .target(
            name: "WaniKaniCore",
            path: "ImiyomiCore",
            resources: [.copy("PrivacyInfo.xcprivacy")]
        ),
        .testTarget(
            name: "ImiyomiTests",
            dependencies: ["WaniKaniCore"],
            path: "ImiyomiTests",
            exclude: nativeTestSources,
            sources: coreTestSources
        )
    ],
    swiftLanguageModes: [.v5]
)

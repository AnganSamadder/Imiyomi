// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WaniKaniCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "WaniKaniCore", targets: ["WaniKaniCore"])],
    targets: [
        .target(name: "WaniKaniCore", path: "WaniKaniCore"),
        .testTarget(
            name: "WaniKaniTests",
            dependencies: ["WaniKaniCore"],
            path: "WaniKaniTests",
            exclude: [
                "ViewModelTests/LessonSessionViewModelTests.swift",
                "ViewModelTests/AudioPlaybackServiceTests.swift",
                "ViewModelTests/LessonSessionPresentationPolicyTests.swift",
                "ViewModelTests/LessonQuizReferencePresentationPolicyTests.swift",
                "LogicTests/RomajiTextFieldCompositionTests.swift",
                "FixtureIsolation/CachedAccountStateTests.swift",
                "ViewModelTests/ReviewSessionEffectLifecycleTests.swift",
                "ViewModelTests/ForecastPresentationTests.swift",
                "ViewModelTests/ReviewSessionViewModelTests.swift",
                "ViewModelTests/ReviewDetailsPronunciationTests.swift",
                "ViewModelTests/ReviewStudyMaterialEditorTests.swift",
                "ViewModelTests/ReviewSessionQueueTests.swift",
                "ViewModelTests/ReviewServingPolicyTests.swift",
                "ViewModelTests/ReviewSessionAccessibilityFocusPolicyTests.swift",
                "ViewModelTests/ProgressOverviewViewModelTests.swift",
                "FixtureIsolation/AccountLessonBootstrapTests.swift",
                "ViewModelTests/LessonSessionRetirementTests.swift",
                "FixtureIsolation/AuthenticationFixtureRootStateTests.swift",
                "FixtureIsolation/CoreAccountProfileBehaviorIsolationTests.swift",
                "FixtureIsolation/HermeticFixturePlatformTests.swift",
                "FixtureIsolation/HermeticFixtureScriptRootAdoptionTests.swift",
                "FixtureIsolation/RootFactoryScenarioIsolationTests.swift",
                "RepositoryTests/CommunityRepositoryTests.swift",
                "RepositoryTests/CommunityRichContentTests.swift",
                "SecurityTests/SecureExternalHandoffPolicyTests.swift",
                "ViewModelTests/AppContainerTests.swift",
                "ViewModelTests/CommunityNavigationStorageBoundaryTests.swift",
                "ViewModelTests/AuthenticationRecoveryViewModelTests.swift",
                "ViewModelTests/CommunitySessionViewModelTests.swift",
                "ViewModelTests/DashboardForecastConfigurationTests.swift",
                "ViewModelTests/DashboardHomeViewModelTests.swift",
                "ViewModelTests/DashboardWidgetPresentationTests.swift",
                "ViewModelTests/ExtraStudyDisplayValueTests.swift",
                "ViewModelTests/ExtraStudySavedSessionProjectionTests.swift",
                "ViewModelTests/OnboardingFlowViewModelTests.swift",
                "ViewModelTests/ReviewsViewModelTests.swift",
                "ViewModelTests/RootReviewAccountEffectScopeTests.swift",
                "ViewModelTests/SettingsHubSaveStateTests.swift",
                "ViewModelTests/StudyHubViewModelTests.swift",
                "ViewModelTests/SubjectBrowserViewModelTests.swift",
                "ViewModelTests/ThemeControllerTests.swift"
            ]
        )
    ],
    swiftLanguageModes: [.v5]
)

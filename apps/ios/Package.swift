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
                "ViewModelTests/ReviewSessionQueueTests.swift",
                "ViewModelTests/ReviewSessionAccessibilityFocusPolicyTests.swift",
                "ViewModelTests/ProgressOverviewViewModelTests.swift",
                "FixtureIsolation/AccountLessonBootstrapTests.swift",
                "ViewModelTests/LessonSessionRetirementTests.swift"
            ]
        )
    ],
    swiftLanguageModes: [.v5]
)

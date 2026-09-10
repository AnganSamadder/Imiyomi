import XCTest
@testable import WaniKani

@MainActor
final class OnboardingFlowViewModelTests: XCTestCase {
    func test_successStories_preserveObservedOrderAttributionAndContext() {
        let stories = OnboardingFlowViewModel.successStories

        XCTAssertEqual(
            stories.map(\.id),
            [
                "andrew-eliot",
                "izzat-yuu",
                "shagun-agrawal",
                "brian-neale"
            ]
        )
        XCTAssertEqual(
            stories.map(\.attribution),
            ["Andrew Eliot", "Izzat Yuu", "Shagun Agrawal", "Brian Neale"]
        )
        XCTAssertEqual(
            stories.map(\.learnerContext),
            ["Self-learner", "Future Japanese Resident", "Self-learner", "Japan Resident"]
        )
        XCTAssertEqual(
            stories.map(\.contextLine),
            [
                "Self-learner · Boston, MA USA",
                "Future Japanese Resident · Kuala Lumpur, Malaysia",
                "Self-learner · California, USA",
                "Japan Resident · Japan"
            ]
        )
    }

    func test_successStories_preserveObservedLearningArcs() {
        let summaries = Dictionary(
            uniqueKeysWithValues: OnboardingFlowViewModel.successStories.map { ($0.id, $0.summary) }
        )

        XCTAssertTrue(summaries["andrew-eliot"]?.contains("College grammar") == true)
        XCTAssertTrue(summaries["andrew-eliot"]?.contains("cramming did not stick") == true)
        XCTAssertTrue(summaries["andrew-eliot"]?.contains("books, games, and manga") == true)
        XCTAssertTrue(summaries["izzat-yuu"]?.contains("Japanese company") == true)
        XCTAssertTrue(summaries["izzat-yuu"]?.contains("about a year") == true)
        XCTAssertTrue(summaries["izzat-yuu"]?.contains("Tokyo") == true)
        XCTAssertTrue(summaries["shagun-agrawal"]?.contains("Textbook study did not stick") == true)
        XCTAssertTrue(summaries["shagun-agrawal"]?.contains("giving up") == true)
        XCTAssertTrue(summaries["shagun-agrawal"]?.contains("SRS, leveling, and mnemonics") == true)
        XCTAssertTrue(summaries["shagun-agrawal"]?.contains("1,000+ kanji") == true)
        XCTAssertTrue(summaries["brian-neale"]?.contains("eight years in Japan") == true)
        XCTAssertTrue(summaries["brian-neale"]?.contains("January 2") == true)
        XCTAssertTrue(summaries["brian-neale"]?.contains("independence") == true)
    }

    func test_init_whenFirstLaunchDraftExists_restoresStableStep() {
        let store = InMemoryOnboardingProgressStore(
            snapshot: OnboardingProgressSnapshot(
                version: OnboardingProgressSnapshot.currentVersion,
                firstLaunchStepID: OnboardingStep.memorySystem.rawValue
            )
        )

        let viewModel = OnboardingFlowViewModel(entryPoint: .firstLaunch, progressStore: store)

        XCTAssertEqual(viewModel.currentStep, .memorySystem)
        XCTAssertEqual(viewModel.stepPosition, 2)
    }

    func test_init_whenSnapshotVersionIsUnsupported_resetsAllProgress() {
        let unsupportedSnapshot = OnboardingProgressSnapshot(
            version: OnboardingProgressSnapshot.currentVersion + 1,
            firstLaunchStepID: OnboardingStep.connectAccount.rawValue,
            settingsStepID: OnboardingStep.memorySystem.rawValue,
            firstLaunchOutcome: .completed
        )
        let store = InMemoryOnboardingProgressStore(snapshot: unsupportedSnapshot)

        let viewModel = OnboardingFlowViewModel(entryPoint: .firstLaunch, progressStore: store)

        XCTAssertEqual(viewModel.currentStep, .learningLoop)
        XCTAssertEqual(store.snapshot, .fresh)
    }

    func test_continueAndBack_whenFirstLaunch_persistCurrentStableStep() {
        let store = InMemoryOnboardingProgressStore()
        let viewModel = OnboardingFlowViewModel(entryPoint: .firstLaunch, progressStore: store)

        XCTAssertNil(viewModel.performPrimaryAction())
        XCTAssertEqual(viewModel.currentStep, .memorySystem)
        XCTAssertEqual(store.snapshot?.firstLaunchStepID, OnboardingStep.memorySystem.rawValue)

        viewModel.goBack()
        XCTAssertEqual(viewModel.currentStep, .learningLoop)
        XCTAssertEqual(store.snapshot?.firstLaunchStepID, OnboardingStep.learningLoop.rawValue)
    }

    func test_skip_whenFirstLaunch_marksSkippedAndReturnsExit() {
        let store = InMemoryOnboardingProgressStore()
        let viewModel = OnboardingFlowViewModel(entryPoint: .firstLaunch, progressStore: store)

        let exit = viewModel.skip()

        XCTAssertEqual(exit, .skipped)
        XCTAssertEqual(store.snapshot?.firstLaunchOutcome, .skipped)
        XCTAssertFalse(viewModel.canSkip)
    }

    func test_primaryAction_whenFinalFirstLaunchStep_marksCompletedAndReturnsExit() {
        let store = InMemoryOnboardingProgressStore(
            snapshot: OnboardingProgressSnapshot(
                version: OnboardingProgressSnapshot.currentVersion,
                firstLaunchStepID: OnboardingStep.connectAccount.rawValue
            )
        )
        let viewModel = OnboardingFlowViewModel(entryPoint: .firstLaunch, progressStore: store)

        let exit = viewModel.performPrimaryAction()

        XCTAssertEqual(exit, .completed)
        XCTAssertEqual(store.snapshot?.firstLaunchOutcome, .completed)
        XCTAssertEqual(viewModel.primaryActionTitle, "Done")
    }

    func test_continueAndReconstruct_whenSettingsReentry_restoresDraftWithoutChangingOutcome() {
        let store = InMemoryOnboardingProgressStore(
            snapshot: OnboardingProgressSnapshot(
                version: OnboardingProgressSnapshot.currentVersion,
                firstLaunchStepID: OnboardingStep.connectAccount.rawValue,
                firstLaunchOutcome: .completed
            )
        )
        let firstViewModel = OnboardingFlowViewModel(entryPoint: .settings, progressStore: store)

        XCTAssertNil(firstViewModel.performPrimaryAction())

        let restoredViewModel = OnboardingFlowViewModel(entryPoint: .settings, progressStore: store)

        XCTAssertEqual(restoredViewModel.currentStep, .memorySystem)
        XCTAssertFalse(restoredViewModel.canSkip)
        XCTAssertEqual(store.snapshot?.firstLaunchOutcome, .completed)
    }

    func test_done_whenSettingsReentry_clearsSettingsDraftAndPreservesFirstLaunchOutcome() {
        let store = InMemoryOnboardingProgressStore(
            snapshot: OnboardingProgressSnapshot(
                version: OnboardingProgressSnapshot.currentVersion,
                firstLaunchStepID: OnboardingStep.connectAccount.rawValue,
                settingsStepID: OnboardingStep.memorySystem.rawValue,
                firstLaunchOutcome: .completed
            )
        )
        let viewModel = OnboardingFlowViewModel(entryPoint: .settings, progressStore: store)

        let exit = viewModel.done()

        XCTAssertEqual(exit, .dismissed)
        XCTAssertNil(store.snapshot?.settingsStepID)
        XCTAssertEqual(store.snapshot?.firstLaunchOutcome, .completed)
    }

    func test_inMemoryProgressStores_doNotShareState() {
        let firstStore = InMemoryOnboardingProgressStore()
        let secondStore = InMemoryOnboardingProgressStore()
        let firstViewModel = OnboardingFlowViewModel(entryPoint: .firstLaunch, progressStore: firstStore)

        _ = firstViewModel.performPrimaryAction()

        XCTAssertEqual(firstStore.snapshot?.firstLaunchStepID, OnboardingStep.memorySystem.rawValue)
        XCTAssertNil(secondStore.snapshot)
    }
}

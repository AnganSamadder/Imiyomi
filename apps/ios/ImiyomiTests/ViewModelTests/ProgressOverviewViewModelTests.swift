import XCTest
import Testing
import SwiftUI
@testable import WaniKani
@testable import WaniKaniCore

struct ProgressCriticalItemsEmptyMessagePolicyTests {
    enum Scenario: String, CaseIterable, Sendable {
        case noStatisticsWithRetainedActivity
        case newUser
        case highPercentageStatistics
        case criticalStatistic
        case criticalStatisticWithoutSubject
    }

    @Test("Critical empty copy describes retained data without inventing measurement coverage",
          arguments: Scenario.allCases)
    func test_emptyMessage_modelStatistics_distinguishesRetainedDataAndVisibleRows(
        scenario: Scenario
    ) {
        let now = Date(timeIntervalSince1970: 1_736_956_800)
        let subject = SubjectSnapshot(
            id: 42, object: "kanji", characters: "字", slug: "synthetic-item",
            level: 1, meanings: [], readings: []
        )
        let activity: [RetainedReviewActivity] = scenario == .noStatisticsWithRetainedActivity
            ? (0..<32).map { index in
                RetainedReviewActivity(
                    assignmentID: 10, subjectID: subject.id,
                    completedAt: now.addingTimeInterval(TimeInterval(-1 - index * 60)),
                    incorrectMeaningAnswers: index.isMultiple(of: 8) ? 1 : 0,
                    incorrectReadingAnswers: 0
                )
            } : []
        let statistics: [ReviewStatisticData]
        switch scenario {
        case .noStatisticsWithRetainedActivity, .newUser:
            statistics = []
        case .highPercentageStatistics, .criticalStatistic, .criticalStatisticWithoutSubject:
            let percentage = scenario == .highPercentageStatistics ? 90 : 60
            statistics = [ReviewStatisticData(
                createdAt: now.addingTimeInterval(-86_400),
                subjectID: scenario == .criticalStatisticWithoutSubject ? 999 : subject.id,
                subjectType: .kanji,
                meaningCorrect: percentage, meaningIncorrect: 100 - percentage,
                meaningMaxStreak: 1, meaningCurrentStreak: 1,
                readingCorrect: 0, readingIncorrect: 0,
                readingMaxStreak: 0, readingCurrentStreak: 0,
                percentageCorrect: percentage, hidden: false
            )]
        }
        let snapshot = ProgressSnapshot(
            currentLevel: scenario == .newUser ? 1 : 4,
            accountStartedAt: now.addingTimeInterval(-30 * 86_400),
            subjects: scenario == .newUser ? [] : [subject], assignments: [],
            retainedReviewActivity: activity, reviewStatistics: statistics,
            lastSyncDate: now, now: now
        )

        let message = ProgressItemListEmptyMessagePolicy.message(for: .critical, snapshot: snapshot)

        #expect(snapshot.summary(for: .allTime).completed == activity.count)
        switch scenario {
        case .noStatisticsWithRetainedActivity:
            #expect(snapshot.hasReviewStatisticHistory == false)
            #expect(snapshot.summary(for: .allTime).completed == 32)
            #expect(snapshot.summary(for: .allTime).correctPercentage == 94)
            #expect(ProgressEmptyStatePresentation.showsRetainedActivity(for: snapshot))
            #expect(message == "No retained review statistics are available to identify Critical Items.")
        case .newUser:
            #expect(snapshot.hasReviewStatisticHistory == false)
            #expect(snapshot.criticalItems.isEmpty)
            #expect(ProgressEmptyStatePresentation.resolve(for: snapshot, hasCompleteStudyHistory: true)
                == .notStarted(level: 1))
            #expect(message == "No retained review statistics are available to identify Critical Items.")
        case .highPercentageStatistics, .criticalStatisticWithoutSubject:
            #expect(snapshot.hasReviewStatisticHistory)
            #expect(snapshot.criticalItems.isEmpty)
            #expect(message == "No Critical Items are available to display from retained statistics.")
        case .criticalStatistic:
            #expect(snapshot.hasReviewStatisticHistory)
            #expect(snapshot.criticalItems.map(\.id) == [subject.id])
            #expect(snapshot.criticalItems.map(\.percentageCorrect) == [60])
            #expect(message == nil, "A visible Critical Item must not acquire empty-state copy.")
        }
    }
}

@MainActor
private final class FailingProgressWidgetConfigurationStore:
    ProgressWidgetConfigurationStoring {
    private(set) var comparisons: [ProgressReviewComparison]
    private(set) var daysStudiedAppearance: ProgressDaysStudiedAppearance
    private(set) var showsBestStudyStreak: Bool
    private(set) var selectedLevel: Int?
    var shouldFail = true

    init(
        comparisons: [ProgressReviewComparison],
        daysStudiedAppearance: ProgressDaysStudiedAppearance = .default,
        showsBestStudyStreak: Bool = true,
        selectedLevel: Int? = nil
    ) {
        self.comparisons = comparisons
        self.daysStudiedAppearance = daysStudiedAppearance
        self.showsBestStudyStreak = showsBestStudyStreak
        self.selectedLevel = selectedLevel
    }

    func loadComparisons() -> [ProgressReviewComparison] {
        comparisons
    }

    func saveComparisons(_ comparisons: [ProgressReviewComparison]) throws {
        if shouldFail {
            throw CocoaError(.fileWriteUnknown)
        }
        self.comparisons = ProgressWidgetConfiguration.normalizedComparisons(comparisons)
    }

    func loadDaysStudiedAppearance() -> ProgressDaysStudiedAppearance {
        daysStudiedAppearance
    }

    func saveDaysStudiedAppearance(_ appearance: ProgressDaysStudiedAppearance) throws {
        if shouldFail {
            throw CocoaError(.fileWriteUnknown)
        }
        daysStudiedAppearance = appearance
    }

    func loadShowsBestStudyStreak() -> Bool {
        showsBestStudyStreak
    }

    func saveShowsBestStudyStreak(_ isVisible: Bool) throws {
        if shouldFail {
            throw CocoaError(.fileWriteUnknown)
        }
        showsBestStudyStreak = isVisible
    }

    func loadSelectedLevel() -> Int? {
        selectedLevel
    }

    func saveSelectedLevel(_ level: Int?) throws {
        if shouldFail {
            throw CocoaError(.fileWriteUnknown)
        }
        selectedLevel = level
    }
}

@MainActor
final class ProgressOverviewViewModelTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "ProgressOverviewViewModelTests")!
        defaults.removePersistentDomain(forName: "ProgressOverviewViewModelTests")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: "ProgressOverviewViewModelTests")
        defaults = nil
        super.tearDown()
    }

    func test_load_whenRepositorySucceeds_publishesSnapshotAndLoadedState() async {
        let repository = ProgressRepositoryMock()
        repository.snapshot = .empty
        let viewModel = ProgressOverviewViewModel(repository: repository)

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.snapshot, .empty)
        XCTAssertEqual(
            viewModel.studyStreakPresentation,
            .unavailable(
                reason: "The official API no longer returns Review history and does not expose Study Streak offerings."
            )
        )
    }

    func test_load_whenAccountHasNoActivity_preservesAccountOriginForHeatMapNavigation() async {
        let calendar = utcCalendar()
        let accountStart = date(2022, 1, 18, calendar: calendar)
        let now = date(2024, 8, 22, calendar: calendar)
        let repository = ProgressRepositoryMock()
        repository.snapshot = ProgressSnapshot(
            currentLevel: 1,
            accountStartedAt: accountStart,
            subjects: [],
            assignments: [],
            reviews: [],
            reviewStatistics: [],
            lastSyncDate: now,
            now: now,
            calendar: calendar
        )
        let viewModel = ProgressOverviewViewModel(
            repository: repository,
            calendar: calendar
        )

        await viewModel.load()

        XCTAssertEqual(
            viewModel.heatMapViewModel.availableMonths.last,
            date(2022, 1, 1, calendar: calendar)
        )
        XCTAssertEqual(
            viewModel.heatMapViewModel.availableYearPeriods,
            [.pastYear, .fixed(2024), .fixed(2023), .fixed(2022)]
        )
    }

    func test_load_whenAuthoritativeFixtureIsEmpty_exposesNewUserStudyStreakState() async {
        let calendar = utcCalendar()
        let snapshot = makeSparseProgressSnapshot(currentLevel: 1)
        let repository = ProgressRepositoryMock()
        repository.snapshot = snapshot
        let viewModel = ProgressOverviewViewModel(
            repository: repository,
            calendar: calendar,
            studyStreakHistoryCoverage: .complete(
                startedAt: snapshot.accountStartedAt ?? snapshot.referenceDate
            )
        )

        await viewModel.load()

        XCTAssertTrue(snapshot.subjects.isEmpty)
        XCTAssertTrue(snapshot.assignments.isEmpty)
        XCTAssertEqual(
            viewModel.studyStreakPresentation,
            .available(
                ProgressStudyStreakSummary(
                    currentStreak: 0,
                    bestStreak: 0,
                    todayStatus: .incomplete,
                    remainingOfferings: 2,
                    nextOfferingAt: nil
                )
            )
        )
    }

    func test_studyStreakOfferingReturnText_usesInjectedAccountTimeZone() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let instant = utc.date(from: DateComponents(
            year: 2026,
            month: 8,
            day: 28,
            hour: 1
        ))!
        let locale = Locale(identifier: "en_US_POSIX")
        let honoluluCalendar = calendar(timeZoneIdentifier: "Pacific/Honolulu")
        let honoluluViewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            calendar: honoluluCalendar,
            locale: locale
        )
        let utcViewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            calendar: utc,
            locale: locale
        )

        XCTAssertEqual(
            honoluluViewModel.studyStreakOfferingReturnText(for: instant),
            "Aug 27, 2026"
        )
        XCTAssertEqual(
            utcViewModel.studyStreakOfferingReturnText(for: instant),
            "Aug 28, 2026"
        )
    }

    func test_accountOriginText_usesInjectedAccountTimeZone() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let instant = utc.date(from: DateComponents(
            year: 2026,
            month: 8,
            day: 28,
            hour: 1
        ))!
        let locale = Locale(identifier: "en_US_POSIX")
        let honoluluViewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            calendar: calendar(timeZoneIdentifier: "Pacific/Honolulu"),
            locale: locale
        )
        let utcViewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            calendar: utc,
            locale: locale
        )

        XCTAssertEqual(honoluluViewModel.accountOriginText(for: instant), "Account created Aug 27, 2026")
        XCTAssertEqual(utcViewModel.accountOriginText(for: instant), "Account created Aug 28, 2026")
    }

    func test_studyStreakDayCountText_whenEnglish_formatsZeroSingularAndPlural() {
        let formatter = ProgressStudyStreakPresentationFormatter(
            locale: Locale(identifier: "en_US_POSIX")
        )

        XCTAssertEqual(formatter.dayCount(0), "0 days")
        XCTAssertEqual(formatter.dayCount(1), "1 day")
        XCTAssertEqual(formatter.dayCount(2), "2 days")
    }

    func test_studyStreak_whenHistoryIsUnavailable_doesNotInferOwnerState() {
        let calendar = calendar(timeZoneIdentifier: "America/New_York")
        let today = date(2026, 8, 27, calendar: calendar)

        let presentation = ProgressStudyStreakCalculator.resolve(
            activity: [today: ProgressDailyActivity(reviews: 4, lessons: 2)],
            referenceDate: today,
            calendar: calendar,
            historyCoverage: .unavailable(
                reason: "Review history and offerings are not exposed by the official API."
            )
        )

        XCTAssertEqual(
            presentation,
            .unavailable(
                reason: "Review history and offerings are not exposed by the official API."
            )
        )
    }

    func test_studyStreak_whenNoQualifyingActivity_hasZeroStreakAndTwoOfferings() {
        let calendar = calendar(timeZoneIdentifier: "America/New_York")
        let start = date(2026, 8, 20, calendar: calendar)
        let today = date(2026, 8, 27, calendar: calendar)

        let presentation = ProgressStudyStreakCalculator.resolve(
            activity: [:],
            referenceDate: today,
            calendar: calendar,
            historyCoverage: .complete(startedAt: start)
        )

        XCTAssertEqual(
            presentation,
            .available(
                ProgressStudyStreakSummary(
                    currentStreak: 0,
                    bestStreak: 0,
                    todayStatus: .incomplete,
                    remainingOfferings: 2,
                    nextOfferingAt: nil
                )
            )
        )
    }

    func test_studyStreak_whenActivityVolumeExceedsOne_countsOneQualifiedDay() {
        let calendar = calendar(timeZoneIdentifier: "America/New_York")
        let today = date(2026, 8, 27, calendar: calendar)

        let presentation = ProgressStudyStreakCalculator.resolve(
            activity: [today: ProgressDailyActivity(reviews: 52, lessons: 8)],
            referenceDate: today,
            calendar: calendar,
            historyCoverage: .complete(startedAt: today)
        )

        XCTAssertEqual(
            presentation,
            .available(
                ProgressStudyStreakSummary(
                    currentStreak: 1,
                    bestStreak: 1,
                    todayStatus: .studied,
                    remainingOfferings: 2,
                    nextOfferingAt: nil
                )
            )
        )
    }

    func test_studyStreak_whenTwoMissesAreFollowedByThirdMiss_breaksStreak() {
        let calendar = calendar(timeZoneIdentifier: "America/New_York")
        let firstDay = date(2026, 8, 1, calendar: calendar)
        let today = date(2026, 8, 5, calendar: calendar)

        let presentation = ProgressStudyStreakCalculator.resolve(
            activity: [
                firstDay: ProgressDailyActivity(reviews: 1, lessons: 0),
                today: ProgressDailyActivity(reviews: 0, lessons: 1)
            ],
            referenceDate: today,
            calendar: calendar,
            historyCoverage: .complete(startedAt: firstDay)
        )

        XCTAssertEqual(
            presentation,
            .available(
                ProgressStudyStreakSummary(
                    currentStreak: 1,
                    bestStreak: 3,
                    todayStatus: .studied,
                    remainingOfferings: 0,
                    nextOfferingAt: date(2026, 8, 9, calendar: calendar)
                )
            )
        )
    }

    func test_studyStreak_whenOfferingIsSevenDaysOld_replenishesBeforeMiss() {
        let calendar = calendar(timeZoneIdentifier: "America/New_York")
        let firstDay = date(2026, 8, 1, calendar: calendar)
        let today = date(2026, 8, 10, calendar: calendar)
        let studiedDays = [1, 3, 4, 5, 6, 7, 8, 10]
        let activity = Dictionary(uniqueKeysWithValues: studiedDays.map { day in
            (
                date(2026, 8, day, calendar: calendar),
                ProgressDailyActivity(reviews: 1, lessons: 0)
            )
        })

        let presentation = ProgressStudyStreakCalculator.resolve(
            activity: activity,
            referenceDate: today,
            calendar: calendar,
            historyCoverage: .complete(startedAt: firstDay)
        )

        XCTAssertEqual(
            presentation,
            .available(
                ProgressStudyStreakSummary(
                    currentStreak: 10,
                    bestStreak: 10,
                    todayStatus: .studied,
                    remainingOfferings: 1,
                    nextOfferingAt: date(2026, 8, 16, calendar: calendar)
                )
            )
        )
    }

    func test_studyStreak_whenTodayIsIncomplete_doesNotConsumeOrBreakUntilDayEnds() {
        let calendar = calendar(timeZoneIdentifier: "America/New_York")
        let firstDay = date(2026, 8, 1, calendar: calendar)
        let today = date(2026, 8, 4, calendar: calendar)

        let presentation = ProgressStudyStreakCalculator.resolve(
            activity: [firstDay: ProgressDailyActivity(reviews: 1, lessons: 0)],
            referenceDate: today,
            calendar: calendar,
            historyCoverage: .complete(startedAt: firstDay)
        )

        XCTAssertEqual(
            presentation,
            .available(
                ProgressStudyStreakSummary(
                    currentStreak: 3,
                    bestStreak: 3,
                    todayStatus: .incomplete,
                    remainingOfferings: 0,
                    nextOfferingAt: date(2026, 8, 9, calendar: calendar)
                )
            )
        )
    }

    func test_progressEmptyStatePresentation_whenCompleteLevelOneHasNoHistory_identifiesNotStarted() {
        let snapshot = makeSparseProgressSnapshot(currentLevel: 1)

        XCTAssertEqual(
            ProgressEmptyStatePresentation.resolve(for: snapshot, hasCompleteStudyHistory: true),
            .notStarted(level: 1)
        )
    }

    func test_progressEmptyStatePresentation_whenActiveAccountHasNoHistory_remainsGeneric() {
        let snapshot = makeSparseProgressSnapshot(currentLevel: 12)

        XCTAssertEqual(
            ProgressEmptyStatePresentation.resolve(for: snapshot),
            .noHistory
        )
    }

    func test_progressEmptyStatePresentation_whenReturningLevelOneHasNoRetainedHistory_remainsGeneric() {
        let snapshot = makeSparseProgressSnapshot(
            currentLevel: 1,
            accountStartedAt: Date(timeIntervalSince1970: 1_600_000_000)
        )

        XCTAssertEqual(
            ProgressEmptyStatePresentation.resolve(for: snapshot),
            .noHistory
        )
    }

    func test_progressEmptyStatePresentation_whenActivityContradictsEmptyItems_reportsUnavailableHistory() {
        let review = ReviewData(
            createdAt: Date(timeIntervalSince1970: 1_800_100_000),
            assignmentID: 10,
            subjectID: 20,
            spacedRepetitionSystemID: 1,
            startingSRSStage: 1,
            endingSRSStage: 2,
            incorrectMeaningAnswers: 0,
            incorrectReadingAnswers: 0
        )
        let snapshot = makeSparseProgressSnapshot(currentLevel: 1, reviews: [review])

        XCTAssertEqual(
            ProgressEmptyStatePresentation.resolve(for: snapshot),
            .historyUnavailable
        )
    }

    func test_progressEmptyStatePresentation_whenUnmatchedReviewStatisticExists_reportsUnavailableHistory() {
        let statistic = ReviewStatisticData(
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            subjectID: 9_999,
            subjectType: .kanji,
            meaningCorrect: 1,
            meaningIncorrect: 0,
            meaningMaxStreak: 1,
            meaningCurrentStreak: 1,
            readingCorrect: 1,
            readingIncorrect: 0,
            readingMaxStreak: 1,
            readingCurrentStreak: 1,
            percentageCorrect: 100,
            hidden: false
        )
        let snapshot = makeSparseProgressSnapshot(
            currentLevel: 1,
            reviewStatistics: [statistic]
        )

        XCTAssertEqual(
            ProgressEmptyStatePresentation.resolve(for: snapshot),
            .historyUnavailable
        )
    }

    func test_refresh_whenRepositoryFails_retainsExistingSnapshotAndShowsError() async {
        let repository = ProgressRepositoryMock()
        repository.snapshot = .empty
        let viewModel = ProgressOverviewViewModel(repository: repository)
        await viewModel.load()
        repository.error = NetworkError.noConnection

        await viewModel.refresh()

        XCTAssertEqual(viewModel.snapshot, .empty)
        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.errorMessage, NetworkError.noConnection.localizedDescription)
    }

    func test_load_whenRepositoryIsCancelled_returnsToIdleAndAllowsRetry() async {
        let repository = ProgressRepositoryMock()
        repository.error = CancellationError()
        let viewModel = ProgressOverviewViewModel(repository: repository)

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .idle)
        XCTAssertNil(viewModel.snapshot)
        XCTAssertNil(viewModel.errorMessage)

        let recoveredSnapshot = makeSparseProgressSnapshot(currentLevel: 14)
        repository.error = nil
        repository.snapshot = recoveredSnapshot

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.snapshot, recoveredSnapshot)
        XCTAssertNil(viewModel.errorMessage)
    }

    func test_refresh_whenRepositoryIsCancelled_preservesLoadedSnapshotWithoutError() async {
        let retainedSnapshot = makeSparseProgressSnapshot(currentLevel: 8)
        let repository = ProgressRepositoryMock()
        repository.snapshot = retainedSnapshot
        let viewModel = ProgressOverviewViewModel(repository: repository)
        await viewModel.load()
        repository.error = CancellationError()

        await viewModel.refresh()

        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.snapshot, retainedSnapshot)
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertFalse(viewModel.isRefreshing)
    }

    func test_load_whenRepositoryFailsWithoutData_publishesFailedState() async {
        let repository = ProgressRepositoryMock()
        repository.error = NetworkError.noConnection
        let viewModel = ProgressOverviewViewModel(repository: repository)

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .failed(NetworkError.noConnection.localizedDescription))
        XCTAssertNil(viewModel.snapshot)
    }

    func test_refresh_whileRepositoryIsLoading_publishesRefreshingState() async {
        let repository = ProgressRepositoryMock()
        repository.snapshot = .empty
        let viewModel = ProgressOverviewViewModel(repository: repository)
        await viewModel.load()
        repository.delayNanoseconds = 200_000_000

        let refreshTask = Task { await viewModel.refresh() }
        try? await Task.sleep(nanoseconds: 20_000_000)

        XCTAssertTrue(viewModel.isRefreshing)
        await refreshTask.value
        XCTAssertFalse(viewModel.isRefreshing)
    }

    func test_refresh_whenOlderInitialLoadFinishesLast_retainsNewestRefreshSnapshot() async {
        let initialRequestStarted = expectation(description: "initial Progress request started")
        let refreshRequestStarted = expectation(description: "refresh Progress request started")
        let repository = HeldProgressRepository(
            requestStartedExpectations: [initialRequestStarted, refreshRequestStarted]
        )
        let viewModel = ProgressOverviewViewModel(repository: repository)
        let initialSnapshot = makeSparseProgressSnapshot(currentLevel: 1)
        let refreshedSnapshot = makeSparseProgressSnapshot(currentLevel: 12)
        let completionTracker = ProgressTaskCompletionTracker()

        let loadTask = Task {
            await viewModel.load()
            await completionTracker.markCompleted(.load)
        }
        guard await XCTWaiter.fulfillment(of: [initialRequestStarted], timeout: 1) == .completed else {
            XCTFail("Initial Progress request did not start before the timeout.")
            let didDrain = await cancelAndDrainProgressTasks(
                [loadTask],
                expecting: [.load],
                tracker: completionTracker,
                repository: repository
            )
            XCTAssertTrue(didDrain, "Cancelled initial-load task did not exit before cleanup timeout.")
            return
        }
        let initialRequestOrder = await repository.startedRequestIDs()
        XCTAssertEqual(initialRequestOrder, [0])

        let refreshTask = Task {
            await viewModel.refresh()
            await completionTracker.markCompleted(.refresh)
        }
        guard await XCTWaiter.fulfillment(of: [refreshRequestStarted], timeout: 1) == .completed else {
            XCTFail("Refresh Progress request did not start before the timeout.")
            let didDrain = await cancelAndDrainProgressTasks(
                [loadTask, refreshTask],
                expecting: [.load, .refresh],
                tracker: completionTracker,
                repository: repository
            )
            XCTAssertTrue(didDrain, "Cancelled Progress tasks did not exit before cleanup timeout.")
            return
        }
        let refreshRequestOrder = await repository.startedRequestIDs()
        XCTAssertEqual(refreshRequestOrder, [0, 1])

        let didResumeRefresh = await repository.succeed(request: 1, with: refreshedSnapshot)
        guard didResumeRefresh else {
            XCTFail("Refresh continuation was not retained for request 1.")
            let didDrain = await cancelAndDrainProgressTasks(
                [loadTask, refreshTask],
                expecting: [.load, .refresh],
                tracker: completionTracker,
                repository: repository
            )
            XCTAssertTrue(didDrain, "Cancelled Progress tasks did not exit before cleanup timeout.")
            return
        }
        guard await completionTracker.waitForCompletion(of: [.refresh]) else {
            XCTFail("Refresh Progress request did not finish before the timeout.")
            let didDrain = await cancelAndDrainProgressTasks(
                [loadTask, refreshTask],
                expecting: [.load, .refresh],
                tracker: completionTracker,
                repository: repository
            )
            XCTAssertTrue(didDrain, "Cancelled Progress tasks did not exit before cleanup timeout.")
            return
        }
        await joinProgressTasks([refreshTask])
        XCTAssertEqual(viewModel.snapshot, refreshedSnapshot)
        XCTAssertEqual(viewModel.selectedLevel, 12)

        let didResumeLoad = await repository.succeed(request: 0, with: initialSnapshot)
        guard didResumeLoad else {
            XCTFail("Initial-load continuation was not retained for request 0.")
            let didDrain = await cancelAndDrainProgressTasks(
                [loadTask, refreshTask],
                expecting: [.load, .refresh],
                tracker: completionTracker,
                repository: repository
            )
            XCTAssertTrue(didDrain, "Progress tasks did not exit before cleanup timeout.")
            return
        }
        guard await completionTracker.waitForCompletion(of: [.load, .refresh]) else {
            XCTFail("Initial Progress request did not finish before the timeout.")
            let didDrain = await cancelAndDrainProgressTasks(
                [loadTask, refreshTask],
                expecting: [.load, .refresh],
                tracker: completionTracker,
                repository: repository
            )
            XCTAssertTrue(didDrain, "Progress tasks did not exit before cleanup timeout.")
            return
        }
        await joinProgressTasks([loadTask, refreshTask])

        XCTAssertEqual(viewModel.snapshot, refreshedSnapshot)
        XCTAssertEqual(viewModel.selectedLevel, 12)
        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertFalse(viewModel.isRefreshing)
    }

    private func cancelAndDrainProgressTasks(
        _ tasks: [Task<Void, Never>],
        expecting taskIDs: Set<ProgressTaskID>,
        tracker: ProgressTaskCompletionTracker,
        repository: HeldProgressRepository
    ) async -> Bool {
        tasks.forEach { $0.cancel() }
        await repository.cancelAllRequests()
        let completedBeforeJoin = await tracker.waitForCompletion(of: taskIDs)
        await joinProgressTasks(tasks)
        let completedAfterJoin = await tracker.hasCompleted(taskIDs)
        return completedBeforeJoin && completedAfterJoin
    }

    private func joinProgressTasks(_ tasks: [Task<Void, Never>]) async {
        for task in tasks {
            await task.value
        }
    }

    func test_levelPresentations_filterFutureSubjectsAndAppendOneLockedNextLevel() async {
        let repository = ProgressRepositoryMock()
        repository.snapshot = makeLevelProgressSnapshot(currentLevel: 3, highestSubjectLevel: 5)
        let viewModel = ProgressOverviewViewModel(repository: repository)

        await viewModel.load()

        XCTAssertEqual(viewModel.levelPresentations.map(\.level), [1, 2, 3, 4])
        XCTAssertEqual(
            viewModel.levelPresentations.map(\.status),
            [.complete, .passedWithItemsRemaining, .current, .lockedNext]
        )
        XCTAssertFalse(viewModel.levelPresentations.contains { $0.level == 5 })
    }

    func test_load_whenLevelProgressIsAvailable_selectsCurrentLevelByDefault() async {
        let repository = ProgressRepositoryMock()
        repository.snapshot = makeLevelProgressSnapshot(currentLevel: 3, highestSubjectLevel: 5)
        let viewModel = ProgressOverviewViewModel(repository: repository)

        await viewModel.load()

        XCTAssertEqual(viewModel.selectedLevel, 3)
        XCTAssertEqual(viewModel.selectedLevelPresentation?.status, .current)
    }

    func test_selectLevel_whenNextLevelIsLocked_exposesExplanationWithoutInventedTotals() async {
        let repository = ProgressRepositoryMock()
        repository.snapshot = makeLevelProgressSnapshot(currentLevel: 3, highestSubjectLevel: 5)
        let viewModel = ProgressOverviewViewModel(repository: repository)
        await viewModel.load()

        viewModel.selectLevel(4)

        XCTAssertEqual(viewModel.selectedLevelPresentation?.status, .lockedNext)
        XCTAssertEqual(
            viewModel.selectedLevelPresentation?.message,
            "Pass 90% of Level 3’s kanji to unlock Level 4."
        )
        XCTAssertNil(viewModel.selectedLevelSummary)
    }

    func test_itemSpreadGraphStages_exposesIndividualStagesAndOmitsBurned() async {
        let repository = ProgressRepositoryMock()
        repository.snapshot = makeLevelProgressSnapshot(currentLevel: 3, highestSubjectLevel: 3)
        let viewModel = ProgressOverviewViewModel(repository: repository)

        await viewModel.load()

        XCTAssertEqual(
            viewModel.itemSpreadGraphStages.map(\.displayName),
            [
                "Apprentice I",
                "Apprentice II",
                "Apprentice III",
                "Apprentice IV",
                "Guru I",
                "Guru II",
                "Master",
                "Enlightened"
            ]
        )
        XCTAssertEqual(viewModel.itemSpreadGraphStages.map(\.stage), Array(1...8))
        XCTAssertEqual(
            viewModel.itemSpreadGraphStages.first { $0.stage == 2 }?.counts,
            ProgressTypeCounts(radicals: 0, kanji: 2, vocabulary: 0)
        )
        XCTAssertEqual(
            viewModel.itemSpreadGraphStages.first { $0.stage == 5 }?.counts,
            ProgressTypeCounts(radicals: 0, kanji: 1, vocabulary: 0)
        )
        XCTAssertFalse(viewModel.itemSpreadGraphStages.contains { $0.stage == 9 })
    }

    func test_levelPresentations_useOfficialPriorLevelBannerCopy() async {
        let repository = ProgressRepositoryMock()
        repository.snapshot = makeLevelProgressSnapshot(currentLevel: 3, highestSubjectLevel: 3)
        let viewModel = ProgressOverviewViewModel(repository: repository)
        await viewModel.load()

        XCTAssertEqual(
            viewModel.levelPresentations.first { $0.level == 1 }?.message,
            "You’ve passed this level, and you’ve Guru’d all items. Great job!"
        )
        XCTAssertEqual(
            viewModel.levelPresentations.first { $0.level == 2 }?.message,
            "You’ve passed this level, but there are items you haven’t Guru’d yet."
        )
    }

    func test_levelPresentations_atLevel60_doNotInventLevel61() async {
        let repository = ProgressRepositoryMock()
        repository.snapshot = makeLevelProgressSnapshot(currentLevel: 60, highestSubjectLevel: 60)
        let viewModel = ProgressOverviewViewModel(repository: repository)

        await viewModel.load()

        XCTAssertEqual(viewModel.levelPresentations.last?.level, 60)
        XCTAssertFalse(viewModel.levelPresentations.contains { $0.status == .lockedNext })
    }

    func test_refresh_whenLockedNextLevelIsSelected_preservesSelection() async {
        let repository = ProgressRepositoryMock()
        repository.snapshot = makeLevelProgressSnapshot(currentLevel: 3, highestSubjectLevel: 5)
        let viewModel = ProgressOverviewViewModel(repository: repository)
        await viewModel.load()
        viewModel.selectLevel(4)

        await viewModel.refresh()

        XCTAssertEqual(viewModel.selectedLevel, 4)
        XCTAssertEqual(viewModel.selectedLevelPresentation?.status, .lockedNext)
    }

    func test_selectLevel_reconstructedWithSameStore_restoresSelectionAfterLoad() async {
        let store = InMemoryProgressWidgetConfigurationStore()
        let firstRepository = ProgressRepositoryMock()
        firstRepository.snapshot = makeLevelProgressSnapshot(
            currentLevel: 3,
            highestSubjectLevel: 5
        )
        let first = ProgressOverviewViewModel(
            repository: firstRepository,
            widgetConfigurationStore: store
        )
        await first.load()

        first.selectLevel(2)

        let reconstructedRepository = ProgressRepositoryMock()
        reconstructedRepository.snapshot = makeLevelProgressSnapshot(
            currentLevel: 3,
            highestSubjectLevel: 5
        )
        let reconstructed = ProgressOverviewViewModel(
            repository: reconstructedRepository,
            widgetConfigurationStore: store
        )
        await reconstructed.load()

        XCTAssertEqual(reconstructed.selectedLevel, 2)
        XCTAssertEqual(
            reconstructed.selectedLevelPresentation?.status,
            .passedWithItemsRemaining
        )
    }

    func test_load_whenStoredLevelIsUnavailable_fallsBackToCurrentAndReplacesStoredSelection() async {
        let store = InMemoryProgressWidgetConfigurationStore(selectedLevel: 8)
        let repository = ProgressRepositoryMock()
        repository.snapshot = makeLevelProgressSnapshot(
            currentLevel: 3,
            highestSubjectLevel: 5
        )
        let viewModel = ProgressOverviewViewModel(
            repository: repository,
            widgetConfigurationStore: store
        )

        await viewModel.load()

        XCTAssertEqual(viewModel.selectedLevel, 3)
        XCTAssertEqual(store.loadSelectedLevel(), 3)
    }

    func test_selectLevel_whenPersistenceFails_keepsSelectionAndRetriesExactLevel() async {
        let store = FailingProgressWidgetConfigurationStore(
            comparisons: ProgressWidgetConfiguration.default.comparisons
        )
        let repository = ProgressRepositoryMock()
        repository.snapshot = makeLevelProgressSnapshot(
            currentLevel: 3,
            highestSubjectLevel: 5
        )
        let viewModel = ProgressOverviewViewModel(
            repository: repository,
            widgetConfigurationStore: store
        )
        await viewModel.load()

        viewModel.selectLevel(4)

        XCTAssertEqual(viewModel.selectedLevel, 4)
        XCTAssertEqual(viewModel.selectedLevelPresentation?.status, .lockedNext)
        XCTAssertEqual(
            viewModel.levelSelectionErrorMessage,
            "Your selected Progress level wasn’t saved. It won’t restore after relaunch. Try again."
        )
        XCTAssertNil(store.loadSelectedLevel())

        store.shouldFail = false
        viewModel.retryLevelSelectionSave()

        XCTAssertEqual(store.loadSelectedLevel(), 4)
        XCTAssertNil(viewModel.levelSelectionErrorMessage)
    }

    func test_progressViewportReachabilityPolicy_reservesTabBarClearanceForEveryPrimaryTabConfiguration() {
        XCTAssertTrue(
            ProgressViewportReachabilityPolicy.shouldReserveTabBarClearance(
                dynamicTypeSize: .accessibility3,
                verticalSizeClass: .compact
            )
        )
        XCTAssertTrue(
            ProgressViewportReachabilityPolicy.shouldReserveTabBarClearance(
                dynamicTypeSize: .accessibility3,
                verticalSizeClass: .regular
            )
        )
        XCTAssertTrue(
            ProgressViewportReachabilityPolicy.shouldReserveTabBarClearance(
                dynamicTypeSize: .large,
                verticalSizeClass: .compact
            )
        )
        XCTAssertTrue(
            ProgressViewportReachabilityPolicy.shouldReserveTabBarClearance(
                dynamicTypeSize: .accessibility3,
                verticalSizeClass: nil
            )
        )
    }

    func test_progressViewportReachabilityPolicy_whenHeatMapSelectionLocks_revealsLockedSummary() {
        let date = Date(timeIntervalSince1970: 1_777_824_000)

        XCTAssertEqual(
            ProgressViewportReachabilityPolicy.scrollTarget(for: .day(date)),
            ProgressViewportReachabilityPolicy.heatMapSelectionTarget
        )
        XCTAssertEqual(
            ProgressViewportReachabilityPolicy.scrollTarget(for: .month(date)),
            ProgressViewportReachabilityPolicy.heatMapSelectionTarget
        )
        XCTAssertNil(ProgressViewportReachabilityPolicy.scrollTarget(for: nil))
    }

    func test_yearGridJumpPolicy_normalizesVisibleMonthAndRejectsUnavailableMonth() {
        let calendar = utcCalendar()
        let january = date(2025, 1, 1, calendar: calendar)
        let february = date(2025, 2, 1, calendar: calendar)

        let target = ProgressYearGridJumpPolicy.target(
            for: date(2025, 2, 18, calendar: calendar),
            availableMonths: [january, february],
            calendar: calendar
        )
        guard let target else {
            return XCTFail("Expected February to produce a Year month scroll target")
        }
        XCTAssertEqual(target, .init(month: february))
        XCTAssertNotEqual(
            AnyHashable(target),
            AnyHashable(february),
            "Year month scroll identities must not alias calendar-day Date identities"
        )
        XCTAssertNil(
            ProgressYearGridJumpPolicy.target(
                for: date(2025, 3, 1, calendar: calendar),
                availableMonths: [january, february],
                calendar: calendar
            )
        )
    }

    func test_widgetConfigurationStore_whenNoPayload_returnsDefaultWithoutWriting() {
        let key = "progress-widget-configuration.default"
        let store = UserDefaultsProgressWidgetConfigurationStore(defaults: defaults, key: key)

        XCTAssertEqual(store.loadComparisons(), ProgressWidgetConfiguration.default.comparisons)
        XCTAssertTrue(store.loadShowsBestStudyStreak())
        XCTAssertNil(defaults.data(forKey: key))
    }

    func test_widgetConfigurationStore_whenLegacyPayloadsExist_migratesThemesAndPreservesOrder() throws {
        let key = "progress-widget-configuration.legacy"
        let legacy = [
            ProgressReviewComparison(period: .thisMonth, theme: .radical),
            ProgressReviewComparison(period: .thisMonth, theme: .kanji),
            ProgressReviewComparison(period: .today, theme: .vocabulary)
        ]
        let legacyData = try JSONEncoder().encode(legacy)
        defaults.set(legacyData, forKey: key)
        let store = UserDefaultsProgressWidgetConfigurationStore(defaults: defaults, key: key)

        XCTAssertEqual(
            store.loadComparisons(),
            [
                ProgressReviewComparison(period: .thisMonth, theme: .pastelProphecy),
                ProgressReviewComparison(period: .today, theme: .vintageCult)
            ]
        )
        XCTAssertEqual(defaults.data(forKey: key), legacyData)

        let versionOneData = try JSONEncoder().encode(
            ProgressWidgetConfiguration(version: 1, comparisons: legacy)
        )
        defaults.set(versionOneData, forKey: key)

        XCTAssertEqual(
            store.loadComparisons(),
            [
                ProgressReviewComparison(period: .thisMonth, theme: .pastelProphecy),
                ProgressReviewComparison(period: .today, theme: .vintageCult)
            ]
        )
        XCTAssertEqual(defaults.data(forKey: key), versionOneData)
    }

    func test_widgetConfigurationStore_saveAndReconstruct_roundTripsCurrentVersion() throws {
        let key = "progress-widget-configuration.current"
        let store = UserDefaultsProgressWidgetConfigurationStore(defaults: defaults, key: key)
        let comparisons = [
            ProgressReviewComparison(period: .pastSevenDays, theme: .crabCandy),
            ProgressReviewComparison(period: .thisYear, theme: .vintageCult)
        ]

        try store.saveComparisons(comparisons)
        try store.saveSelectedLevel(12)
        try store.saveShowsBestStudyStreak(false)
        let reconstructed = UserDefaultsProgressWidgetConfigurationStore(
            defaults: defaults,
            key: key
        )

        XCTAssertEqual(reconstructed.loadComparisons(), comparisons)
        XCTAssertEqual(reconstructed.loadSelectedLevel(), 12)
        XCTAssertFalse(reconstructed.loadShowsBestStudyStreak())
    }

    func test_widgetConfiguration_whenVersionThreePayloadDecodes_defaultsSelectedLevelToNil() throws {
        let payload = Data(
            #"{"version":3,"comparisons":[{"period":"today","theme":"bloodAndMatcha"}],"daysStudiedAppearance":{"voidTheme":"automatic","sceneTheme":"matcha"},"showsBestStudyStreak":false}"#.utf8
        )

        let decoded = try JSONDecoder().decode(ProgressWidgetConfiguration.self, from: payload)

        XCTAssertEqual(decoded.version, 3)
        XCTAssertEqual(decoded.comparisons, ProgressWidgetConfiguration.default.comparisons)
        XCTAssertEqual(decoded.daysStudiedAppearance, .default)
        XCTAssertFalse(decoded.showsBestStudyStreak)
        XCTAssertNil(decoded.selectedLevel)
    }

    func test_widgetConfigurationStore_whenPayloadIsCorruptOrFutureVersion_recoversDefaultWithoutWriting() {
        let key = "progress-widget-configuration.invalid"
        let store = UserDefaultsProgressWidgetConfigurationStore(defaults: defaults, key: key)
        let corruptData = Data("not-json".utf8)
        defaults.set(corruptData, forKey: key)

        XCTAssertEqual(store.loadComparisons(), ProgressWidgetConfiguration.default.comparisons)
        XCTAssertEqual(defaults.data(forKey: key), corruptData)

        let futureData = Data(
            #"{"version":999,"comparisons":[{"period":"today","theme":"bloodAndMatcha"}]}"#.utf8
        )
        defaults.set(futureData, forKey: key)

        XCTAssertEqual(store.loadComparisons(), ProgressWidgetConfiguration.default.comparisons)
        XCTAssertEqual(defaults.data(forKey: key), futureData)
    }

    func test_reviewComparisons_addThemeRemoveAndReconstruct_persistsThroughInjectedStore() {
        let store = InMemoryProgressWidgetConfigurationStore()
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )

        viewModel.addReviewComparison(period: .thisMonth)
        viewModel.setReviewComparisonTheme(.crabCandy, for: .thisMonth)
        viewModel.addReviewComparison(period: .pastSevenDays)
        viewModel.addReviewComparison(period: .thisMonth)
        viewModel.removeReviewComparison(period: .thisMonth)
        viewModel.addReviewComparison(period: .thisMonth)

        let reconstructed = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )

        XCTAssertEqual(
            reconstructed.reviewComparisons,
            [
                ProgressReviewComparison(period: .today, theme: .bloodAndMatcha),
                ProgressReviewComparison(period: .pastSevenDays, theme: .bloodAndMatcha),
                ProgressReviewComparison(period: .thisMonth, theme: .bloodAndMatcha)
            ]
        )
        XCTAssertFalse(reconstructed.availableReviewPeriods.contains(.thisMonth))
        XCTAssertTrue(reconstructed.availableReviewPeriods.contains(.allTime))
    }

    func test_removeReviewComparison_whenOnlyOneCardRemains_preservesNativeMinimum() {
        let store = InMemoryProgressWidgetConfigurationStore()
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )

        viewModel.removeReviewComparison(period: .today)

        XCTAssertEqual(viewModel.reviewComparisons, ProgressWidgetConfiguration.default.comparisons)
        XCTAssertEqual(store.loadComparisons(), ProgressWidgetConfiguration.default.comparisons)
    }

    func test_reviewComparisons_whenPersistenceFails_rollsBackAndExposesRetryableError() {
        let initial = [
            ProgressReviewComparison(period: .today, theme: .bloodAndMatcha)
        ]
        let store = FailingProgressWidgetConfigurationStore(comparisons: initial)
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )

        viewModel.addReviewComparison(period: .thisMonth)

        XCTAssertEqual(viewModel.reviewComparisons, initial)
        XCTAssertEqual(
            viewModel.widgetConfigurationErrorMessage,
            "Your Progress layout wasn’t saved. No changes were applied. Try again."
        )
        XCTAssertEqual(viewModel.widgetConfigurationErrorPeriod, .thisMonth)

        store.shouldFail = false
        viewModel.addReviewComparison(period: .thisMonth)

        XCTAssertEqual(viewModel.reviewComparisons.map(\.period), [.today, .thisMonth])
        XCTAssertNil(viewModel.widgetConfigurationErrorMessage)
        XCTAssertNil(viewModel.widgetConfigurationErrorPeriod)
        let reconstructed = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )
        XCTAssertEqual(reconstructed.reviewComparisons.map(\.period), [.today, .thisMonth])
    }

    func test_setReviewComparisonTheme_changesOnlyRequestedInstance() {
        let store = InMemoryProgressWidgetConfigurationStore(
            comparisons: [
                ProgressReviewComparison(period: .today, theme: .bloodAndMatcha),
                ProgressReviewComparison(period: .thisMonth, theme: .pastelProphecy)
            ]
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )

        viewModel.setReviewComparisonTheme(.crabCandy, for: .today)

        XCTAssertEqual(
            viewModel.reviewComparisons,
            [
                ProgressReviewComparison(period: .today, theme: .crabCandy),
                ProgressReviewComparison(period: .thisMonth, theme: .pastelProphecy)
            ]
        )
        XCTAssertEqual(store.loadComparisons(), viewModel.reviewComparisons)
    }

    func test_moveReviewComparison_persistsOrderAndRollsBackOnFailure() {
        let initial = [
            ProgressReviewComparison(period: .today, theme: .bloodAndMatcha),
            ProgressReviewComparison(period: .thisMonth, theme: .pastelProphecy)
        ]
        let store = FailingProgressWidgetConfigurationStore(comparisons: initial)
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )

        viewModel.moveReviewComparison(period: .thisMonth, offset: -1)
        XCTAssertEqual(viewModel.reviewComparisons, initial)
        XCTAssertEqual(viewModel.widgetConfigurationErrorPeriod, .thisMonth)

        store.shouldFail = false
        viewModel.moveReviewComparison(period: .thisMonth, offset: -1)
        XCTAssertEqual(viewModel.reviewComparisons.map(\.period), [.thisMonth, .today])
        XCTAssertEqual(store.loadComparisons(), viewModel.reviewComparisons)
    }

    func test_daysStudiedAppearance_changesBothProvenDimensionsAndReconstructs() {
        let store = InMemoryProgressWidgetConfigurationStore()
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )

        viewModel.setDaysStudiedVoidTheme(.deepSpace)
        viewModel.setDaysStudiedSceneTheme(.sakura)

        XCTAssertEqual(
            viewModel.daysStudiedAppearance,
            ProgressDaysStudiedAppearance(voidTheme: .deepSpace, sceneTheme: .sakura)
        )
        XCTAssertNil(viewModel.daysStudiedAppearanceErrorMessage)

        let reconstructed = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )
        XCTAssertEqual(reconstructed.daysStudiedAppearance, viewModel.daysStudiedAppearance)
    }

    func test_daysStudiedAppearance_whenPersistenceFails_rollsBackAndRetriesPendingSelection() {
        let initial = ProgressDaysStudiedAppearance.default
        let store = FailingProgressWidgetConfigurationStore(
            comparisons: ProgressWidgetConfiguration.default.comparisons,
            daysStudiedAppearance: initial
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )

        viewModel.setDaysStudiedVoidTheme(.deepSpace)

        XCTAssertEqual(viewModel.daysStudiedAppearance, initial)
        XCTAssertEqual(store.daysStudiedAppearance, initial)
        XCTAssertEqual(
            viewModel.daysStudiedAppearanceErrorMessage,
            "Your Days Studied appearance wasn’t saved. No changes were applied. Try again."
        )

        store.shouldFail = false
        viewModel.retryDaysStudiedAppearanceSave()

        XCTAssertEqual(viewModel.daysStudiedAppearance.voidTheme, .deepSpace)
        XCTAssertEqual(store.daysStudiedAppearance.voidTheme, .deepSpace)
        XCTAssertNil(viewModel.daysStudiedAppearanceErrorMessage)
    }

    func test_daysStudiedAppearanceStore_loadsDefaultForOlderPayloadAndIsolatesExplicitKeys() throws {
        let firstKey = "progress-widget-configuration.days.account-a"
        let secondKey = "progress-widget-configuration.days.account-b"
        let legacyPayload = Data(
            #"{"version":2,"comparisons":[{"period":"thisMonth","theme":"crabCandy"}]}"#.utf8
        )
        defaults.set(legacyPayload, forKey: firstKey)
        let firstStore = UserDefaultsProgressWidgetConfigurationStore(
            defaults: defaults,
            key: firstKey
        )
        let secondStore = UserDefaultsProgressWidgetConfigurationStore(
            defaults: defaults,
            key: secondKey
        )

        XCTAssertEqual(firstStore.loadDaysStudiedAppearance(), .default)
        XCTAssertEqual(secondStore.loadDaysStudiedAppearance(), .default)

        try firstStore.saveDaysStudiedAppearance(
            ProgressDaysStudiedAppearance(voidTheme: .deepSpace, sceneTheme: .sakura)
        )

        XCTAssertEqual(firstStore.loadDaysStudiedAppearance().voidTheme, .deepSpace)
        XCTAssertEqual(firstStore.loadDaysStudiedAppearance().sceneTheme, .sakura)
        XCTAssertEqual(
            firstStore.loadComparisons(),
            [ProgressReviewComparison(period: .thisMonth, theme: .crabCandy)]
        )
        XCTAssertEqual(secondStore.loadDaysStudiedAppearance(), .default)
    }

    func test_studyStreakBestPreference_changesAndReconstructs() {
        let store = InMemoryProgressWidgetConfigurationStore()
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )

        viewModel.setShowsBestStudyStreak(false)

        XCTAssertFalse(viewModel.showsBestStudyStreak)
        XCTAssertNil(viewModel.studyStreakPreferenceErrorMessage)
        let reconstructed = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )
        XCTAssertFalse(reconstructed.showsBestStudyStreak)
    }

    func test_studyStreakBestPreference_whenPersistenceFails_rollsBackAndRetries() {
        let store = FailingProgressWidgetConfigurationStore(
            comparisons: ProgressWidgetConfiguration.default.comparisons
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            widgetConfigurationStore: store
        )

        viewModel.setShowsBestStudyStreak(false)

        XCTAssertTrue(viewModel.showsBestStudyStreak)
        XCTAssertTrue(store.showsBestStudyStreak)
        XCTAssertEqual(
            viewModel.studyStreakPreferenceErrorMessage,
            "Your Study Streak preference wasn’t saved. No changes were applied. Try again."
        )

        store.shouldFail = false
        viewModel.retryStudyStreakPreferenceSave()

        XCTAssertFalse(viewModel.showsBestStudyStreak)
        XCTAssertFalse(store.showsBestStudyStreak)
        XCTAssertNil(viewModel.studyStreakPreferenceErrorMessage)
    }

    func test_correctPercentageGuidance_atLearningZoneBoundaries_returnsOfficialGuidanceBand() {
        XCTAssertEqual(
            ProgressOverviewViewModel.correctPercentageGuidance(for: nil),
            .noData
        )
        XCTAssertEqual(
            ProgressOverviewViewModel.correctPercentageGuidance(for: 84),
            .belowLearningZone
        )
        XCTAssertEqual(
            ProgressOverviewViewModel.correctPercentageGuidance(for: 85),
            .learningZone
        )
        XCTAssertEqual(
            ProgressOverviewViewModel.correctPercentageGuidance(for: 95),
            .learningZone
        )
        XCTAssertEqual(
            ProgressOverviewViewModel.correctPercentageGuidance(for: 96),
            .aboveLearningZone
        )
    }

    func test_correctPercentageMetricVisibility_excludesOnlyAllTimeReviewsExtension() {
        XCTAssertEqual(
            ProgressPeriod.allCases.filter {
                ProgressOverviewViewModel.showsCorrectPercentageMetrics(for: $0)
            },
            [
                .today,
                .pastSevenDays,
                .thisMonth,
                .pastTwentyEightDays,
                .thisYear,
                .pastThreeHundredSixtyFiveDays
            ]
        )
        XCTAssertFalse(ProgressOverviewViewModel.showsCorrectPercentageMetrics(for: .allTime))
        XCTAssertTrue(ProgressOverviewViewModel.showsPreviousReviewComparison(for: .today))
        XCTAssertFalse(ProgressOverviewViewModel.showsPreviousReviewComparison(for: .allTime))
    }

    func test_itemLists_whenLoaded_limitSummaryAndExposeEverySelectedItemWithOfficialMetadata() async {
        let now = Date(timeIntervalSince1970: 1_777_824_000)
        let subjects = (1...12).map { makeItemListSubject(id: $0) }
        let assignments = subjects.map { subject in
            makeItemListAssignment(
                subjectID: subject.id,
                unlockedAt: now.addingTimeInterval(TimeInterval(-subject.id * 3_600)),
                burnedAt: now.addingTimeInterval(TimeInterval(-subject.id * 7_200))
            )
        }
        let statistics = subjects.map { subject in
            makeItemListStatistic(subjectID: subject.id, percentage: subject.id + 20)
        }
        let repository = ProgressRepositoryMock()
        repository.snapshot = ProgressSnapshot(
            currentLevel: 10,
            accountStartedAt: now.addingTimeInterval(-31_536_000),
            subjects: subjects,
            assignments: assignments,
            reviews: [],
            reviewStatistics: statistics,
            lastSyncDate: now,
            now: now
        )
        let viewModel = ProgressOverviewViewModel(repository: repository)

        await viewModel.load()

        XCTAssertEqual(viewModel.selectedItemList, .critical)
        XCTAssertEqual(viewModel.selectedSummaryItems.count, 10)
        XCTAssertEqual(viewModel.selectedItems.count, 12)
        XCTAssertEqual(viewModel.selectedItems.compactMap(\.percentageCorrect), Array(21...32))

        viewModel.selectedItemList = .recentlyUnlocked
        XCTAssertEqual(viewModel.selectedSummaryItems.count, 10)
        XCTAssertEqual(viewModel.selectedItems.count, 12)
        XCTAssertEqual(viewModel.selectedItems.first?.date, now.addingTimeInterval(-3_600))

        viewModel.selectedItemList = .recentlyBurned
        XCTAssertEqual(viewModel.selectedSummaryItems.count, 10)
        XCTAssertEqual(viewModel.selectedItems.count, 12)
        XCTAssertEqual(viewModel.selectedItems.first?.date, now.addingTimeInterval(-7_200))
    }

    func test_itemListConfigurations_allowDuplicateCategoriesAndPersistIndependentChangesInOrder() {
        let store = InMemoryProgressItemListConfigurationStore()
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )
        let firstID = viewModel.itemListConfigurations[0].id

        let duplicateID = viewModel.addItemList(
            category: .critical,
            theme: .crabCandy
        )
        viewModel.setItemListTheme(.pastelProphecy, for: firstID)
        viewModel.setItemListCategory(.recentlyBurned, for: duplicateID)

        XCTAssertEqual(viewModel.focusItemList(.recentlyBurned), duplicateID)
        let recentUnlocksID = viewModel.focusItemList(.recentlyUnlocked)
        XCTAssertEqual(viewModel.itemListConfigurations.last?.id, recentUnlocksID)

        XCTAssertEqual(
            Array(viewModel.itemListConfigurations.prefix(2)),
            [
                ProgressItemListConfiguration(
                    id: firstID,
                    category: .critical,
                    theme: .pastelProphecy
                ),
                ProgressItemListConfiguration(
                    id: duplicateID,
                    category: .recentlyBurned,
                    theme: .crabCandy
                )
            ]
        )

        let reconstructed = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )

        XCTAssertEqual(reconstructed.itemListConfigurations, viewModel.itemListConfigurations)
    }

    func test_moveItemList_persistsOrderAndRollsBackOnFailure() {
        let initial = [
            ProgressItemListConfiguration(
                id: "critical",
                category: .critical,
                theme: .bloodAndMatcha
            ),
            ProgressItemListConfiguration(
                id: "burned",
                category: .recentlyBurned,
                theme: .crabCandy
            )
        ]
        let store = ControllableProgressItemListConfigurationStore(
            configurations: initial,
            saveResults: [false, true]
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )

        viewModel.moveItemList(id: "burned", offset: -1)
        XCTAssertEqual(viewModel.itemListConfigurations, initial)
        XCTAssertNotNil(viewModel.itemListConfigurationErrorMessage)

        viewModel.moveItemList(id: "burned", offset: -1)
        XCTAssertEqual(viewModel.itemListConfigurations.map(\.id), ["burned", "critical"])
        XCTAssertEqual(store.loadConfigurations(), viewModel.itemListConfigurations)
    }

    func test_itemListConfigurations_removeFinalInstanceAndExplicitStoreKeysIsolateAccounts() {
        let suiteName = "ProgressOverviewViewModelTests.ItemListStore"
        let accountDefaults = UserDefaults(suiteName: suiteName)!
        accountDefaults.removePersistentDomain(forName: suiteName)
        defer { accountDefaults.removePersistentDomain(forName: suiteName) }
        let firstStore = UserDefaultsProgressItemListConfigurationStore(
            defaults: accountDefaults,
            key: "progress-item-lists.account-a"
        )
        let otherStore = UserDefaultsProgressItemListConfigurationStore(
            defaults: accountDefaults,
            key: "progress-item-lists.account-b"
        )
        let firstAccount = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: firstStore
        )

        firstAccount.removeItemList(id: firstAccount.itemListConfigurations[0].id)

        XCTAssertTrue(firstAccount.itemListConfigurations.isEmpty)
        XCTAssertTrue(
            ProgressOverviewViewModel(
                repository: ProgressRepositoryMock(),
                itemListConfigurationStore: firstStore
            ).itemListConfigurations.isEmpty
        )
        XCTAssertEqual(
            ProgressOverviewViewModel(
                repository: ProgressRepositoryMock(),
                itemListConfigurationStore: otherStore
            ).itemListConfigurations,
            ProgressItemListConfiguration.defaultConfigurations
        )
    }

    func test_itemListConfigurations_whenAddSaveFails_rollsBackAndRetriesExactIntent() {
        let original = ProgressItemListConfiguration.defaultConfigurations
        let store = ControllableProgressItemListConfigurationStore(
            configurations: original,
            saveResults: [false, true]
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )

        let addedID = viewModel.addItemList(category: .recentlyBurned, theme: .crabCandy)
        let intended = original + [
            ProgressItemListConfiguration(
                id: addedID,
                category: .recentlyBurned,
                theme: .crabCandy
            )
        ]

        XCTAssertEqual(store.saveAttempts, [intended])
        XCTAssertEqual(viewModel.itemListConfigurations, original)
        XCTAssertEqual(viewModel.selectedItemList, .critical)
        XCTAssertNotNil(viewModel.itemListConfigurationErrorMessage)

        viewModel.retryItemListConfigurationSave()

        XCTAssertEqual(store.saveAttempts, [intended, intended])
        XCTAssertEqual(store.loadConfigurations(), intended)
        XCTAssertEqual(viewModel.itemListConfigurations, intended)
        XCTAssertEqual(viewModel.selectedItemList, .recentlyBurned)
        XCTAssertNil(viewModel.itemListConfigurationErrorMessage)
    }

    func test_itemListConfigurations_whenExistingMutationSaveFails_retriesExactIntent() {
        let original = [
            ProgressItemListConfiguration(
                id: "item-list-1",
                category: .critical,
                theme: .bloodAndMatcha
            ),
            ProgressItemListConfiguration(
                id: "item-list-2",
                category: .recentlyBurned,
                theme: .crabCandy
            )
        ]
        let store = ControllableProgressItemListConfigurationStore(
            configurations: original,
            saveResults: [false, true, false, true, false, true]
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )

        var intended = original
        intended[0].theme = .vintageCult
        viewModel.setItemListTheme(.vintageCult, for: "item-list-1")
        XCTAssertEqual(viewModel.itemListConfigurations, original)
        XCTAssertEqual(viewModel.selectedItemList, .critical)
        viewModel.retryItemListConfigurationSave()
        XCTAssertEqual(store.saveAttempts, [intended, intended])
        XCTAssertEqual(viewModel.itemListConfigurations, intended)
        XCTAssertEqual(viewModel.selectedItemList, .critical)

        let beforeCategory = intended
        intended[0].category = .recentlyUnlocked
        viewModel.setItemListCategory(.recentlyUnlocked, for: "item-list-1")
        XCTAssertEqual(viewModel.itemListConfigurations, beforeCategory)
        XCTAssertEqual(viewModel.selectedItemList, .critical)
        viewModel.retryItemListConfigurationSave()
        XCTAssertEqual(Array(store.saveAttempts.suffix(2)), [intended, intended])
        XCTAssertEqual(viewModel.itemListConfigurations, intended)
        XCTAssertEqual(viewModel.selectedItemList, .recentlyUnlocked)

        let beforeRemoval = intended
        intended.removeAll { $0.id == "item-list-2" }
        viewModel.removeItemList(id: "item-list-2")
        XCTAssertEqual(viewModel.itemListConfigurations, beforeRemoval)
        XCTAssertEqual(viewModel.selectedItemList, .recentlyUnlocked)
        viewModel.retryItemListConfigurationSave()
        XCTAssertEqual(Array(store.saveAttempts.suffix(2)), [intended, intended])
        XCTAssertEqual(viewModel.itemListConfigurations, intended)
        XCTAssertEqual(viewModel.selectedItemList, .recentlyUnlocked)
        XCTAssertNil(viewModel.itemListConfigurationErrorMessage)
    }

    func test_removeItemList_reconcilesSelectionToVisibleConfigurationOrder() {
        let configurations = [
            ProgressItemListConfiguration(
                id: "burned-1",
                category: .recentlyBurned,
                theme: .crabCandy
            ),
            ProgressItemListConfiguration(
                id: "burned-2",
                category: .recentlyBurned,
                theme: .vintageCult
            ),
            ProgressItemListConfiguration(
                id: "critical-1",
                category: .critical,
                theme: .bloodAndMatcha
            )
        ]
        let store = ControllableProgressItemListConfigurationStore(
            configurations: configurations,
            saveResults: [true, true, true]
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )
        _ = viewModel.focusItemList(.recentlyBurned)

        viewModel.removeItemList(id: "burned-1")
        XCTAssertEqual(viewModel.selectedItemList, .recentlyBurned)

        viewModel.removeItemList(id: "burned-2")
        XCTAssertEqual(viewModel.selectedItemList, .critical)

        viewModel.removeItemList(id: "critical-1")
        XCTAssertEqual(viewModel.selectedItemList, .critical)
        XCTAssertTrue(viewModel.itemListConfigurations.isEmpty)
    }

    func test_removeSelectedItemList_whenSaveFails_retryAppliesReconciledSelection() {
        let configurations = [
            ProgressItemListConfiguration(
                id: "burned-1",
                category: .recentlyBurned,
                theme: .crabCandy
            ),
            ProgressItemListConfiguration(
                id: "critical-1",
                category: .critical,
                theme: .bloodAndMatcha
            )
        ]
        let intended = [configurations[1]]
        let store = ControllableProgressItemListConfigurationStore(
            configurations: configurations,
            saveResults: [false, true]
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )
        _ = viewModel.focusItemList(.recentlyBurned)

        viewModel.removeItemList(id: "burned-1")

        XCTAssertEqual(viewModel.itemListConfigurations, configurations)
        XCTAssertEqual(viewModel.selectedItemList, .recentlyBurned)
        XCTAssertEqual(store.saveAttempts, [intended])

        viewModel.retryItemListConfigurationSave()

        XCTAssertEqual(store.saveAttempts, [intended, intended])
        XCTAssertEqual(viewModel.itemListConfigurations, intended)
        XCTAssertEqual(viewModel.selectedItemList, .critical)
        XCTAssertNil(viewModel.itemListConfigurationErrorMessage)
    }

    func test_init_afterSelectedCategoryRemoval_restoresFirstVisibleCategory() {
        let store = InMemoryProgressItemListConfigurationStore(
            configurations: [
                ProgressItemListConfiguration(
                    id: "burned-1",
                    category: .recentlyBurned,
                    theme: .crabCandy
                ),
                ProgressItemListConfiguration(
                    id: "unlocked-1",
                    category: .recentlyUnlocked,
                    theme: .pastelProphecy
                )
            ]
        )
        let original = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )
        _ = original.focusItemList(.recentlyBurned)
        original.removeItemList(id: "burned-1")

        let reconstructed = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )

        XCTAssertEqual(original.selectedItemList, .recentlyUnlocked)
        XCTAssertEqual(reconstructed.itemListConfigurations, original.itemListConfigurations)
        XCTAssertEqual(reconstructed.selectedItemList, .recentlyUnlocked)
    }

    func test_itemListConfigurations_newSuccessfulMutationClearsOlderPendingIntent() {
        let original = ProgressItemListConfiguration.defaultConfigurations
        let store = ControllableProgressItemListConfigurationStore(
            configurations: original,
            saveResults: [false, true]
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )

        viewModel.addItemList(category: .recentlyBurned, theme: .crabCandy)
        viewModel.setItemListTheme(.vintageCult, for: original[0].id)
        let successfulConfiguration = [
            ProgressItemListConfiguration(
                id: original[0].id,
                category: .critical,
                theme: .vintageCult
            )
        ]

        XCTAssertEqual(viewModel.itemListConfigurations, successfulConfiguration)
        XCTAssertNil(viewModel.itemListConfigurationErrorMessage)
        XCTAssertEqual(store.saveAttempts.count, 2)

        viewModel.retryItemListConfigurationSave()

        XCTAssertEqual(store.saveAttempts.count, 2)
        XCTAssertEqual(viewModel.itemListConfigurations, successfulConfiguration)
    }

    func test_focusItemList_whenMissingCategorySaveFails_preservesSelectionAndValidTarget() {
        let original = ProgressItemListConfiguration.defaultConfigurations
        let store = ControllableProgressItemListConfigurationStore(
            configurations: original,
            saveResults: [false]
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: store
        )

        let target = viewModel.focusItemList(.recentlyBurned)

        XCTAssertEqual(target, original[0].id)
        XCTAssertEqual(viewModel.selectedItemList, .critical)
        XCTAssertEqual(viewModel.itemListConfigurations, original)
        XCTAssertTrue(viewModel.itemListConfigurations.contains(where: { $0.id == target }))

        let emptyStore = ControllableProgressItemListConfigurationStore(
            configurations: [],
            saveResults: [false]
        )
        let emptyViewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: emptyStore
        )

        XCTAssertEqual(
            emptyViewModel.focusItemList(.recentlyBurned),
            ProgressOverviewViewModel.itemListsSectionScrollTarget
        )
        XCTAssertEqual(emptyViewModel.selectedItemList, .critical)
        XCTAssertTrue(emptyViewModel.itemListConfigurations.isEmpty)
    }

    func test_heatMapVisibleDates_monthAndPastYear_useExactLocalCalendarRanges() {
        let calendar = utcCalendar()
        let now = date(2024, 3, 10, calendar: calendar)
        let viewModel = ProgressHeatMapViewModel(
            activity: [:],
            now: now,
            calendar: calendar,
            configurationStore: InMemoryProgressHeatMapConfigurationStore()
        )

        XCTAssertEqual(viewModel.visibleDates.count, 31)
        XCTAssertEqual(viewModel.visibleDates.first, date(2024, 3, 1, calendar: calendar))
        XCTAssertEqual(viewModel.visibleDates.last, date(2024, 3, 31, calendar: calendar))
        XCTAssertEqual(viewModel.interactiveDates.last, now)

        viewModel.setMode(.year)
        viewModel.setYearPeriod(.pastYear)

        XCTAssertEqual(viewModel.visibleDates.count, 365)
        XCTAssertEqual(viewModel.visibleDates.first, date(2023, 3, 12, calendar: calendar))
        XCTAssertEqual(viewModel.visibleDates.last, now)
        XCTAssertEqual(Set(viewModel.visibleDates).count, 365)

        let mayWeek = viewModel.yearWeeks.first {
            $0.days.contains { $0.date == date(2023, 5, 1, calendar: calendar) }
        }
        XCTAssertEqual(
            mayWeek.flatMap(viewModel.monthAnchor),
            date(2023, 5, 1, calendar: calendar)
        )
    }

    func test_heatMapPeriodNavigation_usesFixedYearsAndStopsAtPastYear() {
        let calendar = utcCalendar()
        let now = date(2024, 8, 22, calendar: calendar)
        let activity = [
            date(2022, 4, 1, calendar: calendar): ProgressDailyActivity(reviews: 1, lessons: 0),
            date(2024, 8, 20, calendar: calendar): ProgressDailyActivity(reviews: 2, lessons: 1)
        ]
        let viewModel = ProgressHeatMapViewModel(
            activity: activity,
            now: now,
            calendar: calendar,
            configurationStore: InMemoryProgressHeatMapConfigurationStore()
        )
        viewModel.setMode(.year)
        viewModel.setYearPeriod(.pastYear)

        XCTAssertEqual(viewModel.availableYearPeriods, [.pastYear, .fixed(2024), .fixed(2023), .fixed(2022)])
        XCTAssertFalse(viewModel.canNavigateForward)

        viewModel.navigate(by: -1)

        XCTAssertEqual(viewModel.configuration.yearPeriod, .fixed(2024))
        XCTAssertTrue(viewModel.canNavigateForward)
        XCTAssertEqual(viewModel.visibleDates.first, date(2024, 1, 1, calendar: calendar))
        XCTAssertEqual(viewModel.visibleDates.last, now)

        viewModel.navigate(by: 1)

        XCTAssertEqual(viewModel.configuration.yearPeriod, .pastYear)
        XCTAssertFalse(viewModel.canNavigateForward)
    }

    func test_heatMapYearPeriodGroups_separateRollingFromFixedYearsInOfficialOrder() {
        let calendar = utcCalendar()
        let now = date(2024, 8, 22, calendar: calendar)
        let activity = [
            date(2022, 4, 1, calendar: calendar): ProgressDailyActivity(reviews: 1, lessons: 0),
            date(2024, 8, 20, calendar: calendar): ProgressDailyActivity(reviews: 2, lessons: 1)
        ]
        let viewModel = ProgressHeatMapViewModel(
            activity: activity,
            now: now,
            calendar: calendar,
            configurationStore: InMemoryProgressHeatMapConfigurationStore()
        )

        XCTAssertEqual(
            viewModel.availableYearPeriodGroups,
            [
                ProgressHeatMapYearPeriodGroup(kind: .rolling, periods: [.pastYear]),
                ProgressHeatMapYearPeriodGroup(
                    kind: .years,
                    periods: [.fixed(2024), .fixed(2023), .fixed(2022)]
                )
            ]
        )
        XCTAssertEqual(viewModel.availableYearPeriodGroups.map(\.title), ["Rolling", "Years"])
    }

    func test_heatMapSelectionAndTheme_preserveSeparateTotalsAndToggleLocks() {
        let calendar = utcCalendar()
        let now = date(2024, 4, 18, calendar: calendar)
        let populatedDay = date(2024, 4, 3, calendar: calendar)
        let activity = [
            populatedDay: ProgressDailyActivity(reviews: 7, lessons: 2),
            date(2024, 4, 8, calendar: calendar): ProgressDailyActivity(reviews: 4, lessons: 1)
        ]
        let viewModel = ProgressHeatMapViewModel(
            activity: activity,
            now: now,
            calendar: calendar,
            configurationStore: InMemoryProgressHeatMapConfigurationStore()
        )

        XCTAssertEqual(viewModel.periodTotals, ProgressHeatMapTotals(reviews: 11, lessons: 3))

        viewModel.toggleDay(populatedDay)
        XCTAssertEqual(viewModel.selection, .day(populatedDay))
        XCTAssertEqual(viewModel.selectedTotals, ProgressHeatMapTotals(reviews: 7, lessons: 2))

        viewModel.setTheme(.vintageCult)
        XCTAssertEqual(viewModel.periodTotals, ProgressHeatMapTotals(reviews: 11, lessons: 3))

        viewModel.toggleDay(populatedDay)
        XCTAssertNil(viewModel.selection)

        viewModel.setMode(.year)
        let april = date(2024, 4, 1, calendar: calendar)
        viewModel.toggleMonth(april)
        XCTAssertEqual(viewModel.selection, .month(april))
        XCTAssertEqual(viewModel.selectedTotals, ProgressHeatMapTotals(reviews: 11, lessons: 3))
        viewModel.toggleMonth(april)
        XCTAssertNil(viewModel.selection)
    }

    func test_heatMapConfiguration_reconstructsSameAccountAndIsolatesAnotherAccount() {
        let calendar = utcCalendar()
        let now = date(2024, 8, 22, calendar: calendar)
        let accountStore = InMemoryProgressHeatMapConfigurationStore()
        let activity = [
            date(2023, 2, 1, calendar: calendar): ProgressDailyActivity(reviews: 1, lessons: 0)
        ]
        let first = ProgressHeatMapViewModel(
            activity: activity,
            now: now,
            calendar: calendar,
            configurationStore: accountStore
        )

        first.setMode(.year)
        first.setYearPeriod(.fixed(2023))
        first.setTheme(.crabCandy)
        first.toggleDay(date(2023, 2, 1, calendar: calendar))

        XCTAssertEqual(
            first.selection,
            .day(date(2023, 2, 1, calendar: calendar))
        )

        let reconstructed = ProgressHeatMapViewModel(
            activity: activity,
            now: now,
            calendar: calendar,
            configurationStore: accountStore
        )
        let otherAccount = ProgressHeatMapViewModel(
            activity: [:],
            now: now,
            calendar: calendar,
            configurationStore: InMemoryProgressHeatMapConfigurationStore()
        )

        XCTAssertEqual(reconstructed.configuration.mode, .year)
        XCTAssertEqual(reconstructed.configuration.yearPeriod, .fixed(2023))
        XCTAssertEqual(reconstructed.configuration.theme, .crabCandy)
        XCTAssertNil(reconstructed.selection)
        XCTAssertEqual(otherAccount.configuration, .default)
        XCTAssertNil(otherAccount.selection)
    }

    func test_heatMapModeSwitch_mapsCurrentAnchorBetweenMonthAndFixedYear() {
        let calendar = utcCalendar()
        let now = date(2024, 8, 22, calendar: calendar)
        let april = date(2023, 4, 1, calendar: calendar)
        let viewModel = ProgressHeatMapViewModel(
            activity: [april: ProgressDailyActivity(reviews: 1, lessons: 0)],
            now: now,
            calendar: calendar,
            configurationStore: InMemoryProgressHeatMapConfigurationStore()
        )

        viewModel.setMonth(april)
        viewModel.setMode(.year)

        XCTAssertEqual(viewModel.configuration.yearPeriod, .fixed(2023))

        viewModel.setMode(.month)

        XCTAssertEqual(viewModel.selectedMonth, date(2023, 12, 1, calendar: calendar))
    }

    func test_heatMapInitialization_sanitizesFutureAnchorAndUnavailableFixedYear() {
        let calendar = utcCalendar()
        let now = date(2024, 8, 22, calendar: calendar)
        let store = InMemoryProgressHeatMapConfigurationStore(
            configuration: ProgressHeatMapConfiguration(
                mode: .month,
                theme: .pastelProphecy,
                monthAnchor: date(2028, 1, 1, calendar: calendar),
                yearPeriod: .fixed(2099)
            )
        )

        let viewModel = ProgressHeatMapViewModel(
            activity: [:],
            now: now,
            calendar: calendar,
            configurationStore: store
        )

        XCTAssertEqual(viewModel.selectedMonth, date(2024, 8, 1, calendar: calendar))
        XCTAssertEqual(viewModel.configuration.yearPeriod, .pastYear)
        XCTAssertEqual(store.loadConfiguration(), viewModel.configuration)
    }

    func test_heatMapUserDefaultsStore_explicitKeysIsolateAccountsAndSupportReset() {
        let suiteName = "ProgressOverviewViewModelTests.HeatMapStore"
        let accountDefaults = UserDefaults(suiteName: suiteName)!
        accountDefaults.removePersistentDomain(forName: suiteName)
        defer { accountDefaults.removePersistentDomain(forName: suiteName) }
        let firstStore = UserDefaultsProgressHeatMapConfigurationStore(
            defaults: accountDefaults,
            key: "progress-heatmap.account-a"
        )
        let secondStore = UserDefaultsProgressHeatMapConfigurationStore(
            defaults: accountDefaults,
            key: "progress-heatmap.account-b"
        )
        let configured = ProgressHeatMapConfiguration(
            mode: .year,
            theme: .vintageCult,
            monthAnchor: nil,
            yearPeriod: .pastYear
        )

        firstStore.saveConfiguration(configured)

        XCTAssertEqual(firstStore.loadConfiguration(), configured)
        XCTAssertEqual(secondStore.loadConfiguration(), .default)

        accountDefaults.removeObject(forKey: "progress-heatmap.account-a")

        XCTAssertEqual(firstStore.loadConfiguration(), .default)
    }

    func test_heatMapUpdate_preservesInRangeSelectionAndClearsOutOfRangeSelection() {
        let calendar = utcCalendar()
        let now = date(2024, 4, 18, calendar: calendar)
        let selectedDay = date(2024, 4, 3, calendar: calendar)
        let viewModel = ProgressHeatMapViewModel(
            activity: [selectedDay: ProgressDailyActivity(reviews: 1, lessons: 0)],
            now: now,
            calendar: calendar,
            configurationStore: InMemoryProgressHeatMapConfigurationStore()
        )

        viewModel.toggleDay(selectedDay)
        viewModel.update(
            activity: [selectedDay: ProgressDailyActivity(reviews: 2, lessons: 0)],
            now: now
        )
        XCTAssertEqual(viewModel.selection, .day(selectedDay))
        XCTAssertEqual(viewModel.selectedTotals, ProgressHeatMapTotals(reviews: 2, lessons: 0))

        viewModel.setMonth(date(2024, 3, 1, calendar: calendar))
        XCTAssertNil(viewModel.selection)
    }

    func test_heatMapVisibleDates_acrossDaylightSavingTime_useLocalMidnightsAndInjectedLabels() {
        let calendar = calendar(timeZoneIdentifier: "America/New_York")
        let now = date(2024, 3, 11, calendar: calendar)
        let transitionDay = date(2024, 3, 10, calendar: calendar)
        let dayAfterTransition = date(2024, 3, 11, calendar: calendar)
        let viewModel = ProgressHeatMapViewModel(
            activity: [:],
            now: now,
            calendar: calendar,
            locale: Locale(identifier: "en_US_POSIX"),
            configurationStore: InMemoryProgressHeatMapConfigurationStore()
        )

        viewModel.setMode(.year)
        viewModel.setYearPeriod(.pastYear)

        XCTAssertEqual(viewModel.visibleDates.count, 365)
        XCTAssertTrue(viewModel.visibleDates.contains(transitionDay))
        XCTAssertEqual(calendar.component(.hour, from: transitionDay), 0)
        XCTAssertEqual(
            dayAfterTransition.timeIntervalSince(transitionDay),
            23 * 60 * 60,
            accuracy: 0.001
        )
        XCTAssertEqual(viewModel.formattedCompleteDate(transitionDay), "Sunday, March 10, 2024")
    }

    func test_heatMapVisibleDates_fixedPriorLeapYear_includeLeapDayAndFullYear() {
        let calendar = utcCalendar()
        let now = date(2024, 8, 22, calendar: calendar)
        let leapDay = date(2020, 2, 29, calendar: calendar)
        let viewModel = ProgressHeatMapViewModel(
            activity: [leapDay: ProgressDailyActivity(reviews: 1, lessons: 0)],
            now: now,
            calendar: calendar,
            configurationStore: InMemoryProgressHeatMapConfigurationStore()
        )

        viewModel.setMode(.year)
        viewModel.setYearPeriod(.fixed(2020))

        XCTAssertEqual(viewModel.visibleDates.count, 366)
        XCTAssertEqual(viewModel.visibleDates.first, date(2020, 1, 1, calendar: calendar))
        XCTAssertEqual(viewModel.visibleDates.last, date(2020, 12, 31, calendar: calendar))
        XCTAssertTrue(viewModel.visibleDates.contains(leapDay))
        XCTAssertEqual(viewModel.periodTotals, ProgressHeatMapTotals(reviews: 1, lessons: 0))
    }

    func test_heatMapMonthNavigation_stopsAtLoadedHistoryAndCurrentMonthBounds() {
        let calendar = utcCalendar()
        let now = date(2024, 3, 10, calendar: calendar)
        let earliestMonth = date(2023, 1, 1, calendar: calendar)
        let currentMonth = date(2024, 3, 1, calendar: calendar)
        let viewModel = ProgressHeatMapViewModel(
            activity: [earliestMonth: ProgressDailyActivity(reviews: 1, lessons: 0)],
            now: now,
            calendar: calendar,
            configurationStore: InMemoryProgressHeatMapConfigurationStore()
        )

        XCTAssertEqual(viewModel.periodLabel(afterNavigationBy: -1), "February 2024")
        XCTAssertNil(viewModel.periodLabel(afterNavigationBy: 1))
        XCTAssertEqual(viewModel.availableMonthGroups.map(\.year), [2024, 2023])

        for _ in 0..<24 {
            viewModel.navigate(by: -1)
        }

        XCTAssertEqual(viewModel.selectedMonth, earliestMonth)
        XCTAssertFalse(viewModel.canNavigateBackward)
        XCTAssertEqual(viewModel.periodLabel(afterNavigationBy: 1), "February 2023")

        for _ in 0..<24 {
            viewModel.navigate(by: 1)
        }

        XCTAssertEqual(viewModel.selectedMonth, currentMonth)
        XCTAssertFalse(viewModel.canNavigateForward)
    }

    func test_heatMapNavigation_whenAccountPredatesFirstActivity_includesEmptyAccountPeriods() {
        let calendar = utcCalendar()
        let accountStart = date(2022, 1, 18, calendar: calendar)
        let firstActivity = date(2023, 4, 9, calendar: calendar)
        let now = date(2024, 8, 22, calendar: calendar)
        let viewModel = ProgressHeatMapViewModel(
            now: now,
            calendar: calendar,
            configurationStore: InMemoryProgressHeatMapConfigurationStore(),
            hasLoadedActivityContext: false
        )

        viewModel.update(
            activity: [
                firstActivity: ProgressDailyActivity(reviews: 2, lessons: 1)
            ],
            now: now,
            historyStart: accountStart
        )

        XCTAssertEqual(viewModel.availableMonths.last, date(2022, 1, 1, calendar: calendar))
        XCTAssertEqual(
            viewModel.availableYearPeriods,
            [.pastYear, .fixed(2024), .fixed(2023), .fixed(2022)]
        )

        viewModel.setMonth(accountStart)
        XCTAssertEqual(viewModel.periodTotals, .zero)

        viewModel.setMode(.year)
        viewModel.setYearPeriod(.fixed(2022))
        XCTAssertEqual(viewModel.periodTotals, .zero)
    }

    private func utcCalendar() -> Calendar {
        calendar(timeZoneIdentifier: "GMT")
    }

    private func makeLevelProgressSnapshot(
        currentLevel: Int,
        highestSubjectLevel: Int
    ) -> ProgressSnapshot {
        let now = Date(timeIntervalSince1970: 1_800_100_000)
        let subjects = (1...highestSubjectLevel).map { level in
            SubjectSnapshot(
                id: 10_000 + level,
                object: SubjectType.kanji.rawValue,
                characters: "字",
                slug: "level-\(level)-kanji",
                level: level,
                meanings: [
                    MeaningSnapshot(
                        meaning: "Level \(level)",
                        primary: true,
                        acceptedAnswer: true
                    )
                ],
                readings: []
            )
        }
        let assignments = (1...min(currentLevel, highestSubjectLevel)).map { level in
            AssignmentSnapshot(
                id: 20_000 + level,
                subjectID: 10_000 + level,
                subjectType: .kanji,
                srsStage: level == 1 ? 5 : 2,
                availableAt: nil,
                unlockedAt: now,
                startedAt: now,
                passedAt: level == 1 ? now : nil,
                burnedAt: nil,
                hidden: false
            )
        }
        return ProgressSnapshot(
            currentLevel: currentLevel,
            accountStartedAt: now,
            subjects: subjects,
            assignments: assignments,
            reviews: [],
            reviewStatistics: [],
            lastSyncDate: now,
            now: now,
            calendar: utcCalendar()
        )
    }

    private func makeSparseProgressSnapshot(
        currentLevel: Int?,
        accountStartedAt: Date? = Date(timeIntervalSince1970: 1_800_100_000),
        reviews: [ReviewData] = [],
        reviewStatistics: [ReviewStatisticData] = []
    ) -> ProgressSnapshot {
        ProgressSnapshot(
            currentLevel: currentLevel,
            accountStartedAt: accountStartedAt,
            subjects: [],
            assignments: [],
            reviews: reviews,
            reviewStatistics: reviewStatistics,
            lastSyncDate: nil,
            now: Date(timeIntervalSince1970: 1_800_100_000),
            calendar: utcCalendar()
        )
    }

    private func makeItemListSubject(id: Int) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: SubjectType.kanji.rawValue,
            characters: "字",
            slug: "item-\(id)",
            level: 10,
            meanings: [
                MeaningSnapshot(meaning: "Item \(id)", primary: true, acceptedAnswer: true)
            ],
            readings: []
        )
    }

    private func makeItemListAssignment(
        subjectID: Int,
        unlockedAt: Date,
        burnedAt: Date
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: subjectID + 1_000,
            subjectID: subjectID,
            subjectType: .kanji,
            srsStage: 9,
            availableAt: nil,
            unlockedAt: unlockedAt,
            startedAt: unlockedAt,
            passedAt: unlockedAt,
            burnedAt: burnedAt,
            hidden: false
        )
    }

    private func makeItemListStatistic(subjectID: Int, percentage: Int) -> ReviewStatisticData {
        ReviewStatisticData(
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            subjectID: subjectID,
            subjectType: .kanji,
            meaningCorrect: percentage,
            meaningIncorrect: 100 - percentage,
            meaningMaxStreak: 1,
            meaningCurrentStreak: 1,
            readingCorrect: 0,
            readingIncorrect: 0,
            readingMaxStreak: 0,
            readingCurrentStreak: 0,
            percentageCorrect: percentage,
            hidden: false
        )
    }

    private func calendar(timeZoneIdentifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }
}

private final class ProgressRepositoryMock: ProgressRepositoryProtocol, @unchecked Sendable {
    var snapshot: ProgressSnapshot = .empty
    var error: Error?
    var delayNanoseconds: UInt64 = 0

    func fetchProgress(now _: Date) async throws -> ProgressSnapshot {
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        if let error { throw error }
        return snapshot
    }
}

private actor HeldProgressRepository: ProgressRepositoryProtocol {
    private enum HarnessError: Error {
        case unexpectedRequest(Int)
    }

    private var nextRequestID = 0
    private let requestStartedExpectations: [XCTestExpectation]
    private var startedRequests: [Int] = []
    private var fetchContinuations: [Int: CheckedContinuation<ProgressSnapshot, Error>] = [:]
    private var rejectsNewRequests = false

    init(requestStartedExpectations: [XCTestExpectation]) {
        self.requestStartedExpectations = requestStartedExpectations
    }

    func fetchProgress(now _: Date) async throws -> ProgressSnapshot {
        guard !rejectsNewRequests else { throw CancellationError() }
        let requestID = nextRequestID
        nextRequestID += 1
        startedRequests.append(requestID)
        guard requestStartedExpectations.indices.contains(requestID) else {
            throw HarnessError.unexpectedRequest(requestID)
        }
        requestStartedExpectations[requestID].fulfill()
        return try await withCheckedThrowingContinuation { continuation in
            fetchContinuations[requestID] = continuation
        }
    }

    func startedRequestIDs() -> [Int] {
        startedRequests
    }

    @discardableResult
    func succeed(request: Int, with snapshot: ProgressSnapshot) -> Bool {
        guard let continuation = fetchContinuations.removeValue(forKey: request) else {
            return false
        }
        continuation.resume(returning: snapshot)
        return true
    }

    func cancelAllRequests() {
        rejectsNewRequests = true
        let continuations = Array(fetchContinuations.values)
        fetchContinuations.removeAll()
        continuations.forEach { $0.resume(throwing: CancellationError()) }
    }
}

private enum ProgressTaskID: Hashable, Sendable {
    case load
    case refresh
}

private actor ProgressTaskCompletionTracker {
    private var completed: Set<ProgressTaskID> = []

    func markCompleted(_ taskID: ProgressTaskID) {
        completed.insert(taskID)
    }

    func hasCompleted(_ taskIDs: Set<ProgressTaskID>) -> Bool {
        taskIDs.isSubset(of: completed)
    }

    func waitForCompletion(
        of taskIDs: Set<ProgressTaskID>,
        attempts: Int = 100,
        intervalNanoseconds: UInt64 = 10_000_000
    ) async -> Bool {
        for _ in 0..<attempts {
            if taskIDs.isSubset(of: completed) {
                return true
            }
            try? await Task.sleep(nanoseconds: intervalNanoseconds)
        }
        return taskIDs.isSubset(of: completed)
    }
}

@MainActor
private final class ControllableProgressItemListConfigurationStore:
    ProgressItemListConfigurationStore {
    private var configurations: [ProgressItemListConfiguration]
    private var saveResults: [Bool]
    private(set) var saveAttempts: [[ProgressItemListConfiguration]] = []

    init(
        configurations: [ProgressItemListConfiguration],
        saveResults: [Bool]
    ) {
        self.configurations = configurations
        self.saveResults = saveResults
    }

    func loadConfigurations() -> [ProgressItemListConfiguration] {
        configurations
    }

    func saveConfigurations(_ configurations: [ProgressItemListConfiguration]) -> Bool {
        saveAttempts.append(configurations)
        let result = saveResults.isEmpty ? true : saveResults.removeFirst()
        if result {
            self.configurations = configurations
        }
        return result
    }
}

@MainActor
struct ProgressRetainedActivityPresentationTests {
    @Test("Retained review counts remain presentable without subject or assignment details")
    func retainedCountsDoNotRequireCatalogDetails() {
        let snapshot = retainedSnapshot()

        #expect(snapshot.subjects.isEmpty)
        #expect(snapshot.assignments.isEmpty)
        #expect(ProgressEmptyStatePresentation.showsRetainedActivity(for: snapshot))
        #expect(ProgressEmptyStatePresentation.resolve(for: snapshot) == .historyUnavailable)
        #expect(snapshot.summary(for: .today).completed == 1)
        #expect(snapshot.summary(for: .today).correctPercentage == nil)
        #expect(ProgressOverviewViewModel.correctPercentageGuidance(
            for: snapshot.summary(for: .today).correctPercentage,
            completed: snapshot.summary(for: .today).completed
        ) == .questionDetailsUnavailable)
    }

    @Test("An empty level-one cache establishes no-study history only with explicit complete coverage", arguments: [false, true])
    func emptyLevelOneUsesInjectedHistoryCoverage(isComplete: Bool) {
        let snapshot = retainedSnapshot(hasActivity: false)
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            studyStreakHistoryCoverage: isComplete
                ? .complete(startedAt: snapshot.referenceDate)
                : .productionUnavailable
        )

        #expect(viewModel.hasCompleteStudyHistory == isComplete)
        #expect(ProgressEmptyStatePresentation.resolve(
            for: snapshot,
            hasCompleteStudyHistory: viewModel.hasCompleteStudyHistory
        ) == (isComplete ? .notStarted(level: 1) : .noHistory))
        #expect(ProgressEmptyStatePresentation.showsRetainedActivity(for: snapshot) == false)
        #expect(snapshot.activityCoverage == .retainedLocalHistory)
    }

    @Test("Unavailable accuracy differs from an empty period and measured zero accuracy")
    func missingQuestionDetailsWithholdLearningZoneGuidance() {
        #expect(ProgressOverviewViewModel.correctPercentageGuidance(for: nil, completed: 1) == .questionDetailsUnavailable)
        #expect(ProgressOverviewViewModel.correctPercentageGuidance(for: nil, completed: 0) == .noData)
        #expect(ProgressOverviewViewModel.correctPercentageGuidance(for: 0, completed: 1) == .belowLearningZone)
    }

    @Test("A failed checked-history refresh retains the previously loaded nonzero counts")
    func checkedHistoryRefreshFailureKeepsRetainedSnapshot() async {
        func statistic(meaningCorrect: Int) -> ReviewStatisticData {
            ReviewStatisticData(
                createdAt: .distantPast, subjectID: 420, subjectType: .kanji,
                meaningCorrect: meaningCorrect, meaningIncorrect: 1, meaningMaxStreak: 1, meaningCurrentStreak: 1,
                readingCorrect: 1, readingIncorrect: meaningCorrect, readingMaxStreak: 1, readingCurrentStreak: 1,
                percentageCorrect: 50, hidden: false
            )
        }

        let repository = ProgressRepositoryMock()
        let snapshot = retainedSnapshot(statistics: [statistic(meaningCorrect: 1)])
        repository.snapshot = snapshot
        let viewModel = ProgressOverviewViewModel(repository: repository)
        await viewModel.load()
        repository.error = RetainedReviewActivityReadError.missingCompletionDate
        repository.snapshot = retainedSnapshot(statistics: [statistic(meaningCorrect: 3)])

        await viewModel.refresh()

        #expect(viewModel.state == .loaded)
        #expect(viewModel.snapshot == snapshot)
        #expect(viewModel.snapshot?.summary(for: .today).completed == 1)
        #expect(viewModel.snapshot?.answerAccuracy.meaning.total == 2)
        #expect(viewModel.snapshot?.answerAccuracy.reading.total == 2)
        #expect(viewModel.isSnapshotStale)
        #expect(viewModel.errorMessage != nil)

        repository.error = nil
        await viewModel.refresh()

        #expect(viewModel.snapshot?.answerAccuracy.meaning.total == 4)
        #expect(viewModel.snapshot?.answerAccuracy.meaning.percentage == 75)
        #expect(viewModel.snapshot?.answerAccuracy.reading.percentage == 25)
        #expect(viewModel.isSnapshotStale == false)
        #expect(viewModel.errorMessage == nil)
    }

    private func retainedSnapshot(
        hasActivity: Bool = true, statistics: [ReviewStatisticData] = []
    ) -> ProgressSnapshot {
        let completedAt = Date(timeIntervalSince1970: 1_791_300_000)
        return ProgressSnapshot(
            currentLevel: 1,
            accountStartedAt: completedAt.addingTimeInterval(-86_400 * 365),
            subjects: [],
            assignments: [],
            retainedReviewActivity: hasActivity ? [RetainedReviewActivity(
                assignmentID: 42,
                subjectID: 420,
                completedAt: completedAt,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0
            )] : [],
            reviewStatistics: statistics,
            lastSyncDate: nil,
            now: completedAt.addingTimeInterval(1)
        )
    }
}

#if DEBUG
@MainActor
struct ProgressItemListFailureFixtureTests {
    @Test
    func test_failedConfiguration_preservesBytesRetriesExactInstanceAndDoesNotRearm() throws {
        let suiteName = "ProgressItemListFailureFixtureTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "item-lists"
        let consumedKey = "\(key).saveFailureOnce.consumed"
        let original = [
            ProgressItemListConfiguration(id: "primary", category: .critical, theme: .bloodAndMatcha),
            ProgressItemListConfiguration(id: "secondary", category: .critical, theme: .pastelProphecy)
        ]
        let base = UserDefaultsProgressItemListConfigurationStore(defaults: defaults, key: key)
        try #require(base.saveConfigurations(original))
        let fixture = FixtureFailOnceProgressItemListConfigurationStore(
            base: base, defaults: defaults, consumedKey: consumedKey
        )
        try #require(fixture.saveConfigurations(original))
        #expect(!defaults.bool(forKey: consumedKey))
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: fixture
        )
        var intended = original
        intended[1].category = .recentlyUnlocked
        let committedBytes = try #require(defaults.data(forKey: key))

        viewModel.setItemListCategory(.recentlyUnlocked, for: "secondary")

        #expect(viewModel.itemListConfigurations == original)
        #expect(viewModel.selectedItemList == .critical)
        #expect(viewModel.itemListConfigurationErrorMessage != nil)
        #expect(defaults.data(forKey: key) == committedBytes)

        viewModel.retryItemListConfigurationSave()

        #expect(viewModel.itemListConfigurations == intended)
        #expect(viewModel.selectedItemList == .recentlyUnlocked)
        #expect(viewModel.itemListConfigurationErrorMessage == nil)
        #expect(base.loadConfigurations() == intended)

        let restored = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: FixtureFailOnceProgressItemListConfigurationStore(
                base: UserDefaultsProgressItemListConfigurationStore(defaults: defaults, key: key),
                defaults: defaults,
                consumedKey: consumedKey
            )
        )
        #expect(restored.itemListConfigurations == intended)
        restored.setItemListTheme(.crabCandy, for: "secondary")
        intended[1].theme = .crabCandy
        #expect(restored.itemListConfigurations == intended)
        #expect(restored.itemListConfigurationErrorMessage == nil)
        #expect(base.loadConfigurations() == intended)

        let otherKey = "other-item-lists"
        let otherBase = UserDefaultsProgressItemListConfigurationStore(defaults: defaults, key: otherKey)
        try #require(otherBase.saveConfigurations(original))
        let otherFixture = FixtureFailOnceProgressItemListConfigurationStore(
            base: otherBase, defaults: defaults, consumedKey: "\(otherKey).saveFailureOnce.consumed"
        )
        #expect(!otherFixture.saveConfigurations(intended))
        #expect(otherBase.loadConfigurations() == original)
        #expect(base.loadConfigurations() == intended)
    }

    @Test
    func test_consumedFailure_stillPropagatesUnderlyingSaveFailureBeforeRetry() throws {
        let suiteName = "ProgressItemListFailureFixtureTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let original = ProgressItemListConfiguration.defaultConfigurations
        let base = ControllableProgressItemListConfigurationStore(
            configurations: original, saveResults: [false, true]
        )
        let viewModel = ProgressOverviewViewModel(
            repository: ProgressRepositoryMock(),
            itemListConfigurationStore: FixtureFailOnceProgressItemListConfigurationStore(
                base: base, defaults: defaults, consumedKey: "item-lists.failure.consumed"
            )
        )
        let addedID = viewModel.addItemList(category: .recentlyBurned)
        #expect(base.saveAttempts.isEmpty)
        #expect(viewModel.itemListConfigurations == original)

        viewModel.retryItemListConfigurationSave()

        #expect(base.saveAttempts.count == 1)
        #expect(viewModel.itemListConfigurations == original)
        #expect(viewModel.itemListConfigurationErrorMessage != nil)
        #expect(base.loadConfigurations() == original)

        viewModel.retryItemListConfigurationSave()

        let intended = original + [ProgressItemListConfiguration(
            id: addedID, category: .recentlyBurned, theme: .bloodAndMatcha
        )]
        #expect(base.saveAttempts == [intended, intended])
        #expect(viewModel.itemListConfigurations == intended)
        #expect(base.loadConfigurations() == intended)
        #expect(viewModel.itemListConfigurationErrorMessage == nil)
    }
}
#endif

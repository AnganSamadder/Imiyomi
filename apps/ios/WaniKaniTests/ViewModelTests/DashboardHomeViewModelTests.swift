import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class DashboardHomeViewModelTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_736_956_800)
    private var repository: MockDashboardRepository!
    private var sut: DashboardHomeViewModel!

    override func setUp() {
        super.setUp()
        repository = MockDashboardRepository()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now)
        )
    }

    override func tearDown() {
        sut = nil
        repository = nil
        super.tearDown()
    }

    func test_load_whenRepositorySucceeds_setsLoadedForecast() async {
        let firstHour = now.addingTimeInterval(3_600)
        repository.mockAssignments = [
            AssignmentSnapshot(
                id: 1,
                subjectID: 10,
                subjectType: .kanji,
                srsStage: 2,
                availableAt: now,
                unlockedAt: now.addingTimeInterval(-86_400),
                startedAt: now.addingTimeInterval(-43_200),
                passedAt: nil,
                burnedAt: nil,
                hidden: false
            )
        ]
        repository.mockSummary = Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: nil,
            data: SummaryData(
                lessons: [LessonSummary(availableAt: now, subjectIDs: [1, 2])],
                reviews: [
                    ReviewSummary(availableAt: now, subjectIDs: [10, 11, 12]),
                    ReviewSummary(availableAt: firstHour, subjectIDs: [13, 14])
                ],
                nextReviewsAt: firstHour
            )
        )
        repository.mockProgress = DashboardProgressSnapshot(
            currentLevel: 5,
            radicalProgress: DashboardItemProgress(passed: 9, total: 27),
            kanjiProgress: DashboardItemProgress(passed: 32, total: 45),
            vocabularyProgress: DashboardItemProgress(passed: 18, total: 88),
            srsStageCounts: SRSStageCounts(
                apprentice: 42,
                guru: 84,
                master: 21,
                enlightened: 13,
                burned: 120
            ),
            reviewsCompletedToday: 19,
            reviewsCompletedPreviousDay: 14
        )

        await sut.load()

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.lessonsCount, 2)
        XCTAssertEqual(sut.reviewsCount, 3)
        XCTAssertEqual(
            sut.lessonsMetricPresentation,
            DashboardSessionMetricPresentation(
                displayValue: "2",
                accessibilityValue: "2 available",
                isActionEnabled: true
            )
        )
        XCTAssertEqual(
            sut.reviewsMetricPresentation,
            DashboardSessionMetricPresentation(
                displayValue: "3",
                accessibilityValue: "3 available",
                isActionEnabled: true
            )
        )
        XCTAssertEqual(sut.forecast?.reviewWorkloadAtHorizon, 5)
        XCTAssertEqual(sut.forecast?.hourlyReviews.first?.incomingCount, 2)
        XCTAssertEqual(sut.assignmentForecast?.apprenticeAvailableNowCount, 1)
        XCTAssertEqual(sut.assignmentForecast?.dailyReviews.count, 5)
        XCTAssertEqual(sut.nextReviewText, "Reviews are ready now")
        XCTAssertEqual(sut.progress?.currentLevel, 5)
        XCTAssertEqual(sut.progress?.radicalProgress, DashboardItemProgress(passed: 9, total: 27))
        XCTAssertEqual(sut.progress?.kanjiProgress, DashboardItemProgress(passed: 32, total: 45))
        XCTAssertEqual(sut.progress?.vocabularyProgress, DashboardItemProgress(passed: 18, total: 88))
        XCTAssertEqual(sut.progress?.srsStageCounts.apprentice, 42)
        XCTAssertEqual(sut.progress?.reviewsCompletedToday, 19)
        XCTAssertEqual(sut.progress?.reviewsCompletedPreviousDay, 14)
    }

    func test_setForecastPeriodVisible_whenConfigured_updatesIndependentlyAndSurvivesRefresh() async {
        stubEmptyDashboard()
        await sut.load()

        XCTAssertTrue(sut.isForecastPeriodVisible(.next24Hours))
        XCTAssertTrue(sut.isForecastPeriodVisible(.next5Days))

        sut.setForecastPeriod(.next24Hours, isVisible: false)

        await sut.refresh()

        XCTAssertFalse(sut.isForecastPeriodVisible(.next24Hours))
        XCTAssertTrue(sut.isForecastPeriodVisible(.next5Days))

        sut.setForecastPeriod(.next5Days, isVisible: false)

        XCTAssertFalse(sut.isForecastPeriodVisible(.next24Hours))
        XCTAssertFalse(sut.isForecastPeriodVisible(.next5Days))

        sut.setForecastPeriod(.next24Hours, isVisible: true)

        XCTAssertTrue(sut.isForecastPeriodVisible(.next24Hours))
        XCTAssertFalse(sut.isForecastPeriodVisible(.next5Days))
    }

    func test_load_whenQueuesAreEmpty_presentsSynchronizedZeroesAsAvailableActions() async {
        stubEmptyDashboard()

        await sut.load()

        XCTAssertEqual(
            sut.lessonsMetricPresentation,
            DashboardSessionMetricPresentation(
                displayValue: "0",
                accessibilityValue: "0 available",
                isActionEnabled: true
            )
        )
        XCTAssertEqual(
            sut.reviewsMetricPresentation,
            DashboardSessionMetricPresentation(
                displayValue: "0",
                accessibilityValue: "0 available",
                isActionEnabled: true
            )
        )
    }

    func test_setPriorityReviewsVisible_whenConfigured_updatesEachForecastPeriodIndependentlyAndSurvivesRefresh() async {
        stubEmptyDashboard()
        await sut.load()

        XCTAssertTrue(sut.isPriorityReviewsVisible(.next24Hours))
        XCTAssertTrue(sut.isPriorityReviewsVisible(.next5Days))

        sut.setPriorityReviews(.next24Hours, isVisible: false)

        await sut.refresh()

        XCTAssertFalse(sut.isPriorityReviewsVisible(.next24Hours))
        XCTAssertTrue(sut.isPriorityReviewsVisible(.next5Days))

        sut.setPriorityReviews(.next5Days, isVisible: false)
        sut.setPriorityReviews(.next24Hours, isVisible: true)

        XCTAssertTrue(sut.isPriorityReviewsVisible(.next24Hours))
        XCTAssertFalse(sut.isPriorityReviewsVisible(.next5Days))
    }

    func test_availablePriorityReviewsConfiguration_whenToggled_survivesReconstructionAndRefresh() async {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        stubEmptyDashboard()

        XCTAssertFalse(sut.showsAvailablePriorityReviews)

        sut.setAvailablePriorityReviewsVisible(true)
        await sut.load()
        await sut.refresh()

        XCTAssertTrue(sut.showsAvailablePriorityReviews)
        XCTAssertEqual(sut.availablePriorityReviewsCount, 0)

        let reconstructed = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        XCTAssertTrue(reconstructed.showsAvailablePriorityReviews)
    }

    func test_forecastConfiguration_whenCardIsHiddenAndRestored_retainsItsPriorityChoice() {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        sut.setPriorityReviews(.next24Hours, isVisible: false)
        sut.setForecastPeriod(.next24Hours, isVisible: false)
        sut.setForecastPeriod(.next24Hours, isVisible: true)

        XCTAssertTrue(sut.isForecastPeriodVisible(.next24Hours))
        XCTAssertFalse(sut.isPriorityReviewsVisible(.next24Hours))

        let reconstructed = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        XCTAssertTrue(reconstructed.isForecastPeriodVisible(.next24Hours))
        XCTAssertFalse(reconstructed.isPriorityReviewsVisible(.next24Hours))
    }

    func test_forecastConfiguration_whenBothPeriodsAreRemovedAndReadded_restoresEachLifecycleIndependently() {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        sut.setPriorityReviews(.next24Hours, isVisible: false)
        sut.setForecastTheme(.pastelProphecy, for: .next24Hours)
        sut.setPriorityReviews(.next5Days, isVisible: true)
        sut.setForecastTheme(.crabCandy, for: .next5Days)
        sut.setForecastPeriod(.next24Hours, isVisible: false)

        XCTAssertFalse(sut.isForecastPeriodVisible(.next24Hours))
        XCTAssertTrue(sut.isForecastPeriodVisible(.next5Days))

        sut.setForecastPeriod(.next5Days, isVisible: false)

        XCTAssertFalse(sut.isForecastPeriodVisible(.next24Hours))
        XCTAssertFalse(sut.isForecastPeriodVisible(.next5Days))

        let removed = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        XCTAssertFalse(removed.isForecastPeriodVisible(.next24Hours))
        XCTAssertFalse(removed.isForecastPeriodVisible(.next5Days))

        removed.setForecastPeriod(.next5Days, isVisible: true)

        let fiveDayOnly = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        XCTAssertFalse(fiveDayOnly.isForecastPeriodVisible(.next24Hours))
        XCTAssertTrue(fiveDayOnly.isForecastPeriodVisible(.next5Days))
        XCTAssertFalse(fiveDayOnly.isPriorityReviewsVisible(.next24Hours))
        XCTAssertTrue(fiveDayOnly.isPriorityReviewsVisible(.next5Days))
        XCTAssertEqual(fiveDayOnly.forecastTheme(for: .next24Hours), .pastelProphecy)
        XCTAssertEqual(fiveDayOnly.forecastTheme(for: .next5Days), .crabCandy)

        fiveDayOnly.setForecastPeriod(.next24Hours, isVisible: true)

        XCTAssertTrue(fiveDayOnly.isForecastPeriodVisible(.next24Hours))
        XCTAssertTrue(fiveDayOnly.isForecastPeriodVisible(.next5Days))

        let bothReadded = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        XCTAssertTrue(bothReadded.isForecastPeriodVisible(.next24Hours))
        XCTAssertTrue(bothReadded.isForecastPeriodVisible(.next5Days))
        XCTAssertFalse(bothReadded.isPriorityReviewsVisible(.next24Hours))
        XCTAssertTrue(bothReadded.isPriorityReviewsVisible(.next5Days))
        XCTAssertEqual(bothReadded.forecastTheme(for: .next24Hours), .pastelProphecy)
        XCTAssertEqual(bothReadded.forecastTheme(for: .next5Days), .crabCandy)

        bothReadded.setForecastPeriod(.next5Days, isVisible: false)

        XCTAssertTrue(bothReadded.isForecastPeriodVisible(.next24Hours))
        XCTAssertFalse(bothReadded.isForecastPeriodVisible(.next5Days))

        let twentyFourHourOnly = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        XCTAssertTrue(twentyFourHourOnly.isForecastPeriodVisible(.next24Hours))
        XCTAssertFalse(twentyFourHourOnly.isForecastPeriodVisible(.next5Days))
        XCTAssertFalse(twentyFourHourOnly.isPriorityReviewsVisible(.next24Hours))
        XCTAssertTrue(twentyFourHourOnly.isPriorityReviewsVisible(.next5Days))
        XCTAssertEqual(twentyFourHourOnly.forecastTheme(for: .next24Hours), .pastelProphecy)
        XCTAssertEqual(twentyFourHourOnly.forecastTheme(for: .next5Days), .crabCandy)
    }

    func test_setForecastTheme_whenPeriodsChange_updatesIndependentlyAndRetainsHiddenTheme() {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        sut.setForecastTheme(.crabCandy, for: .next24Hours)
        sut.setForecastTheme(.vintageCult, for: .next5Days)
        sut.setForecastPeriod(.next24Hours, isVisible: false)

        XCTAssertEqual(sut.forecastTheme(for: .next24Hours), .crabCandy)
        XCTAssertEqual(sut.forecastTheme(for: .next5Days), .vintageCult)

        let reconstructed = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        XCTAssertFalse(reconstructed.isForecastPeriodVisible(.next24Hours))
        XCTAssertEqual(reconstructed.forecastTheme(for: .next24Hours), .crabCandy)
        XCTAssertEqual(reconstructed.forecastTheme(for: .next5Days), .vintageCult)
    }




    func test_addWidgetGroup_whenPlacedAboveAndBelow_insertsRelativeBlankGroups() throws {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        let anchorID = try XCTUnwrap(sut.widgetGroups.first?.id)

        let aboveID = try XCTUnwrap(sut.addWidgetGroup(relativeTo: anchorID, placement: .above))
        let belowID = try XCTUnwrap(sut.addWidgetGroup(relativeTo: anchorID, placement: .below))

        XCTAssertEqual(sut.widgetGroups.prefix(3).map(\.id), [aboveID, anchorID, belowID])
        XCTAssertTrue(try XCTUnwrap(sut.widgetGroup(id: aboveID)).widgets.isEmpty)
        XCTAssertTrue(try XCTUnwrap(sut.widgetGroup(id: belowID)).widgets.isEmpty)
    }

    func test_setWidgetGroupLayout_whenCapacityWouldShrinkBelowWidgetCount_rejectsUntilWidgetsFit() throws {
        let group = DashboardWidgetGroup(
            id: "study",
            layout: .threeEqual,
            widgets: [.sessionSummary, .upcoming, .reviewForecast]
        )
        let configurationStore = InMemoryDashboardForecastConfigurationStore(
            configuration: DashboardForecastConfiguration(
                visiblePeriods: Set(DashboardForecastPeriod.allCases),
                priorityReviewPeriods: Set(DashboardForecastPeriod.allCases),
                widgetGroups: [group]
            )
        )
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        XCTAssertFalse(sut.setWidgetGroupLayout(.single, groupID: group.id))
        XCTAssertEqual(try XCTUnwrap(sut.widgetGroup(id: group.id)).layout, .threeEqual)

        sut.removeWidget(.reviewForecast)
        XCTAssertTrue(sut.setWidgetGroupLayout(.twoLeadingWide, groupID: group.id))
        XCTAssertEqual(try XCTUnwrap(sut.widgetGroup(id: group.id)).layout, .twoLeadingWide)
    }

    func test_widgetGallery_whenWidgetIsRemovedAndAdded_tracksOnlyUnplacedFamilies() throws {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        let targetID = try XCTUnwrap(sut.addWidgetGroup(
            relativeTo: try XCTUnwrap(sut.widgetGroups.last?.id),
            placement: .below
        ))

        sut.removeWidget(.community)
        XCTAssertTrue(sut.availableWidgetFamilies.contains(.community))
        XCTAssertTrue(sut.addWidget(.community, toGroupID: targetID))
        XCTAssertFalse(sut.availableWidgetFamilies.contains(.community))
        XCTAssertEqual(try XCTUnwrap(sut.widgetGroup(id: targetID)).widgets, [.community])
    }

    func test_moveWidgetAcrossGroupsAndMoveGroup_whenReconstructed_preservesPlacement() throws {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        let sessionGroupID = try XCTUnwrap(sut.widgetGroups.first?.id)
        let upcomingGroupID = try XCTUnwrap(sut.widgetGroups.dropFirst().first?.id)

        XCTAssertTrue(sut.setWidgetGroupLayout(.twoEqual, groupID: upcomingGroupID))
        XCTAssertTrue(sut.moveWidget(.sessionSummary, toGroupID: upcomingGroupID, position: 0))
        sut.moveWidgetGroup(upcomingGroupID, direction: .later)

        let reconstructed = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        XCTAssertTrue(try XCTUnwrap(reconstructed.widgetGroup(id: sessionGroupID)).widgets.isEmpty)
        XCTAssertEqual(
            try XCTUnwrap(reconstructed.widgetGroup(id: upcomingGroupID)).widgets,
            [.sessionSummary, .upcoming]
        )
        XCTAssertEqual(reconstructed.widgetGroups[2].id, upcomingGroupID)
    }

    func test_removeWidgetGroup_removesEveryContainedWidgetButProtectsLastVisibleWidget() throws {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        let firstID = try XCTUnwrap(sut.widgetGroups.first?.id)
        let secondID = try XCTUnwrap(sut.widgetGroups.dropFirst().first?.id)
        XCTAssertTrue(sut.setWidgetGroupLayout(.twoEqual, groupID: firstID))
        XCTAssertTrue(sut.moveWidget(.upcoming, toGroupID: firstID, position: 1))

        XCTAssertTrue(sut.removeWidgetGroup(firstID))
        XCTAssertTrue(sut.availableWidgetFamilies.contains(.sessionSummary))
        XCTAssertTrue(sut.availableWidgetFamilies.contains(.upcoming))
        XCTAssertNotNil(sut.widgetGroup(id: secondID))

        for family in sut.placedWidgetFamilies.dropFirst() {
            sut.removeWidget(family)
        }
        let lastGroupID = try XCTUnwrap(sut.widgetGroups.first(where: { $0.widgets.isEmpty == false })?.id)
        XCTAssertFalse(sut.removeWidgetGroup(lastGroupID))
        XCTAssertEqual(sut.placedWidgetFamilies.count, 1)
    }


    func test_moveWidget_whenMovingEarlierAndLater_updatesPersistedOrderAndHonorsBoundaries() {
        let configurationStore = InMemoryDashboardForecastConfigurationStore(
            configuration: DashboardForecastConfiguration(
                visiblePeriods: [.next24Hours, .next5Days],
                priorityReviewPeriods: [.next24Hours, .next5Days]
            )
        )
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        sut.moveWidget(.upcoming, direction: .earlier)
        sut.moveWidget(.sessionSummary, direction: .earlier)
        sut.moveWidget(.sessionSummary, direction: .earlier)
        sut.moveWidget(.upcoming, direction: .later)
        sut.moveWidget(.upcoming, direction: .earlier)

        XCTAssertEqual(sut.widgetOrder.prefix(3), [.sessionSummary, .upcoming, .reviewForecast])

        let reconstructed = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        XCTAssertEqual(reconstructed.widgetOrder, sut.widgetOrder)
    }

    func test_setWidgetVisible_whenOnlyOneFamilyRemains_preventsAnEmptyDashboard() {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        for family in DashboardWidgetFamily.allCases where family != .sessionSummary {
            sut.setWidget(family, isVisible: false)
        }
        sut.setWidget(.sessionSummary, isVisible: false)

        XCTAssertEqual(sut.visibleWidgetFamilies, [.sessionSummary])
        XCTAssertFalse(sut.canHideWidget(.sessionSummary))
    }

    func test_restoreDefaultWidgetLayout_restoresWidgetsWithoutResettingForecastChoices() {
        let configurationStore = InMemoryDashboardForecastConfigurationStore(configuration: customTodayConfiguration)
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        sut.restoreDefaultWidgetLayout()

        assertResetTodayLayout(sut)
        assertCustomTodayPreferences(sut)
        let reconstructed = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        assertResetTodayLayout(reconstructed)
        assertCustomTodayPreferences(reconstructed)
    }

    func test_restoreDefaultWidgetLayout_whenSaveFails_retriesExactCandidateAndDismissDiscardsRetry() {
        let initial = customTodayConfiguration
        let configurationStore = FailingDashboardConfigurationStore(configuration: initial)
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        let expectedOrder: [DashboardWidgetFamily] = [
            .sessionSummary, .upcoming, .recentMistakes, .extraStudy,
            .reviewForecast, .progress, .itemLists, .community
        ]
        let expected = initial.replacing(
            widgetOrder: expectedOrder,
            hiddenWidgetFamilies: [],
            widgetGroups: expectedOrder.map {
                DashboardWidgetGroup(id: "default-\($0.rawValue)", layout: .single, widgets: [$0])
            }
        )

        sut.restoreDefaultWidgetLayout()
        XCTAssertEqual(configurationStore.attemptedConfigurations, [expected])
        XCTAssertEqual(sut.widgetGroups, initial.widgetGroups)
        XCTAssertEqual(sut.widgetOrder, initial.widgetOrder)
        XCTAssertEqual(sut.hiddenWidgetFamilies, initial.hiddenWidgetFamilies)
        assertCustomTodayPreferences(sut)
        XCTAssertNotNil(sut.dashboardConfigurationErrorMessage)

        sut.retryDashboardConfigurationSave()
        XCTAssertEqual(configurationStore.attemptedConfigurations, [expected, expected])
        XCTAssertEqual(configurationStore.loadConfiguration(), initial)
        XCTAssertEqual(sut.widgetGroups, initial.widgetGroups)
        XCTAssertNotNil(sut.dashboardConfigurationErrorMessage)

        sut.dismissDashboardConfigurationError()
        XCTAssertNil(sut.dashboardConfigurationErrorMessage)
        configurationStore.acceptsSaves = true
        sut.retryDashboardConfigurationSave()
        XCTAssertEqual(configurationStore.attemptedConfigurations, [expected, expected])
        XCTAssertEqual(configurationStore.loadConfiguration(), initial)
        XCTAssertEqual(sut.widgetGroups, initial.widgetGroups)

        configurationStore.acceptsSaves = false
        sut.restoreDefaultWidgetLayout()
        configurationStore.acceptsSaves = true
        sut.retryDashboardConfigurationSave()
        XCTAssertEqual(configurationStore.attemptedConfigurations, [expected, expected, expected, expected])
        XCTAssertEqual(configurationStore.loadConfiguration(), expected)
        XCTAssertNil(sut.dashboardConfigurationErrorMessage)
        assertResetTodayLayout(sut)
        assertCustomTodayPreferences(sut)
    }

    func test_widgetCustomization_whenPersistenceFails_rollsBackAndSurfacesRecoverableMessage() {
        let initialConfiguration = DashboardForecastConfiguration.defaults
        let configurationStore = FailingDashboardConfigurationStore(
            configuration: initialConfiguration
        )
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        sut.setWidget(.community, isVisible: false)

        XCTAssertTrue(sut.isWidgetVisible(.community))
        XCTAssertEqual(sut.dashboardConfigurationErrorMessage, "Dashboard changes couldn’t be saved. Try again.")
        XCTAssertEqual(configurationStore.attemptedConfigurations.count, 1)
        XCTAssertEqual(configurationStore.loadConfiguration(), initialConfiguration)

        sut.dismissDashboardConfigurationError()
        XCTAssertNil(sut.dashboardConfigurationErrorMessage)
    }

    func test_retryDashboardConfigurationSave_whenStoreRecovers_appliesPendingSummaryChange() {
        let configurationStore = FailingDashboardConfigurationStore(
            configuration: .defaults
        )
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        sut.setAvailablePriorityReviewsVisible(true)
        XCTAssertFalse(sut.showsAvailablePriorityReviews)
        XCTAssertNotNil(sut.dashboardConfigurationErrorMessage)

        configurationStore.acceptsSaves = true
        sut.retryDashboardConfigurationSave()

        XCTAssertTrue(sut.showsAvailablePriorityReviews)
        XCTAssertNil(sut.dashboardConfigurationErrorMessage)
        XCTAssertEqual(configurationStore.attemptedConfigurations.count, 2)
    }

    func test_setWidget_whenUpcomingIsHidden_keepsStandaloneLifecycleControlsAvailable() {
        XCTAssertFalse(sut.shouldShowStandaloneLifecycleControls)

        sut.setWidget(.upcoming, isVisible: false)

        XCTAssertTrue(sut.shouldShowStandaloneLifecycleControls)
    }





    func test_load_whenAvailableReviewsMixStagesAndCachedAssignments_derivesSummaryScopedApprenticeSubset() async {
        repository.mockSummary = Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: now,
            data: SummaryData(
                lessons: [],
                reviews: [ReviewSummary(availableAt: now, subjectIDs: [101, 102, 103, 104, 105])],
                nextReviewsAt: now
            )
        )
        repository.mockAssignments = [
            makeAssignment(id: 1, subjectID: 101, stage: 1, availableAt: now),
            makeAssignment(id: 2, subjectID: 102, stage: 4, availableAt: now),
            makeAssignment(id: 3, subjectID: 103, stage: 5, availableAt: now),
            makeAssignment(id: 4, subjectID: 104, stage: 2, availableAt: now, hidden: true),
            makeAssignment(id: 5, subjectID: 777, stage: 2, availableAt: now)
        ]

        await sut.load()

        XCTAssertEqual(sut.reviewsCount, 5)
        XCTAssertEqual(sut.availablePriorityReviewsCount, 2)
    }

    func test_refresh_whenPriorityCountWasLoadedAndRefreshFails_clearsSecondaryCountButPreservesPreference() async {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        repository.mockSummary = Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: now,
            data: SummaryData(
                lessons: [],
                reviews: [ReviewSummary(availableAt: now, subjectIDs: [101])],
                nextReviewsAt: now
            )
        )
        repository.mockAssignments = [
            makeAssignment(id: 1, subjectID: 101, stage: 2, availableAt: now)
        ]
        sut.setAvailablePriorityReviewsVisible(true)
        await sut.load()
        XCTAssertEqual(sut.availablePriorityReviewsCount, 1)
        repository.error = NSError(
            domain: "test",
            code: -1,
            userInfo: [NSLocalizedDescriptionKey: "Refresh unavailable"]
        )

        await sut.refresh()

        XCTAssertNil(sut.availablePriorityReviewsCount)
        XCTAssertTrue(sut.showsAvailablePriorityReviews)
        XCTAssertEqual(sut.refreshErrorMessage, "Refresh unavailable")
    }

    func test_load_whileDashboardIsPending_keepsEnabledPriorityCountUnavailableUntilFreshDataArrives() async {
        let gate = DashboardTestGate()
        let gatedRepository = GatedDashboardRepository(gate: gate)
        let configurationStore = InMemoryDashboardForecastConfigurationStore(
            configuration: DashboardForecastConfiguration(
                visiblePeriods: Set(DashboardForecastPeriod.allCases),
                priorityReviewPeriods: Set(DashboardForecastPeriod.allCases),
                showsAvailablePriorityReviews: true
            )
        )
        sut = DashboardHomeViewModel(
            repository: gatedRepository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        let loadTask = Task { await sut.load() }
        await waitForGate(gate, waiterCount: 3)

        XCTAssertEqual(sut.state, .loading)
        XCTAssertTrue(sut.showsAvailablePriorityReviews)
        XCTAssertNil(sut.availablePriorityReviewsCount)
        XCTAssertEqual(
            sut.lessonsMetricPresentation,
            DashboardSessionMetricPresentation(
                displayValue: "—",
                accessibilityValue: "Loading",
                isActionEnabled: false
            )
        )
        XCTAssertEqual(
            sut.reviewsMetricPresentation,
            DashboardSessionMetricPresentation(
                displayValue: "—",
                accessibilityValue: "Loading",
                isActionEnabled: false
            )
        )

        await gate.release()
        await loadTask.value

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.availablePriorityReviewsCount, 0)
    }

    func test_load_whileInitialRequestIsPending_joinsOwnerAndCancelsWaiterIndependently() async {
        let gate = DashboardTestGate()
        let invocationProbe = DashboardRepositoryInvocationProbe()
        sut = DashboardHomeViewModel(
            repository: GatedDashboardRepository(gate: gate, invocationProbe: invocationProbe),
            clock: TestDashboardClock(now: now)
        )
        let initialLoad = Task { await sut.load() }
        await waitForGate(gate, waiterCount: 3)
        let duplicateLoad = Task {
            await sut.load()
            await invocationProbe.recordDuplicateLoadCompletion()
        }
        await waitForFetchWaiters(1)
        let cancelledWaiterFinished = expectation(description: "Cancelled waiter finishes before owner release")
        let cancelledWaiter = Task {
            await sut.load()
            cancelledWaiterFinished.fulfill()
        }
        await waitForFetchWaiters(2)
        cancelledWaiter.cancel()
        await fulfillment(of: [cancelledWaiterFinished], timeout: 2)

        let duplicateFinishedEarly = await invocationProbe.hasDuplicateLoadCompleted()
        XCTAssertFalse(duplicateFinishedEarly, "An active joiner must wait for the owner")
        XCTAssertEqual(sut.state, .loading)
        var counts = await invocationProbe.snapshot()
        XCTAssertEqual(counts.summary, 1)
        XCTAssertEqual(counts.assignments, 1)
        XCTAssertEqual(counts.progress, 1)
        await gate.release()
        await initialLoad.value
        await duplicateLoad.value
        await cancelledWaiter.value

        counts = await invocationProbe.snapshot()
        XCTAssertEqual(counts.summary, 1)
        XCTAssertEqual(counts.assignments, 1)
        XCTAssertEqual(counts.progress, 1)
        XCTAssertEqual(sut.state, .loaded)
        let duplicateFinished = await invocationProbe.hasDuplicateLoadCompleted()
        XCTAssertTrue(duplicateFinished)
    }

    private func waitForFetchWaiters(_ count: Int) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while await sut.pendingFetchWaiterCount != count, clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
        let registered = await sut.pendingFetchWaiterCount
        XCTAssertEqual(registered, count, "Joiners must register before cancellation or owner release")
    }

    func test_load_whenAssignmentsSpan24HourHorizon_buildsHourlyApprenticeArrivals() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let firstHour = now.addingTimeInterval(3_600)
        let secondHour = now.addingTimeInterval(7_200)
        stubEmptyDashboard()
        repository.mockSummary = Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: nil,
            data: SummaryData(
                lessons: [],
                reviews: [
                    ReviewSummary(availableAt: firstHour, subjectIDs: [101, 102, 103]),
                    ReviewSummary(availableAt: secondHour, subjectIDs: [104, 105])
                ],
                nextReviewsAt: firstHour
            )
        )
        repository.mockAssignments = [
            makeAssignment(id: 1, subjectID: 101, stage: 2, availableAt: firstHour),
            makeAssignment(id: 2, subjectID: 102, stage: 4, availableAt: firstHour),
            makeAssignment(id: 3, subjectID: 103, stage: 5, availableAt: firstHour),
            makeAssignment(id: 4, subjectID: 104, stage: 1, availableAt: secondHour),
            makeAssignment(id: 5, subjectID: 105, stage: 3, availableAt: secondHour, hidden: true),
            makeAssignment(id: 6, subjectID: 106, stage: 2, availableAt: now),
            makeAssignment(id: 7, subjectID: 107, stage: 4, availableAt: now.addingTimeInterval(25 * 3_600))
        ]
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            calendar: calendar
        )

        await sut.load()

        XCTAssertEqual(
            sut.next24HourForecastHours,
            [
                DashboardForecastHour(
                    availableAt: firstHour,
                    incomingCount: 3,
                    apprenticeIncomingCount: 2,
                    cumulativeCount: 3
                ),
                DashboardForecastHour(
                    availableAt: secondHour,
                    incomingCount: 2,
                    apprenticeIncomingCount: 1,
                    cumulativeCount: 5
                )
            ]
        )
    }

    func test_load_whenCachedAssignmentSharesHourButIsAbsentFromSummary_excludesStaleSubject() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let reviewHour = now.addingTimeInterval(3_600)
        stubEmptyDashboard()
        repository.mockSummary = Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: nil,
            data: SummaryData(
                lessons: [],
                reviews: [ReviewSummary(availableAt: reviewHour, subjectIDs: [101])],
                nextReviewsAt: reviewHour
            )
        )
        repository.mockAssignments = [
            makeAssignment(id: 1, subjectID: 101, stage: 2, availableAt: now.addingTimeInterval(7_200)),
            makeAssignment(id: 2, subjectID: 999, stage: 3, availableAt: reviewHour)
        ]
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            calendar: calendar
        )

        await sut.load()

        XCTAssertEqual(sut.next24HourForecastHours.first?.incomingCount, 1)
        XCTAssertEqual(sut.next24HourForecastHours.first?.apprenticeIncomingCount, 1)
    }

    func test_selectForecastDay_whenAssignmentsSpanHours_buildsHourlyNewPriorityAndCumulativeTotals() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let startOfToday = calendar.startOfDay(for: now)
        let firstHour = try XCTUnwrap(calendar.date(byAdding: .hour, value: 18, to: startOfToday))
        let secondHour = try XCTUnwrap(calendar.date(byAdding: .hour, value: 20, to: startOfToday))
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: startOfToday))
        stubEmptyDashboard()
        repository.mockAssignments = [
            makeAssignment(id: 1, subjectID: 101, stage: 2, availableAt: now.addingTimeInterval(-3_600)),
            makeAssignment(id: 2, subjectID: 102, stage: 3, availableAt: firstHour),
            makeAssignment(id: 3, subjectID: 103, stage: 5, availableAt: firstHour),
            makeAssignment(id: 4, subjectID: 104, stage: 4, availableAt: secondHour),
            makeAssignment(id: 5, subjectID: 105, stage: 2, availableAt: tomorrow)
        ]
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            calendar: calendar
        )

        await sut.load()
        sut.selectForecastDay(startOfToday)

        let detail = try XCTUnwrap(sut.selectedForecastDayDetail)
        XCTAssertEqual(detail.day, startOfToday)
        XCTAssertEqual(detail.incomingCount, 3)
        XCTAssertEqual(detail.apprenticeIncomingCount, 2)
        XCTAssertEqual(detail.cumulativeCount, 4)
        XCTAssertEqual(
            detail.hours,
            [
                DashboardForecastHour(
                    availableAt: firstHour,
                    incomingCount: 2,
                    apprenticeIncomingCount: 1,
                    cumulativeCount: 3
                ),
                DashboardForecastHour(
                    availableAt: secondHour,
                    incomingCount: 1,
                    apprenticeIncomingCount: 1,
                    cumulativeCount: 4
                )
            ]
        )
    }

    func test_refresh_whenForecastDetailIsDismissedWhileAssignmentsAreHeld_keepsDetailDismissed() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let selectedDay = calendar.startOfDay(for: now)
        let firstHour = try XCTUnwrap(calendar.date(byAdding: .hour, value: 18, to: selectedDay))
        let secondHour = try XCTUnwrap(calendar.date(byAdding: .hour, value: 20, to: selectedDay))
        let heldRepository = HeldRefreshDashboardRepository(
            initialAssignments: [makeAssignment(id: 1, subjectID: 101, stage: 2, availableAt: firstHour)],
            refreshedAssignments: [
                makeAssignment(id: 1, subjectID: 101, stage: 2, availableAt: firstHour),
                makeAssignment(id: 2, subjectID: 102, stage: 5, availableAt: secondHour)
            ]
        )
        sut = DashboardHomeViewModel(
            repository: heldRepository,
            clock: TestDashboardClock(now: now),
            calendar: calendar
        )

        await sut.load()
        sut.selectForecastDay(selectedDay)
        let refreshTask = Task { await sut.refresh() }
        await heldRepository.waitUntilRefreshIsHeld()

        sut.dismissForecastDayDetail()
        await heldRepository.releaseRefresh()
        await refreshTask.value

        XCTAssertNil(sut.selectedForecastDayDetail)
    }

    func test_refresh_whenNewerForecastDayIsSelectedWhileAssignmentsAreHeld_rebuildsNewerDay() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let firstDay = calendar.startOfDay(for: now)
        let secondDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: firstDay))
        let firstDayHour = try XCTUnwrap(calendar.date(byAdding: .hour, value: 18, to: firstDay))
        let secondDayHour = try XCTUnwrap(calendar.date(byAdding: .hour, value: 10, to: secondDay))
        let refreshedSecondDayHour = try XCTUnwrap(calendar.date(byAdding: .hour, value: 12, to: secondDay))
        let heldRepository = HeldRefreshDashboardRepository(
            initialAssignments: [
                makeAssignment(id: 1, subjectID: 101, stage: 2, availableAt: firstDayHour),
                makeAssignment(id: 2, subjectID: 102, stage: 5, availableAt: secondDayHour)
            ],
            refreshedAssignments: [
                makeAssignment(id: 1, subjectID: 101, stage: 2, availableAt: firstDayHour),
                makeAssignment(id: 2, subjectID: 102, stage: 5, availableAt: secondDayHour),
                makeAssignment(id: 3, subjectID: 103, stage: 3, availableAt: refreshedSecondDayHour)
            ]
        )
        sut = DashboardHomeViewModel(
            repository: heldRepository,
            clock: TestDashboardClock(now: now),
            calendar: calendar
        )

        await sut.load()
        sut.selectForecastDay(firstDay)
        let refreshTask = Task { await sut.refresh() }
        await heldRepository.waitUntilRefreshIsHeld()

        sut.selectForecastDay(secondDay)
        await heldRepository.releaseRefresh()
        await refreshTask.value

        let refreshed = try XCTUnwrap(sut.selectedForecastDayDetail)
        XCTAssertEqual(refreshed.day, secondDay)
        XCTAssertEqual(refreshed.incomingCount, 2)
        XCTAssertEqual(refreshed.apprenticeIncomingCount, 1)
        XCTAssertEqual(
            refreshed.hours.map(\.availableAt),
            [secondDayHour, refreshedSecondDayHour]
        )
    }

    func test_refresh_whenSelectedForecastDayDisappearsFromRefreshedAssignments_dismissesDetail() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let firstDay = calendar.startOfDay(for: now)
        let secondDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: firstDay))
        let firstDayHour = try XCTUnwrap(calendar.date(byAdding: .hour, value: 18, to: firstDay))
        let secondDayHour = try XCTUnwrap(calendar.date(byAdding: .hour, value: 10, to: secondDay))
        let heldRepository = HeldRefreshDashboardRepository(
            initialAssignments: [
                makeAssignment(id: 1, subjectID: 101, stage: 2, availableAt: firstDayHour),
                makeAssignment(id: 2, subjectID: 102, stage: 5, availableAt: secondDayHour)
            ],
            refreshedAssignments: [
                makeAssignment(id: 1, subjectID: 101, stage: 2, availableAt: firstDayHour)
            ]
        )
        sut = DashboardHomeViewModel(
            repository: heldRepository,
            clock: TestDashboardClock(now: now),
            calendar: calendar
        )

        await sut.load()
        sut.selectForecastDay(secondDay)
        XCTAssertNotNil(sut.selectedForecastDayDetail)
        let refreshTask = Task { await sut.refresh() }
        await heldRepository.waitUntilRefreshIsHeld()

        await heldRepository.releaseRefresh()
        await refreshTask.value

        XCTAssertNil(sut.selectedForecastDayDetail)
    }

    func test_dayLabel_whenForecastInstantCrossesTimeZoneBoundary_usesInjectedCalendarAndLocale() throws {
        let boundaryInstant = Date(timeIntervalSince1970: 1_787_962_500)
        let referenceDate = Date(timeIntervalSince1970: 1_787_184_000)
        let locale = Locale(identifier: "en_US")
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        var honoluluCalendar = Calendar(identifier: .gregorian)
        honoluluCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Pacific/Honolulu"))

        let utc = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: referenceDate),
            calendar: utcCalendar,
            locale: locale
        )
        let honolulu = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: referenceDate),
            calendar: honoluluCalendar,
            locale: locale
        )

        XCTAssertEqual(utc.dayLabel(for: boundaryInstant), "Sat, Aug 29")
        XCTAssertEqual(honolulu.dayLabel(for: boundaryInstant), "Fri, Aug 28")
    }

    func test_load_whenExtraStudySucceeds_derivesOfficialModeCardsAndDirectDestinations() async {
        stubEmptyDashboard()
        let extraStudyRepository = MockDashboardExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [makeSubject(id: 101, object: "kanji"), makeSubject(id: 102, object: "vocabulary")],
                recentMistakes: [makeSubject(id: 201, object: "radical")],
                burnedItems: [
                    makeSubject(id: 301, object: "kanji"),
                    makeSubject(id: 302, object: "vocabulary"),
                    makeSubject(id: 303, object: "radical")
                ],
                recentMistakesValidUntil: now.addingTimeInterval(3_600)
            )
        )
        sut = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: extraStudyRepository,
            clock: TestDashboardClock(now: now)
        )

        await sut.load()

        XCTAssertEqual(
            sut.extraStudyModeCards,
            [
                DashboardExtraStudyModeCard(
                    mode: .recentLessons,
                    title: "Recent Lessons",
                    count: 2,
                    countDescription: "2 items available"
                ),
                DashboardExtraStudyModeCard(
                    mode: .recentMistakes,
                    title: "Recent Mistakes",
                    count: 1,
                    countDescription: "1 item with a mistake in the last 24 hours"
                ),
                DashboardExtraStudyModeCard(
                    mode: .burnedItems,
                    title: "Burned Items",
                    count: 3,
                    countDescription: "3 items available"
                )
            ]
        )
        XCTAssertEqual(
            sut.recentMistakesCard,
            DashboardRecentMistakesCard(
                count: 1,
                countDescription: "1 item with a mistake in the last 24 hours",
                guidance: "1 item from an incorrect review in the past 24 hours",
                destination: .recentMistakes
            )
        )
        XCTAssertTrue(
            sut.extraStudyModeCards.allSatisfy {
                $0.launchBehavior == .requestsModeOrResumesUnfinishedSession
            }
        )
    }

    func test_recentMistakesContentReplayRequest_loadedCurrentSnapshot_deduplicatesInSourceOrder() async throws {
        stubEmptyDashboard()
        let first = makeSubject(id: 201, object: "radical")
        let second = makeSubject(id: 202, object: "kanji")
        sut = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: MockDashboardExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [],
                    recentMistakes: [second, first, second],
                    burnedItems: [],
                    recentMistakesValidUntil: now.addingTimeInterval(3_600)
                )
            ),
            clock: TestDashboardClock(now: now)
        )

        await sut.load()

        let request = try XCTUnwrap(sut.recentMistakesContentReplayRequest)
        XCTAssertEqual(request.orderedSubjectIDs, [202, 201])
        XCTAssertEqual(request.subjects.map(\.id), [202, 201])
        XCTAssertEqual(request.orderedSubjects.map(\.id), [202, 201])
        XCTAssertNil(request.restoredSubjectID)
    }

    func test_recentMistakesWidgetPresentation_whenConfigured_persistsAcrossReconstruction() {
        let configurationStore = InMemoryDashboardForecastConfigurationStore()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )

        XCTAssertEqual(sut.recentMistakesWidgetStyle, .itemList)

        sut.setRecentMistakesWidgetStyle(.flashcard)

        let reconstructed = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: configurationStore
        )
        XCTAssertEqual(reconstructed.recentMistakesWidgetStyle, .flashcard)
    }

    func test_recentMistakesSubjects_loadedCurrentSnapshot_deduplicatesInSourceOrder() async {
        stubEmptyDashboard()
        let first = makeSubject(id: 201, object: "radical")
        let second = makeSubject(id: 202, object: "kanji")
        sut = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: MockDashboardExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [],
                    recentMistakes: [second, first, second],
                    burnedItems: [],
                    recentMistakesValidUntil: now.addingTimeInterval(3_600)
                )
            ),
            clock: TestDashboardClock(now: now)
        )

        await sut.load()

        XCTAssertEqual(sut.recentMistakesSubjects.map(\.id), [202, 201])
    }



    func test_recentMistakesContentReplayRequest_emptyOrExpiredSnapshot_returnsNil() async {
        stubEmptyDashboard()
        let subject = makeSubject(id: 201, object: "radical")
        sut = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: MockDashboardExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [],
                    recentMistakes: [],
                    burnedItems: [],
                    recentMistakesValidUntil: nil
                )
            ),
            clock: TestDashboardClock(now: now)
        )

        XCTAssertNil(sut.recentMistakesContentReplayRequest)
        await sut.load()
        XCTAssertNil(sut.recentMistakesContentReplayRequest)

        let expired = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: MockDashboardExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [],
                    recentMistakes: [subject],
                    burnedItems: [],
                    recentMistakesValidUntil: now.addingTimeInterval(-1)
                )
            ),
            clock: TestDashboardClock(now: now)
        )
        await expired.load()
        XCTAssertNil(expired.recentMistakesContentReplayRequest)

        let failed = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: MockDashboardExtraStudyRepository(
                error: NetworkError.serverError(statusCode: 503)
            ),
            clock: TestDashboardClock(now: now)
        )
        await failed.load()
        XCTAssertNil(failed.recentMistakesContentReplayRequest)
    }

    func test_savedExtraStudySession_whenProjectionChanges_refreshesStableProgressSeparatelyFromAvailability() {
        let subjects = [
            makeSavedSessionSubject(id: 401, object: "radical"),
            makeSavedSessionSubject(id: 402, object: "vocabulary"),
            makeSavedSessionSubject(id: 403, object: "radical")
        ]
        var projection: ExtraStudySavedSessionProjection? = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: subjects.map(\.id),
            queueSubjects: subjects.map(ExtraStudySessionSubject.init(subject:)),
            currentIndex: 1,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "",
            completedQuestionCount: 1,
            completedSubjectCount: 1
        ).savedSessionProjection
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            savedExtraStudySessionProvider: { projection }
        )

        XCTAssertEqual(
            sut.savedExtraStudySession,
            DashboardExtraStudySavedSessionCard(
                mode: .recentLessons,
                title: "Recent Lessons",
                progressText: "2 of 3 items left",
                isCompleted: false
            )
        )

        projection = nil
        sut.refreshSavedExtraStudySession()

        XCTAssertNil(sut.savedExtraStudySession)
    }

    func test_load_whenExtraStudyIsEmpty_derivesRecentMistakesEmptyGuidance() async {
        stubEmptyDashboard()
        sut = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: MockDashboardExtraStudyRepository(snapshot: .empty),
            clock: TestDashboardClock(now: now)
        )

        await sut.load()

        XCTAssertEqual(
            sut.recentMistakesCard,
            DashboardRecentMistakesCard(
                count: 0,
                countDescription: "0 items with mistakes in the last 24 hours",
                guidance: "No recent mistakes. Incorrect reviews from the past 24 hours will appear here.",
                destination: .recentMistakes
            )
        )
        XCTAssertEqual(sut.extraStudyModeCards.map(\.count), [0, 0, 0])
        XCTAssertEqual(
            sut.extraStudyModeCards.map(\.countDescription),
            [
                "0 items available",
                "0 items with mistakes in the last 24 hours",
                "0 items available"
            ]
        )
    }

    func test_recentMistakesCount_whenSourceDeadlinePasses_becomesUnavailableUntilRefresh() async {
        stubEmptyDashboard()
        let validUntil = now.addingTimeInterval(60)
        let clock = AutoAdvancingDashboardClock(now: now)
        sut = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: MockDashboardExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [],
                    recentMistakes: [makeSubject(id: 201, object: "radical")],
                    burnedItems: [],
                    recentMistakesValidUntil: validUntil
                )
            ),
            clock: clock
        )

        await sut.load()
        for _ in 0..<1_000 where sut.recentMistakesCard?.count != nil {
            await Task.yield()
        }

        XCTAssertEqual(clock.requestedDeadlines, [validUntil])
        XCTAssertEqual(
            sut.recentMistakesCard,
            DashboardRecentMistakesCard(
                count: nil,
                countDescription: "Count unavailable until practice queues refresh",
                guidance: "Recent Mistakes may have changed. Refresh practice counts to continue.",
                destination: .recentMistakes
            )
        )
        XCTAssertNil(
            sut.extraStudyModeCards.first(where: { $0.mode == .recentMistakes })?.count
        )
    }

    func test_recentMistakesCount_whenNonemptySourceHasNoDeadline_failsClosed() async {
        stubEmptyDashboard()
        sut = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: MockDashboardExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [],
                    recentMistakes: [makeSubject(id: 201, object: "radical")],
                    burnedItems: []
                )
            ),
            clock: TestDashboardClock(now: now)
        )

        await sut.load()

        XCTAssertNil(sut.recentMistakesCard?.count)
        XCTAssertEqual(
            sut.recentMistakesCard?.countDescription,
            "Count unavailable until practice queues refresh"
        )
    }

    func test_retryExtraStudy_whenOlderRequestFinishesLast_keepsNewestSnapshotAndDeadline() async {
        stubEmptyDashboard()
        let extraStudyRepository = OutOfOrderDashboardExtraStudyRepository()
        sut = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: extraStudyRepository,
            clock: TestDashboardClock(now: now)
        )
        let olderSnapshot = ExtraStudySnapshot(
            recentLessons: [],
            recentMistakes: [makeSubject(id: 201, object: "radical")],
            burnedItems: [],
            recentMistakesValidUntil: now.addingTimeInterval(600)
        )
        let newestSnapshot = ExtraStudySnapshot(
            recentLessons: [],
            recentMistakes: [makeSubject(id: 202, object: "kanji")],
            burnedItems: [],
            recentMistakesValidUntil: now.addingTimeInterval(1_200)
        )

        let initialLoad = Task { await sut.load() }
        await extraStudyRepository.waitForRequestCount(1)
        let retry = Task { await sut.retryExtraStudy() }
        await extraStudyRepository.waitForRequestCount(2)

        await extraStudyRepository.resolve(request: 1, with: newestSnapshot)
        await retry.value
        await extraStudyRepository.resolve(request: 0, with: olderSnapshot)
        await initialLoad.value

        XCTAssertEqual(sut.recentMistakesCard?.count, 1)
        guard case let .loaded(snapshot) = sut.extraStudyState else {
            return XCTFail("The newest Extra Study request must own publication.")
        }
        XCTAssertEqual(snapshot.recentMistakes.map(\.id), [202])
        XCTAssertEqual(snapshot.recentMistakesValidUntil, now.addingTimeInterval(1_200))
    }

    func test_extraStudyLaunchBehavior_whenSessionMayBeInterrupted_disclosesResumePrecedence() {
        let behavior = DashboardExtraStudyLaunchBehavior.requestsModeOrResumesUnfinishedSession

        XCTAssertEqual(
            behavior.guidance,
            "Selecting a mode requests it, but an unfinished Extra Study session resumes first."
        )
        XCTAssertEqual(
            behavior.accessibilityHint,
            "Requests this Extra Study mode. An unfinished session may resume first."
        )
    }

    func test_load_whenExtraStudyFails_keepsDashboardLoadedAndPublishesWidgetFailure() async {
        stubEmptyDashboard()
        sut = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: MockDashboardExtraStudyRepository(
                error: NSError(
                    domain: "test",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Extra Study unavailable"]
                )
            ),
            clock: TestDashboardClock(now: now)
        )

        await sut.load()

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.extraStudyState, .failed("Extra Study unavailable"))
    }

    func test_retryExtraStudy_afterFailure_recoversAllModeAvailability() async {
        stubEmptyDashboard()
        let expectedSnapshot = ExtraStudySnapshot(
            recentLessons: [makeSubject(id: 301, object: "kanji")],
            recentMistakes: [makeSubject(id: 302, object: "vocabulary")],
            burnedItems: [makeSubject(id: 303, object: "radical")],
            recentMistakesValidUntil: now.addingTimeInterval(600)
        )
        sut = DashboardHomeViewModel(
            repository: repository,
            extraStudyRepository: FailOnceDashboardExtraStudyRepository(
                snapshot: expectedSnapshot
            ),
            clock: TestDashboardClock(now: now)
        )

        await sut.load()
        XCTAssertEqual(sut.extraStudyState, .failed("Extra Study unavailable"))

        await sut.retryExtraStudy()

        XCTAssertEqual(sut.extraStudyState, .loaded(expectedSnapshot))
        XCTAssertEqual(
            sut.extraStudyModeCards.map(\.count),
            [1, 1, 1]
        )
    }

    func test_load_whileDashboardIsPending_startsExtraStudyLoadingAndCompletesItIndependently() async {
        let dashboardGate = DashboardTestGate()
        let extraStudyGate = DashboardTestGate()
        let dashboardRepository = GatedDashboardRepository(gate: dashboardGate)
        let extraStudyRepository = GatedDashboardExtraStudyRepository(gate: extraStudyGate)
        sut = DashboardHomeViewModel(
            repository: dashboardRepository,
            extraStudyRepository: extraStudyRepository,
            clock: TestDashboardClock(now: now)
        )

        let loadTask = Task { await sut.load() }
        await waitForGate(dashboardGate, waiterCount: 3)
        await waitForGate(extraStudyGate, waiterCount: 1)

        XCTAssertEqual(sut.state, .loading)
        XCTAssertEqual(sut.extraStudyState, .loading)

        await extraStudyGate.release()
        for _ in 0..<1_000 {
            if !sut.extraStudyModeCards.isEmpty {
                break
            }
            await Task.yield()
        }

        XCTAssertEqual(sut.state, .loading)
        XCTAssertEqual(sut.extraStudyModeCards.map(\.count), [1, 0, 0])

        await dashboardGate.release()
        await loadTask.value
        XCTAssertEqual(sut.state, .loaded)
    }

    func test_dashboardProgressSnapshot_derivesOfficialProgressAndReviewGroups() {
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = utcCalendar.startOfDay(for: now)
        let yesterday = utcCalendar.date(byAdding: .day, value: -1, to: today)!
        let subjects = [
            makeSubject(id: 1, object: "radical"),
            makeSubject(id: 2, object: "radical"),
            makeSubject(id: 3, object: "kanji"),
            makeSubject(id: 4, object: "kanji"),
            makeSubject(id: 5, object: "vocabulary")
        ]
        let assignments = [
            makeAssignment(id: 10, subjectID: 1, stage: 3, passedAt: now.addingTimeInterval(-86_400)),
            makeAssignment(id: 11, subjectID: 2, stage: 4),
            makeAssignment(id: 12, subjectID: 3, stage: 6, passedAt: now.addingTimeInterval(-43_200)),
            makeAssignment(id: 13, subjectID: 4, stage: 7),
            makeAssignment(id: 14, subjectID: 5, stage: 9, passedAt: now.addingTimeInterval(-21_600)),
            makeAssignment(id: 15, subjectID: 99, stage: 9, passedAt: now, hidden: true)
        ]

        let snapshot = DashboardProgressSnapshot(
            currentLevel: 5,
            currentLevelSubjects: subjects,
            assignments: assignments,
            dailyReviewCounts: [today: 19, yesterday: 14],
            now: now,
            calendar: utcCalendar
        )

        XCTAssertEqual(snapshot.radicalProgress, DashboardItemProgress(passed: 1, total: 2))
        XCTAssertEqual(snapshot.kanjiProgress, DashboardItemProgress(passed: 1, total: 2))
        XCTAssertEqual(snapshot.vocabularyProgress, DashboardItemProgress(passed: 1, total: 1))
        XCTAssertEqual(
            snapshot.srsStageCounts,
            SRSStageCounts(apprentice: 2, guru: 1, master: 1, enlightened: 0, burned: 1)
        )
        XCTAssertEqual(snapshot.reviewsCompletedToday, 19)
        XCTAssertEqual(snapshot.reviewsCompletedPreviousDay, 14)
    }

    func test_load_whenRepositoryFails_setsFailedState() async {
        repository.error = NSError(domain: "test", code: -1, userInfo: [NSLocalizedDescriptionKey: "boom"])

        await sut.load()

        if case .failed(let message) = sut.state {
            XCTAssertEqual(message, "boom")
        } else {
            XCTFail("Expected failed state")
        }
        XCTAssertEqual(
            sut.lessonsMetricPresentation,
            DashboardSessionMetricPresentation(
                displayValue: "—",
                accessibilityValue: "Unavailable",
                isActionEnabled: false
            )
        )
        XCTAssertEqual(
            sut.reviewsMetricPresentation,
            DashboardSessionMetricPresentation(
                displayValue: "—",
                accessibilityValue: "Unavailable",
                isActionEnabled: false
            )
        )
    }

    func test_refresh_whenRepositoryFails_retainsLoadedDashboardAndPublishesError() async {
        repository.mockSummary = Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: nil,
            data: SummaryData(lessons: [], reviews: [], nextReviewsAt: nil)
        )
        await sut.load()
        let loadedForecast = sut.forecast
        repository.error = NSError(
            domain: "test",
            code: -1,
            userInfo: [NSLocalizedDescriptionKey: "Refresh unavailable"]
        )

        await sut.refresh()

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.forecast, loadedForecast)
        XCTAssertEqual(sut.refreshErrorMessage, "Refresh unavailable")
        XCTAssertFalse(sut.isRefreshing)
    }

    func test_load_whenRepositorySucceeds_reconcilesStudyNotificationsFromForecast() async {
        let firstHour = now.addingTimeInterval(3_600)
        repository.mockSummary = Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: nil,
            data: SummaryData(
                lessons: [LessonSummary(availableAt: now, subjectIDs: [1, 2])],
                reviews: [
                    ReviewSummary(availableAt: now, subjectIDs: [10, 11, 12]),
                    ReviewSummary(availableAt: firstHour, subjectIDs: [13, 14])
                ],
                nextReviewsAt: firstHour
            )
        )
        let scheduler = MockDashboardNotificationScheduler()
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            notificationScheduler: scheduler
        )

        await sut.load()

        XCTAssertEqual(scheduler.lastReconciliation?.availableLessonsCount, 2)
        XCTAssertEqual(scheduler.lastReconciliation?.nextReviewsAt, firstHour)
        XCTAssertEqual(scheduler.lastReconciliation?.reviewCountAtNextAvailability, 5)
        XCTAssertEqual(scheduler.lastReconciliation?.observedAt, now)
        XCTAssertEqual(scheduler.lastReconciliation?.reviewAvailability.first?.date, firstHour)
        XCTAssertEqual(scheduler.lastReconciliation?.reviewAvailability.first?.count, 5)
        XCTAssertEqual(scheduler.lastReconciliation?.reviewAvailability.last?.count, 5)
    }

    func test_notificationScheduler_whenEnabledAndAuthorized_replacesPendingStudyReminders() async {
        let suiteName = "DashboardNotificationSchedulerTests.authorized"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let preferences = PreferencesManager(userDefaults: defaults)
        try? preferences.updateStudyNotificationsEnabled(true)
        let center = MockNotificationCenter()
        center.authorizationStatus = .authorized
        let scheduler = DashboardNotificationScheduler(
            preferencesManager: preferences,
            notificationManager: NotificationManager(center: center)
        )

        await scheduler.reconcile(
            DashboardNotificationReconciliation(
                availableLessonsCount: 2,
                nextReviewsAt: now.addingTimeInterval(3_600),
                reviewCountAtNextAvailability: 5
            )
        )

        XCTAssertTrue(center.removeAllPendingRequestsCalled)
        XCTAssertEqual(center.addedRequests.count, 2)
        XCTAssertTrue(center.addedRequests.contains { $0.identifier == "lesson-reminder" })
        XCTAssertTrue(center.addedRequests.contains { $0.content.body == "You have 5 reviews waiting!" })
    }

    func test_notificationScheduler_whenPermissionIsDenied_disablesPreferenceAndCancels() async {
        let suiteName = "DashboardNotificationSchedulerTests.denied"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let preferences = PreferencesManager(userDefaults: defaults)
        try? preferences.updateStudyNotificationsEnabled(true)
        let center = MockNotificationCenter()
        center.authorizationStatus = .denied
        let scheduler = DashboardNotificationScheduler(
            preferencesManager: preferences,
            notificationManager: NotificationManager(center: center)
        )

        await scheduler.reconcile(
            DashboardNotificationReconciliation(
                availableLessonsCount: 2,
                nextReviewsAt: now.addingTimeInterval(3_600),
                reviewCountAtNextAvailability: 5
            )
        )

        XCTAssertFalse(try preferences.loadStudySettingsSnapshot().notificationsEnabled)
        XCTAssertTrue(center.removeAllPendingRequestsCalled)
        XCTAssertTrue(center.addedRequests.isEmpty)
    }

    private func makeSubject(id: Int, object: String) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: object,
            characters: nil,
            slug: "subject-\(id)",
            level: 5,
            meanings: [],
            readings: []
        )
    }

    private func makeSavedSessionSubject(id: Int, object: String) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: object,
            characters: object == "radical" ? "入" : "部屋",
            slug: "saved-session-\(id)",
            level: 5,
            meanings: [
                MeaningSnapshot(
                    meaning: "Saved Session \(id)",
                    primary: true,
                    acceptedAnswer: true
                )
            ],
            readings: []
        )
    }

    private func stubEmptyDashboard() {
        repository.mockSummary = Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: nil,
            data: SummaryData(lessons: [], reviews: [], nextReviewsAt: nil)
        )
    }

    private func waitForGate(_ gate: DashboardTestGate, waiterCount: Int) async {
        for _ in 0..<1_000 {
            if await gate.waiterCount >= waiterCount {
                return
            }
            await Task.yield()
        }
        XCTFail("Timed out waiting for \(waiterCount) repository calls")
    }

    private func makeAssignment(
        id: Int,
        subjectID: Int,
        stage: Int,
        availableAt: Date? = nil,
        passedAt: Date? = nil,
        hidden: Bool = false
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: id,
            subjectID: subjectID,
            subjectType: .kanji,
            srsStage: stage,
            availableAt: availableAt,
            unlockedAt: now.addingTimeInterval(-86_400),
            startedAt: now.addingTimeInterval(-43_200),
            passedAt: passedAt,
            burnedAt: stage == 9 ? now : nil,
            hidden: hidden
        )
    }
}

extension DashboardHomeViewModelTests {
    func test_savedTodayLayout_whenWidgetKeysAreMissing_preservesLegacyChoicesAndExactBytes() async throws {
        let order: [DashboardWidgetFamily] = [
            .sessionSummary, .upcoming, .reviewForecast, .recentMistakes,
            .extraStudy, .progress, .itemLists, .community
        ]
        try await assertSavedTodayLayout(
            rawLayout: "",
            order: order,
            hidden: [],
            groups: order.map { DashboardWidgetGroup(id: "default-\($0.rawValue)", layout: .single, widgets: [$0]) }
        )
    }

    func test_savedTodayLayout_whenLegacyOrderIsPartial_preservesHiddenChoicesAndLegacyTail() async throws {
        let order: [DashboardWidgetFamily] = [
            .community, .reviewForecast, .sessionSummary, .upcoming,
            .recentMistakes, .extraStudy, .progress, .itemLists
        ]
        try await assertSavedTodayLayout(
            rawLayout: """
              , "widgetOrder" : [ "community", "reviewForecast" ],
                "hiddenWidgetFamilies" : [ "extraStudy", "upcoming" ]
            """,
            order: order,
            hidden: [.extraStudy, .upcoming],
            groups: [DashboardWidgetFamily.community, .reviewForecast, .sessionSummary,
                     .recentMistakes, .progress, .itemLists].map {
                DashboardWidgetGroup(id: "default-\($0.rawValue)", layout: .single, widgets: [$0])
            }
        )
    }

    func test_savedTodayLayout_whenGroupsMatchOldDefaults_doesNotTreatThemAsFresh() async throws {
        let order: [DashboardWidgetFamily] = [
            .sessionSummary, .upcoming, .reviewForecast, .recentMistakes,
            .extraStudy, .progress, .itemLists, .community
        ]
        try await assertSavedTodayLayout(
            rawLayout: """
              , "widgetOrder" : [ "sessionSummary", "upcoming", "reviewForecast", "recentMistakes",
                                  "extraStudy", "progress", "itemLists", "community" ],
                "hiddenWidgetFamilies" : [],
                "widgetGroups" : [
                  { "id":"default-sessionSummary", "layout":"single", "widgets":["sessionSummary"] },
                  { "id":"default-upcoming", "layout":"single", "widgets":["upcoming"] },
                  { "id":"default-reviewForecast", "layout":"single", "widgets":["reviewForecast"] },
                  { "id":"default-recentMistakes", "layout":"single", "widgets":["recentMistakes"] },
                  { "id":"default-extraStudy", "layout":"single", "widgets":["extraStudy"] },
                  { "id":"default-progress", "layout":"single", "widgets":["progress"] },
                  { "id":"default-itemLists", "layout":"single", "widgets":["itemLists"] },
                  { "id":"default-community", "layout":"single", "widgets":["community"] }
                ]
            """,
            order: order,
            hidden: [],
            groups: order.map { DashboardWidgetGroup(id: "default-\($0.rawValue)", layout: .single, widgets: [$0]) }
        )
    }

    func test_savedTodayLayout_whenCustomGroupsOmitOrder_preservesColumnsBlankGroupAndHiddenTail() async throws {
        try await assertSavedTodayLayout(
            rawLayout: """
              , "hiddenWidgetFamilies" : [ "reviewForecast" ],
                "widgetGroups" : [
                  { "widgets":["reviewForecast","sessionSummary"], "layout":"twoLeadingWide", "id":"forecast-first" },
                  { "widgets":[], "id":"saved-blank", "layout":"threeEqual" },
                  { "id":"practice", "widgets":["recentMistakes","community"], "layout":"twoTrailingWide" }
                ]
            """,
            order: [.reviewForecast, .sessionSummary, .recentMistakes, .community,
                    .upcoming, .extraStudy, .progress, .itemLists],
            hidden: [.upcoming, .extraStudy, .progress, .itemLists],
            groups: [
                DashboardWidgetGroup(
                    id: "forecast-first", layout: .twoLeadingWide, widgets: [.reviewForecast, .sessionSummary]
                ),
                DashboardWidgetGroup(id: "saved-blank", layout: .threeEqual, widgets: []),
                DashboardWidgetGroup(id: "practice", layout: .twoTrailingWide, widgets: [.recentMistakes, .community])
            ],
            editsForecast: true
        )
    }

    private func assertSavedTodayLayout(
        rawLayout: String,
        order: [DashboardWidgetFamily],
        hidden: Set<DashboardWidgetFamily>,
        groups: [DashboardWidgetGroup],
        editsForecast: Bool = false,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        let suiteName = "DashboardHomeViewModelTests.legacy-layout.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "forecast-configuration"
        // Preserve raw version-1 whitespace/key ordering: a load or equal edit must not re-encode it.
        let originalData = Data("""
          { "configuration" : {
              "priorityReviewPeriods" : [ "next24Hours" ],
              "visiblePeriods" : [ "next5Days" ],
              "showsAvailablePriorityReviews" : true,
              "recentMistakesWidgetStyle" : "flashcard",
              "themesByPeriod" : [ "next5Days", "vintageCult", "next24Hours", "pastelProphecy" ]
              \(rawLayout)
            }, "version" : 1 }

        """.utf8)
        defaults.set(originalData, forKey: key)
        let store = UserDefaultsDashboardForecastConfigurationStore(defaults: defaults, key: key)
        let loaded = store.loadConfiguration()
        XCTAssertEqual(loaded.widgetOrder, order, file: file, line: line)
        XCTAssertEqual(loaded.hiddenWidgetFamilies, hidden, file: file, line: line)
        XCTAssertEqual(loaded.widgetGroups, groups, file: file, line: line)
        XCTAssertEqual(defaults.data(forKey: key), originalData, file: file, line: line)
        sut = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: store
        )
        repository.mockSummary = Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: now,
            data: SummaryData(lessons: [], reviews: [], nextReviewsAt: nil)
        )
        await sut.load()
        await sut.refresh()
        XCTAssertEqual(sut.state, .loaded, file: file, line: line)
        applyUnchangedTodayPreferences(sut)
        let reconstructed = DashboardHomeViewModel(
            repository: repository,
            clock: TestDashboardClock(now: now),
            forecastConfigurationStore: store
        )
        XCTAssertEqual(reconstructed.widgetOrder, order, file: file, line: line)
        XCTAssertEqual(reconstructed.hiddenWidgetFamilies, hidden, file: file, line: line)
        XCTAssertEqual(reconstructed.widgetGroups, groups, file: file, line: line)
        assertCustomTodayPreferences(reconstructed, file: file, line: line)
        XCTAssertEqual(defaults.data(forKey: key), originalData, file: file, line: line)

        if editsForecast {
            assertForecastEditPreservesTodayLayout(reconstructed, store: store, loaded: loaded, file: file, line: line)
        }
    }

    private func applyUnchangedTodayPreferences(_ viewModel: DashboardHomeViewModel) {
        viewModel.setForecastPeriod(.next24Hours, isVisible: false)
        viewModel.setForecastPeriod(.next5Days, isVisible: true)
        viewModel.setPriorityReviews(.next24Hours, isVisible: true)
        viewModel.setPriorityReviews(.next5Days, isVisible: false)
        viewModel.setForecastTheme(.pastelProphecy, for: .next24Hours)
        viewModel.setForecastTheme(.vintageCult, for: .next5Days)
        viewModel.setAvailablePriorityReviewsVisible(true)
        viewModel.setRecentMistakesWidgetStyle(.flashcard)
        viewModel.dismissDashboardConfigurationError()
        viewModel.retryDashboardConfigurationSave()
    }

    private func assertForecastEditPreservesTodayLayout(
        _ viewModel: DashboardHomeViewModel,
        store: UserDefaultsDashboardForecastConfigurationStore,
        loaded: DashboardForecastConfiguration,
        file: StaticString,
        line: UInt
    ) {
        // An explicit forecast edit may re-encode, but must retain the effective layout and other choices.
        viewModel.setForecastPeriod(.next24Hours, isVisible: true)
        let edited = store.loadConfiguration()
        XCTAssertEqual(edited.widgetOrder, loaded.widgetOrder, file: file, line: line)
        XCTAssertEqual(edited.hiddenWidgetFamilies, loaded.hiddenWidgetFamilies, file: file, line: line)
        XCTAssertEqual(edited.widgetGroups, loaded.widgetGroups, file: file, line: line)
        XCTAssertEqual(edited.visiblePeriods, [.next24Hours, .next5Days], file: file, line: line)
        XCTAssertEqual(edited.priorityReviewPeriods, [.next24Hours], file: file, line: line)
        XCTAssertEqual(edited.themesByPeriod, loaded.themesByPeriod, file: file, line: line)
        XCTAssertEqual(
            edited.showsAvailablePriorityReviews, loaded.showsAvailablePriorityReviews, file: file, line: line
        )
        XCTAssertEqual(edited.recentMistakesWidgetStyle, loaded.recentMistakesWidgetStyle, file: file, line: line)
    }

    private var customTodayConfiguration: DashboardForecastConfiguration {
        DashboardForecastConfiguration(
            visiblePeriods: [.next5Days],
            priorityReviewPeriods: [.next24Hours],
            showsAvailablePriorityReviews: true,
            recentMistakesWidgetStyle: .flashcard,
            themesByPeriod: [.next24Hours: .pastelProphecy, .next5Days: .vintageCult],
            widgetGroups: [
                DashboardWidgetGroup(
                    id: "forecast-first", layout: .twoLeadingWide, widgets: [.reviewForecast, .sessionSummary]
                ),
                DashboardWidgetGroup(id: "blank", layout: .threeEqual, widgets: [])
            ]
        )
    }

    private func assertResetTodayLayout(
        _ viewModel: DashboardHomeViewModel,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let order: [DashboardWidgetFamily] = [
            .sessionSummary, .upcoming, .recentMistakes, .extraStudy,
            .reviewForecast, .progress, .itemLists, .community
        ]
        XCTAssertEqual(viewModel.widgetOrder, order, file: file, line: line)
        XCTAssertEqual(viewModel.visibleWidgetFamilies, order, file: file, line: line)
        XCTAssertTrue(viewModel.hiddenWidgetFamilies.isEmpty, file: file, line: line)
        XCTAssertEqual(viewModel.widgetGroups, order.map {
            DashboardWidgetGroup(id: "default-\($0.rawValue)", layout: .single, widgets: [$0])
        }, file: file, line: line)
    }

    private func assertCustomTodayPreferences(
        _ viewModel: DashboardHomeViewModel,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertFalse(viewModel.isForecastPeriodVisible(.next24Hours), file: file, line: line)
        XCTAssertTrue(viewModel.isForecastPeriodVisible(.next5Days), file: file, line: line)
        XCTAssertTrue(viewModel.isPriorityReviewsVisible(.next24Hours), file: file, line: line)
        XCTAssertFalse(viewModel.isPriorityReviewsVisible(.next5Days), file: file, line: line)
        XCTAssertEqual(viewModel.forecastTheme(for: .next24Hours), .pastelProphecy, file: file, line: line)
        XCTAssertEqual(viewModel.forecastTheme(for: .next5Days), .vintageCult, file: file, line: line)
        XCTAssertTrue(viewModel.showsAvailablePriorityReviews, file: file, line: line)
        XCTAssertEqual(viewModel.recentMistakesWidgetStyle, .flashcard, file: file, line: line)
    }
}

private final class MockDashboardExtraStudyRepository: ExtraStudyRepositoryProtocol, @unchecked Sendable {
    let snapshot: ExtraStudySnapshot
    let error: Error?

    init(snapshot: ExtraStudySnapshot) {
        self.snapshot = snapshot
        error = nil
    }

    init(error: Error) {
        snapshot = .empty
        self.error = error
    }

    func fetchExtraStudy(now _: Date) async throws -> ExtraStudySnapshot {
        if let error {
            throw error
        }
        return snapshot
    }
}

private actor FailOnceDashboardExtraStudyRepository: ExtraStudyRepositoryProtocol {
    private let snapshot: ExtraStudySnapshot
    private var hasFailed = false

    init(snapshot: ExtraStudySnapshot) {
        self.snapshot = snapshot
    }

    func fetchExtraStudy(now _: Date) async throws -> ExtraStudySnapshot {
        guard hasFailed else {
            hasFailed = true
            throw NSError(
                domain: "test",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Extra Study unavailable"]
            )
        }
        return snapshot
    }
}

private actor OutOfOrderDashboardExtraStudyRepository: ExtraStudyRepositoryProtocol {
    private var requestCount = 0
    private var continuations: [Int: CheckedContinuation<ExtraStudySnapshot, Never>] = [:]

    func fetchExtraStudy(now _: Date) async throws -> ExtraStudySnapshot {
        let request = requestCount
        requestCount += 1
        return await withCheckedContinuation { continuation in
            continuations[request] = continuation
        }
    }

    func waitForRequestCount(_ expectedCount: Int) async {
        while requestCount < expectedCount {
            await Task.yield()
        }
    }

    func resolve(request: Int, with snapshot: ExtraStudySnapshot) {
        continuations.removeValue(forKey: request)?.resume(returning: snapshot)
    }
}

@MainActor
private final class FailingDashboardConfigurationStore: DashboardForecastConfigurationStoring {
    private var configuration: DashboardForecastConfiguration
    var acceptsSaves = false
    private(set) var attemptedConfigurations: [DashboardForecastConfiguration] = []

    init(configuration: DashboardForecastConfiguration) {
        self.configuration = configuration
    }

    func loadConfiguration() -> DashboardForecastConfiguration {
        configuration
    }

    func saveConfiguration(_ configuration: DashboardForecastConfiguration) -> Bool {
        attemptedConfigurations.append(configuration)
        if acceptsSaves {
            self.configuration = configuration
        }
        return acceptsSaves
    }
}

private enum DashboardRepositoryInvocationMethod: Sendable {
    case summary
    case assignments
    case progress
}

private struct DashboardRepositoryInvocationCounts: Equatable, Sendable {
    var summary = 0
    var assignments = 0
    var progress = 0

}

private actor DashboardRepositoryInvocationProbe {
    private var counts = DashboardRepositoryInvocationCounts()
    private var duplicateLoadCompleted = false

    func record(_ method: DashboardRepositoryInvocationMethod) {
        switch method {
        case .summary:
            counts.summary += 1
        case .assignments:
            counts.assignments += 1
        case .progress:
            counts.progress += 1
        }
    }

    func recordDuplicateLoadCompletion() {
        duplicateLoadCompleted = true
    }

    func hasDuplicateLoadCompleted() -> Bool { duplicateLoadCompleted }

    func snapshot() -> DashboardRepositoryInvocationCounts {
        counts
    }
}

private actor DashboardTestGate {
    private var isReleased = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    var waiterCount: Int { waiters.count }

    func wait() async {
        guard !isReleased else { return }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func release() {
        isReleased = true
        let pendingWaiters = waiters
        waiters.removeAll()
        pendingWaiters.forEach { $0.resume() }
    }
}

private final class GatedDashboardRepository: DashboardRepositoryProtocol, @unchecked Sendable {
    private let gate: DashboardTestGate
    private let invocationProbe: DashboardRepositoryInvocationProbe?

    init(
        gate: DashboardTestGate,
        invocationProbe: DashboardRepositoryInvocationProbe? = nil
    ) {
        self.gate = gate
        self.invocationProbe = invocationProbe
    }

    func fetchDashboardSummary() async throws -> Summary {
        await invocationProbe?.record(.summary)
        await gate.wait()
        return Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: nil,
            data: SummaryData(lessons: [], reviews: [], nextReviewsAt: nil)
        )
    }

    func fetchDashboardAssignments() async throws -> [AssignmentSnapshot] {
        await invocationProbe?.record(.assignments)
        await gate.wait()
        return []
    }

    func fetchDashboardProgress(now _: Date) async throws -> DashboardProgressSnapshot {
        await invocationProbe?.record(.progress)
        await gate.wait()
        return .empty
    }
}

private actor HeldRefreshDashboardRepository: DashboardRepositoryProtocol {
    private let initialAssignments: [AssignmentSnapshot]
    private let refreshedAssignments: [AssignmentSnapshot]
    private var assignmentRequestCount = 0
    private var refreshContinuation: CheckedContinuation<[AssignmentSnapshot], Never>?
    private var heldWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        initialAssignments: [AssignmentSnapshot],
        refreshedAssignments: [AssignmentSnapshot]
    ) {
        self.initialAssignments = initialAssignments
        self.refreshedAssignments = refreshedAssignments
    }

    func fetchDashboardSummary() async throws -> Summary {
        Summary(
            object: "report",
            url: "https://api.wanikani.com/v2/summary",
            dataUpdatedAt: nil,
            data: SummaryData(lessons: [], reviews: [], nextReviewsAt: nil)
        )
    }

    func fetchDashboardAssignments() async throws -> [AssignmentSnapshot] {
        assignmentRequestCount += 1
        guard assignmentRequestCount > 1 else { return initialAssignments }

        return await withCheckedContinuation { continuation in
            refreshContinuation = continuation
            let waiters = heldWaiters
            heldWaiters.removeAll()
            waiters.forEach { $0.resume() }
        }
    }

    func fetchDashboardProgress(now _: Date) async throws -> DashboardProgressSnapshot {
        .empty
    }

    func waitUntilRefreshIsHeld() async {
        guard refreshContinuation == nil else { return }
        await withCheckedContinuation { continuation in
            heldWaiters.append(continuation)
        }
    }

    func releaseRefresh() {
        refreshContinuation?.resume(returning: refreshedAssignments)
        refreshContinuation = nil
    }
}

private final class GatedDashboardExtraStudyRepository: ExtraStudyRepositoryProtocol, @unchecked Sendable {
    private let gate: DashboardTestGate

    init(gate: DashboardTestGate) {
        self.gate = gate
    }

    func fetchExtraStudy(now _: Date) async throws -> ExtraStudySnapshot {
        await gate.wait()
        return ExtraStudySnapshot(
            recentLessons: [
                SubjectSnapshot(
                    id: 401,
                    object: "radical",
                    characters: "一",
                    slug: "ground",
                    level: 1,
                    meanings: [],
                    readings: []
                )
            ],
            recentMistakes: [],
            burnedItems: []
        )
    }
}

private struct TestDashboardClock: DashboardClock {
    let now: Date

    func currentDate() -> Date {
        now
    }
}

private final class AutoAdvancingDashboardClock: DashboardClock, @unchecked Sendable {
    private let lock = NSLock()
    private var now: Date
    private var deadlines: [Date] = []

    init(now: Date) {
        self.now = now
    }

    var requestedDeadlines: [Date] {
        lock.withLock { deadlines }
    }

    func currentDate() -> Date {
        lock.withLock { now }
    }

    func sleep(until deadline: Date) async throws {
        lock.withLock {
            deadlines.append(deadline)
            now = deadline
        }
    }
}

@MainActor
private final class MockDashboardNotificationScheduler: DashboardNotificationScheduling {
    private(set) var lastReconciliation: DashboardNotificationReconciliation?

    func reconcile(_ reconciliation: DashboardNotificationReconciliation) async {
        lastReconciliation = reconciliation
    }
}

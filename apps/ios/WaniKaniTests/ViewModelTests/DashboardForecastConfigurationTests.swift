import Foundation
import XCTest
@testable import WaniKani

@MainActor
final class DashboardForecastConfigurationTests: XCTestCase {
    func test_defaults_whenNoConfigurationIsSaved_placesPracticeBeforeReviewForecastWithoutSaving() throws {
        let suiteName = "DashboardForecastConfigurationTests.fresh.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "forecast-configuration"
        let configuration = UserDefaultsDashboardForecastConfigurationStore(defaults: defaults, key: key)
            .loadConfiguration()
        let expectedOrder: [DashboardWidgetFamily] = [
            .sessionSummary, .upcoming, .recentMistakes, .extraStudy,
            .reviewForecast, .progress, .itemLists, .community
        ]

        XCTAssertEqual(DashboardForecastConfiguration.defaults.widgetOrder, expectedOrder)
        XCTAssertEqual(configuration.widgetOrder, expectedOrder)
        XCTAssertEqual(configuration.widgetGroups, expectedOrder.map {
            DashboardWidgetGroup(id: "default-\($0.rawValue)", layout: .single, widgets: [$0])
        })
        XCTAssertTrue(configuration.hiddenWidgetFamilies.isEmpty)
        XCTAssertNil(defaults.data(forKey: key))
    }

    func test_initializer_whenLayoutIsImplicit_retainsLegacyOrder() {
        let expectedOrder: [DashboardWidgetFamily] = [
            .sessionSummary, .upcoming, .reviewForecast, .recentMistakes,
            .extraStudy, .progress, .itemLists, .community
        ]
        let configuration = DashboardForecastConfiguration(visiblePeriods: [], priorityReviewPeriods: [])

        XCTAssertEqual(DashboardWidgetFamily.allCases, expectedOrder)
        XCTAssertEqual(DashboardWidgetFamily.defaultOrder, expectedOrder)
        XCTAssertEqual(configuration.widgetOrder, expectedOrder)
        XCTAssertEqual(configuration.widgetGroups.flatMap(\.widgets), expectedOrder)
    }

    func test_widgetGroups_whenConfigurationContainsDuplicateIdentitiesAndWidgets_normalizesDeterministically() {
        let configuration = DashboardForecastConfiguration(
            visiblePeriods: Set(DashboardForecastPeriod.allCases),
            priorityReviewPeriods: Set(DashboardForecastPeriod.allCases),
            widgetGroups: [
                DashboardWidgetGroup(
                    id: "primary",
                    layout: .twoEqual,
                    widgets: [.sessionSummary, .upcoming]
                ),
                DashboardWidgetGroup(
                    id: "primary",
                    layout: .threeEqual,
                    widgets: [.upcoming, .reviewForecast, .extraStudy]
                )
            ]
        )

        XCTAssertEqual(configuration.widgetGroups.map(\.id), ["primary", "primary-2"])
        XCTAssertEqual(configuration.widgetGroups[0].widgets, [.sessionSummary, .upcoming])
        XCTAssertEqual(configuration.widgetGroups[1].widgets, [.reviewForecast, .extraStudy])
        XCTAssertEqual(
            configuration.hiddenWidgetFamilies,
            [.recentMistakes, .progress, .itemLists, .community]
        )
    }

    func test_widgetConfiguration_whenOrderContainsDuplicatesAndOmitsFamilies_normalizesEveryKnownFamilyOnce() {
        let configuration = DashboardForecastConfiguration(
            visiblePeriods: Set(DashboardForecastPeriod.allCases),
            priorityReviewPeriods: Set(DashboardForecastPeriod.allCases),
            widgetOrder: [.community, .sessionSummary, .community],
            hiddenWidgetFamilies: [.upcoming, .progress]
        )

        XCTAssertEqual(
            configuration.widgetOrder,
            [
                .community,
                .sessionSummary,
                .upcoming,
                .reviewForecast,
                .recentMistakes,
                .extraStudy,
                .progress,
                .itemLists
            ]
        )
        XCTAssertEqual(configuration.hiddenWidgetFamilies, [.upcoming, .progress])
    }

    func test_widgetConfigurationStore_whenLoadingVersionOneWithoutWidgetFields_restoresDefaultWidgetLayout() throws {
        let suiteName = "DashboardForecastConfigurationTests.legacy-widgets.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "forecast-configuration"
        let originalData = Data("""
          { "configuration" : {
              "priorityReviewPeriods" : [ "next24Hours" ],
              "visiblePeriods" : [ "next5Days" ]
            }, "version" : 1 }

        """.utf8)
        defaults.set(originalData, forKey: key)

        let configuration = UserDefaultsDashboardForecastConfigurationStore(defaults: defaults, key: key)
            .loadConfiguration()
        let expectedOrder: [DashboardWidgetFamily] = [
            .sessionSummary, .upcoming, .reviewForecast, .recentMistakes,
            .extraStudy, .progress, .itemLists, .community
        ]

        XCTAssertEqual(configuration.widgetOrder, expectedOrder)
        XCTAssertTrue(configuration.hiddenWidgetFamilies.isEmpty)
        XCTAssertEqual(configuration.widgetGroups, expectedOrder.map {
            DashboardWidgetGroup(id: "default-\($0.rawValue)", layout: .single, widgets: [$0])
        })
        XCTAssertEqual(configuration.recentMistakesWidgetStyle, .itemList)
        XCTAssertEqual(defaults.data(forKey: key), originalData)
    }

    func test_widgetConfiguration_whenGroupedLayoutRoundTrips_preservesStableGroupIdentityAndPlacement() throws {
        let configuration = DashboardForecastConfiguration(
            visiblePeriods: [.next5Days],
            priorityReviewPeriods: [.next24Hours],
            widgetGroups: [
                DashboardWidgetGroup(
                    id: "study-and-forecast",
                    layout: .twoLeadingWide,
                    widgets: [.sessionSummary, .reviewForecast]
                ),
                DashboardWidgetGroup(id: "blank", layout: .threeEqual, widgets: [])
            ]
        )

        let decoded = try JSONDecoder().decode(
            DashboardForecastConfiguration.self,
            from: JSONEncoder().encode(configuration)
        )

        XCTAssertEqual(decoded, configuration)
        XCTAssertEqual(decoded.widgetGroups.map(\.id), ["study-and-forecast", "blank"])
        XCTAssertEqual(decoded.hiddenWidgetFamilies, [
            .upcoming,
            .recentMistakes,
            .extraStudy,
            .progress,
            .itemLists,
            .community
        ])
    }

    func test_forecastConfigurationStore_whenLoadingVersionOneWithoutThemes_migratesExistingChoices() throws {
        let suiteName = "DashboardForecastConfigurationTests.legacy"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "forecast-configuration"
        defaults.set(
            try JSONSerialization.data(
                withJSONObject: [
                    "version": 1,
                    "configuration": [
                        "visiblePeriods": ["next5Days"],
                        "priorityReviewPeriods": ["next24Hours"]
                    ]
                ]
            ),
            forKey: key
        )
        let store = UserDefaultsDashboardForecastConfigurationStore(defaults: defaults, key: key)

        let configuration = store.loadConfiguration()

        XCTAssertEqual(configuration.visiblePeriods, [.next5Days])
        XCTAssertEqual(configuration.priorityReviewPeriods, [.next24Hours])
        XCTAssertEqual(configuration.themesByPeriod, DashboardForecastConfiguration.defaultThemesByPeriod)
        XCTAssertFalse(configuration.showsAvailablePriorityReviews)
    }

    func test_forecastConfigurationStore_whenSavingThemes_restoresEachPeriodIndependently() throws {
        let suiteName = "DashboardForecastConfigurationTests.themes"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "forecast-configuration"
        let store = UserDefaultsDashboardForecastConfigurationStore(defaults: defaults, key: key)
        store.saveConfiguration(
            DashboardForecastConfiguration(
                visiblePeriods: [.next24Hours],
                priorityReviewPeriods: [.next5Days],
                themesByPeriod: [
                    .next24Hours: .pastelProphecy,
                    .next5Days: .crabCandy
                ]
            )
        )

        let reconstructedStore = UserDefaultsDashboardForecastConfigurationStore(defaults: defaults, key: key)
        let configuration = reconstructedStore.loadConfiguration()

        XCTAssertEqual(configuration.visiblePeriods, [.next24Hours])
        XCTAssertEqual(configuration.priorityReviewPeriods, [.next5Days])
        XCTAssertEqual(configuration.themesByPeriod[.next24Hours], .pastelProphecy)
        XCTAssertEqual(configuration.themesByPeriod[.next5Days], .crabCandy)
    }

    func test_forecastConfigurationStore_whenSavingAvailablePriorityPreference_restoresEnabledValue() throws {
        let suiteName = "DashboardForecastConfigurationTests.available-priority"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "forecast-configuration"
        let store = UserDefaultsDashboardForecastConfigurationStore(defaults: defaults, key: key)
        store.saveConfiguration(
            DashboardForecastConfiguration(
                visiblePeriods: Set(DashboardForecastPeriod.allCases),
                priorityReviewPeriods: Set(DashboardForecastPeriod.allCases),
                showsAvailablePriorityReviews: true
            )
        )

        let reconstructedStore = UserDefaultsDashboardForecastConfigurationStore(defaults: defaults, key: key)

        XCTAssertTrue(reconstructedStore.loadConfiguration().showsAvailablePriorityReviews)
    }
}

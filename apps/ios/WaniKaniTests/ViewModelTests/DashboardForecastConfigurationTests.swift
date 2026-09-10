import Foundation
import XCTest
@testable import WaniKani

@MainActor
final class DashboardForecastConfigurationTests: XCTestCase {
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
        let suiteName = "DashboardForecastConfigurationTests.legacy-widgets"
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

        let configuration = UserDefaultsDashboardForecastConfigurationStore(
            defaults: defaults,
            key: key
        ).loadConfiguration()

        XCTAssertEqual(configuration.widgetOrder, DashboardWidgetFamily.defaultOrder)
        XCTAssertTrue(configuration.hiddenWidgetFamilies.isEmpty)
        XCTAssertEqual(configuration.widgetGroups, DashboardWidgetGroup.defaults)
        XCTAssertEqual(configuration.recentMistakesWidgetStyle, .itemList)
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

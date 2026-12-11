import Foundation
import XCTest
@testable import WaniKani

@MainActor
final class ForecastPresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_736_956_800)

    func test_forecastThemeNames_matchOfficialWebsiteTerminology() {
        XCTAssertEqual(
            DashboardForecastTheme.allCases.map(\.displayName),
            ["Blood and Matcha", "Pastel Prophecy", "Crab Candy", "Vintage Cult"]
        )
    }

    func test_forecastBarScale_whenCumulativeCountsGrow_usesIncomingCountForMaximumAndFraction() {
        let buckets = [
            DashboardForecastHour(
                availableAt: now.addingTimeInterval(-3_600),
                incomingCount: 0,
                apprenticeIncomingCount: 0,
                cumulativeCount: 47
            ),
            DashboardForecastHour(
                availableAt: now,
                incomingCount: 3,
                apprenticeIncomingCount: 1,
                cumulativeCount: 50
            ),
            DashboardForecastHour(
                availableAt: now.addingTimeInterval(3_600),
                incomingCount: 8,
                apprenticeIncomingCount: 2,
                cumulativeCount: 58
            )
        ]

        let scale = DashboardForecastBarScale(buckets: buckets)

        XCTAssertEqual(scale.maximumIncomingCount, 8)
        XCTAssertEqual(scale.fraction(for: buckets[0]), 0)
        XCTAssertEqual(scale.fraction(for: buckets[1]), 3.0 / 8.0)
        XCTAssertEqual(scale.fraction(for: buckets[2]), 1.0)
    }
}

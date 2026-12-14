import XCTest
@testable import WaniKani

final class AppForegroundRefreshIntentTests: XCTestCase {
    func test_pendingIntentWaitsForForegroundVisibleIdleScreenThenIsConsumedOnce() {
        var intent = AppForegroundRefreshIntent()
        intent.didEnterBackground()
        XCTAssertFalse(intent.consumeIfReady(isActive: false, isVisible: true, isFetching: false))
        XCTAssertTrue(intent.isPending)
        XCTAssertFalse(intent.consumeIfReady(isActive: true, isVisible: false, isFetching: false))
        XCTAssertTrue(intent.isPending)
        XCTAssertFalse(intent.consumeIfReady(isActive: true, isVisible: true, isFetching: true))
        XCTAssertTrue(intent.isPending)
        XCTAssertTrue(intent.consumeIfReady(isActive: true, isVisible: true, isFetching: false))
        XCTAssertFalse(intent.isPending)
        XCTAssertFalse(intent.consumeIfReady(isActive: true, isVisible: true, isFetching: false))
    }
}

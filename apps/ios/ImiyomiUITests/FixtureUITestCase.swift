import XCTest

@MainActor
class FixtureUITestCase: XCTestCase {
    private var application: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCTAssertTrue(URLProtocol.registerClass(DenyTestRunnerNetwork.self))
    }

    override func tearDownWithError() throws {
        defer { URLProtocol.unregisterClass(DenyTestRunnerNetwork.self) }
        finishFixture()
    }

    func finishFixture() {
        guard let app = application else { return }
        defer {
            app.terminate()
            application = nil
        }
        if app.buttons["review-kana-done-button"].exists {
            app.buttons["review-kana-done-button"].tap()
        }
        if app.navigationBars["Account"].exists || app.navigationBars["Today"].exists
            || app.navigationBars["Search"].exists { backToKana(app) }
        assertFixtureIsolation(app)
    }

    func launchFixture(_ scenario: String, presentationArguments: [String] = []) -> XCUIApplication {
        finishFixture()
        let app = XCUIApplication()
        application = app
        app.launchArguments = ["-UITesting", "-FixtureAccountScenario", scenario,
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + presentationArguments
        app.launchEnvironment["WANIKANI_UI_TESTING"] = "1"
        app.launchEnvironment["WANIKANI_NETWORK_DENY_ALL"] = "1"
        app.launchEnvironment["WANIKANI_UI_TEST_RUN_ID"] = UUID().uuidString
        app.launch()
        assertFixtureIsolation(app)
        return app
    }

    func assertFixtureIsolation(_ app: XCUIApplication) {
        let status = app.buttons["fixture-isolation-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let previousSample = status.value as? String ?? ""
        status.tap()
        let freshSample = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", previousSample), object: status
        )
        XCTAssertEqual(XCTWaiter.wait(for: [freshSample], timeout: 5), .completed)
        let value = status.value as? String ?? ""
        XCTAssertTrue(value.hasSuffix(":Production blocked; network denied; no violations"), value)
    }

    func openAccount(_ app: XCUIApplication, requiresVisibleTokenField: Bool = true) {
        app.buttons["account-open-button"].tap()
        XCTAssertTrue(app.navigationBars["Account"].waitForExistence(timeout: 5))
        if requiresVisibleTokenField {
            XCTAssertTrue(app.secureTextFields["wanikani-api-token-field"].waitForExistence(timeout: 5))
        }
    }

    func backToKana(_ app: XCUIApplication) {
        for _ in 0..<2 {
            if app.navigationBars["Account"].exists {
                app.navigationBars["Account"].buttons.element(boundBy: 0).tap()
            } else if app.navigationBars["Search"].exists {
                app.navigationBars["Search"].buttons.element(boundBy: 0).tap()
            } else if app.navigationBars["Today"].exists {
                app.navigationBars["Today"].buttons.element(boundBy: 0).tap()
            } else { break }
        }
        XCTAssertTrue(app.buttons["kana-chart-open-button"].waitForExistence(timeout: 5))
    }

    func enterToken(_ token: String, in app: XCUIApplication, usingGo: Bool = false) {
        let field = app.secureTextFields["wanikani-api-token-field"]
        field.tap()
        field.typeText(token)
        XCTAssertFalse((field.value as? String ?? "").contains(token), "The token must stay masked.")
        if usingGo { UITestNativeControl.submitToken(field, in: app) }
        else { app.buttons["authentication-continue"].tap() }
    }

    func confirmTokenReplacement(in app: XCUIApplication) {
        let confirm = app.alerts.buttons["Replace Token and Clear Data"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
    }

    func waitForEnabled(_ button: XCUIElement, timeout: TimeInterval = 5) {
        let predicate = NSPredicate(format: "enabled == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed)
    }
}

extension UITestNativeControl {
    static func submitToken(_ field: XCUIElement, in app: XCUIApplication) {
        // A hardware keyboard can leave a Go key below the window in the AX tree.
        // Press Return in the same focused field in that case.
        let go = app.keyboards.buttons["Go"]
        if go.exists && app.frame.intersects(go.frame) {
            XCTAssertTrue(go.wait(for: \.isHittable, toEqual: true, timeout: 5))
            go.tap()
        } else {
            field.typeText("\n")
        }
    }
}

// This supplements the app's fixture-first startup and app-process raw trap.
private final class DenyTestRunnerNetwork: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        XCTFail("Network request attempted in the UI test runner.")
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}

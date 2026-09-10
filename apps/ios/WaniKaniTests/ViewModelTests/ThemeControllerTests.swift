import XCTest
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
final class ThemeControllerTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "ThemeControllerTests")!
        defaults.removePersistentDomain(forName: "ThemeControllerTests")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: "ThemeControllerTests")
        defaults = nil
        super.tearDown()
    }

    func test_themeMode_persistsSystemLightAndDarkAcrossControllerRelaunch() {
        let preferences = PreferencesManager(userDefaults: defaults)
        let controller = ThemeController(preferences: preferences)
        XCTAssertEqual(controller.themeMode, .system)

        controller.themeMode = .light
        XCTAssertEqual(ThemeController(preferences: preferences).themeMode, .light)

        controller.themeMode = .dark
        XCTAssertEqual(ThemeController(preferences: preferences).themeMode, .dark)

        controller.themeMode = .system
        XCTAssertEqual(ThemeController(preferences: preferences).themeMode, .system)
    }

    func test_themeMode_migratesLegacyDarkPreference() {
        let preferences = PreferencesManager(userDefaults: defaults)
        preferences.darkModeEnabled = true

        let controller = ThemeController(preferences: preferences)

        XCTAssertEqual(controller.themeMode, .dark)
    }
}

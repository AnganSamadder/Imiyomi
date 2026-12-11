import XCTest
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
final class ThemeControllerTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "ThemeControllerTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func test_firstLaunchSeedsImiyomiAndLaterLaunchHonorsSelection() {
        let preferences = PreferencesManager(userDefaults: defaults)
        InitialAppearance.seedIfNeeded(defaults: defaults, domain: suiteName)
        let controller = ThemeController.fixture(preferences: preferences)
        XCTAssertEqual(controller.colorTheme, .imiyomi)
        controller.colorTheme = .matcha
        InitialAppearance.seedIfNeeded(defaults: defaults, domain: suiteName)
        XCTAssertEqual(ThemeController.fixture(preferences: preferences).colorTheme, .matcha)
    }

    func test_existingInstallWithoutSelectedPaletteKeepsOriginalFallback() {
        defaults.set(Data(), forKey: "nativeOnboardingProgress")
        InitialAppearance.seedIfNeeded(defaults: defaults, domain: suiteName)
        let preferences = PreferencesManager(userDefaults: defaults)
        XCTAssertNil(preferences.colorThemeRawValue)
        XCTAssertEqual(ThemeController.fixture(preferences: preferences).colorTheme, .wanikani)
    }

    func test_themeMode_persistsSystemLightAndDarkAcrossControllerRelaunch() {
        let preferences = PreferencesManager(userDefaults: defaults)
        let controller = ThemeController.fixture(preferences: preferences)
        XCTAssertEqual(controller.themeMode, .system)
        XCTAssertEqual(controller.colorTheme, .wanikani)

        controller.themeMode = .light
        XCTAssertEqual(ThemeController.fixture(preferences: preferences).themeMode, .light)

        controller.themeMode = .dark
        XCTAssertEqual(ThemeController.fixture(preferences: preferences).themeMode, .dark)

        controller.themeMode = .system
        XCTAssertEqual(ThemeController.fixture(preferences: preferences).themeMode, .system)
    }

    func test_themeMode_migratesLegacyDarkPreference() {
        let preferences = PreferencesManager(userDefaults: defaults)
        preferences.darkModeEnabled = true

        let controller = ThemeController.fixture(preferences: preferences)

        XCTAssertEqual(controller.themeMode, .dark)
        XCTAssertEqual(controller.colorTheme, .wanikani)
        XCTAssertNil(preferences.colorThemeRawValue)
    }

    func test_colorTheme_persistsEveryPresetAcrossControllerRelaunch() {
        let preferences = PreferencesManager(userDefaults: defaults)
        let controller = ThemeController.fixture(preferences: preferences)

        for preset in AppColorTheme.allCases {
            controller.colorTheme = preset

            let reloadedPreferences = PreferencesManager(userDefaults: defaults)
            XCTAssertEqual(reloadedPreferences.colorThemeRawValue, preset.rawValue)
            XCTAssertEqual(ThemeController.fixture(preferences: reloadedPreferences).colorTheme, preset)
        }
    }

    func test_colorThemeAndDisplayMode_persistIndependently() {
        let preferences = PreferencesManager(userDefaults: defaults)
        let controller = ThemeController.fixture(preferences: preferences)

        for mode in ThemeMode.allCases {
            controller.themeMode = mode
            for preset in AppColorTheme.allCases {
                controller.colorTheme = preset
                let reloaded = ThemeController.fixture(preferences: preferences)
                XCTAssertEqual(reloaded.themeMode, mode)
                XCTAssertEqual(reloaded.colorTheme, preset)
            }
        }

        controller.themeMode = .light
        XCTAssertEqual(ThemeController.fixture(preferences: preferences).colorTheme, .ink)
    }

    func test_unknownColorTheme_fallsBackWithoutReplacingStoredValue() {
        let preferences = PreferencesManager(userDefaults: defaults)
        preferences.colorThemeRawValue = "future-preset"

        let controller = ThemeController.fixture(preferences: preferences)

        XCTAssertEqual(controller.colorTheme, .wanikani)
        XCTAssertEqual(preferences.colorThemeRawValue, "future-preset")
        controller.colorTheme = .sakura
        XCTAssertEqual(preferences.colorThemeRawValue, "sakura")
    }

    func test_wrongStoredColorThemeType_fallsBackToDefault() {
        defaults.set(42, forKey: "colorThemeRawValue")

        XCTAssertEqual(
            ThemeController.fixture(preferences: PreferencesManager(userDefaults: defaults)).colorTheme,
            .wanikani
        )
        XCTAssertEqual(defaults.object(forKey: "colorThemeRawValue") as? Int, 42)
    }

    func test_explicitMode_takesPrecedenceOverLegacyDarkPreference() {
        let preferences = PreferencesManager(userDefaults: defaults)
        preferences.darkModeEnabled = true
        preferences.themeModeRawValue = ThemeMode.light.rawValue

        let controller = ThemeController.fixture(preferences: preferences)

        XCTAssertEqual(controller.themeMode, .light)
        XCTAssertEqual(controller.colorTheme, .wanikani)
    }

    func test_resetAppearance_resetsOnlyAppearanceAndPersistsAcrossRelaunch() {
        let preferences = PreferencesManager(userDefaults: defaults)
        preferences.notificationsEnabled = true
        preferences.lessonsBatchSize = 8
        preferences.reviewAudioAutoplay = true
        preferences.progressReviewComparisons = [
            ProgressReviewComparison(period: .today, theme: .radical)
        ]
        let unrelatedKeys = [
            "notificationsEnabled", "lessonsBatchSize", "reviewAudioAutoplay",
            "progressReviewComparisons"
        ]
        let previousValues = unrelatedKeys.map { defaults.object(forKey: $0) as? NSObject }
        let controller = ThemeController.fixture(preferences: preferences)
        controller.themeMode = .dark
        controller.colorTheme = .matcha

        controller.resetAppearance()

        let reloaded = ThemeController.fixture(preferences: preferences)
        XCTAssertEqual(controller.themeMode, .system)
        XCTAssertEqual(controller.colorTheme, .imiyomi)
        XCTAssertEqual(reloaded.themeMode, .system)
        XCTAssertEqual(reloaded.colorTheme, .imiyomi)
        XCTAssertFalse(preferences.darkModeEnabled)
        XCTAssertEqual(unrelatedKeys.map { defaults.object(forKey: $0) as? NSObject }, previousValues)
    }

    func test_resetAllPreferences_removesColorTheme() {
        let preferences = PreferencesManager(userDefaults: defaults)
        preferences.colorThemeRawValue = AppColorTheme.ink.rawValue

        preferences.reset()

        XCTAssertNil(preferences.colorThemeRawValue)
        XCTAssertEqual(ThemeController.fixture(preferences: preferences).colorTheme, .wanikani)
    }

    #if DEBUG
    func test_fixtureColorTheme_usesArgumentUntilAnExplicitSelectionIsStored() {
        let arguments = ["-appColorTheme", "matcha", "-darkModeEnabled", "YES"]
        let controller = ThemeController.fixture(userDefaults: defaults, arguments: arguments)
        XCTAssertEqual(controller.colorTheme, .matcha)
        XCTAssertEqual(controller.themeMode, .dark)
        XCTAssertNil(defaults.object(forKey: "fixtureColorTheme"))

        controller.colorTheme = .sakura
        controller.themeMode = .light

        let relaunched = ThemeController.fixture(userDefaults: defaults, arguments: arguments)
        XCTAssertEqual(relaunched.colorTheme, .sakura)
        XCTAssertEqual(relaunched.themeMode, .light)
        XCTAssertEqual(defaults.string(forKey: "fixtureColorTheme"), "sakura")
        XCTAssertNil(defaults.object(forKey: "colorThemeRawValue"))
        XCTAssertNil(defaults.object(forKey: "themeModeRawValue"))
    }

    func test_fixtureColorTheme_ignoresProductionKeysAndDoesNotMutateThem() {
        let preferences = PreferencesManager(userDefaults: defaults)
        preferences.colorThemeRawValue = "ink"
        preferences.themeModeRawValue = ThemeMode.dark.rawValue

        let controller = ThemeController.fixture(userDefaults: defaults, arguments: [])
        XCTAssertEqual(controller.colorTheme, .imiyomi)
        XCTAssertEqual(controller.themeMode, .system)
        controller.colorTheme = .matcha
        controller.themeMode = .light
        controller.resetAppearance()

        XCTAssertEqual(preferences.colorThemeRawValue, "ink")
        XCTAssertEqual(preferences.themeModeRawValue, ThemeMode.dark.rawValue)
        XCTAssertEqual(defaults.string(forKey: "fixtureColorTheme"), "imiyomi")
        XCTAssertEqual(defaults.integer(forKey: "fixtureThemeMode"), ThemeMode.system.rawValue)
    }

    func test_fixtureColorTheme_separateDefaultsRemainIsolated() {
        let otherSuiteName = "ThemeControllerTests.\(UUID().uuidString)"
        let otherDefaults = UserDefaults(suiteName: otherSuiteName)!
        defer { otherDefaults.removePersistentDomain(forName: otherSuiteName) }
        let first = ThemeController.fixture(userDefaults: defaults, arguments: [])
        let second = ThemeController.fixture(userDefaults: otherDefaults, arguments: [])

        first.colorTheme = .ink

        XCTAssertEqual(second.colorTheme, .imiyomi)
        XCTAssertEqual(
            ThemeController.fixture(userDefaults: otherDefaults, arguments: []).colorTheme,
            .imiyomi
        )
        XCTAssertNil(otherDefaults.object(forKey: "fixtureColorTheme"))
    }

    func test_fixtureColorTheme_invalidStoredValueBlocksLaunchOverride() {
        defaults.set("future-preset", forKey: "fixtureColorTheme")

        let controller = ThemeController.fixture(
            userDefaults: defaults,
            arguments: ["-appColorTheme", "matcha"]
        )

        XCTAssertEqual(controller.colorTheme, .wanikani)
        XCTAssertEqual(defaults.string(forKey: "fixtureColorTheme"), "future-preset")
    }

    func test_fixtureColorTheme_invalidOrMissingArgumentUsesDefault() {
        for arguments in [[], ["-appColorTheme"], ["-appColorTheme", "unknown"]] {
            XCTAssertEqual(
                ThemeController.fixture(userDefaults: defaults, arguments: arguments).colorTheme,
                .imiyomi
            )
        }
    }
    #endif
}

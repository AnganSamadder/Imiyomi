import SwiftUI
import WaniKaniCore

// MARK: - Theme Mode

public enum ThemeMode: Int, CaseIterable {
    case system = 0
    case light = 1
    case dark = 2

    public var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    public var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Theme Controller

/// Manages app-wide theme preferences.
/// This is a view-only controller that reads/writes to PreferencesManager.
@MainActor
public final class ThemeController: ObservableObject {
    private static let sharedInstance: ThemeController = {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.themeController)
        return ThemeController()
    }()

    public static var shared: ThemeController {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.themeController)
        return sharedInstance
    }

    private let saveThemeModeHandler: @MainActor (ThemeMode) -> Void
    private let saveColorThemeHandler: @MainActor (AppColorTheme) -> Void

    @Published public var themeMode: ThemeMode {
        didSet {
            saveThemeMode()
        }
    }

    @Published public var colorTheme: AppColorTheme {
        didSet {
            saveColorThemeHandler(colorTheme)
        }
    }

    /// Convenience property for backward compatibility with `darkModeEnabled`
    public var preferredColorScheme: ColorScheme? {
        themeMode.colorScheme
    }

    convenience init(preferences: PreferencesManager? = nil) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.themeController)
        self.init(persistence: preferences ?? PreferencesManager())
    }

    private init(persistence preferences: PreferencesManager) {
        saveThemeModeHandler = { mode in
            preferences.themeModeRawValue = mode.rawValue
            // Keep the native theme selection compatible with the legacy stored Boolean.
            preferences.darkModeEnabled = (mode == .dark)
        }
        saveColorThemeHandler = { theme in
            preferences.colorThemeRawValue = theme.rawValue
        }
        colorTheme = preferences.colorThemeRawValue.flatMap(AppColorTheme.init(rawValue:)) ?? .imiyomi
        if let rawValue = preferences.themeModeRawValue,
           let persistedMode = ThemeMode(rawValue: rawValue) {
            self.themeMode = persistedMode
        } else if preferences.darkModeEnabled {
            // Migrate the legacy two-state preference without changing the user's appearance.
            self.themeMode = .dark
        } else {
            self.themeMode = .system
        }
    }

    #if DEBUG
    /// Exercises the production persistence contract with explicitly supplied isolated storage.
    /// This path never resolves shared preferences or constructs a production dependency.
    static func fixture(preferences: PreferencesManager) -> ThemeController {
        ThemeController(persistence: preferences)
    }

    static func fixture(userDefaults: UserDefaults, arguments: [String]) -> ThemeController {
        let argumentMode: ThemeMode?
        if let index = arguments.firstIndex(of: "-darkModeEnabled"),
           arguments.indices.contains(index + 1) {
            argumentMode = arguments[index + 1] == "YES" ? .dark : .light
        } else {
            argumentMode = nil
        }

        let storedMode = (userDefaults.object(forKey: "fixtureThemeMode") as? Int)
            .flatMap(ThemeMode.init(rawValue:))
        let colorTheme: AppColorTheme
        if let storedValue = userDefaults.object(forKey: "fixtureColorTheme") {
            // A stored unknown value still takes precedence over launch arguments.
            colorTheme = (storedValue as? String).flatMap(AppColorTheme.init(rawValue:)) ?? .imiyomi
        } else if let index = arguments.firstIndex(of: "-appColorTheme"),
                  arguments.indices.contains(index + 1) {
            colorTheme = AppColorTheme(rawValue: arguments[index + 1]) ?? .imiyomi
        } else {
            colorTheme = .imiyomi
        }
        return ThemeController(
            initialMode: storedMode ?? argumentMode ?? .system,
            initialColorTheme: colorTheme,
            saveThemeMode: { mode in
                userDefaults.set(mode.rawValue, forKey: "fixtureThemeMode")
            },
            saveColorTheme: { theme in
                userDefaults.set(theme.rawValue, forKey: "fixtureColorTheme")
            }
        )
    }
    #endif

    static func sampleAccount(colorTheme: AppColorTheme) -> ThemeController {
        ThemeController(
            initialMode: .system,
            initialColorTheme: colorTheme,
            saveThemeMode: { _ in },
            saveColorTheme: { _ in }
        )
    }

    private init(
        initialMode: ThemeMode,
        initialColorTheme: AppColorTheme,
        saveThemeMode: @escaping @MainActor (ThemeMode) -> Void,
        saveColorTheme: @escaping @MainActor (AppColorTheme) -> Void
    ) {
        self.themeMode = initialMode
        self.colorTheme = initialColorTheme
        self.saveThemeModeHandler = saveThemeMode
        self.saveColorThemeHandler = saveColorTheme
    }

    private func saveThemeMode() {
        saveThemeModeHandler(themeMode)
    }

    /// Restores the app's appearance without resetting study or account preferences.
    public func resetAppearance() {
        themeMode = .system
        colorTheme = .imiyomi
    }

    /// Toggle between light and dark (useful for quick toggle)
    public func toggleDarkMode() {
        switch themeMode {
        case .system:
            themeMode = .dark
        case .light:
            themeMode = .dark
        case .dark:
            themeMode = .light
        }
    }
}

// MARK: - Theme Environment Modifier

/// A view modifier that applies the theme controller's color scheme
public struct ThemedViewModifier: ViewModifier {
    @ObservedObject private var themeController = ThemeController.shared

    public func body(content: Content) -> some View {
        content
            .preferredColorScheme(themeController.preferredColorScheme)
            .environment(\.appColorTheme, themeController.colorTheme)
    }
}

extension View {
    /// Apply app-wide theme from ThemeController
    public func applyTheme() -> some View {
        modifier(ThemedViewModifier())
    }
}

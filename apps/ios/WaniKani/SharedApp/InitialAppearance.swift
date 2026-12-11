import Foundation

/// Older installations without an explicit palette continue to use the original fallback.
/// Run once at production startup, before onboarding or account setup writes preferences.
enum InitialAppearance {
    static func seedIfNeeded(defaults: UserDefaults, domain: String) {
        guard defaults.persistentDomain(forName: domain)?.isEmpty != false else { return }
        defaults.set(AppColorTheme.imiyomi.rawValue, forKey: "colorThemeRawValue")
    }
}

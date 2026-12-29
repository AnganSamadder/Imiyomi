import Foundation

/// Keep this option outside the session journal. A preference alone isn't unfinished work.
struct ExtraStudySpellingPreference {
    static let registryKey = "WaniKani.Account.ExtraStudy.SpellingKeys.v1"

    let defaults: UserDefaults
    let key: String
    var isCurrentAccount: @MainActor () -> Bool = { true }

    @MainActor var isEnabled: Bool {
        get { isCurrentAccount() && defaults.bool(forKey: key) }
        nonmutating set {
            guard isCurrentAccount() else { return }
            defaults.set(newValue, forKey: key)
        }
    }
}

import Foundation

/// Small account-scoped query state. It never changes an online retry/cooldown.
@MainActor
final class OfflineReferenceRecoveryStore {
    private let defaults: UserDefaults
    private let key: String
    private let registry: String
    private let priorQueryKey: String?
    private let maximumBytes = 32_768

    init(defaults: UserDefaults, key: String, registry: String, priorQueryKey: String? = nil) {
        self.defaults = defaults
        self.key = key
        self.registry = registry
        self.priorQueryKey = priorQueryKey
    }

    func load() -> OfflineReferenceBrowserRecovery? {
        guard let raw = defaults.object(forKey: key) else {
            guard let priorQueryKey, let bytes = defaults.data(forKey: priorQueryKey), bytes.count <= 65_536,
                  let prior = try? JSONDecoder().decode(SubjectSearchRecoverySnapshot.self, from: bytes),
                  prior.version == SubjectSearchRecoverySnapshot.currentVersion else { return nil }
            return OfflineReferenceBrowserRecovery(
                query: prior.query, submittedQuery: prior.submittedQuery, selectedSubjectID: nil)
        }
        guard let bytes = raw as? Data, bytes.count <= maximumBytes,
              let value = try? JSONDecoder().decode(OfflineReferenceBrowserRecovery.self, from: bytes),
              isValid(value) else { return nil }
        return value
    }

    @discardableResult
    func save(_ value: OfflineReferenceBrowserRecovery) -> Bool {
        guard isValid(value) else { return false }
        // Preserve unknown and unreadable formats, including raw non-Data values.
        if let raw = defaults.object(forKey: key) {
            guard let data = raw as? Data, data.count <= maximumBytes,
                  let stored = try? JSONDecoder().decode(OfflineReferenceBrowserRecovery.self, from: data),
                  isValid(stored) else { return false }
        }
        let registered: [String]
        if let raw = defaults.object(forKey: registry) {
            guard let keys = raw as? [String], keys.allSatisfy({ !$0.isEmpty }) else { return false }
            registered = keys
        } else { registered = [] }
        guard let bytes = try? JSONEncoder().encode(value), bytes.count <= maximumBytes else { return false }
        if !registered.contains(key) { defaults.set((registered + [key]).sorted(), forKey: registry) }
        if defaults.data(forKey: key) != bytes { defaults.set(bytes, forKey: key) }
        return defaults.data(forKey: key) == bytes
    }

    private func isValid(_ value: OfflineReferenceBrowserRecovery) -> Bool {
        value.version == 1 && value.query.utf8.count <= 8_192 && value.submittedQuery.utf8.count <= 8_192
            && (value.selectedSubjectID.map { $0 > 0 } ?? true)
    }
}

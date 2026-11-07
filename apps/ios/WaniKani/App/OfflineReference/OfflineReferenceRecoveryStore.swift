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

    private enum PriorQuery {
        case known(SubjectSearchRecoverySnapshot?)
        case unreadable
    }

    private func priorQuery() -> PriorQuery {
        guard let priorQueryKey, let raw = defaults.object(forKey: priorQueryKey) else { return .known(nil) }
        guard let bytes = raw as? Data, bytes.count <= 65_536,
            let value = try? JSONDecoder().decode(SubjectSearchRecoverySnapshot.self, from: bytes),
            value.version == SubjectSearchRecoverySnapshot.currentVersion,
            value.query.utf8.count <= 8_192, value.submittedQuery.utf8.count <= 8_192
        else { return .unreadable }
        return .known(value)
    }

    private func importedQuery(_ value: SubjectSearchRecoverySnapshot?) -> OfflineReferenceBrowserRecovery {
        OfflineReferenceBrowserRecovery(
            query: value?.query ?? "", submittedQuery: value?.submittedQuery ?? "",
            selectedSubjectID: nil,
            onlineQueryAtSave: value.map {
                OfflineReferenceQueryOwner(query: $0.query, submittedQuery: $0.submittedQuery)
            })
    }

    func load(preferredSubmittedQuery: String? = nil) -> OfflineReferenceBrowserRecovery? {
        guard let raw = defaults.object(forKey: key) else {
            guard case .known(let prior?) = priorQuery() else { return nil }
            return importedQuery(prior)
        }
        guard let bytes = raw as? Data, bytes.count <= maximumBytes,
            let value = try? JSONDecoder().decode(OfflineReferenceBrowserRecovery.self, from: bytes),
            isValid(value)
        else { return nil }
        if case .known(let prior) = priorQuery() {
            let imported = importedQuery(prior)
            let currentNavigationOwnsQuery =
                preferredSubmittedQuery != nil
                && prior?.submittedQuery == preferredSubmittedQuery && value.submittedQuery != preferredSubmittedQuery
            if imported.onlineQueryAtSave != value.onlineQueryAtSave || currentNavigationOwnsQuery { return imported }
        }
        return value
    }

    @discardableResult
    func save(_ value: OfflineReferenceBrowserRecovery) -> Bool {
        guard isValid(value) else { return false }
        // Preserve unknown and unreadable formats, including raw non-Data values.
        var previous: OfflineReferenceBrowserRecovery?
        if let raw = defaults.object(forKey: key) {
            guard let data = raw as? Data, data.count <= maximumBytes,
                let stored = try? JSONDecoder().decode(OfflineReferenceBrowserRecovery.self, from: data),
                isValid(stored)
            else { return false }
            previous = stored
        }
        let registered: [String]
        if let raw = defaults.object(forKey: registry) {
            guard let keys = raw as? [String], keys.allSatisfy({ !$0.isEmpty }) else { return false }
            registered = keys
        } else {
            registered = []
        }
        var persisted = value
        switch priorQuery() {
        case .known(let prior): persisted.onlineQueryAtSave = importedQuery(prior).onlineQueryAtSave
        case .unreadable: persisted.onlineQueryAtSave = previous?.onlineQueryAtSave
        }
        guard let bytes = try? JSONEncoder().encode(persisted), bytes.count <= maximumBytes else { return false }
        if !registered.contains(key) { defaults.set((registered + [key]).sorted(), forKey: registry) }
        if defaults.data(forKey: key) != bytes { defaults.set(bytes, forKey: key) }
        return defaults.data(forKey: key) == bytes
    }

    private func isValid(_ value: OfflineReferenceBrowserRecovery) -> Bool {
        value.version == 1 && value.query.utf8.count <= 8_192 && value.submittedQuery.utf8.count <= 8_192
            && (value.selectedSubjectID.map { $0 > 0 } ?? true)
            && (value.onlineQueryAtSave.map { $0.query.utf8.count <= 8_192 && $0.submittedQuery.utf8.count <= 8_192 }
                ?? true)
    }
}

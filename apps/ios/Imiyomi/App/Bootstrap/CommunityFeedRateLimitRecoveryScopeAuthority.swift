import Foundation

struct CommunityPaginationRecoveryScope: Codable, Hashable, Sendable {
    let account: String
    let run: String
}


/// Durable authority for one production account's cooldown generation.
///
/// Account clearing advances the generation while holding the same lock used by
/// every authorized store mutation. An old view model can therefore finish a
/// request after sign-out, but it cannot recreate cooldown bytes for its revoked
/// generation. A replacement session for the same account receives a new scope.
final class CommunityFeedRateLimitRecoveryScopeAuthority: @unchecked Sendable {
    private struct State: Codable, Equatable {
        let version: Int
        var generations: [String: UInt64]
    }

    private enum LoadedState {
        case active(State)
        case denied
    }

    private static let lock = NSLock()
    private static let currentVersion = 1

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func currentScope(account: String) -> CommunityPaginationRecoveryScope? {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        guard isValidAccount(account), case .active(let state) = load() else { return nil }
        return writableScope(account: account, generation: state.generations[account] ?? 0)
    }

    func withCurrentScope<T>(
        _ requestedScope: CommunityPaginationRecoveryScope,
        perform operation: () -> T
    ) -> T? {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        guard isValidAccount(requestedScope.account),
              case .active(let state) = load(),
              let currentScope = writableScope(
                account: requestedScope.account,
                generation: state.generations[requestedScope.account] ?? 0
              ),
              requestedScope == currentScope else { return nil }
        return operation()
    }

    /// Revokes the current generation and removes its archive atomically with
    /// respect to every store using this authority. Invalid authority data denies
    /// all store access and still permits removal of the unsafe archive.
    @discardableResult
    func revokeCurrentScope(account: String, removingArchive: () -> Void) -> Bool {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        guard isValidAccount(account), case .active(var state) = load() else {
            removingArchive()
            return false
        }
        let currentGeneration = state.generations[account] ?? 0
        guard currentGeneration < UInt64.max else {
            removingArchive()
            return true
        }
        state.generations[account] = currentGeneration + 1
        guard persist(state), loadMatches(state) else {
            removingArchive()
            return false
        }
        removingArchive()
        return true
    }

    private func load() -> LoadedState {
        guard let data = defaults.data(forKey: key) else {
            return .active(State(version: Self.currentVersion, generations: [:]))
        }
        guard let state = try? JSONDecoder().decode(State.self, from: data),
              state.version == Self.currentVersion,
              state.generations.allSatisfy({ isValidAccount($0.key) }) else {
            return .denied
        }
        return .active(state)
    }

    private func persist(_ state: State) -> Bool {
        guard let data = try? JSONEncoder().encode(state) else { return false }
        defaults.set(data, forKey: key)
        return true
    }

    private func loadMatches(_ expected: State) -> Bool {
        guard case .active(let state) = load() else { return false }
        return state == expected
    }

    private func writableScope(
        account: String,
        generation: UInt64
    ) -> CommunityPaginationRecoveryScope? {
        guard generation < UInt64.max else { return nil }
        return CommunityPaginationRecoveryScope(
            account: account,
            run: generation == 0 ? "production" : "production.\(generation)"
        )
    }

    private func isValidAccount(_ account: String) -> Bool {
        !account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

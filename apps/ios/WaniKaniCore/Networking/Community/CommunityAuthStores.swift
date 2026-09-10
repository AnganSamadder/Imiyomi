import Foundation

private func normalizedCommunityAuthToken(_ token: String) -> String {
    token.trimmingCharacters(in: .whitespacesAndNewlines)
}

public actor DefaultCommunityAuthSessionStore: CommunityAuthSessionStore {
    private let keychain: KeychainWrapper
    private let tokenKey: String

    public init(
        keychain: KeychainWrapper? = nil,
        tokenKey: String = "community_api_token"
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(
            .defaultCommunityAuthSessionStore
        )
        self.keychain = keychain ?? KeychainWrapper(
            service: "com.angansamadder.wanikani.community"
        )
        self.tokenKey = tokenKey
    }

    public func currentAuthToken() async throws -> String? {
        do {
            let token = normalizedCommunityAuthToken(
                try keychain.retrieveString(forKey: tokenKey)
            )
            return token.isEmpty ? nil : token
        } catch KeychainError.itemNotFound {
            return nil
        } catch {
            throw CommunityAuthSessionPersistenceError.loadFailed
        }
    }

    public func saveAuthToken(
        _ token: String
    ) async throws -> CommunityAuthSessionPersistenceOutcome {
        let token = normalizedCommunityAuthToken(token)
        guard !token.isEmpty else {
            throw CommunityAuthSessionPersistenceError.invalidToken
        }
        do {
            try keychain.save(token, forKey: tokenKey)
            return .saved
        } catch {
            throw CommunityAuthSessionPersistenceError.saveFailed
        }
    }

    public func deleteAuthToken() async throws -> CommunityAuthSessionPersistenceOutcome {
        try clearToken(
            cleared: .deleted,
            alreadyClear: .alreadyAbsent,
            failure: .deleteFailed
        )
    }

    public func clearAccountData() async throws -> CommunityAuthSessionPersistenceOutcome {
        try clearToken(
            cleared: .accountCleared,
            alreadyClear: .accountAlreadyClear,
            failure: .accountClearFailed
        )
    }

    private func clearToken(
        cleared: CommunityAuthSessionPersistenceOutcome,
        alreadyClear: CommunityAuthSessionPersistenceOutcome,
        failure: CommunityAuthSessionPersistenceError
    ) throws -> CommunityAuthSessionPersistenceOutcome {
        do {
            _ = try keychain.retrieveString(forKey: tokenKey)
        } catch KeychainError.itemNotFound {
            return alreadyClear
        } catch {
            throw failure
        }

        do {
            try keychain.delete(forKey: tokenKey)
            return cleared
        } catch {
            throw failure
        }
    }
}

public actor InMemoryCommunityAuthSessionStore: CommunityAuthSessionStore {
    private var token: String?

    public init(token: String? = nil) {
        self.token = token
    }

    public func currentAuthToken() async throws -> String? {
        token
            .map(normalizedCommunityAuthToken)
            .flatMap { $0.isEmpty ? nil : $0 }
    }

    public func saveAuthToken(
        _ token: String
    ) async throws -> CommunityAuthSessionPersistenceOutcome {
        let token = normalizedCommunityAuthToken(token)
        guard !token.isEmpty else {
            throw CommunityAuthSessionPersistenceError.invalidToken
        }
        self.token = token
        return .saved
    }

    public func deleteAuthToken() async throws -> CommunityAuthSessionPersistenceOutcome {
        guard token != nil else { return .alreadyAbsent }
        token = nil
        return .deleted
    }

    public func clearAccountData() async throws -> CommunityAuthSessionPersistenceOutcome {
        guard token != nil else { return .accountAlreadyClear }
        token = nil
        return .accountCleared
    }
}

/// Hermetic Community session store that records operation kinds without retaining
/// credential values and can fail each selected operation exactly once.
public actor CommunityFixtureAuthSessionRecorder: CommunityAuthSessionStore {
    private var token: String?
    private var pendingFailures: Set<CommunityAuthSessionPersistenceOperation>
    private var operations: [CommunityAuthSessionPersistenceOperation] = []

    public init(
        token: String? = nil,
        failsOnce: Set<CommunityAuthSessionPersistenceOperation> = []
    ) {
        self.token = token
        pendingFailures = failsOnce
    }

    public func currentAuthToken() async throws -> String? {
        try recordAndFailIfNeeded(.load)
        return token
            .map(normalizedCommunityAuthToken)
            .flatMap { $0.isEmpty ? nil : $0 }
    }

    public func saveAuthToken(
        _ token: String
    ) async throws -> CommunityAuthSessionPersistenceOutcome {
        let token = normalizedCommunityAuthToken(token)
        guard !token.isEmpty else {
            throw CommunityAuthSessionPersistenceError.invalidToken
        }
        try recordAndFailIfNeeded(.save)
        self.token = token
        return .saved
    }

    public func deleteAuthToken() async throws -> CommunityAuthSessionPersistenceOutcome {
        try recordAndFailIfNeeded(.delete)
        guard token != nil else { return .alreadyAbsent }
        token = nil
        return .deleted
    }

    public func clearAccountData() async throws -> CommunityAuthSessionPersistenceOutcome {
        try recordAndFailIfNeeded(.accountClear)
        guard token != nil else { return .accountAlreadyClear }
        token = nil
        return .accountCleared
    }

    /// Returns only operation kinds; credential material is never recorded.
    public func recordedOperations() -> [CommunityAuthSessionPersistenceOperation] {
        operations
    }

    private func recordAndFailIfNeeded(
        _ operation: CommunityAuthSessionPersistenceOperation
    ) throws {
        operations.append(operation)
        guard pendingFailures.remove(operation) != nil else { return }
        switch operation {
        case .load:
            throw CommunityAuthSessionPersistenceError.loadFailed
        case .save:
            throw CommunityAuthSessionPersistenceError.saveFailed
        case .delete:
            throw CommunityAuthSessionPersistenceError.deleteFailed
        case .accountClear:
            throw CommunityAuthSessionPersistenceError.accountClearFailed
        }
    }
}

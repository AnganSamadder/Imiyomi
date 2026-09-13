import Foundation
import Combine

/// A redacted local failure that prevents an authentication transaction from completing.
public enum AuthenticationTransactionFailure: Equatable, Sendable {
    case credentialRead
    case accountClear
    case credentialSave
    case credentialDelete
}

/// The committed outcome of a local authentication transaction.
public enum AuthenticationTransactionResult: Equatable, Sendable {
    case authenticated(accountChanged: Bool)
    case signedOut
    case failed(AuthenticationTransactionFailure)
}

@MainActor
public final class AuthenticationManager: ObservableObject {
    @Published public var isAuthenticated = false
    @Published public private(set) var transactionFailure: AuthenticationTransactionFailure?
    private let keychain: CredentialStoring
    private let sessionManager: SessionClearing
    private let logger = SmartLogger(subsystem: "com.angansamadder.wanikani", category: "Authentication")
    
    private static let sharedInstance: AuthenticationManager = {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.authenticationManager)
        if ProcessInfo.processInfo.arguments.contains("-UITesting") {
            return AuthenticationManager(
                keychain: ProcessLocalCredentialStore(),
                sessionManager: SessionManager.shared
            )
        }
        return AuthenticationManager(
            keychain: KeychainWrapper(),
            sessionManager: SessionManager.shared
        )
    }()

    public static var shared: AuthenticationManager {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.authenticationManager)
        return sharedInstance
    }
    
    init(keychain: CredentialStoring, sessionManager: SessionClearing) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.authenticationManager)
        self.keychain = keychain
        self.sessionManager = sessionManager
        checkLoginStatus()
    }
    
    @discardableResult
    func checkLoginStatus() -> AuthenticationTransactionResult {
        do {
            let _ = try keychain.retrieveString(forKey: "apiToken")
            isAuthenticated = true
            transactionFailure = nil
            logger.info("Login status checked: Authenticated")
            return .authenticated(accountChanged: false)
        } catch KeychainError.itemNotFound {
            isAuthenticated = false
            transactionFailure = nil
            logger.info("Login status checked: Not Authenticated")
            return .signedOut
        } catch {
            isAuthenticated = false
            transactionFailure = .credentialRead
            logger.error("Login status check failed")
            return .failed(.credentialRead)
        }
    }
    
    /// Replaces a credential only after checked cleanup of the previous account.
    /// The per-call cleanup is skipped for a failed credential read, first login,
    /// or unchanged credential. A cleanup error preserves the previous identity.
    @discardableResult
    public func login(
        apiKey: String,
        clearAccountState: @MainActor () throws -> Void = {}
    ) -> AuthenticationTransactionResult {
        let currentToken: String?
        do {
            currentToken = try keychain.retrieveString(forKey: "apiToken")
        } catch KeychainError.itemNotFound {
            currentToken = nil
        } catch {
            transactionFailure = .credentialRead
            logger.error("Login aborted because credential state could not be read")
            return .failed(.credentialRead)
        }

        if currentToken == apiKey {
            isAuthenticated = true
            transactionFailure = nil
            return .authenticated(accountChanged: false)
        }

        if currentToken != nil {
            do {
                try clearAccountState()
                try sessionManager.clearSession()
            } catch {
                transactionFailure = .accountClear
                logger.error("Login aborted because account data could not be cleared")
                return .failed(.accountClear)
            }
        }

        do {
            try keychain.save(apiKey, forKey: "apiToken")
        } catch {
            isAuthenticated = currentToken != nil
            transactionFailure = .credentialSave
            logger.error("Login aborted because the credential could not be saved")
            return .failed(.credentialSave)
        }

        isAuthenticated = true
        transactionFailure = nil
        logger.info("User logged in with API key")
        return .authenticated(accountChanged: currentToken != nil)
    }
    
    /// Runs checked account cleanup before clearing the session or credential.
    /// Cleanup must tolerate retries; its error is reported as `accountClear`.
    @discardableResult
    public func logout(
        clearAccountState: @MainActor () throws -> Void = {}
    ) -> AuthenticationTransactionResult {
        do {
            try clearAccountState()
            try sessionManager.clearSession()
        } catch {
            transactionFailure = .accountClear
            logger.error("Logout aborted because account data could not be cleared")
            return .failed(.accountClear)
        }

        do {
            try keychain.delete(forKey: "apiToken")
        } catch KeychainError.itemNotFound {
            // A missing credential is already the desired signed-out state.
        } catch {
            transactionFailure = .credentialDelete
            logger.error("Logout aborted because the credential could not be deleted")
            return .failed(.credentialDelete)
        }

        isAuthenticated = false
        transactionFailure = nil
        logger.info("User logged out")
        return .signedOut
    }
    
    public var apiToken: String? {
        try? keychain.retrieveString(forKey: "apiToken")
    }

    /// Clears the redacted presentation failure after the user dismisses or edits recovery UI.
    public func clearTransactionFailure() {
        transactionFailure = nil
    }
}

/// Volatile credential storage used only by the UI-test application process.
private final class ProcessLocalCredentialStore: CredentialStoring {
    private var values: [String: String] = [:]

    func save(_ string: String, forKey key: String) throws {
        values[key] = string
    }

    func retrieveString(forKey key: String) throws -> String {
        guard let value = values[key] else {
            throw KeychainError.itemNotFound
        }
        return value
    }

    func delete(forKey key: String) throws {
        values.removeValue(forKey: key)
    }
}

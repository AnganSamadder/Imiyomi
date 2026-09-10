import Foundation


@MainActor
public final class SessionManager: SessionClearing {
    private static let sharedInstance: SessionManager = {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.sessionManager)
        return SessionManager()
    }()

    public static var shared: SessionManager {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.sessionManager)
        return sharedInstance
    }

    private let persistenceManager: PersistenceManager
    private let preferencesManager: PreferencesManager

    init(
        persistenceManager: PersistenceManager? = nil,
        preferencesManager: PreferencesManager? = nil
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.sessionManager)
        self.persistenceManager = persistenceManager ?? .shared
        self.preferencesManager = preferencesManager ?? PreferencesManager()
    }

    /// Binds cleanup to the same explicit store and preferences owned by the account.
    /// The delegated initializer retains the production construction audit.
    public convenience init(
        persistenceManager: PersistenceManager,
        preferencesManager: PreferencesManager
    ) {
        self.init(
            persistenceManager: Optional(persistenceManager),
            preferencesManager: Optional(preferencesManager)
        )
    }

    public func clearSession() throws {
        // Revoke cached-mode eligibility before account clearing begins. If persistence
        // clearing fails partway through, the remaining local data cannot be reopened.
        preferencesManager.cachedAccountManifestData = nil
        try persistenceManager.clearAccountData()
        try preferencesManager.clearLessonSessionAccountData()
        preferencesManager.lastSyncDate = nil
        NotificationCenter.default.post(name: .logoutRequest, object: nil)
    }
}

public extension Notification.Name {
    static let logoutRequest = Notification.Name("LogoutRequest")
}

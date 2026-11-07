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
    private let offlineReferenceAuthority: OfflineReferenceAuthority?

    init(
        persistenceManager: PersistenceManager? = nil,
        preferencesManager: PreferencesManager? = nil,
        offlineReferenceAuthority: OfflineReferenceAuthority? = nil
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.sessionManager)
        self.persistenceManager = persistenceManager ?? .shared
        self.preferencesManager = preferencesManager ?? PreferencesManager()
        self.offlineReferenceAuthority = offlineReferenceAuthority
            ?? (persistenceManager == nil ? (try? OfflineReferenceStore.production())?.authority : nil)
    }

    /// Binds cleanup to the same explicit store and preferences owned by the account.
    /// The delegated initializer retains the production construction audit.
    public convenience init(
        persistenceManager: PersistenceManager,
        preferencesManager: PreferencesManager,
        offlineReferenceAuthority: OfflineReferenceAuthority? = nil
    ) {
        self.init(
            persistenceManager: Optional(persistenceManager),
            preferencesManager: Optional(preferencesManager),
            offlineReferenceAuthority: offlineReferenceAuthority
        )
    }

    public func clearSession() throws {
        // Revoke cached-mode eligibility before account clearing begins. If persistence
        // clearing fails partway through, the remaining local data cannot be reopened.
        try offlineReferenceAuthority?.revoke()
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

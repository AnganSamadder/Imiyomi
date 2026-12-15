import Foundation

public struct OfflineReferenceSyncContext: Sendable {
    public let store: OfflineReferenceStore
    public let credentialScope: String
    let now: @Sendable () -> Date

    public init(
        store: OfflineReferenceStore, credentialScope: String, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.credentialScope = credentialScope
        self.now = now
    }
}

public enum OfflineReferenceFailurePolicy {
    public static func isOrdinaryNetworkFailure(_ error: Error) -> Bool {
        switch error {
        case NetworkError.noConnection, NetworkError.rateLimited: return true
        case NetworkError.serverError(let code): return (500...599).contains(code)
        default: return false
        }
    }

    public static func deniesPrevious(_ error: Error) -> Bool {
        if case NetworkError.unauthorized = error { return true }
        if case NetworkError.unknown(let underlying) = error {
            let value = underlying as NSError
            return value.domain == "NetworkClient" && [401, 403].contains(value.code)
        }
        return false
    }
}

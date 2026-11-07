import Foundation

public struct OfflineReferenceSyncContext: Sendable {
    public let store: OfflineReferenceStore
    public let credentialScope: String
    let now: @Sendable () -> Date

    public init(store: OfflineReferenceStore, credentialScope: String, now: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store
        self.credentialScope = credentialScope
        self.now = now
    }
}

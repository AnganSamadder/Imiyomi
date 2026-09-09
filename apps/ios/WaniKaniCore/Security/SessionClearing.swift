/// Clears the account state owned by the caller before credential replacement or sign-out.
/// Implementations must support retries and invalidate any account work made stale by clearing.
/// Clearing may have changed account data even when this method or a later credential write fails.
@MainActor
public protocol SessionClearing: AnyObject {
    func clearSession() throws
}

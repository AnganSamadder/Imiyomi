/// Coalesces foreground events until the visible screen has no request owner.
struct AppForegroundRefreshIntent {
    private(set) var isPending = false

    mutating func didEnterBackground() {
        isPending = true
    }

    mutating func consumeIfReady(isActive: Bool, isVisible: Bool, isFetching: Bool) -> Bool {
        guard isPending, isActive, isVisible, !isFetching else { return false }
        isPending = false
        return true
    }
}

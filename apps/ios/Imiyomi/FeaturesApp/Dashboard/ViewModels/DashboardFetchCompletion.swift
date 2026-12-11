import Foundation

/// Coordinates route entrants without retaining a ViewModel in cancellation cleanup.
actor DashboardFetchCompletion {
    private var wasCancelled: Bool?
    private var waiters: [UUID: CheckedContinuation<Bool?, Never>] = [:]

    var waiterCount: Int { waiters.count }

    func wait() async -> Bool? {
        let id = UUID()
        return await withTaskCancellationHandler {
            guard !Task.isCancelled else { return nil }
            if let wasCancelled { return wasCancelled }
            return await withCheckedContinuation { waiters[id] = $0 }
        } onCancel: {
            // The synchronous cancellation callback can only enqueue actor cleanup.
            // This task owns no repository or ViewModel and resumes just this waiter.
            Task { await self.cancelWaiter(id) }
        }
    }

    func finish(wasCancelled: Bool) {
        guard self.wasCancelled == nil else { return }
        self.wasCancelled = wasCancelled
        let pending = Array(waiters.values)
        waiters.removeAll()
        pending.forEach { $0.resume(returning: wasCancelled) }
    }

    private func cancelWaiter(_ id: UUID) {
        waiters.removeValue(forKey: id)?.resume(returning: nil)
    }
}

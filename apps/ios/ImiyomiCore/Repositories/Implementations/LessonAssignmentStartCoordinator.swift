import Foundation

/// Shares Assignment Start requests across every Lesson repository created for one account session.
@MainActor
public final class LessonAssignmentStartCoordinator {
    private struct Key: Hashable {
        let accountScope: String
        let generation: UInt64
        let assignmentID: Int
    }

    private var tasksByKey: [Key: Task<Assignment, Error>] = [:]
    private var generation: UInt64 = 0

    public nonisolated init() {}

    func startTask(
        accountScope: String,
        generation: UInt64,
        assignmentID: Int,
        operation: @escaping @MainActor () async throws -> Assignment
    ) -> Task<Assignment, Error> {
        guard generation == self.generation else {
            return Task { throw LessonCompletionReconciliationError.accountChanged }
        }
        let key = Key(
            accountScope: accountScope,
            generation: generation,
            assignmentID: assignmentID
        )
        if let existingTask = tasksByKey[key] {
            return existingTask
        }
        let task = Task { try await operation() }
        tasksByKey[key] = task
        return task
    }

    func existingTask(
        accountScope: String,
        generation: UInt64,
        assignmentID: Int
    ) -> Task<Assignment, Error>? {
        tasksByKey[
            Key(
                accountScope: accountScope,
                generation: generation,
                assignmentID: assignmentID
            )
        ]
    }

    func clearTask(accountScope: String, generation: UInt64, assignmentID: Int) {
        tasksByKey[
            Key(
                accountScope: accountScope,
                generation: generation,
                assignmentID: assignmentID
            )
        ] = nil
    }

    func currentGeneration() -> UInt64 {
        generation
    }

    func isCurrent(generation: UInt64) -> Bool {
        generation == self.generation
    }

    public func invalidateAllAccountScopes() {
        generation &+= 1
        tasksByKey.values.forEach { $0.cancel() }
        tasksByKey.removeAll()
    }
}

import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct RootSyncStatusTests {
    @Test
    func progressUsesOnlyObservedCountsAndKeepsFinishingDistinctFromSuccess() async throws {
        let events: [SyncProgress] = [
            .starting, .syncingUser,
            .syncingSubjects(0), .syncingSubjects(0), .syncingSubjects(1), .syncingSubjects(2_731),
            .syncingAssignments(0), .syncingAssignments(0), .syncingAssignments(42), .completed
        ]
        var messages: [String] = []
        await RootSyncStatus.display(AsyncStream { continuation in
            for event in events { continuation.yield(event) }
            continuation.finish()
        }) { messages.append($0) }

        try #require(messages.count == 8)
        #expect(messages[1].contains("profile"))
        #expect(messages[2].contains("subjects"))
        #expect(messages[2].contains(where: \.isNumber) == false)
        #expect(messages[3].contains(1.formatted()))
        #expect(messages[4].contains(2731.formatted()))
        #expect(messages[5].contains("assignments"))
        #expect(messages[5].contains(where: \.isNumber) == false)
        #expect(messages[6].contains(42.formatted()))
        #expect(messages[7].contains("Finishing"))
        #expect(messages.allSatisfy { !$0.contains("%") })
    }

    @Test
    func cancellationDropsBufferedUpdates() async {
        let (events, reporter) = AsyncStream<SyncProgress>.makeStream()
        reporter.yield(.syncingSubjects(25))
        reporter.finish()
        let delivery = Task { @MainActor in
            var messages: [String] = []
            await RootSyncStatus.display(events) { messages.append($0) }
            return messages
        }
        delivery.cancel()
        let delivered = await delivery.value
        #expect(delivered.isEmpty)
    }

    @Test
    func failedProgressNeverDisplaysTransportDetailsOrAnEmptyQueue() async {
        let events: AsyncStream<SyncProgress> = AsyncStream { continuation in
            continuation.yield(.syncingAssignments(0))
            continuation.yield(.failed("private diagnostic"))
            continuation.finish()
        }
        var messages: [String] = []
        await RootSyncStatus.display(events) { messages.append($0) }
        #expect(messages.count == 1)
        #expect(messages.first?.contains("assignments") == true)
        #expect(messages.first?.contains("private") == false)
    }

    @Test
    func failureKeepsTheRetryDelayAndDistinguishesAccessFromConnectionLoss() {
        let limited = RootSyncStatus.failure(for: NetworkError.rateLimited(retryAfter: 37))
        #expect(limited.kind == .rateLimited(retryAfter: 37))
        #expect(limited.message.contains(37.formatted()))
        let offline = RootSyncStatus.failure(for: NetworkError.noConnection)
        #expect(offline.kind == .offline)
        #expect(!offline.offersTokenEntry)
        let rejected = RootSyncStatus.failure(for: NetworkError.unauthorized)
        #expect(rejected.offersTokenEntry)
        #expect(rejected.message.contains("token"))
        #expect(rejected.message != offline.message)
        let privateError = NSError(domain: "fixture", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "private diagnostic"
        ])
        #expect(RootSyncStatus.failure(for: privateError).message.contains("private") == false)
    }
}

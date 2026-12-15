import Foundation
import Testing
@testable import WaniKaniCore

@MainActor
struct StudyMaterialPreflightAccountTests {
    @Test(arguments: [false, true])
    func accountRevocationOrCancellationDuringLookupPreventsMutation(cancel: Bool) async throws {
        let owner = PreflightAccountOwner()
        let client = HeldStudyMaterialPreflightClient()
        let persistence = PersistenceManager(inMemory: true)
        let repository = StudyMaterialRepository(
            api: WaniKaniAPI(networkClient: client, apiToken: "fixture-token"),
            persistenceManager: persistence,
            shouldPersistMutationResult: { owner.isCurrent }
        )
        let task = Task {
            try await repository.upsertStudyMaterial(
                subjectID: 42, meaningNote: "Draft", readingNote: nil, meaningSynonyms: ["Alias"]
            )
        }
        await client.waitForRead()
        if cancel { task.cancel() } else { owner.isCurrent = false }
        await client.releaseRead()
        do {
            _ = try await task.value
            Issue.record("Revoked or cancelled operation unexpectedly succeeded")
        } catch is CancellationError {
            #expect(cancel)
        } catch StudyMaterialRepository.MutationPersistenceError.invalidatedAccountGeneration {
            #expect(cancel == false)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(await client.writeCount == 0)
        #expect(persistence.fetchStudyMaterial(subjectID: 42) == nil)
    }
}

@MainActor
private final class PreflightAccountOwner {
    var isCurrent = true
}

private actor HeldStudyMaterialPreflightClient: NetworkClient {
    private var readStarted = false
    private var observer: CheckedContinuation<Void, Never>?
    private var gate: CheckedContinuation<Void, Never>?
    private(set) var writeCount = 0

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        guard endpoint.method == .get else {
            writeCount += 1
            throw Failure.unexpectedWrite
        }
        guard endpoint.path == "/study_materials",
              endpoint.queryParameters == ["subject_ids": "42"] else {
            throw Failure.unexpectedRead
        }
        readStarted = true
        observer?.resume()
        observer = nil
        // Deliberately return even after cancellation to exercise the write boundary.
        await withCheckedContinuation { gate = $0 }
        let response = CollectionEnvelope<StudyMaterial>(
            object: "collection", url: "https://api.wanikani.com/v2/study_materials",
            pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil),
            totalCount: 0, dataUpdatedAt: nil, data: []
        )
        guard let typed = response as? T else { throw Failure.unexpectedRead }
        return typed
    }

    func waitForRead() async {
        if readStarted { return }
        await withCheckedContinuation { observer = $0 }
    }

    func releaseRead() {
        gate?.resume()
        gate = nil
    }

    private enum Failure: Error { case unexpectedRead, unexpectedWrite }
}

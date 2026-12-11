import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct SubjectAdjacentLoadingTests {
    @Test
    func test_adjacentLoading_heldFailureAndRetry_preservesPrimaryAndIndependentContent() async throws {
        let catalog = HeldAdjacentCatalog()
        let model = makeModel(catalog: catalog)

        try await withOperation(catalog: catalog, { await model.load() }) { operation in
            try await waitUntil { await catalog.requestCount == 1 && model.studyMaterial != nil }
            #expect(model.state == .loaded)
            #expect(model.subject == room)
            #expect(model.isAdjacentContentLoading)
            #expect(model.previousSubject == nil)
            #expect(model.nextSubject == nil)
            #expect(model.adjacentContentError == nil)
            await catalog.finish(1, result: .failure(NetworkError.serverError(statusCode: 503)))
            try await waitUntil { operation.finished }
        }
        #expect(model.isAdjacentContentLoading == false)
        #expect(model.adjacentContentError == NetworkError.serverError(statusCode: 503).localizedDescription)
        let material = model.studyMaterial
        let freshness = model.lastSyncDate

        try await withOperation(catalog: catalog, { await model.retryAdjacentContent() }) { operation in
            try await waitUntil { await catalog.requestCount == 2 }
            #expect(model.isAdjacentContentLoading)
            #expect(model.adjacentContentError == nil)
            #expect(model.subject == room)
            #expect(model.studyMaterial == material)

            // A second tap while the read is outstanding must return without creating a third read.
            try await withOperation(catalog: catalog, { await model.retryAdjacentContent() }) { duplicate in
                try await waitUntil { duplicate.finished }
                #expect(await catalog.requestCount == 2)
                #expect(model.isAdjacentContentLoading)
            }
            await catalog.finish(2, result: .success([kitchen, room]))
            try await waitUntil { operation.finished }
        }
        #expect(model.isAdjacentContentLoading == false)
        #expect(model.adjacentContentError == nil)
        #expect(model.previousSubject == nil)
        #expect(model.nextSubject == kitchen)
        #expect(model.subject == room)
        #expect(model.studyMaterial == material)
        #expect(model.lastSyncDate == freshness)
        #expect(model.relatedContentError == nil)
        #expect(model.studyMaterialError == nil)
        #expect(model.usagePatternsError == nil)
        #expect(model.progressError == nil)
        #expect(model.statisticsError == nil)
    }

    @Test
    func test_adjacentLoading_cancelledRead_exposesInterruptedRecoveryAfterReappearance() async throws {
        let catalog = HeldAdjacentCatalog()
        let model = makeModel(catalog: catalog)
        try await withOperation(catalog: catalog, { await model.load() }) { operation in
            try await waitUntil { await catalog.requestCount == 1 }
            #expect(model.isAdjacentContentLoading)
            operation.cancel()
            // Model must also reject a repository that returns success after cancellation.
            await catalog.finish(1, result: .success([room, kitchen]))
            try await waitUntil { operation.finished }
        }
        #expect(model.isAdjacentContentLoading == false)
        #expect(model.isAdjacentContentInterrupted)
        #expect(model.adjacentContentError == nil)
        #expect(model.nextSubject == nil)
        #expect(model.subject == room)

        // This is the view's reappearance entry point; recovery must remain visible without an implicit read.
        await model.load()
        #expect(await catalog.requestCount == 1)
        #expect(model.isAdjacentContentInterrupted)

        try await withOperation(catalog: catalog, { await model.retryAdjacentContent() }) { operation in
            try await waitUntil { await catalog.requestCount == 2 }
            #expect(model.isAdjacentContentLoading)
            #expect(model.isAdjacentContentInterrupted == false)
            #expect(model.adjacentContentError == nil)
            await catalog.finish(2, result: .success([room, kitchen]))
            try await waitUntil { operation.finished }
        }
        #expect(model.isAdjacentContentLoading == false)
        #expect(model.isAdjacentContentInterrupted == false)
        #expect(model.nextSubject == kitchen)
    }

    @Test
    func test_adjacentLoading_fullRetry_ignoresOlderCompletionWhileNewReadIsHeld() async throws {
        let catalog = HeldAdjacentCatalog()
        let model = makeModel(catalog: catalog)
        try await withOperation(catalog: catalog, { await model.load() }) { original in
            try await waitUntil { await catalog.requestCount == 1 }
            try await withOperation(catalog: catalog, { await model.retry() }) { replacement in
                try await waitUntil { await catalog.requestCount == 2 }
                await catalog.finish(1, result: .success([room, kitchen]))
                try await waitUntil { original.finished }
                #expect(model.state == .loaded)
                #expect(model.subject == room)
                #expect(model.isAdjacentContentLoading)
                #expect(model.isAdjacentContentInterrupted == false)
                #expect(model.nextSubject == nil)
                #expect(model.adjacentContentError == nil)
                #expect(replacement.finished == false)

                await catalog.finish(2, result: .failure(NetworkError.serverError(statusCode: 503)))
                try await waitUntil { replacement.finished }
            }
        }
        #expect(model.isAdjacentContentLoading == false)
        #expect(model.nextSubject == nil)
        #expect(model.adjacentContentError == NetworkError.serverError(statusCode: 503).localizedDescription)
    }

    private var room: SubjectSnapshot { subject(id: 301, name: "Room", position: 1) }
    private var kitchen: SubjectSnapshot { subject(id: 307, name: "Kitchen", position: 2) }

    private func subject(id: Int, name: String, position: Int) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: "vocabulary", characters: name, slug: name, level: 1,
            lessonPosition: position,
            meanings: [MeaningSnapshot(meaning: name, primary: true, acceptedAnswer: true)],
            readings: []
        )
    }

    private func makeModel(catalog: HeldAdjacentCatalog) -> SubjectDetailViewModel {
        let detail = AdjacentPrimaryRepository(subject: room)
        return SubjectDetailViewModel(
            subjectID: room.id, repository: detail, catalogRepository: catalog,
            relationsRepository: detail, studyMaterialRepository: detail,
            usagePatternRepository: detail, progressRepository: detail
        )
    }

    private func waitUntil(
        sourceLocation: SourceLocation = #_sourceLocation,
        _ condition: @MainActor () async -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while clock.now < deadline {
            if await condition() { return }
            try Task.checkCancellation()
            await Task.yield()
        }
        let satisfied = await condition()
        try #require(satisfied, "Timed out waiting for adjacent loading boundary.", sourceLocation: sourceLocation)
    }

    private func withOperation(
        catalog: HeldAdjacentCatalog,
        _ action: @escaping @MainActor () async -> Void,
        body: (Operation) async throws -> Void
    ) async throws {
        let operation = Operation()
        let task = Task { @MainActor in
            defer { operation.finished = true }
            await action()
        }
        operation.cancel = { task.cancel() }
        do {
            try await body(operation)
            try await waitUntil { operation.finished }
        } catch {
            task.cancel()
            await catalog.cancelAll()
            await task.value
            throw error
        }
        await task.value
    }

    private final class Operation {
        var finished = false
        var cancel: () -> Void = {}
    }
}

private struct AdjacentPrimaryRepository: SubjectDetailRepositoryProtocol,
    SubjectRelationsRepositoryProtocol, SubjectProgressRepositoryProtocol,
    StudyMaterialRepositoryProtocol, UsagePatternRepositoryProtocol {
    let subject: SubjectSnapshot
    func fetchSubjectDetail(id: Int) async throws -> SubjectSnapshot? { subject }
    func fetchSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] { [] }
    func fetchCachedSubjectDetails(ids: [Int]) async throws -> [SubjectSnapshot] { [] }
    func fetchAssignment(subjectID: Int) async throws -> AssignmentSnapshot? { nil }
    func fetchUsagePatterns(for subject: SubjectSnapshot) async throws -> [UsagePattern] { [] }
    func syncStudyMaterials(subjectIDs: [Int]?) async throws {}
    func fetchStudyMaterial(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        StudyMaterialSnapshot(
            subjectID: subjectID, meaningNote: "Local fixture note", readingNote: nil,
            meaningSynonyms: [], updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
    }
    func upsertStudyMaterial(
        subjectID: Int, meaningNote: String?, readingNote: String?, meaningSynonyms: [String]
    ) async throws -> StudyMaterialSnapshot {
        throw UnexpectedMutation.notSupported
    }

    private enum UnexpectedMutation: Error { case notSupported }
}

/// Deliberately permits a late response after cancellation to exercise the model's ownership checks.
private actor HeldAdjacentCatalog: SubjectCatalogRepositoryProtocol {
    private(set) var requestCount = 0
    private var pending: [Int: CheckedContinuation<[SubjectSnapshot], Error>] = [:]

    func fetchSubjects(level: Int?) async throws -> [SubjectSnapshot] {
        try Task.checkCancellation()
        requestCount += 1
        let request = requestCount
        return try await withCheckedThrowingContinuation { pending[request] = $0 }
    }

    func fetchLastSuccessfulSyncDate() async -> Date? {
        Date(timeIntervalSince1970: 1_700_000_000)
    }

    func finish(_ request: Int, result: Result<[SubjectSnapshot], Error>) {
        pending.removeValue(forKey: request)?.resume(with: result)
    }

    func cancelAll() {
        let continuations = Array(pending.values)
        pending.removeAll()
        for continuation in continuations { continuation.resume(throwing: CancellationError()) }
    }
}

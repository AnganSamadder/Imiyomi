import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct CommunityEditingReadbackRefreshTests {
    @Test("A late pre-acceptance read cannot replace the accepted refresh", .timeLimit(.minutes(1)))
    func test_refreshAcceptedEditingReadback_whenOldReadFinishesLate_preservesAcceptedBody() async throws {
        try await withFixture(heldReads: [2, 3]) { fixture in
            let oldRead = fixture.start { await fixture.model.loadNavigationDestination(fixture.destination) }
            try await fixture.repository.waitUntilCaptured(2)
            let captured = await fixture.repository.capturedDetail(2)
            try #require(captured?.posts.first?.rawBody == ReadbackRefreshData.originalBody)

            let receipt = try await fixture.acceptEditAndDismiss()
            let refresh = fixture.start {
                await fixture.model.refreshAcceptedEditingReadback(presentationPath: fixture.path)
            }
            try await fixture.repository.waitUntilCaptured(3)
            let acceptedRead = await fixture.repository.capturedDetail(3)
            try #require(acceptedRead?.posts.first?.rawBody == ReadbackRefreshData.editedBody)
            await fixture.repository.release(3)
            await refresh.value
            #expect(fixture.model.topicDetail?.posts.first?.rawBody == ReadbackRefreshData.editedBody)

            // The transport ignores cancellation until release, so this is a real late value.
            await fixture.repository.release(2)
            await oldRead.value
            let detail = try #require(fixture.model.topicDetail)
            #expect(detail.posts.first?.rawBody == ReadbackRefreshData.editedBody)
            #expect(detail.posts.first?.cookedHTML == "<p>Readback verified.</p>")
            #expect(detail.posts.dropFirst() == ReadbackRefreshData.detail().posts.dropFirst())
            #expect(detail.topic == ReadbackRefreshData.detail().topic)
            #expect(detail.orderedPostIDs == ReadbackRefreshData.detail().orderedPostIDs)
            #expect(fixture.model.editing.state == receipt)
            #expect(await fixture.repository.requestedTopicIDs() == [1003, 1003, 1003])
            #expect(await fixture.recorder.editingRequestCount() == 1)
        }
    }

    @Test("A leaf change rejects the accepted reload's late topic response", .timeLimit(.minutes(1)))
    func test_refreshAcceptedEditingReadback_whenNavigationLeafChanges_rejectsLateResponse() async throws {
        try await withFixture(heldReads: [2]) { fixture in
            let receipt = try await fixture.acceptEditAndDismiss()
            let refresh = fixture.start {
                await fixture.model.refreshAcceptedEditingReadback(presentationPath: fixture.path)
            }
            try await fixture.repository.waitUntilCaptured(2)
            let acceptedRead = await fixture.repository.capturedDetail(2)
            try #require(acceptedRead?.posts.first?.rawBody == ReadbackRefreshData.editedBody)

            let other = CommunityTopicNavigationDestination(topic: ReadbackRefreshData.detail(topicID: 1004).topic)
            fixture.model.navigationPath = [.topic(other)]
            await fixture.model.loadNavigationDestination(other)
            try #require(fixture.model.topicDetail?.topic.id == 1004)
            let visibleLeaf = fixture.model.topicDetail

            await fixture.repository.release(2)
            await refresh.value
            #expect(fixture.model.navigationPath == [.topic(other)])
            #expect(fixture.model.topicDetail == visibleLeaf)
            #expect(fixture.model.topicDetail?.posts.first?.rawBody == ReadbackRefreshData.originalBody)
            #expect(fixture.model.editing.state == receipt)
            #expect(await fixture.repository.requestedTopicIDs() == [1003, 1003, 1004])
            #expect(await fixture.recorder.editingRequestCount() == 1)
        }
    }

    @Test("Read transport failure preserves the accepted receipt without redispatch", .timeLimit(.minutes(1)))
    func test_refreshAcceptedEditingReadback_whenReadTransportFails_preservesReceiptWithoutRedispatch() async throws {
        try await withFixture(failingReads: [2]) { fixture in
            let receipt = try await fixture.acceptEditAndDismiss()
            let recordsBefore = try await fixture.recorder.acceptedEditingSnapshot()
            try #require(recordsBefore.count == 1)

            await fixture.model.refreshAcceptedEditingReadback(presentationPath: fixture.path)

            #expect(fixture.model.topicDetailState == .offline)
            #expect(fixture.model.topicDetail == nil, "A failed read must not be labeled accepted readback.")
            #expect(fixture.model.editing.state == receipt)
            #expect(fixture.model.editing.isPresented == false)
            #expect(try await fixture.recorder.acceptedEditingSnapshot() == recordsBefore)
            #expect(await fixture.recorder.editingRequestCount() == 1)
            #expect(await fixture.repository.requestedTopicIDs() == [1003, 1003])
        }
    }

    private func withFixture(
        heldReads: Set<Int> = [],
        failingReads: Set<Int> = [],
        operation: @MainActor (ReadbackRefreshFixture) async throws -> Void
    ) async throws {
        let fixture = try ReadbackRefreshFixture(heldReads: heldReads, failingReads: failingReads)
        do {
            await fixture.model.loadNavigationDestination(fixture.destination)
            try #require(fixture.model.topicDetail == ReadbackRefreshData.detail())
            try await operation(fixture)
            #expect(await fixture.repository.feedRequestCount() == 0)
        } catch {
            await fixture.finish()
            throw error
        }
        await fixture.finish()
    }
}

@MainActor
private final class ReadbackRefreshFixture {
    let recorder: CommunityFixtureEditingRecorder
    let repository: ReadbackRefreshRepository
    let model: CommunityHubViewModel
    let destination = CommunityTopicNavigationDestination(topic: ReadbackRefreshData.detail().topic)
    var path: [CommunityNavigationDestination] { [.topic(destination)] }
    private var tasks: [Task<Void, Never>] = []

    init(heldReads: Set<Int>, failingReads: Set<Int>) throws {
        let recorder = CommunityFixtureEditingRecorder()
        let repository = ReadbackRefreshRepository(
            recorder: recorder, heldReads: heldReads, failingReads: failingReads
        )
        let resolvedAdmission = try CommunityEditingReadbackAdmission.resolve(
            arguments: ["-FixtureAccount", "-FixtureAccountScenario", "communityLoaded",
                        CommunityEditingReadbackAdmission.argument],
            scenarioRawValue: "communityLoaded"
        )
        let admission = try #require(resolvedAdmission)
        self.recorder = recorder
        self.repository = repository
        model = CommunityHubViewModel(
            repository: repository,
            loadsNativePreview: true,
            editingAccess: .fixture(recorder),
            editingDraftStore: InMemoryCommunityEditingDraftStore(),
            editingTransactionStore: InMemoryCommunityEditingTransactionStore(),
            editingMutationIDProvider: { "accepted-readback-refresh" },
            editingReadbackAdmission: admission
        )
        model.navigationPath = [.topic(destination)]
    }

    func start(_ operation: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let task = Task { await operation() }
        tasks.append(task)
        return task
    }

    func acceptEditAndDismiss() async throws -> CommunityEditingViewModel.State {
        let post = try #require(model.topicDetail?.posts.first { $0.id == 1 })
        try #require(model.postEditingCapability(for: post) == .available)
        await model.presentPostEditor(for: post)
        try #require(model.editing.isPresented)
        model.editing.updatePostBody(ReadbackRefreshData.editedBody)
        await model.editing.submit()
        let receipt = model.editing.state
        guard case .succeeded(let attempt, let result) = receipt else {
            Issue.record("Expected real local edit acceptance before reader refresh.")
            throw ReadbackRefreshSetupError.editNotAccepted
        }
        try #require(attempt.target == .post(id: 1))
        try #require(result.target == attempt.target)
        try #require(result.edited == .postBody(raw: ReadbackRefreshData.editedBody))
        let accepted = try await recorder.acceptedEditingSnapshot()
        try #require(accepted.count == 1)
        try #require(accepted.first?.attempt == attempt)
        try #require(accepted.first?.acceptedResult == result)
        await model.editing.dismiss()
        try #require(model.editing.isPresented == false)
        return receipt
    }

    func finish() async {
        // Release even on setup/require failure or test-limit cancellation; join all callers.
        await repository.close()
        for task in tasks {
            task.cancel()
            await task.value
        }
    }
}

private enum ReadbackRefreshSetupError: Error { case editNotAccepted }

private enum ReadbackRefreshData {
    static let originalBody = "Deterministic fixture post."
    static let editedBody = "Readback verified."

    static func detail(topicID: Int = 1003) -> CommunityTopicDetail {
        CommunityTopicDetail(
            topic: CommunityTopic(id: topicID, title: "Synthetic readback topic", postsCount: 2),
            posts: [
                CommunityPost(
                    id: 1, cookedHTML: "<p>Deterministic fixture post.</p>", rawBody: originalBody,
                    authorUsername: "synthetic", postNumber: 1, likeCount: 2, canEdit: true
                ),
                CommunityPost(
                    id: 2, cookedHTML: "<p>Neighbor</p>", rawBody: "Neighbor",
                    authorUsername: "synthetic", postNumber: 2, canEdit: true
                )
            ],
            canReply: true, canEditMetadata: true
        )
    }
}

/// Only read transport/order is controlled. Edit acceptance and projection are real.
private actor ReadbackRefreshRepository: CommunityRepositoryProtocol {
    private let readback: CommunityEditingFixtureReadback
    private let heldReads: Set<Int>
    private let failingReads: Set<Int>
    private var topicIDs: [Int] = []
    private var feedReads = 0
    private var captures: [Int: CommunityTopicDetail] = [:]
    private var held: [Int: CheckedContinuation<Void, Never>] = [:]
    private var observers: [Int: [UUID: CheckedContinuation<Void, Error>]] = [:]
    private var closed = false

    init(recorder: CommunityFixtureEditingRecorder, heldReads: Set<Int>, failingReads: Set<Int>) {
        readback = CommunityEditingFixtureReadback(
            topicID: 1003, postID: 1, originalBody: ReadbackRefreshData.originalBody, recorder: recorder
        )
        self.heldReads = heldReads
        self.failingReads = failingReads
    }

    func fetchCategories() async throws -> [CommunityCategory] { [] }
    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        feedReads += 1
        return [ReadbackRefreshData.detail().topic]
    }
    func searchTopics(query: String) async throws -> [CommunityTopic] {
        throw DiscourseError.invalidResponse
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        guard !closed, id == 1003 || id == 1004 else { throw DiscourseError.invalidResponse }
        topicIDs.append(id)
        let request = topicIDs.count
        // Snapshot before the hold: later recorder acceptance cannot rewrite this old value.
        let projected = try await readback.applying(to: ReadbackRefreshData.detail(topicID: id))
        guard !closed else { throw CancellationError() }
        captures[request] = projected
        let waiting = observers.removeValue(forKey: request) ?? [:]
        for continuation in waiting.values { continuation.resume() }
        if heldReads.contains(request) {
            await withCheckedContinuation { held[request] = $0 }
        }
        guard !closed else { throw CancellationError() }
        if failingReads.contains(request) { throw DiscourseError.transport }
        return projected
    }

    func capturedDetail(_ request: Int) -> CommunityTopicDetail? { captures[request] }
    func requestedTopicIDs() -> [Int] { topicIDs }
    func feedRequestCount() -> Int { feedReads }

    func waitUntilCaptured(_ request: Int) async throws {
        let observerID = UUID()
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            if captures[request] != nil { return }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if closed || Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    observers[request, default: [:]][observerID] = continuation
                }
            }
        } onCancel: {
            Task { await self.cancelObserver(observerID, request: request) }
        }
    }

    private func cancelObserver(_ id: UUID, request: Int) {
        observers[request]?.removeValue(forKey: id)?.resume(throwing: CancellationError())
    }

    func release(_ request: Int) { held.removeValue(forKey: request)?.resume() }

    func close() {
        closed = true
        let pendingReads = held
        held.removeAll()
        for continuation in pendingReads.values { continuation.resume() }
        let pendingObservers = observers
        observers.removeAll()
        for group in pendingObservers.values {
            for continuation in group.values { continuation.resume(throwing: CancellationError()) }
        }
    }
}

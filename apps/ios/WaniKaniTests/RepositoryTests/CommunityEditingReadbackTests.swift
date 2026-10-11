import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

struct CommunityEditingReadbackTests {
    @Test("An accepted fixture edit changes reader content and the next edit original")
    func acceptedPostChangesReaderAndOriginal() async throws {
        let recorder = CommunityFixtureEditingRecorder()
        let projection = projection(recorder)
        let seed = detail()
        let initial = try await projection.applying(to: seed)
        #expect(initial.posts[0].rawBody == "Deterministic fixture post.")
        _ = try await recorder.edit(attempt())
        let accepted = try await projection.applying(to: seed)
        #expect(accepted.posts[0].rawBody == "Readback verified.")
        #expect(accepted.posts[0].cookedHTML == "<p>Readback verified.</p>")
        #expect(accepted.posts[0].likeCount == seed.posts[0].likeCount)
        #expect(accepted.posts[1] == seed.posts[1])
        #expect(accepted.topic == seed.topic)
        #expect(accepted.orderedPostIDs == seed.orderedPostIDs)
        #expect(await recorder.editingRequestCount() == 1)
    }

    @Test("Unaccepted ambiguity keeps original content until exact-identity retry accepts")
    func ambiguousUnacceptedThenRetry() async throws {
        let recorder = CommunityFixtureEditingRecorder(scriptedOutcomes: [.failed(.responseLost)])
        let projection = projection(recorder)
        let change = attempt()
        await #expect(throws: DiscourseError.responseLost) { try await recorder.edit(change) }
        #expect(try await projection.applying(to: detail()) == detail())
        #expect(try await recorder.reconcileEditing(change) == .notAccepted)
        _ = try await recorder.edit(change)
        #expect(try await projection.applying(to: detail()).posts[0].rawBody == "Readback verified.")
        #expect(try await recorder.acceptedEditingSnapshot().count == 1)
        _ = try await projection.applying(to: detail())
        #expect(await recorder.editingRequestCount() == 2)
    }

    @Test("A held pending write cannot appear in the reader before acceptance")
    func heldPendingRemainsOriginal() async throws {
        let recorder = CommunityFixtureEditingRecorder(holdsFirstRequest: true)
        let change = attempt()
        let writing = Task { try await recorder.edit(change) }
        await recorder.waitUntilFirstRequestIsHeld()
        let whilePending = try? await projection(recorder).applying(to: detail())
        await recorder.releaseFirstRequest()
        _ = try await writing.value
        #expect(whilePending == detail())
        #expect(try await projection(recorder).applying(to: detail()).posts[0].rawBody == "Readback verified.")
        #expect(await recorder.editingRequestCount() == 1)
    }

    @Test("Readback scopes topic and post identity and rejects stale or foreign accepted chains")
    func compoundScopeAndChainFailClosed() async throws {
        let recorder = CommunityFixtureEditingRecorder()
        let projection = projection(recorder)
        _ = try await recorder.edit(attempt())
        let anotherTopic = detail(topicID: 1004)
        #expect(try await projection.applying(to: anotherTopic) == anotherTopic)
        #expect(try await projection.applying(to: [detail().posts[1]], topicID: 1003) == [detail().posts[1]])
        await #expect(throws: CommunityEditingLocalError.mismatchedIdentity) {
            try await projection.applying(to: detail(original: "Drifted seed"))
        }
        _ = try await recorder.edit(attempt(id: "stale-second-edit", edited: "Wrong original"))
        await #expect(throws: CommunityEditingLocalError.mismatchedIdentity) {
            try await projection.applying(to: detail())
        }
        let foreignRecorder = CommunityFixtureEditingRecorder()
        _ = try await foreignRecorder.edit(CommunityEditingAttempt(
            id: "foreign-post", subject: .post(id: 2, originalRawBody: "Neighbor", canEdit: true),
            edited: .postBody(raw: "Changed neighbor"), createdAt: Date(timeIntervalSince1970: 0)
        ))
        await #expect(throws: CommunityEditingLocalError.mismatchedIdentity) {
            try await self.projection(foreignRecorder).applying(to: detail())
        }
    }

    @Test("Same-storage restoration retains accepted chain and literal plain-text rendering")
    func restorationAndLiteralText() async throws {
        let defaults = try #require(UserDefaults(suiteName: "fixture.edit-readback.\(UUID().uuidString)"))
        let recorder = CommunityFixtureEditingRecorder(persistenceDefaults: defaults, persistenceKey: "ledger")
        _ = try await recorder.edit(attempt())
        let restored = CommunityFixtureEditingRecorder(persistenceDefaults: defaults, persistenceKey: "ledger")
        let restoredProjection = projection(restored)
        let firstReadback = try await restoredProjection.applying(to: detail())
        let reeditOriginal = try #require(firstReadback.posts[0].rawBody)
        #expect(reeditOriginal == "Readback verified.")
        let raw = "<script> & [spoiler]literal[/spoiler]\nSecond line"
        let second = attempt(id: "second-edit", original: reeditOriginal, edited: raw)
        _ = try await restored.edit(second)
        _ = try await restored.edit(second)
        #expect(try await restored.acceptedEditingSnapshot().count == 2)
        let reloaded = CommunityFixtureEditingRecorder(persistenceDefaults: defaults, persistenceKey: "ledger")
        let latest = try await projection(reloaded).applying(to: detail())
        #expect(latest.posts[0].rawBody == raw)
        #expect(latest.posts[0].cookedHTML == "<p>&lt;script&gt; &amp; [spoiler]literal[/spoiler]<br>Second line</p>")
        #expect(await reloaded.editingRequestCount() == 0)
    }

    @Test("Corrupt or mismatched stored acceptance cannot become an empty successful read")
    func corruptAcceptedSnapshotFailsLoudly() async throws {
        let defaults = try #require(UserDefaults(suiteName: "fixture.edit-readback.corrupt.\(UUID().uuidString)"))
        defaults.set(Data([0xFF, 0x00]), forKey: "ledger")
        let corrupt = CommunityFixtureEditingRecorder(persistenceDefaults: defaults, persistenceKey: "ledger")
        await #expect(throws: CommunityEditingLocalError.corruptLedger) {
            try await projection(corrupt).applying(to: detail())
        }
        struct Envelope: Encodable {
            let records: [CommunityFixtureEditingRecorder.Record]
            let consumedOutcomeCount = 0
        }
        let invalid = Envelope(records: [.init(
            attempt: attempt(), acceptedResult: .init(target: .post(id: 2), edited: .postBody(raw: "Wrong target"))
        )])
        defaults.set(try JSONEncoder().encode(invalid), forKey: "mismatched")
        let mismatched = CommunityFixtureEditingRecorder(persistenceDefaults: defaults, persistenceKey: "mismatched")
        await #expect(throws: CommunityEditingLocalError.corruptLedger) {
            try await projection(mismatched).applying(to: detail())
        }
    }

    @Test("Read decorator preserves filtered and paged reads while replacing only the allocated body")
    func repositoryReadSeams() async throws {
        let recorder = CommunityFixtureEditingRecorder()
        _ = try await recorder.edit(attempt())
        let source = ReadSource(detail: detail())
        let repository = CommunityEditingFixtureReadbackRepository(base: source, readback: projection(recorder))
        #expect(try await repository.fetchTopic(id: 1003).posts[0].rawBody == "Readback verified.")
        let filtered = try await repository.fetchTopic(id: 1003, filter: .topReplies)
        #expect(filtered.posts.count == 1)
        #expect(filtered.posts[0].id == 2)
        let page = try await repository.fetchTopicPosts(topicID: 1003, postIDs: [1])
        #expect(page.count == 1)
        #expect(page[0].rawBody == "Readback verified.")
        await #expect(throws: DiscourseError.invalidResponse) {
            try await repository.fetchTopic(id: 9999)
        }
        let request = CommunityAdvancedSearchRequest(query: "readback", scope: .topicsAndPosts)
        #expect(try await repository.searchCommunityPage(request: request, page: 2).page == 2)
        #expect(try await repository.fetchTopicPage(feed: .latest, categoryId: nil, continuation: nil).continuation?.value == "next")
    }

    private func attempt(
        id: String = "accepted-edit",
        original: String = "Deterministic fixture post.",
        edited: String = "Readback verified."
    ) -> CommunityEditingAttempt {
        CommunityEditingAttempt(
            id: id, subject: .post(id: 1, originalRawBody: original, canEdit: true),
            edited: .postBody(raw: edited), createdAt: Date(timeIntervalSince1970: 0)
        )
    }

    private func detail(topicID: Int = 1003, original: String = "Deterministic fixture post.") -> CommunityTopicDetail {
        CommunityTopicDetail(
            topic: CommunityTopic(id: topicID, title: "Synthetic readback topic", postsCount: 2),
            posts: [
                CommunityPost(id: 1, cookedHTML: "<p>Deterministic fixture post.</p>",
                              rawBody: original, authorUsername: "synthetic",
                              postNumber: 1, likeCount: 2, canEdit: true),
                CommunityPost(id: 2, cookedHTML: "<p>Neighbor</p>", rawBody: "Neighbor",
                              authorUsername: "synthetic", postNumber: 2, canEdit: true)
            ], canReply: true, canEditMetadata: true
        )
    }

    private func projection(_ recorder: CommunityFixtureEditingRecorder) -> CommunityEditingFixtureReadback {
        CommunityEditingFixtureReadback(
            topicID: 1003, postID: 1, originalBody: "Deterministic fixture post.", recorder: recorder
        )
    }

    private struct ReadSource: CommunityRepositoryProtocol, CommunityTopicFilteringRepositoryProtocol,
        CommunityPaginatedSearchRepositoryProtocol {
        let detail: CommunityTopicDetail
        func fetchCategories() async throws -> [CommunityCategory] { [] }
        func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] { [detail.topic] }
        func searchTopics(query: String) async throws -> [CommunityTopic] { [detail.topic] }
        func fetchTopic(id: Int) async throws -> CommunityTopicDetail { detail }
        func fetchTopic(id: Int, filter: CommunityTopicPostFilter) async throws -> CommunityTopicDetail {
            guard filter == .topReplies else { return detail }
            return CommunityTopicDetail(topic: detail.topic, posts: [detail.posts[1]], orderedPostIDs: detail.orderedPostIDs)
        }
        func fetchTopicPosts(topicID: Int, postIDs: [Int]) async throws -> [CommunityPost] {
            detail.posts.filter { postIDs.contains($0.id) }
        }
        func fetchTopicPage(feed: CommunityTopicFeed, categoryId: Int?, continuation: CommunityPageContinuation?) async throws -> CommunityTopicPage {
            CommunityTopicPage(topics: [detail.topic], continuation: .init(value: "next"))
        }
        func searchCommunityPage(request: CommunityAdvancedSearchRequest, page: Int) async throws -> CommunitySearchPage {
            CommunitySearchPage(results: .topicsAndPosts([]), page: page, hasMoreResults: true)
        }
    }
}

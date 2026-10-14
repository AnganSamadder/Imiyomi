#if STRICT_FIXTURE_AUDIT
import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct CommunityRelatedParticipantRootProfileTests {
    @Test("Ordinary Community root supplies Related participants without changing account or authority")
    func test_communityRelatedParticipantProfile_rootReads_preserveAccountAuthorityAndIsolation() async throws {
        let runID = "community-related-participant-root-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", FixtureAccountScenario.communityLoaded.rawValue
        ]
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID,
            "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        try #require(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll)
        let runtime = RootAppRuntime.make(
            arguments: arguments, environment: environment,
            makeProductionRuntime: {
                preconditionFailure("Related participant root reads must never construct production dependencies.")
            }
        )
        try #require(runtime.isFixture)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let projection = try #require(container.accountProjection)
        let isolation = try #require(runtime.fixtureIsolation)
        let beforeAccount = try await projection.snapshot()
        let beforeIsolation = isolation.snapshot()
        let beforeEvidence = try runtime.hermeticFixtureRootAdmissionEvidenceSnapshot()
        #expect(beforeEvidence.realCredentialReadCount == 0)
        #expect(beforeEvidence.productionDependencies.isEmpty)
        #expect(beforeEvidence.unexpectedExternalRequests.isEmpty)

        let repository = container.makeCommunityRepository()
        let filtering = try #require(repository as? any CommunityTopicFilteringRepositoryProtocol)
        let expected = CommunityParityFixturePayloads.topicDetail(
            relatedParticipantProfile: .synthetic
        )
        #expect(CommunityParityFixturePayloads.topicDetail().relatedTopics.allSatisfy {
            $0.participants.isEmpty
        })
        let all = try await filtering.fetchTopic(id: CommunityParityFixturePayloads.topicID, filter: .all)
        let top = try await filtering.fetchTopic(id: CommunityParityFixturePayloads.topicID, filter: .topReplies)
        #expect(all.relatedTopics == expected.relatedTopics,
            "The admitted root must select participant inputs, not the empty baseline.")
        #expect(top.relatedTopics == expected.relatedTopics)
        #expect(all.relatedTopics.map(\.id) == CommunityParityFixturePayloads.relatedTopicIDs)
        #expect(all.relatedTopics.map(\.viewCount) == [382, 0, nil, -3, 12_700, 1_500, 1_300])
        #expect(all.posts.map(\.id) == CommunityParityFixturePayloads.allPostIDs)
        #expect(top.posts.map(\.id) == CommunityParityFixturePayloads.topReplyPostIDs)
        #expect(all.canReply == false && all.canEditMetadata == false)
        #expect(top.canReply == false && top.canEditMetadata == false)

        let expectedChild = try #require(expected.relatedTopics.first)
        let child = try await repository.fetchTopic(id: 9_101)
        #expect(child.topic == expectedChild,
            "Child reads must retain the same supplied profile as their parent row.")
        #expect(child.canReply == false && child.canEditMetadata == false)
        #expect(child.orderedPostIDs == [910_101, 910_102])
        let childPosts = try await repository.fetchTopicPosts(topicID: 9_101, postIDs: [910_102])
        #expect(childPosts.map(\.id) == [910_102])
        #expect(childPosts.map(\.postNumber) == [2])
        #expect(childPosts.allSatisfy { $0.canLike == false && $0.canBookmark == false && $0.canEdit == false })

        let session = container.makeCommunitySessionViewModel()
        await session.load()
        #expect(session.boundaryAvailability == .fixtureReviewOnly)
        #expect(session.state == .credentialStored)
        #expect(runtime.authentication.isAuthenticated)
        #expect(await container.communityAuthSessionRecorder.recordedOperations() == [.load])
        #expect(try await projection.snapshot() == beforeAccount)
        let afterIsolation = isolation.snapshot()
        #expect(afterIsolation.records == beforeIsolation.records)
        #expect(afterIsolation.externalRequests.isEmpty)
        #expect(afterIsolation.events.filter { $0.kind == .communityTopicPostsRead }.last?.resource == "9101:910102")
        let afterEvidence = try runtime.hermeticFixtureRootAdmissionEvidenceSnapshot()
        #expect(afterEvidence.realCredentialReadCount == 0)
        #expect(afterEvidence.productionDependencies.isEmpty)
        #expect(afterEvidence.unexpectedExternalRequests.isEmpty)
        let markerURL = try #require(NetworkPolicyViolationRecorder.currentMarkerURL)
        #expect(FileManager.default.fileExists(atPath: markerURL.path) == false)
    }
}
#endif

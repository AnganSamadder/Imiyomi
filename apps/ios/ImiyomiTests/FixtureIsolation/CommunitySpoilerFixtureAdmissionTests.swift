import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct CommunitySpoilerFixtureAdmissionTests {
    private let flag = "-FixtureCommunitySpoilerContent"

    @Test("Spoiler overlay rejects ambiguous or incompatible account selectors")
    func rejectsUnsafeAdmission() throws {
        let invalidArguments = [
            [flag], [flag, "unknown"], [flag, "static"],
            ["-FixtureAccount", flag, "static", flag, "static"],
            ["-FixtureAccount", flag, "static", "-FixtureScriptState", "script"],
            ["-FixtureAccount", flag, "static", "-FixtureCommunityReadContent", "loaded"],
            ["-FixtureAccount", flag, "static", "-FixtureAccountScenario", "newUser"],
            ["-FixtureAccount", flag, "static", "-FixtureAccountScenario"],
            ["-FixtureAccount", flag, "static", "-FixtureAccountScenario", "communityLoaded", "-FixtureAccountScenario", "newUser"],
            ["-FixtureAccount", flag, "static", "-FixtureAccountScenario", "communityLoaded", "-FixtureAccountScenario"]
        ]
        for arguments in invalidArguments {
            #expect(throws: CommunitySpoilerFixtureSelection.AdmissionError.self) {
                try CommunitySpoilerFixtureSelection.resolve(arguments: arguments, scenario: .communityLoaded)
            }
        }
        #expect(throws: CommunitySpoilerFixtureSelection.AdmissionError.self) {
            try CommunitySpoilerFixtureSelection.resolve(
                arguments: ["-FixtureAccount", flag, "static"], scenario: .activeMidLevel
            )
        }
        #expect(try CommunitySpoilerFixtureSelection.resolve(arguments: [], scenario: .communityLoaded) == nil)
    }

    @Test("Static overlay preserves feed size, old rich topic and native-only read scope")
    func staticOverlayIsScopedAndReadOnly() async throws {
        let isolation = FixtureIsolationBoundary()
        let baseline = FixtureCommunityRepository(scenario: .communityLoaded, isolation: isolation, arguments: [])
        let overlay = FixtureCommunityRepository(
            scenario: .communityLoaded, isolation: isolation,
            arguments: ["-FixtureAccount", flag, "static"]
        )
        let baselinePage = try await baseline.fetchTopicPage(feed: .latest, categoryId: nil, continuation: nil)
        let page = try await overlay.fetchTopicPage(feed: .latest, categoryId: nil, continuation: nil)
        #expect(page.topics.count == 10)
        #expect(page.topics.map(\.id) == baselinePage.topics.map(\.id))
        #expect(page.topics.filter { $0.id != 1_003 } == baselinePage.topics.filter { $0.id != 1_003 })
        #expect(page.topics.first { $0.id == 1_003 }?.postsCount == 2)
        let originalRichTopic = try await baseline.fetchTopic(id: 9_001)
        #expect(try await overlay.fetchTopic(id: 9_001) == originalRichTopic)
        let detail = try await overlay.fetchTopic(id: 1_003)
        #expect(detail.posts.map(\.id) == [940_401, 940_402])
        #expect(detail.topic.postsCount == detail.posts.count)
        #expect(detail.canReply == false && detail.canEditMetadata == false)
        #expect(detail.posts.allSatisfy { $0.canLike == false && $0.canBookmark == false && $0.canEdit == false })
        #expect(try await overlay.fetchTopic(id: 1_003) == detail)
        #expect(try await overlay.fetchTopic(id: 1_003, filter: .topReplies).orderedPostIDs == [940_402])
        #expect(isolation.snapshot().records.isEmpty)
        #expect(isolation.snapshot().externalRequests.isEmpty)
    }

    @Test("Replacement is consumed only by targeted all-post reads and remains process-local")
    func replacementCounterDoesNotCrossReadBoundaries() async throws {
        let isolation = FixtureIsolationBoundary()
        let arguments = ["-FixtureAccount", flag, "reload-once"]
        let repository = FixtureCommunityRepository(scenario: .communityLoaded, isolation: isolation, arguments: arguments)
        _ = try await repository.fetchCategories()
        _ = try await repository.fetchTopic(id: 9_001)
        _ = try await repository.fetchTopic(id: 1_003, filter: .topReplies)
        let first = try await repository.fetchTopic(id: 1_003)
        let replacement = try await repository.fetchTopic(id: 1_003)
        #expect(first.posts.first?.cookedHTML.contains("revision A") == true)
        #expect(replacement.posts.first?.cookedHTML.contains("revision B") == true)
        #expect(first.orderedPostIDs == replacement.orderedPostIDs)
        #expect(first.posts.first?.cookedHTML != replacement.posts.first?.cookedHTML)
        let reconstructed = FixtureCommunityRepository(scenario: .communityLoaded, isolation: isolation, arguments: arguments)
        #expect(try await reconstructed.fetchTopic(id: 1_003) == first)
        #expect(isolation.snapshot().records.isEmpty && isolation.snapshot().externalRequests.isEmpty)
    }
}

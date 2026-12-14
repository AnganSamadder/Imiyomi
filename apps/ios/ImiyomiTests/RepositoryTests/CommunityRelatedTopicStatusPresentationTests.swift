import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

struct CommunityRelatedTopicStatusPresentationTests {
    @Test("Shared feed/related status projection preserves supplied flags and expansion order")
    func test_presentations_statusProjection_preservesFlagsAndExistingMetadata() {
        let topics = [
            CommunityTopic(id: 940_021, title: "SYNTHETIC all statuses", postsCount: 2,
                           isPinned: true, isClosed: true, isSolved: true, viewCount: 19),
            CommunityTopic(id: 940_022, title: "SYNTHETIC closed", postsCount: 3,
                           isClosed: true, viewCount: 0),
            CommunityTopic(id: 940_023, title: "SYNTHETIC solved", postsCount: 4, isSolved: true),
            CommunityTopic(id: 940_024, title: "SYNTHETIC no supplied statuses", postsCount: 5, viewCount: -3),
            CommunityTopic(id: 940_025, title: "SYNTHETIC pinned", postsCount: 6, isPinned: true),
            CommunityTopic(id: 940_026, title: "SYNTHETIC no statuses", postsCount: 7),
            CommunityTopic(id: 940_027, title: "SYNTHETIC closed solved", postsCount: 8,
                           isClosed: true, isSolved: true)
        ]
        let expected: [[CommunityTopicRowStatus]] = [
            [.pinned, .closed, .solved], [.closed], [.solved], [], [.pinned], [], [.closed, .solved]
        ]
        let collapsed = CommunityRelatedTopicList.presentations(topics: topics, categories: [], isExpanded: false)
        let expanded = CommunityRelatedTopicList.presentations(topics: topics, categories: [], isExpanded: true)

        #expect(topics.map { CommunityTopicRowStatus.statuses(for: $0) } == expected)
        #expect(collapsed.map(\.statuses) == Array(expected.prefix(5)))
        #expect(expanded.map(\.statuses) == expected)
        #expect(collapsed.map(\.topic) == Array(topics.prefix(5)))
        #expect(expanded.map(\.topic) == topics)
        #expect(expanded.map(\.replyCount) == [1, 2, 3, 4, 5, 6, 7])
        #expect(expanded.map(\.viewCount) == [19, 0, nil, nil, nil, nil, nil])
        #expect(CommunityRelatedTopicList.remainingCount(topics: topics, isExpanded: false) == 2)
        #expect(CommunityRelatedTopicList.remainingCount(topics: topics, isExpanded: true) == 0)
    }
}

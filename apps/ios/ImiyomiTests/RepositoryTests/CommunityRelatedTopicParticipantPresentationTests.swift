import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

struct CommunityRelatedTopicParticipantPresentationTests {
    @Test("Related participant projection preserves supplied roles and expansion order")
    func test_presentations_participants_preserveRolesAndExistingMetadata() throws {
        let participants = [
            CommunityTopicParticipant(userID: 940_301, username: "SYNTHETIC-unknown"),
            CommunityTopicParticipant(
                userID: 940_302,
                username: "SYNTHETIC-latest",
                displayName: "SYNTHETIC Latest",
                avatarTemplate: "/synthetic-latest/{size}.png",
                isLatestPoster: true
            )
        ]
        let topics = (1...6).map { offset in
            CommunityTopic(
                id: 940_400 + offset,
                title: "SYNTHETIC related \(offset)",
                postsCount: 4,
                isClosed: true,
                viewCount: 0,
                participants: offset == 1 ? participants : []
            )
        }
        let collapsed = CommunityRelatedTopicList.presentations(
            topics: topics, categories: [], isExpanded: false
        )
        let expanded = CommunityRelatedTopicList.presentations(
            topics: topics, categories: [], isExpanded: true
        )
        let first = try #require(collapsed.first)

        #expect(first.participants == participants)
        #expect(first.participants.first?.isLatestPoster == nil)
        #expect(collapsed.map(\.participants) == [participants, [], [], [], []])
        #expect(expanded.map(\.participants) == [participants, [], [], [], [], []])
        #expect(collapsed.map(\.topic) == Array(topics.prefix(5)))
        #expect(expanded.map(\.topic) == topics)
        #expect(expanded.map(\.statuses) == Array(repeating: [.closed], count: 6))
        #expect(expanded.map(\.viewCount) == Array(repeating: 0, count: 6))
        #expect(expanded.map(\.replyCount) == Array(repeating: 3, count: 6))
        #expect(CommunityRelatedTopicList.remainingCount(topics: topics, isExpanded: false) == 1)
        #expect(CommunityRelatedTopicList.remainingCount(topics: topics, isExpanded: true) == 0)
    }
}

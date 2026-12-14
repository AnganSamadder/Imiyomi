import Foundation
import Testing
@testable import WaniKani
import WaniKaniCore

struct CommunityRelatedParticipantFixtureProfileTests {
    @Test("Related participant fixture profile is opt-in and preserves wire metadata and read authority")
    func test_profile_optIn_preservesBaselineWireMetadataAndReadAuthority() throws {
        let expectedIDs = [
            [941_101, 941_102, 941_103], [941_201, 941_202], [],
            Array(941_401...941_407), [941_501], [], []
        ]
        let expectedRoles: [[Bool?]] = [
            [nil, true, nil], [nil, nil], [],
            [nil, nil, nil, nil, nil, nil, true], [nil], [], []
        ]
        for filter in [CommunityTopicPostFilter.all, .topReplies] {
            let baseline = CommunityParityFixturePayloads.topicDetail(filter: filter)
            let selected = CommunityParityFixturePayloads.topicDetail(
                filter: filter, relatedParticipantProfile: .synthetic
            )
            let baselineJSON = try #require(JSONSerialization.jsonObject(
                with: CommunityParityFixturePayloads.topicDetailJSON(filter: filter)
            ) as? [String: Any])
            let selectedJSON = try #require(JSONSerialization.jsonObject(
                with: CommunityParityFixturePayloads.topicDetailJSON(
                    filter: filter, relatedParticipantProfile: .synthetic
                )
            ) as? [String: Any])
            let baselineRows = try #require(baselineJSON["related_topics"] as? [[String: Any]])
            let selectedRows = try #require(selectedJSON["related_topics"] as? [[String: Any]])
            try #require(baselineRows.count == 7 && selectedRows.count == 7)

            #expect(baseline.relatedTopics.allSatisfy { $0.participants.isEmpty })
            #expect(baselineRows.allSatisfy { $0["posters"] == nil })
            #expect(selected.relatedTopics.map { $0.participants.map(\.userID) } == expectedIDs)
            #expect(selected.relatedTopics.map { $0.participants.map(\.isLatestPoster) } == expectedRoles)
            #expect(selected.relatedTopics.map(\.id) == CommunityParityFixturePayloads.relatedTopicIDs)
            #expect(selected.relatedTopics.map(\.postsCount) == baseline.relatedTopics.map(\.postsCount))
            #expect(selected.relatedTopics.map(\.viewCount) == baseline.relatedTopics.map(\.viewCount))
            #expect(selected.relatedTopics.map { [$0.isPinned, $0.isClosed, $0.isSolved] }
                == baseline.relatedTopics.map { [$0.isPinned, $0.isClosed, $0.isSolved] })
            #expect(selected.topic == baseline.topic)
            #expect(selected.posts == baseline.posts)
            #expect(selected.orderedPostIDs == baseline.orderedPostIDs)
            #expect(selected.canReply == false && selected.canEditMetadata == false)
            let firstChildSource = try #require(selected.relatedTopics.first)
            #expect(firstChildSource.id == 9_101)
            #expect(firstChildSource.participants.map(\.userID) == expectedIDs[0])
            #expect(selected.relatedTopics[4].participants.first?.displayName
                == "SYNTHETIC Long Display Identity\nSecond Line With Additional Words")
            let postStream = try #require(selectedJSON["post_stream"] as? [String: Any])
            #expect(postStream["stream"] as? [Int] == selected.orderedPostIDs)

            for index in selectedRows.indices {
                let posters = try #require(selectedRows[index]["posters"] as? [[String: Any]])
                let users = try posters.map { try #require($0["user"] as? [String: Any]) }
                let participants = selected.relatedTopics[index].participants
                #expect(users.compactMap { $0["id"] as? Int } == participants.map(\.userID))
                #expect(users.compactMap { $0["username"] as? String } == participants.map(\.username))
                #expect(users.map { $0["name"] as? String } == participants.map(\.displayName))
                #expect(users.allSatisfy { $0["avatar_template"] == nil })
                #expect(posters.map { $0["extras"] as? String }
                    == participants.map { $0.isLatestPoster == true ? "latest single" : nil })
                var withoutPosters = selectedRows[index]
                withoutPosters.removeValue(forKey: "posters")
                #expect(NSDictionary(dictionary: withoutPosters).isEqual(to: baselineRows[index]))
            }
        }
    }
}

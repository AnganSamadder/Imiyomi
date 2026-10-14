import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

struct CommunityRelatedTopicPresentationTests {
    @Test("Related Views preserve zero, omit unknown/negative counts, and retain expansion order")
    func test_presentations_relatedViews_preserveTruthfulMetadataAndExpansion() {
        let activity = Date(timeIntervalSince1970: 1_700_000_000)
        let rawCounts: [Int?] = [382, 0, nil, -3, 12_700, 1_500, 1_300]
        let topics = rawCounts.enumerated().map { index, count in
            CommunityTopic(
                id: 940_021 + index, title: "SYNTHETIC related \(index + 1)",
                postsCount: index + 2, slug: "synthetic-\(index + 1)",
                categoryID: 7, lastPostedAt: activity.addingTimeInterval(Double(index)),
                viewCount: count
            )
        }
        let categories = [CommunityCategory(id: 7, name: "SYNTHETIC category")]
        let collapsed = CommunityRelatedTopicList.presentations(
            topics: topics, categories: categories, isExpanded: false
        )
        let expanded = CommunityRelatedTopicList.presentations(
            topics: topics, categories: categories, isExpanded: true
        )

        #expect(collapsed.map(\.topic) == Array(topics.prefix(5)))
        #expect(collapsed.map(\.viewCount) == [382, 0, nil, nil, 12_700])
        #expect(expanded.map(\.topic) == topics)
        #expect(expanded.map(\.viewCount) == [382, 0, nil, nil, 12_700, 1_500, 1_300])
        #expect(expanded.map(\.replyCount) == [1, 2, 3, 4, 5, 6, 7])
        #expect(expanded.map(\.categoryName) == Array(repeating: "SYNTHETIC category", count: 7))
        #expect(CommunityRelatedTopicList.remainingCount(topics: topics, isExpanded: false) == 2)
        #expect(CommunityRelatedTopicList.remainingCount(topics: topics, isExpanded: true) == 0)

        let ordinaryRows = topics.map { CommunityTopicRowPresentation(topic: $0, categories: categories) }
        #expect(topics[3].viewCount == -3)
        #expect(ordinaryRows[3].viewCount == nil)
        #expect(ordinaryRows[1].viewCount == 0)
    }
}

import Foundation
import WaniKaniCore

enum CommunityTopicRowStatus: Hashable, Sendable {
    case pinned
    case closed
    case solved

    var label: String {
        switch self {
        case .pinned: "Pinned"
        case .closed: "Closed"
        case .solved: "Solved"
        }
    }

    var systemImage: String {
        switch self {
        case .pinned: "pin.fill"
        case .closed: "lock.fill"
        case .solved: "checkmark.seal.fill"
        }
    }

    static func statuses(for topic: CommunityTopic) -> [Self] {
        [
            topic.isPinned ? .pinned : nil,
            topic.isClosed ? .closed : nil,
            topic.isSolved ? .solved : nil
        ].compactMap { $0 }
    }
}

struct CommunityRelatedTopicPresentation: Equatable, Sendable {
    let topic: CommunityTopic
    let categoryName: String?

    var replyCount: Int { max(topic.postsCount - 1, 0) }

    var statuses: [CommunityTopicRowStatus] { CommunityTopicRowStatus.statuses(for: topic) }

    var participants: [CommunityTopicParticipant] { topic.participants }

    var replyLabel: String {
        replyCount == 1 ? "1 reply" : "\(replyCount) replies"
    }

    /// Missing or invalid server metadata must not be presented as zero views.
    var viewCount: Int? {
        guard let count = topic.viewCount, count >= 0 else { return nil }
        return count
    }
}

enum CommunityRelatedTopicList {
    static let collapsedCount = 5

    static func presentations(
        topics: [CommunityTopic],
        categories: [CommunityCategory],
        isExpanded: Bool
    ) -> [CommunityRelatedTopicPresentation] {
        let namesByID = categories.reduce(into: [Int: String]()) { result, category in
            // A malformed duplicate category must not crash a read-only topic.
            if result[category.id] == nil {
                result[category.id] = category.name
            }
        }
        let visibleTopics = isExpanded ? topics : Array(topics.prefix(collapsedCount))
        return visibleTopics.map { topic in
            CommunityRelatedTopicPresentation(
                topic: topic,
                categoryName: topic.categoryID.flatMap { namesByID[$0] }
            )
        }
    }

    static func remainingCount(topics: [CommunityTopic], isExpanded: Bool) -> Int {
        isExpanded ? 0 : max(topics.count - collapsedCount, 0)
    }
}

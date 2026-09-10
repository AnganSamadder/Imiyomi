import Foundation

struct CommunityMutationAttempt: Codable, Equatable, Identifiable, Sendable {
    enum Payload: Codable, Equatable, Sendable {
        case reply(topicID: Int, postNumber: Int, raw: String)
        case like(postID: Int)
        case unlike(postID: Int)
        case bookmark(postID: Int)
        case unbookmark(postID: Int, bookmarkID: Int)
    }

    let id: String
    let payload: Payload
    let createdAt: Date

    var topicID: Int? {
        guard case .reply(let topicID, _, _) = payload else { return nil }
        return topicID
    }

    var postID: Int? {
        switch payload {
        case .reply: nil
        case .like(let postID), .unlike(let postID), .bookmark(let postID): postID
        case .unbookmark(let postID, _): postID
        }
    }
}

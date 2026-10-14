import Foundation
import WaniKaniCore

enum CommunityParticipantAccessibilityPresentation {
    static func label(
        visibleParticipants: [CommunityTopicParticipant],
        totalCount: Int
    ) -> String {
        let names = visibleParticipants.map { participant in
            let name = participant.displayName ?? participant.username
            return participant.isLatestPoster == true ? "\(name), latest poster" : name
        }
        let remainingCount = max(totalCount - visibleParticipants.count, 0)
        let suffix = remainingCount > 0 ? ", and \(remainingCount) more" : ""
        return "Participants: \(names.joined(separator: ", "))\(suffix)"
    }
}

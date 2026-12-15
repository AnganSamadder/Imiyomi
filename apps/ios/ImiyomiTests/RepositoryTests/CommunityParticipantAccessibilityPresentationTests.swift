import Testing
@testable import WaniKani
import WaniKaniCore

struct CommunityParticipantAccessibilityPresentationTests {
    @Test("Participant accessibility announces only supplied latest roles without losing identities or overflow")
    func test_label_suppliedLatestRole_preservesIdentityOrderAndRemainingCount() {
        let unknown = CommunityTopicParticipant(
            userID: 942_101,
            username: "SYNTHETIC-unknown",
            displayName: "SYNTHETIC Long Identity\nSecond Line"
        )
        let notLatest = CommunityTopicParticipant(
            userID: 942_102, username: "SYNTHETIC-false", isLatestPoster: false
        )
        let latest = CommunityTopicParticipant(
            userID: 942_103,
            username: "SYNTHETIC-known",
            displayName: "SYNTHETIC Supplied",
            isLatestPoster: true
        )
        let visible = [unknown, notLatest, latest]
        let expectedNames = "SYNTHETIC Long Identity\nSecond Line, SYNTHETIC-false, SYNTHETIC Supplied, latest poster"

        #expect(CommunityParticipantAccessibilityPresentation.label(
            visibleParticipants: visible, totalCount: 5
        ) == "Participants: \(expectedNames), and 2 more")
        #expect(CommunityParticipantAccessibilityPresentation.label(
            visibleParticipants: visible, totalCount: 1
        ) == "Participants: \(expectedNames)")
        #expect(CommunityParticipantAccessibilityPresentation.label(
            visibleParticipants: [latest], totalCount: 3
        ) == "Participants: SYNTHETIC Supplied, latest poster, and 2 more")
    }
}

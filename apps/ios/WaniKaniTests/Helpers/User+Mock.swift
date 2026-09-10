import Foundation
@testable import WaniKaniCore

extension User {
    static func mock(
        id: String = "test-user-id",
        username: String = "testuser",
        level: Int = 10,
        subscriptionActive: Bool = true
    ) -> User {
        User(
            id: id,
            username: username,
            level: level,
            profileURL: "https://www.wanikani.com/users/testuser",
            startedAt: Date(),
            currentVacationStartedAt: nil,
            subscription: Subscription(
                active: subscriptionActive,
                type: .recurring,
                maxLevelGranted: 60,
                periodEndsAt: nil
            ),
            preferences: Preferences(
                defaultVoiceActorID: 1,
                lessonsAutoplayAudio: false,
                lessonsBatchSize: 5,
                lessonsPresentationOrder: "ascending_level_then_subject",
                reviewsAutoplayAudio: false,
                reviewsDisplaySRSIndicator: true,
                extraStudyAutoplayAudio: false,
                reviewsPresentationOrder: "shuffled"
            )
        )
    }
}

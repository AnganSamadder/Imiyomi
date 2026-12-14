import Foundation

// MARK: - User

public struct User: Codable, Equatable, Identifiable {
    public let id: String
    public let username: String
    public let level: Int
    public let profileURL: String
    public let startedAt: Date
    public let currentVacationStartedAt: Date?
    public let subscription: Subscription
    public let preferences: Preferences

    public var isLifetimeMember: Bool { subscription.type == .lifetime }
    public var isOnVacation: Bool { currentVacationStartedAt != nil }

    private enum CodingKeys: String, CodingKey {
        case id, username, level
        case profileURL = "profile_url"
        case startedAt = "started_at"
        case currentVacationStartedAt = "current_vacation_started_at"
        case subscription, preferences
    }

    public init(
        id: String,
        username: String,
        level: Int,
        profileURL: String,
        startedAt: Date,
        currentVacationStartedAt: Date? = nil,
        subscription: Subscription,
        preferences: Preferences
    ) {
        self.id = id
        self.username = username
        self.level = level
        self.profileURL = profileURL
        self.startedAt = startedAt
        self.currentVacationStartedAt = currentVacationStartedAt
        self.subscription = subscription
        self.preferences = preferences
    }
}

// MARK: - Subscription

public struct Subscription: Codable, Equatable {
    public let active: Bool
    public let type: SubscriptionType
    public let maxLevelGranted: Int
    public let periodEndsAt: Date?

    private enum CodingKeys: String, CodingKey {
        case active, type
        case maxLevelGranted = "max_level_granted"
        case periodEndsAt = "period_ends_at"
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let rawType = try fields.decode(String.self, forKey: .type)
        let active = try fields.decode(Bool.self, forKey: .active)
        let limit = try fields.decode(Int.self, forKey: .maxLevelGranted)
        let end = try fields.decodeIfPresent(Date.self, forKey: .periodEndsAt)

        // WaniKani defines "unknown" as free. Cap the stored grant too, since some readers use it directly.
        if rawType == "unknown" {
            self.init(active: false, type: .free, maxLevelGranted: min(limit, 3))
            return
        }
        guard let type = SubscriptionType(rawValue: rawType) else {
            throw DecodingError.dataCorruptedError(
                forKey: .type, in: fields, debugDescription: "Unsupported subscription type"
            )
        }
        self.init(active: active, type: type, maxLevelGranted: limit, periodEndsAt: end)
    }

    public init(active: Bool, type: SubscriptionType, maxLevelGranted: Int, periodEndsAt: Date? = nil) {
        self.active = active
        self.type = type
        self.maxLevelGranted = maxLevelGranted
        self.periodEndsAt = periodEndsAt
    }
}

public enum SubscriptionType: String, Codable {
    case free
    case recurring
    case lifetime
}

/// Study level and subscription access are independent. A paid catalog can
/// outlive the subscription that downloaded it, including across a relaunch.
struct SubjectAccess: Equatable, Sendable {
    let accountID: String?
    let maximumLevel: Int

    init(_ user: User?, now: Date = .now) {
        accountID = user?.id
        guard let subscription = user?.subscription else {
            maximumLevel = 3
            return
        }
        let hasPaidAccess = subscription.active && subscription.type != .free
            && (subscription.periodEndsAt.map { $0 > now } ?? true)
        maximumLevel = min(subscription.maxLevelGranted, hasPaidAccess ? 60 : 3)
    }

    func allows(_ level: Int) -> Bool {
        level > 0 && level <= maximumLevel
    }
}

// MARK: - Preferences

public struct Preferences: Codable, Equatable {
    public let defaultVoiceActorID: Int
    public let lessonsAutoplayAudio: Bool
    public let lessonsBatchSize: Int
    public let lessonsPresentationOrder: String
    public let reviewsAutoplayAudio: Bool
    public let reviewsDisplaySRSIndicator: Bool
    public let extraStudyAutoplayAudio: Bool
    public let reviewsPresentationOrder: String

    private enum CodingKeys: String, CodingKey {
        case defaultVoiceActorID = "default_voice_actor_id"
        case lessonsAutoplayAudio = "lessons_autoplay_audio"
        case lessonsBatchSize = "lessons_batch_size"
        case lessonsPresentationOrder = "lessons_presentation_order"
        case reviewsAutoplayAudio = "reviews_autoplay_audio"
        case reviewsDisplaySRSIndicator = "reviews_display_srs_indicator"
        case extraStudyAutoplayAudio = "extra_study_autoplay_audio"
        case reviewsPresentationOrder = "reviews_presentation_order"
    }

    public init(
        defaultVoiceActorID: Int,
        lessonsAutoplayAudio: Bool,
        lessonsBatchSize: Int,
        lessonsPresentationOrder: String,
        reviewsAutoplayAudio: Bool,
        reviewsDisplaySRSIndicator: Bool,
        extraStudyAutoplayAudio: Bool,
        reviewsPresentationOrder: String
    ) {
        self.defaultVoiceActorID = defaultVoiceActorID
        self.lessonsAutoplayAudio = lessonsAutoplayAudio
        self.lessonsBatchSize = lessonsBatchSize
        self.lessonsPresentationOrder = lessonsPresentationOrder
        self.reviewsAutoplayAudio = reviewsAutoplayAudio
        self.reviewsDisplaySRSIndicator = reviewsDisplaySRSIndicator
        self.extraStudyAutoplayAudio = extraStudyAutoplayAudio
        self.reviewsPresentationOrder = reviewsPresentationOrder
    }
}

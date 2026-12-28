import Combine
import Foundation
import UserNotifications
import WaniKaniCore

enum NotificationPermissionState: Equatable, Sendable {
    case notRequested
    case authorized
    case denied

    var displayName: String {
        switch self {
        case .notRequested:
            "Not requested"
        case .authorized:
            "Allowed"
        case .denied:
            "Blocked in iOS Settings"
        }
    }
}

enum WebsiteEmailPreferenceOwnership: Equatable, Sendable {
    case officialWebsite
}

enum WebsiteEmailPreferenceAccess: Equatable, Sendable {
    case readOnlyReference
}

enum WebsiteEmailPreferenceReferenceID: String, CaseIterable, Hashable, Sendable {
    case announcementAndMarketing
    case levelUp
    case lessonAndReviewCounts
}

struct WebsiteEmailPreferenceReference: Identifiable, Equatable, Sendable {
    let id: WebsiteEmailPreferenceReferenceID
    let title: String
    let detail: String
    let choices: [String]
    let selectedChoice: String?
}

struct WebsiteEmailPreferencesPresentation: Equatable, Sendable {
    let title: String
    let introduction: String
    let ownershipExplanation: String
    let privacyExplanation: String
    let handoffExplanation: String
    let ownership: WebsiteEmailPreferenceOwnership
    let access: WebsiteEmailPreferenceAccess
    let preferences: [WebsiteEmailPreferenceReference]
    let handoffDestination: WaniKaniExternalDestination
}

enum WebsiteEmailPreferencesMapping {
    static let presentation = WebsiteEmailPreferencesPresentation(
        title: "Website Email Preferences",
        introduction: "Email preferences are managed on WaniKani.com. "
            + "Imiyomi cannot read or change your current website email choices. "
            + "Study reminders are local to this iPhone. Continuing opens the official account settings page "
            + "without sending your API token or app session; you may need to sign in there.",
        ownershipExplanation: "Website emails come from WaniKani. Imiyomi schedules reminders on this iPhone.",
        privacyExplanation: "Reference only. The app does not read or display your current website choices, and nothing here changes them.",
        handoffExplanation: "To view or change the website choices, continue to official WaniKani Account Settings in your browser.",
        ownership: .officialWebsite,
        access: .readOnlyReference,
        preferences: [
            WebsiteEmailPreferenceReference(
                id: .announcementAndMarketing,
                title: "WaniKani related announcement and marketing emails",
                detail: "Receive important announcements and promotions.",
                choices: ["Yes", "No"],
                selectedChoice: nil
            ),
            WebsiteEmailPreferenceReference(
                id: .levelUp,
                title: "Level up emails",
                detail: "Transactional emails when you have reached a new level.",
                choices: ["Yes", "No"],
                selectedChoice: nil
            ),
            WebsiteEmailPreferenceReference(
                id: .lessonAndReviewCounts,
                title: "Lessons & review counts email update frequency",
                detail: "Get email updates on your lesson and review counts at regular intervals.",
                choices: ["none", "daily", "semiweekly", "weekly"],
                selectedChoice: nil
            )
        ],
        handoffDestination: .accountSettings
    )
}

enum SettingsPreferenceFamily: String, CaseIterable, Hashable, Sendable {
    case pronunciationVoice
    case lessonAudioAutoplay
    case reviewAudioAutoplay
    case extraStudyAudioAutoplay
    case lessonBatchSize
    case maximumDailyLessons
    case interleaveAdvancedLessons
    case reviewSRSUpdateIndicator
    case reviewPresentationOrder
    case reviewPromptOrder
    case notifications
    case reminderConfiguration
    case undoButton
    case reviewCorrectAnswerVisibility
    case reviewAutoAdvance

    var displayName: String {
        switch self {
        case .pronunciationVoice:
            "Pronunciation voice"
        case .lessonAudioAutoplay:
            "Lesson audio autoplay"
        case .reviewAudioAutoplay:
            "Review audio autoplay"
        case .extraStudyAudioAutoplay:
            "Extra Study audio autoplay"
        case .lessonBatchSize:
            "Lesson batch size"
        case .maximumDailyLessons:
            "Maximum daily lessons"
        case .interleaveAdvancedLessons:
            "Advanced Lesson interleaving"
        case .reviewSRSUpdateIndicator:
            "Review SRS update indicator"
        case .reviewPresentationOrder:
            "Review ordering"
        case .reviewPromptOrder:
            "Review question order"
        case .notifications:
            "Study reminders"
        case .reminderConfiguration:
            "Reminder choices"
        case .undoButton:
            "Undo answers"
        case .reviewCorrectAnswerVisibility:
            "Show correct answers"
        case .reviewAutoAdvance:
            "Auto-advance"
        }
    }
}

enum SettingsLoadState: Equatable, Sendable {
    case idle
    case loading
    case loaded
    case failed(SettingsPersistenceFailure)
}

enum SettingsPersistenceFailure: Error, Equatable, Sendable {
    case offline
    case server
    case rateLimited
    case storageUnavailable
    case unsupportedFormat
    case unknown

    var recoveryMessage: String {
        switch self {
        case .offline:
            "You appear to be offline."
        case .server:
            "The settings service is temporarily unavailable."
        case .rateLimited:
            "Settings are being updated too quickly."
        case .storageUnavailable:
            "Local settings storage is temporarily unavailable."
        case .unsupportedFormat:
            "Saved settings use an unsupported format. Use a compatible app version before changing them."
        case .unknown:
            "The change could not be stored."
        }
    }
}

enum SettingsSaveRecovery: Equatable, Sendable {
    case retryOrRevert
    case retryOnly(families: Set<SettingsPreferenceFamily>)
}

enum SettingsSaveState: Equatable, Sendable {
    case idle
    case saving(
        anchorFamily: SettingsPreferenceFamily,
        unresolvedFamilies: Set<SettingsPreferenceFamily>,
        attempted: StudySettingsSnapshot
    )
    case failed(
        anchorFamily: SettingsPreferenceFamily,
        unresolvedFamilies: Set<SettingsPreferenceFamily>,
        attempted: StudySettingsSnapshot,
        lastSuccessful: StudySettingsSnapshot,
        failure: SettingsPersistenceFailure,
        recovery: SettingsSaveRecovery
    )
}

protocol SettingsSyncFreshnessClock: Sendable {
    func currentDate() -> Date
}

struct SystemSettingsSyncFreshnessClock: SettingsSyncFreshnessClock {
    func currentDate() -> Date {
        Date()
    }
}

enum SettingsSyncDataScope: Equatable, Sendable {
    case coreAccountData

    var detail: String {
        switch self {
        case .coreAccountData:
            "Covers the signed-in account, subjects, and assignments saved by the app."
        }
    }
}

struct SettingsSyncAccountContext: Equatable, Sendable {
    let namespace: String
    let dataScope: SettingsSyncDataScope

    fileprivate var hasUsableNamespace: Bool {
        !namespace.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}


enum SettingsSyncRetainedData: Equatable, Sendable {
    case none
    case usable(lastSuccessfulSyncAt: Date)
}

/// Authoritative account-scoped sync state supplied by the root sync owner.
///
/// The source must emit `.synchronized` or usable retained data only after it verifies that the
/// cache manifest is complete, readable, and belongs to `context.namespace`.
enum SettingsSyncFreshnessSourceState: Equatable, Sendable {
    case neverSynced(context: SettingsSyncAccountContext)
    case synchronized(context: SettingsSyncAccountContext, successfulSyncAt: Date)
    case failedLastAttempt(
        context: SettingsSyncAccountContext,
        failure: SettingsSyncAttemptFailure,
        retainedData: SettingsSyncRetainedData
    )
}

enum SettingsSyncFreshnessState: Equatable, Sendable {
    case neverSynced
    case fresh
    case staleButUsable
    case failedLastAttempt
}

struct SettingsSyncFreshnessPresentation: Equatable, Sendable {
    let state: SettingsSyncFreshnessState
    /// Opaque isolation key for tests and root reconciliation. This value must never be displayed.
    let accountNamespace: String
    let title: String
    let detail: String
    let lastSuccessfulSyncAt: Date?
    let dataScopeDetail: String
    let recoveryDetail: String

    var allowsSyncRetry: Bool {
        state != .fresh
    }
}

@MainActor
final class SettingsSyncRetryCoordinator: ObservableObject {
    @Published private(set) var isRetrying = false

    func retry(using action: @escaping @MainActor () async -> Void) async {
        guard !isRetrying else { return }
        isRetrying = true
        defer { isRetrying = false }
        await action()
    }
}

enum SettingsSyncFreshnessPolicy {
    /// Data is fresh strictly before 24 hours. The exact 24-hour boundary is stale-but-usable.
    static let freshnessInterval: TimeInterval = 24 * 60 * 60

    static func presentation(
        for sourceState: SettingsSyncFreshnessSourceState,
        referenceDate: Date
    ) -> SettingsSyncFreshnessPresentation? {
        switch sourceState {
        case let .neverSynced(context):
            guard context.hasUsableNamespace else { return nil }
            return SettingsSyncFreshnessPresentation(
                state: .neverSynced,
                accountNamespace: context.namespace,
                title: "Not synced yet",
                detail: "This account has no successful app sync.",
                lastSuccessfulSyncAt: nil,
                dataScopeDetail: context.dataScope.detail,
                recoveryDetail: "Use Retry Sync when a connection is available."
            )
        case let .synchronized(context, successfulSyncAt):
            guard context.hasUsableNamespace else { return nil }
            let age = referenceDate.timeIntervalSince(successfulSyncAt)
            if age >= 0, age < freshnessInterval {
                return SettingsSyncFreshnessPresentation(
                    state: .fresh,
                    accountNamespace: context.namespace,
                    title: "Data synced recently",
                    detail: "The verified saved data for this account is less than 24 hours old.",
                    lastSuccessfulSyncAt: successfulSyncAt,
                    dataScopeDetail: context.dataScope.detail,
                    recoveryDetail: ""
                )
            }

            let detail = age < 0
                ? "The device clock is earlier than the last successful sync, so freshness cannot be confirmed. Saved data remains usable."
                : "The verified saved data is 24 hours old or older. It remains usable, but it may be out of date."
            return SettingsSyncFreshnessPresentation(
                state: .staleButUsable,
                accountNamespace: context.namespace,
                title: "Older data available",
                detail: detail,
                lastSuccessfulSyncAt: successfulSyncAt,
                dataScopeDetail: context.dataScope.detail,
                recoveryDetail: "Use Retry Sync when a connection is available."
            )
        case let .failedLastAttempt(context, failure, retainedData):
            guard context.hasUsableNamespace else { return nil }
            let retainedDetail: String
            let lastSuccessfulSyncAt: Date?
            switch retainedData {
            case .none:
                retainedDetail = "No verified saved data is available."
                lastSuccessfulSyncAt = nil
            case let .usable(date):
                retainedDetail = "Saved data from the last successful sync remains usable, but it may be out of date."
                lastSuccessfulSyncAt = date
            }
            return SettingsSyncFreshnessPresentation(
                state: .failedLastAttempt,
                accountNamespace: context.namespace,
                title: "Last sync failed",
                detail: "\(failure.detail) \(retainedDetail)",
                lastSuccessfulSyncAt: lastSuccessfulSyncAt,
                dataScopeDetail: context.dataScope.detail,
                recoveryDetail: "Use Retry Sync when a connection is available."
            )
        }
    }
}

enum WaniKaniEntitlementKind: Equatable, Sendable {
    case free
    case recurring
    case lifetime

    init(_ type: SubscriptionType) {
        switch type {
        case .free:
            self = .free
        case .recurring:
            self = .recurring
        case .lifetime:
            self = .lifetime
        }
    }
}

struct WaniKaniEntitlementSnapshot: Equatable, Sendable {
    let isActive: Bool
    let kind: WaniKaniEntitlementKind
    let maxLevelGranted: Int

    init(
        isActive: Bool,
        kind: WaniKaniEntitlementKind,
        maxLevelGranted: Int
    ) {
        self.isActive = isActive
        self.kind = kind
        self.maxLevelGranted = maxLevelGranted
    }

    init(subscription: WaniKaniCore.Subscription) {
        self.init(
            isActive: subscription.active,
            kind: WaniKaniEntitlementKind(subscription.type),
            maxLevelGranted: subscription.maxLevelGranted
        )
    }
}

enum WaniKaniEntitlementSourceState: Equatable, Sendable {
    case unavailable
    case stale
    case current(WaniKaniEntitlementSnapshot)
}

enum WaniKaniAccountAccessState: Equatable, Sendable {
    case free
    case activePremium
    case stale
    case unavailable
}

struct WaniKaniAccessInformation: Equatable, Sendable {
    let state: WaniKaniAccountAccessState

    let freeRange = "Levels 1–3"
    let freeDetail = "Available without a paid subscription."
    let premiumRange = "Levels 4–60"
    let premiumDetail = "Requires active premium access."

    var statusTitle: String {
        switch state {
        case .free:
            "Free access"
        case .activePremium:
            "Premium active"
        case .stale:
            "Access information may be stale"
        case .unavailable:
            "Access unavailable"
        }
    }

    var statusDetail: String {
        switch state {
        case .free:
            "This account currently has access to levels 1–3."
        case .activePremium:
            "This account currently has premium access to levels 4–60."
        case .stale:
            "Saved access information may be out of date because a current account synchronization has not been confirmed."
        case .unavailable:
            "Current authoritative access information is unavailable. No access level is being inferred."
        }
    }

    var statusSystemImage: String {
        switch state {
        case .free:
            "lock.open.fill"
        case .activePremium:
            "checkmark.seal.fill"
        case .stale:
            "clock.badge.exclamationmark"
        case .unavailable:
            "questionmark.circle.fill"
        }
    }
}

enum WaniKaniEntitlementAccessPolicy {
    static func resolve(
        _ sourceState: WaniKaniEntitlementSourceState
    ) -> WaniKaniAccessInformation {
        let state: WaniKaniAccountAccessState
        switch sourceState {
        case .unavailable:
            state = .unavailable
        case .stale:
            state = .stale
        case .current(let snapshot):
            if snapshot.maxLevelGranted == 3,
               snapshot.kind == .free || !snapshot.isActive {
                state = .free
            } else if snapshot.maxLevelGranted == 60,
                      snapshot.isActive,
                      snapshot.kind == .recurring || snapshot.kind == .lifetime {
                state = .activePremium
            } else {
                // Access data that contradicts the documented free/premium boundaries must not
                // be converted into a user-facing entitlement claim.
                state = .unavailable
            }
        }
        return WaniKaniAccessInformation(state: state)
    }
}

/// Loads and atomically replaces the complete native study-settings snapshot.
///
/// Conforming stores must leave their durable snapshot unchanged whenever load or save throws.
/// A successful save must make the entire supplied snapshot durable as one logical transaction.
protocol SettingsPersistenceProtocol: Sendable {
    func loadStudySettings() async throws -> StudySettingsSnapshot
    func saveStudySettings(_ settings: StudySettingsSnapshot) async throws
}

/// Marker used by the root isolation audit to prove fixture mode did not receive a production
/// settings store. Conformance is intentionally limited to run-scoped, deny-all fixture stores.
protocol FixtureIsolatedSettingsPersistenceProtocol: SettingsPersistenceProtocol {}

/// Temporary compatibility for the legacy nonthrowing repository contract.
///
/// This adapter cannot surface production persistence failures or prove atomic rollback. Root/Core
/// must supply a real `SettingsPersistenceProtocol` store before production recovery is verified.
private struct NonFailingSettingsRepositoryCompatibilityAdapter: SettingsPersistenceProtocol {
    let repository: any SettingsRepositoryProtocol

    func loadStudySettings() async throws -> StudySettingsSnapshot {
        await repository.loadStudySettings()
    }

    func saveStudySettings(_ settings: StudySettingsSnapshot) async throws {
        await repository.saveStudySettings(settings)
    }
}

@MainActor
protocol NotificationPermissionManaging {
    func currentState() async -> NotificationPermissionState
    func requestAuthorization() async throws -> Bool
    func cancelAllNotifications()
}

@MainActor
final class SystemNotificationPermissionManager: NotificationPermissionManaging {
    private let manager: NotificationManager

    init(manager: NotificationManager = NotificationManager()) {
        self.manager = manager
    }

    func currentState() async -> NotificationPermissionState {
        switch await manager.getAuthorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            .authorized
        case .denied:
            .denied
        case .notDetermined:
            .notRequested
        @unknown default:
            .denied
        }
    }

    func requestAuthorization() async throws -> Bool {
        try await manager.requestAuthorization()
    }

    func cancelAllNotifications() {
        manager.cancelAllNotifications()
    }
}

enum HelpKnowledgeCategory: String, CaseIterable, Identifiable, Sendable {
    case gettingStarted
    case accountAndMembership
    case paymentAndBilling
    case wanikani
    case japanese
    case apiAndThirdPartyApps
    case widgets

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gettingStarted: "Getting Started"
        case .accountAndMembership: "Account & Membership"
        case .paymentAndBilling: "Payment & Billing"
        case .wanikani: "WaniKani"
        case .japanese: "Japanese"
        case .apiAndThirdPartyApps: "API & Third–Party Apps"
        case .widgets: "Widgets"
        }
    }

    var destination: HelpOfficialDestination {
        switch self {
        case .gettingStarted: .gettingStartedCategory
        case .accountAndMembership: .accountCategory
        case .paymentAndBilling: .billingCategory
        case .wanikani: .wanikaniCategory
        case .japanese: .japaneseCategory
        case .apiAndThirdPartyApps: .appsCategory
        case .widgets: .widgetsCategory
        }
    }
}

enum HelpMethodConcept: String, CaseIterable, Identifiable, Sendable {
    case mnemonics
    case radicals
    case kanji
    case vocabulary
    case lessonsAndReviews
    case spacedRepetitionSystem

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mnemonics: "Mnemonics"
        case .radicals: "Radicals"
        case .kanji: "Kanji"
        case .vocabulary: "Vocabulary"
        case .lessonsAndReviews: "Lessons & Reviews"
        case .spacedRepetitionSystem: "Spaced Repetition System"
        }
    }

    var explanation: String {
        switch self {
        case .mnemonics:
            "Short stories create memorable hooks for meanings and readings."
        case .radicals:
            "Simple components become the building blocks for kanji stories."
        case .kanji:
            "Radical knowledge supports learning each kanji’s meaning and reading."
        case .vocabulary:
            "Known kanji make vocabulary meanings and readings easier to connect."
        case .lessonsAndReviews:
            "Lessons introduce material; typed Reviews practice recall every day."
        case .spacedRepetitionSystem:
            "Correct recall lengthens the interval, while mistakes return sooner."
        }
    }

    var position: Int {
        (Self.allCases.firstIndex(of: self) ?? 0) + 1
    }
}

enum HelpOfficialDestination: String, CaseIterable, Hashable, Sendable {
    case publicSignup
    case publicTofugu
    case knowledgeGuide
    case methodGuide
    case support
    case gettingStartedCategory
    case accountCategory
    case billingCategory
    case wanikaniCategory
    case japaneseCategory
    case appsCategory
    case widgetsCategory
    case firstLessons
    case firstReviews
    case changeEmail
    case freeGuide
    case websiteAppSettings
    case audioGuide
    case readingsAndMeanings
    case iosAppGuide
    case extraStudyGuide
    case heatMapGuide
    case serviceStatus
    case incidentHistory
    case incidentFeed
    case knowledgeSource
    case knowledgeSocial
    case knowledgeFeed

    var title: String {
        switch self {
        case .publicSignup: "Join Us"
        case .publicTofugu: "Tofugu"
        case .knowledgeGuide: "Complete Knowledge Guide"
        case .methodGuide: "What is WaniKani?"
        case .support: "Chat with Us"
        case .gettingStartedCategory: "Browse Getting Started"
        case .accountCategory: "Browse Account & Membership"
        case .billingCategory: "Browse Payment & Billing"
        case .wanikaniCategory: "Browse WaniKani"
        case .japaneseCategory: "Browse Japanese"
        case .appsCategory: "Browse API & Third–Party Apps"
        case .widgetsCategory: "Browse Widgets"
        case .firstLessons: "Doing Your First Lessons"
        case .firstReviews: "Doing Your First Reviews"
        case .changeEmail: "Change My Email"
        case .freeGuide: "Is WaniKani Free?"
        case .websiteAppSettings: "App Settings"
        case .audioGuide: "Audio"
        case .readingsAndMeanings: "Readings vs Meanings"
        case .iosAppGuide: "Third-Party iOS Apps"
        case .extraStudyGuide: "Extra Study"
        case .heatMapGuide: "Heat Map"
        case .serviceStatus: "Live Service Status"
        case .incidentHistory: "Incident History"
        case .incidentFeed: "Incident History Feed"
        case .knowledgeSource: "Knowledge Source on GitHub"
        case .knowledgeSocial: "WaniKani on X / Twitter"
        case .knowledgeFeed: "Knowledge RSS Feed"
        }
    }

    var detail: String {
        switch self {
        case .publicSignup:
            "Create a new WaniKani account on the official website. Account creation stays outside this app."
        case .publicTofugu:
            "Visit Tofugu, the company that created WaniKani."
        case .knowledgeGuide:
            "Search and browse the complete official Knowledge site."
        case .methodGuide:
            "Read WaniKani’s complete explanation of its learning method."
        case .support:
            "Open the Knowledge Guide, then choose Chat with Us. No conversation starts automatically; anything you enter there goes to WaniKani support."
        case .serviceStatus:
            "See the current official system status, response time, and uptime in your browser."
        case .incidentHistory:
            "Read the official month-by-month incident and maintenance history."
        case .incidentFeed:
            "Open the official Atom feed. Your feed reader decides whether to subscribe."
        case .knowledgeSource:
            "View the public Knowledge base source repository."
        case .knowledgeSocial:
            "Open the official WaniKani social profile."
        case .knowledgeFeed:
            "Open the official Knowledge RSS feed. Your feed reader decides whether to subscribe."
        default:
            "Open this official WaniKani Knowledge page in your browser."
        }
    }

    var systemImage: String {
        switch self {
        case .publicSignup: "person.badge.plus"
        case .publicTofugu: "building.2.fill"
        case .support: "message.fill"
        case .serviceStatus: "checkmark.circle.fill"
        case .incidentHistory: "clock.arrow.circlepath"
        case .incidentFeed, .knowledgeFeed: "dot.radiowaves.left.and.right"
        case .knowledgeSource: "chevron.left.forwardslash.chevron.right"
        case .knowledgeSocial: "bubble.left.and.bubble.right.fill"
        case .methodGuide: "brain.head.profile"
        default: "book.closed.fill"
        }
    }

    var accessibilityIdentifier: String {
        "help-official-\(rawValue)"
    }

    fileprivate var absoluteURLString: String {
        switch self {
        case .publicSignup:
            "https://www.wanikani.com/signup"
        case .publicTofugu:
            "https://www.tofugu.com/"
        case .knowledgeGuide, .support:
            "https://knowledge.wanikani.com/"
        case .methodGuide:
            "https://knowledge.wanikani.com/getting-started/how-wanikani-works/"
        case .gettingStartedCategory:
            "https://knowledge.wanikani.com/category/getting-started/"
        case .accountCategory:
            "https://knowledge.wanikani.com/category/account-and-membership/"
        case .billingCategory:
            "https://knowledge.wanikani.com/category/payment-and-billing/"
        case .wanikaniCategory:
            "https://knowledge.wanikani.com/category/wanikani/"
        case .japaneseCategory:
            "https://knowledge.wanikani.com/category/japanese/"
        case .appsCategory:
            "https://knowledge.wanikani.com/category/api-and-third-party-apps/"
        case .widgetsCategory:
            "https://knowledge.wanikani.com/category/widgets/"
        case .firstLessons:
            "https://knowledge.wanikani.com/getting-started/first-lessons/"
        case .firstReviews:
            "https://knowledge.wanikani.com/getting-started/first-reviews/"
        case .changeEmail:
            "https://knowledge.wanikani.com/account-and-membership/change-email/"
        case .freeGuide:
            "https://knowledge.wanikani.com/getting-started/payment-and-billing/wanikani/wanikani-free/"
        case .websiteAppSettings:
            "https://knowledge.wanikani.com/wanikani/app-settings/"
        case .audioGuide:
            "https://knowledge.wanikani.com/wanikani/audio/"
        case .readingsAndMeanings:
            "https://knowledge.wanikani.com/wanikani/japanese/readings-vs-meanings/"
        case .iosAppGuide:
            "https://knowledge.wanikani.com/api-and-third-party-apps/ios-app/"
        case .extraStudyGuide:
            "https://knowledge.wanikani.com/widgets/extra-study/"
        case .heatMapGuide:
            "https://knowledge.wanikani.com/widgets/heat-map/"
        case .serviceStatus:
            "https://wanikani-status.com/"
        case .incidentHistory:
            "https://wanikani-status.com/incidents"
        case .incidentFeed:
            "https://wanikani-status.com/incidents.atom"
        case .knowledgeSource:
            "https://github.com/tofugu/wanikani-knowledgebase"
        case .knowledgeSocial:
            "https://twitter.com/wanikaniapp"
        case .knowledgeFeed:
            "https://knowledge.wanikani.com/feed.xml"
        }
    }
}

enum HelpPublicFooterRoute: Equatable, Sendable {
    case official(HelpOfficialDestination)
    case nativeAPITokenAuthentication
}

enum HelpPublicFooterAction: String, CaseIterable, Equatable, Identifiable, Sendable {
    case joinUs
    case existingUserSignIn
    case tofugu

    var id: String { rawValue }

    var title: String {
        switch self {
        case .joinUs: "Join Us"
        case .existingUserSignIn: "Sign In — Existing Account"
        case .tofugu: "Tofugu"
        }
    }

    var detail: String {
        switch self {
        case .joinUs:
            "Create a new WaniKani account on the official website."
        case .existingUserSignIn:
            "Use an API token to connect Imiyomi. Sign in only on the official WaniKani website."
        case .tofugu:
            "Visit the company that created WaniKani."
        }
    }

    var route: HelpPublicFooterRoute {
        switch self {
        case .joinUs: .official(.publicSignup)
        case .existingUserSignIn: .nativeAPITokenAuthentication
        case .tofugu: .official(.publicTofugu)
        }
    }

    var accessibilityIdentifier: String {
        "help-public-footer-\(rawValue)"
    }
}

enum HelpPublicFooterAttribution {
    static let relationship = "WaniKani study content"
    static let copyright = "Study content comes from the WaniKani API, provided by Tofugu LLC."
}

enum HelpSupportResponsibility: String, CaseIterable, Identifiable, Sendable {
    case appClient
    case wanikaniAccountOrService

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appClient: "Imiyomi"
        case .wanikaniAccountOrService: "WaniKani"
        }
    }

    var guidance: String {
        switch self {
        case .appClient:
            "Contact the Imiyomi developer for app questions and bug reports."
        case .wanikaniAccountOrService:
            "Account or service questions belong with official WaniKani support."
        }
    }

    var systemImage: String {
        switch self {
        case .appClient: "hammer.fill"
        case .wanikaniAccountOrService: "message.fill"
        }
    }

    var officialDestination: HelpOfficialDestination? {
        switch self {
        case .appClient: nil
        case .wanikaniAccountOrService: .support
        }
    }
}

struct HelpKnowledgeArticle: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let category: HelpKnowledgeCategory
    let summary: String
    let keywords: [String]
    let destination: HelpOfficialDestination

    fileprivate var searchableText: String {
        ([title, category.displayName, summary] + keywords).joined(separator: " ")
    }
}

enum HelpKnowledgeSearchState: Equatable, Sendable {
    case browsing
    case results(query: String, count: Int)
    case noResults(query: String)
}

enum HelpOfficialLinkPolicy {
    static func url(for destination: HelpOfficialDestination) -> URL? {
        URL(string: destination.absoluteURLString)
    }

    static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              url.user == nil,
              url.password == nil,
              url.port == nil,
              url.query == nil,
              url.fragment == nil else {
            return false
        }

        return HelpOfficialDestination.allCases
            .compactMap(Self.url(for:))
            .contains(url)
    }
}

enum HelpSystemActionPolicy: Equatable, Sendable {
    case allowed
    case fixtureBlocked

    static func resolved(
        arguments: [String],
        environment: [String: String]
    ) -> HelpSystemActionPolicy {
        NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .allowAll
            ? .allowed
            : .fixtureBlocked
    }

    static var currentProcess: HelpSystemActionPolicy {
        resolved(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
    }
}

struct HelpShareRequest: Identifiable, Equatable, Sendable {
    let title: String
    let message: String
    let url: URL

    var id: String { url.absoluteString }

    static func methodGuide() -> HelpShareRequest? {
        guard let url = HelpOfficialLinkPolicy.url(for: .methodGuide) else { return nil }
        return HelpShareRequest(
            title: "How WaniKani Works",
            message: "Official WaniKani learning-method guide",
            url: url
        )
    }
}

enum HelpSharePreparation: Equatable, Sendable {
    case present(HelpShareRequest)
    case recordedInFixture(HelpShareRequest)
    case rejected
}

@MainActor
protocol HelpShareRecording: AnyObject {
    func record(_ request: HelpShareRequest)
}

@MainActor
final class HelpInMemoryShareRecorder: HelpShareRecording {
    private(set) var requests: [HelpShareRequest] = []

    func record(_ request: HelpShareRequest) {
        requests.append(request)
    }
}

@MainActor
enum HelpShareBoundary {
    static func prepare(
        request: HelpShareRequest,
        systemActionPolicy: HelpSystemActionPolicy,
        recorder: any HelpShareRecording
    ) -> HelpSharePreparation {
        guard request.url == HelpOfficialLinkPolicy.url(for: .methodGuide),
              HelpOfficialLinkPolicy.isAllowed(request.url) else {
            return .rejected
        }
        guard systemActionPolicy == .allowed else {
            recorder.record(request)
            return .recordedInFixture(request)
        }
        return .present(request)
    }
}

enum HelpOfficialHandoffFailure: Equatable, Sendable {
    case policyRejected
    case unavailable
}

enum HelpOfficialHandoffState: Equatable, Sendable {
    case idle
    case opening(HelpOfficialDestination)
    case failed(HelpOfficialDestination, HelpOfficialHandoffFailure)

    var isOpening: Bool {
        if case .opening = self { return true }
        return false
    }

    var isFailure: Bool {
        if case .failed = self { return true }
        return false
    }

    var failureTitle: String? {
        guard case .failed(let destination, _) = self else { return nil }
        return "Couldn’t Open \(destination.title)"
    }

    var failureMessage: String? {
        guard case .failed(let destination, let failure) = self else { return nil }
        switch failure {
        case .policyRejected:
            return "This destination was blocked because it is not an exact approved address."
        case .unavailable:
            return "Your device could not open \(destination.title). Try again or cancel."
        }
    }
}

struct HelpOfficialHandoffTransition: Equatable, Sendable {
    let state: HelpOfficialHandoffState
    let urlToOpen: URL?
}

struct HelpOfficialHandoffRequest: Equatable, Sendable {
    let destination: HelpOfficialDestination
    let url: URL
}

enum HelpOfficialHandoffPreparation: Equatable, Sendable {
    case requestOpen(HelpOfficialHandoffRequest)
    case recordedInFixture(HelpOfficialHandoffRequest)
    case unavailableInFixture(HelpOfficialHandoffRequest)
    case rejected
}

enum HelpFixtureHandoffDisposition: Equatable, Sendable {
    case handled
    case discarded
    case rejected

    static func resolved(arguments: [String]) -> HelpFixtureHandoffDisposition {
        let isDiscarded = arguments.contains("-FixtureExternalHandoffDiscarded")
        let isRejected = arguments.contains("-FixtureExternalHandoffRejected")
        precondition(
            !(isDiscarded && isRejected),
            "Fixture Help handoff can be discarded or rejected, not both."
        )
        if isRejected { return .rejected }
        if isDiscarded { return .discarded }
        return .handled
    }

    static var currentProcess: HelpFixtureHandoffDisposition {
        resolved(arguments: ProcessInfo.processInfo.arguments)
    }
}

@MainActor
protocol HelpOfficialHandoffRecording: AnyObject {
    func record(_ request: HelpOfficialHandoffRequest)
}

@MainActor
final class HelpInMemoryHandoffRecorder: HelpOfficialHandoffRecording {
    private(set) var requests: [HelpOfficialHandoffRequest] = []

    func record(_ request: HelpOfficialHandoffRequest) {
        requests.append(request)
    }
}

@MainActor
enum HelpOfficialHandoffBoundary {
    static func prepare(
        request: HelpOfficialHandoffRequest,
        systemActionPolicy: HelpSystemActionPolicy,
        fixtureDisposition: HelpFixtureHandoffDisposition = .currentProcess,
        recorder: any HelpOfficialHandoffRecording
    ) -> HelpOfficialHandoffPreparation {
        guard request.url == HelpOfficialLinkPolicy.url(for: request.destination),
              HelpOfficialLinkPolicy.isAllowed(request.url) else {
            return .rejected
        }

        guard systemActionPolicy == .allowed else {
            switch fixtureDisposition {
            case .handled:
                recorder.record(request)
                return .recordedInFixture(request)
            case .discarded:
                recorder.record(request)
                return .unavailableInFixture(request)
            case .rejected:
                return .rejected
            }
        }

        return .requestOpen(request)
    }
}

enum HelpOfficialHandoffFlow {
    static func begin(
        destination: HelpOfficialDestination,
        currentState: HelpOfficialHandoffState,
        candidateURL: URL?
    ) -> HelpOfficialHandoffTransition {
        guard !currentState.isOpening else {
            return HelpOfficialHandoffTransition(state: currentState, urlToOpen: nil)
        }
        guard let candidateURL,
              candidateURL == HelpOfficialLinkPolicy.url(for: destination),
              HelpOfficialLinkPolicy.isAllowed(candidateURL) else {
            return HelpOfficialHandoffTransition(
                state: .failed(destination, .policyRejected),
                urlToOpen: nil
            )
        }
        return HelpOfficialHandoffTransition(
            state: .opening(destination),
            urlToOpen: candidateURL
        )
    }

    static func complete(
        destination: HelpOfficialDestination,
        accepted: Bool,
        currentState: HelpOfficialHandoffState
    ) -> HelpOfficialHandoffState {
        guard currentState == .opening(destination) else { return currentState }
        return accepted ? .idle : .failed(destination, .unavailable)
    }

    static func cancel(
        destination: HelpOfficialDestination,
        currentState: HelpOfficialHandoffState
    ) -> HelpOfficialHandoffState {
        switch currentState {
        case .idle:
            return .idle
        case .opening(let activeDestination), .failed(let activeDestination, _):
            return activeDestination == destination ? .idle : currentState
        }
    }
}

@MainActor
final class HelpKnowledgeViewModel: ObservableObject {
    @Published var query = ""

    let articles: [HelpKnowledgeArticle]

    init(articles: [HelpKnowledgeArticle]? = nil) {
        self.articles = articles ?? Self.defaultArticles
    }

    var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasSearchInput: Bool {
        !query.isEmpty
    }

    var searchResults: [HelpKnowledgeArticle] {
        guard !trimmedQuery.isEmpty else { return [] }
        return articles.filter { article in
            article.searchableText.range(
                of: trimmedQuery,
                options: [.caseInsensitive, .diacriticInsensitive]
            ) != nil
        }
    }

    var searchState: HelpKnowledgeSearchState {
        guard !trimmedQuery.isEmpty else { return .browsing }
        if searchResults.isEmpty {
            return .noResults(query: trimmedQuery)
        }
        return .results(query: trimmedQuery, count: searchResults.count)
    }

    func articles(in category: HelpKnowledgeCategory) -> [HelpKnowledgeArticle] {
        articles.filter { $0.category == category }
    }

    func clearSearch() {
        query = ""
    }

    static let defaultArticles: [HelpKnowledgeArticle] = [
        HelpKnowledgeArticle(
            id: "how-wanikani-works",
            title: "What is WaniKani?",
            category: .gettingStarted,
            summary: "Lessons, Reviews, mnemonics, radicals, kanji, vocabulary, and spaced repetition.",
            keywords: ["method", "srs", "onboarding", "daily"],
            destination: .methodGuide
        ),
        HelpKnowledgeArticle(
            id: "first-lessons",
            title: "Doing Your First Lessons",
            category: .gettingStarted,
            summary: "Learn how the lesson study and quiz flow works.",
            keywords: ["lesson", "quiz", "radical", "kanji", "vocabulary"],
            destination: .firstLessons
        ),
        HelpKnowledgeArticle(
            id: "first-reviews",
            title: "Doing Your First Reviews",
            category: .gettingStarted,
            summary: "Learn how typed review answers and the review queue work.",
            keywords: ["review", "answer", "queue"],
            destination: .firstReviews
        ),
        HelpKnowledgeArticle(
            id: "change-email",
            title: "Change My Email",
            category: .accountAndMembership,
            summary: "The website sends subscription information and review notifications to this address.",
            keywords: ["notifications", "email", "subscription"],
            destination: .changeEmail
        ),
        HelpKnowledgeArticle(
            id: "free-guide",
            title: "Is WaniKani Free?",
            category: .paymentAndBilling,
            summary: "Read the official explanation of free levels and subscription access.",
            keywords: ["free", "payment", "billing", "subscription"],
            destination: .freeGuide
        ),
        HelpKnowledgeArticle(
            id: "app-settings",
            title: "App Settings",
            category: .wanikani,
            summary: "Review official lesson, review, ordering, and audio preferences.",
            keywords: ["settings", "lesson batch", "autoplay", "ordering"],
            destination: .websiteAppSettings
        ),
        HelpKnowledgeArticle(
            id: "audio",
            title: "Audio",
            category: .wanikani,
            summary: "Read how pronunciation audio and voice preferences work.",
            keywords: ["audio", "voice", "pronunciation", "autoplay"],
            destination: .audioGuide
        ),
        HelpKnowledgeArticle(
            id: "readings-meanings",
            title: "Readings vs Meanings",
            category: .japanese,
            summary: "Learn when to enter a Japanese reading or an English meaning.",
            keywords: ["reading", "meaning", "onyomi", "kunyomi"],
            destination: .readingsAndMeanings
        ),
        HelpKnowledgeArticle(
            id: "ios-app",
            title: HelpOfficialDestination.iosAppGuide.title,
            category: .apiAndThirdPartyApps,
            summary: "Imiyomi is an unofficial client. Find out who handles app and account questions.",
            keywords: ["api", "third party", "iphone", "ios", "the wanikani ios app"],
            destination: .iosAppGuide
        ),
        HelpKnowledgeArticle(
            id: "extra-study",
            title: "Extra Study",
            category: .widgets,
            summary: "Practice recent lessons, mistakes, or burned items without changing SRS.",
            keywords: ["practice", "recent mistakes", "burned"],
            destination: .extraStudyGuide
        ),
        HelpKnowledgeArticle(
            id: "heat-map",
            title: "Heat Map",
            category: .widgets,
            summary: "Read the official explanation of the dashboard activity heat map.",
            keywords: ["progress", "activity", "dashboard"],
            destination: .heatMapGuide
        )
    ]
}

@MainActor
final class SettingsHubViewModel: ObservableObject {
    @Published private(set) var pronunciationVoicePreference: PronunciationVoicePreference = .preferMasculine
    @Published private(set) var autoplayAudio = false
    @Published private(set) var lessonAudioAutoplay = false
    @Published private(set) var reviewAudioAutoplay = false
    @Published private(set) var extraStudyAudioAutoplay = false
    @Published private(set) var lessonBatchSize = 5
    @Published private(set) var maximumDailyLessons = 15
    @Published private(set) var interleaveAdvancedLessons = true
    @Published private(set) var reviewSRSUpdateIndicator = true
    @Published private(set) var reviewPresentationOrder: ReviewPresentationOrder = .shuffled
    @Published private(set) var reviewPromptOrder: ReviewPromptOrder = .spaced
    @Published private(set) var notificationsEnabled = false
    @Published private(set) var notificationPermissionState: NotificationPermissionState = .notRequested
    @Published private(set) var notificationErrorMessage: String?
    @Published private(set) var undoButtonEnabled = true
    @Published private(set) var reviewCorrectAnswerVisible = true
    @Published private(set) var reviewAutoAdvance = false
    private(set) var canConfigureReviewAutoAdvance = true
    @Published private(set) var lastSyncDate: Date?
    @Published private(set) var isLoaded = false
    @Published private(set) var loadState: SettingsLoadState = .idle
    @Published private(set) var saveState: SettingsSaveState = .idle
    @Published private(set) var retryLoadIsRunning = false
    @Published private(set) var accessInformation: WaniKaniAccessInformation?
    @Published private(set) var syncFreshnessPresentation: SettingsSyncFreshnessPresentation?

    private struct PendingSave {
        let family: SettingsPreferenceFamily
        let snapshot: StudySettingsSnapshot
        let recovery: SettingsSaveRecovery
        let loadGenerationOwner: UInt?
        let notificationOperationOwner: UInt?
    }

    @Published private(set) var studyReminderConfiguration = StudyReminderConfiguration.defaults
    @Published private(set) var reminderConfigurationErrorMessage: String?
    @Published private(set) var studyReminderStatus: StudyReminderStatus?
    private weak var studyReminders: AppStudyReminders?
    private var reminderOwner: StudyReminderAccount?
    private var reminderStatusObservation: AnyCancellable?

    private let persistence: any SettingsPersistenceProtocol
    private let notificationManager: NotificationPermissionManaging
    private let syncFreshnessClock: any SettingsSyncFreshnessClock
    private var syncFreshnessSourceState: SettingsSyncFreshnessSourceState?
    private var lastSuccessfulSnapshot: StudySettingsSnapshot?
    private var pendingSave: PendingSave?
    private var saveLoopIsRunning = false
    private var inFlightRecovery: SettingsSaveRecovery?
    private var latestLoadGeneration: UInt = 0
    private var latestNotificationPermissionOperationGeneration: UInt = 0
    private var cancelledNotificationPersistenceOwners: Set<UInt> = []
    private var loadReconciliationTask: Task<Void, Never>?

    init(
        repository: SettingsRepositoryProtocol,
        entitlementSourceState: WaniKaniEntitlementSourceState? = nil,
        syncFreshnessSourceState: SettingsSyncFreshnessSourceState? = nil,
        syncFreshnessClock: any SettingsSyncFreshnessClock = SystemSettingsSyncFreshnessClock()
    ) {
        persistence = NonFailingSettingsRepositoryCompatibilityAdapter(repository: repository)
        self.notificationManager = SystemNotificationPermissionManager()
        self.syncFreshnessSourceState = syncFreshnessSourceState
        self.syncFreshnessClock = syncFreshnessClock
        accessInformation = entitlementSourceState.map {
            WaniKaniEntitlementAccessPolicy.resolve($0)
        }
        syncFreshnessPresentation = syncFreshnessSourceState.flatMap {
            SettingsSyncFreshnessPolicy.presentation(
                for: $0,
                referenceDate: syncFreshnessClock.currentDate()
            )
        }
    }

    init(
        repository: SettingsRepositoryProtocol,
        notificationManager: NotificationPermissionManaging,
        entitlementSourceState: WaniKaniEntitlementSourceState? = nil,
        syncFreshnessSourceState: SettingsSyncFreshnessSourceState? = nil,
        syncFreshnessClock: any SettingsSyncFreshnessClock = SystemSettingsSyncFreshnessClock()
    ) {
        persistence = NonFailingSettingsRepositoryCompatibilityAdapter(repository: repository)
        self.notificationManager = notificationManager
        self.syncFreshnessSourceState = syncFreshnessSourceState
        self.syncFreshnessClock = syncFreshnessClock
        accessInformation = entitlementSourceState.map {
            WaniKaniEntitlementAccessPolicy.resolve($0)
        }
        syncFreshnessPresentation = syncFreshnessSourceState.flatMap {
            SettingsSyncFreshnessPolicy.presentation(
                for: $0,
                referenceDate: syncFreshnessClock.currentDate()
            )
        }
    }

    init(
        persistence: any SettingsPersistenceProtocol,
        notificationManager: NotificationPermissionManaging,
        canConfigureReviewAutoAdvance: Bool = true,
        entitlementSourceState: WaniKaniEntitlementSourceState? = nil,
        syncFreshnessSourceState: SettingsSyncFreshnessSourceState? = nil,
        syncFreshnessClock: any SettingsSyncFreshnessClock = SystemSettingsSyncFreshnessClock()
    ) {
        self.persistence = persistence
        self.canConfigureReviewAutoAdvance = canConfigureReviewAutoAdvance
        self.notificationManager = notificationManager
        self.syncFreshnessSourceState = syncFreshnessSourceState
        self.syncFreshnessClock = syncFreshnessClock
        accessInformation = entitlementSourceState.map {
            WaniKaniEntitlementAccessPolicy.resolve($0)
        }
        syncFreshnessPresentation = syncFreshnessSourceState.flatMap {
            SettingsSyncFreshnessPolicy.presentation(
                for: $0,
                referenceDate: syncFreshnessClock.currentDate()
            )
        }
    }

    func connectStudyReminders(_ runtime: AppStudyReminders?) {
        studyReminders = runtime
        reminderOwner = runtime?.currentAccount
        reminderStatusObservation = runtime?.coordinator.$status.sink { [weak self] status in
            guard let self else { return }
            self.studyReminderStatus = status
        }
    }

    var savedStudyReminderConfiguration: StudyReminderConfiguration {
        lastSuccessfulSnapshot?.studyReminderConfiguration ?? .defaults
    }

    func setStudyReminderConfiguration(_ value: StudyReminderConfiguration) async {
        do { try value.validate() } catch {
            reminderConfigurationErrorMessage = "Choose valid local times and a whole minimum count from 1 to 10000."
            return
        }
        reminderConfigurationErrorMessage = nil
        studyReminderConfiguration = value
        await enqueueSave(for: .reminderConfiguration)
    }

    func retryStudyReminders() async {
        guard let runtime = studyReminders, reminderOwner == runtime.currentAccount else { return }
        await runtime.foreground()
    }

    private func cancelReminderEffects() {
        guard let runtime = studyReminders else {
            notificationManager.cancelAllNotifications()
            return
        }
        guard let reminderOwner, reminderOwner == runtime.currentAccount else { return }
        if !notificationsEnabled { runtime.coordinator.beginDisable(for: reminderOwner) } else {
            runtime.coordinator.invalidateStudyData()
        }
    }

    private func reminderPreferenceDidCommit(_ snapshot: StudySettingsSnapshot) async {
        guard let runtime = studyReminders, let reminderOwner,
              reminderOwner == runtime.currentAccount else { return }
        await runtime.coordinator.preferenceDidCommit(enabled: snapshot.notificationsEnabled, for: reminderOwner)
    }

    func updateEntitlementSourceState(_ sourceState: WaniKaniEntitlementSourceState?) {
        let resolved = sourceState.map {
            WaniKaniEntitlementAccessPolicy.resolve($0)
        }
        guard resolved != accessInformation else { return }
        accessInformation = resolved
    }

    func updateSyncFreshnessSourceState(_ sourceState: SettingsSyncFreshnessSourceState?) {
        syncFreshnessSourceState = sourceState
        refreshSyncFreshness()
    }

    func refreshSyncFreshness() {
        syncFreshnessPresentation = syncFreshnessSourceState.flatMap {
            SettingsSyncFreshnessPolicy.presentation(
                for: $0,
                referenceDate: syncFreshnessClock.currentDate()
            )
        }
    }

    func load() async {
        latestLoadGeneration += 1
        let loadGeneration = latestLoadGeneration
        loadReconciliationTask?.cancel()
        loadReconciliationTask = nil
        let previousLoadState = loadState
        let wasLoaded = isLoaded || lastSuccessfulSnapshot != nil
        loadState = .loading
        isLoaded = wasLoaded

        let settings: StudySettingsSnapshot
        do {
            settings = try await persistence.loadStudySettings()
        } catch {
            guard loadGeneration == latestLoadGeneration else { return }
            if error is CancellationError || Task.isCancelled {
                restoreLoadStateAfterCancellation(previousLoadState, wasLoaded: wasLoaded)
                return
            }
            isLoaded = wasLoaded
            loadState = .failed(persistenceFailure(from: error))
            return
        }

        guard loadGeneration == latestLoadGeneration else { return }
        guard !Task.isCancelled else {
            restoreLoadStateAfterCancellation(previousLoadState, wasLoaded: wasLoaded)
            return
        }
        let permissionState = await notificationManager.currentState()
        guard loadGeneration == latestLoadGeneration else { return }
        guard !Task.isCancelled else {
            restoreLoadStateAfterCancellation(previousLoadState, wasLoaded: wasLoaded)
            return
        }

        apply(settings)
        lastSuccessfulSnapshot = settings
        saveState = .idle
        notificationPermissionState = permissionState
        notificationsEnabled = settings.notificationsEnabled
        isLoaded = true
        loadState = .loaded
        if settings.notificationsEnabled && permissionState != .authorized { cancelReminderEffects() }
    }

    func retryLoad() async {
        guard canRetryLoad else { return }
        retryLoadIsRunning = true
        defer { retryLoadIsRunning = false }
        await load()
    }

    var canRetryLoad: Bool {
        guard case .failed = loadState else { return false }
        return !retryLoadIsRunning
    }

    func setAutoplayAudio(_ value: Bool) async {
        await setLessonAudioAutoplay(value)
    }

    func setPronunciationVoicePreference(_ value: PronunciationVoicePreference) async {
        pronunciationVoicePreference = value
        await enqueueSave(for: .pronunciationVoice)
    }

    func setLessonAudioAutoplay(_ value: Bool) async {
        lessonAudioAutoplay = value
        autoplayAudio = value
        await enqueueSave(for: .lessonAudioAutoplay)
    }

    func setReviewAudioAutoplay(_ value: Bool) async {
        reviewAudioAutoplay = value
        await enqueueSave(for: .reviewAudioAutoplay)
    }

    func setExtraStudyAudioAutoplay(_ value: Bool) async {
        extraStudyAudioAutoplay = value
        await enqueueSave(for: .extraStudyAudioAutoplay)
    }

    func setLessonBatchSize(_ value: Int) async {
        lessonBatchSize = min(max(value, 3), 10)
        await enqueueSave(for: .lessonBatchSize)
    }

    func setMaximumDailyLessons(_ value: Int) async {
        maximumDailyLessons = min(max(value, 0), 100)
        await enqueueSave(for: .maximumDailyLessons)
    }

    func setInterleaveAdvancedLessons(_ value: Bool) async {
        interleaveAdvancedLessons = value
        await enqueueSave(for: .interleaveAdvancedLessons)
    }

    func setReviewSRSUpdateIndicator(_ value: Bool) async {
        reviewSRSUpdateIndicator = value
        await enqueueSave(for: .reviewSRSUpdateIndicator)
    }

    func setReviewPresentationOrder(_ value: ReviewPresentationOrder) async {
        reviewPresentationOrder = value
        await enqueueSave(for: .reviewPresentationOrder)
    }

    func setReviewPromptOrder(_ value: ReviewPromptOrder) async {
        reviewPromptOrder = value
        await enqueueSave(for: .reviewPromptOrder)
    }

    func setNotificationsEnabled(_ value: Bool) async {
        latestNotificationPermissionOperationGeneration += 1
        cancelledNotificationPersistenceOwners.removeAll()
        let operationGeneration = latestNotificationPermissionOperationGeneration
        guard ownsNotificationPermissionOperation(operationGeneration) else { return }
        notificationErrorMessage = nil

        guard value else {
            guard ownsNotificationPermissionOperation(operationGeneration) else { return }
            notificationsEnabled = false
            cancelReminderEffects()
            guard ownsNotificationPermissionOperation(operationGeneration) else { return }
            await enqueueSave(
                for: .notifications,
                recovery: .retryOnly(families: [.notifications]),
                notificationOperationOwner: operationGeneration
            )
            return
        }

        switch notificationPermissionState {
        case .authorized:
            notificationsEnabled = true
        case .denied:
            notificationsEnabled = false
        case .notRequested:
            do {
                _ = try await notificationManager.requestAuthorization()
                guard ownsNotificationPermissionOperation(operationGeneration) else { return }
                let refreshedState = await notificationManager.currentState()
                guard ownsNotificationPermissionOperation(operationGeneration) else { return }
                notificationPermissionState = refreshedState
                notificationsEnabled = notificationPermissionState == .authorized
            } catch is CancellationError {
                return
            } catch {
                guard ownsNotificationPermissionOperation(operationGeneration) else { return }
                let refreshedState = await notificationManager.currentState()
                guard ownsNotificationPermissionOperation(operationGeneration) else { return }
                notificationPermissionState = refreshedState
                notificationsEnabled = false
                notificationErrorMessage = "Couldn’t update notification permission. Try again."
            }
        }

        guard ownsNotificationPermissionOperation(operationGeneration) else { return }
        if !notificationsEnabled {
            cancelReminderEffects()
            guard ownsNotificationPermissionOperation(operationGeneration) else { return }
            await enqueueSave(
                for: .notifications,
                recovery: .retryOnly(families: [.notifications]),
                notificationOperationOwner: operationGeneration
            )
            return
        }
        guard ownsNotificationPermissionOperation(operationGeneration) else { return }
        await enqueueSave(
            for: .notifications,
            notificationOperationOwner: operationGeneration
        )
    }

    func refreshNotificationPermission() async {
        latestNotificationPermissionOperationGeneration += 1
        cancelledNotificationPersistenceOwners.removeAll()
        let operationGeneration = latestNotificationPermissionOperationGeneration
        let refreshedState = await notificationManager.currentState()
        guard ownsNotificationPermissionOperation(operationGeneration) else { return }
        notificationPermissionState = refreshedState
        notificationErrorMessage = nil
        if refreshedState != .authorized && notificationsEnabled { cancelReminderEffects() }
        await retryStudyReminders()
    }

    private func ownsNotificationPermissionOperation(_ generation: UInt) -> Bool {
        generation == latestNotificationPermissionOperationGeneration && !Task.isCancelled
    }

    var notificationStatusText: String {
        notificationPermissionState.displayName
    }

    func setUndoButtonEnabled(_ value: Bool) async {
        undoButtonEnabled = value
        await enqueueSave(for: .undoButton)
    }

    func setReviewCorrectAnswerVisible(_ value: Bool) async {
        reviewCorrectAnswerVisible = value
        await enqueueSave(for: .reviewCorrectAnswerVisibility)
    }

    func setReviewAutoAdvance(_ value: Bool) async {
        guard canConfigureReviewAutoAdvance else { return }
        reviewAutoAdvance = value
        await enqueueSave(for: .reviewAutoAdvance)
    }

    var preferenceControlsDisabled: Bool {
        !isLoaded || loadState != .loaded || saveState != .idle
    }

    var showsRetainedLoadStatus: Bool {
        isLoaded && loadState != .loaded
    }

    var isLoadInProgress: Bool {
        loadState == .loading
    }

    var usesFixtureIsolatedPersistence: Bool {
        persistence is any FixtureIsolatedSettingsPersistenceProtocol
    }

    var hasUnsavedPreference: Bool {
        saveState != .idle
    }

    var failedPreferenceFamily: SettingsPreferenceFamily? {
        guard case let .failed(anchorFamily, _, _, _, _, _) = saveState else { return nil }
        return anchorFamily
    }

    var saveFailure: SettingsPersistenceFailure? {
        guard case let .failed(_, _, _, _, failure, _) = saveState else { return nil }
        return failure
    }

    var activeSaveFamily: SettingsPreferenceFamily? {
        switch saveState {
        case .idle:
            nil
        case let .saving(anchorFamily, _, _), let .failed(anchorFamily, _, _, _, _, _):
            anchorFamily
        }
    }

    var unresolvedPreferenceFamilies: Set<SettingsPreferenceFamily> {
        switch saveState {
        case .idle:
            []
        case let .saving(_, unresolvedFamilies, _),
             let .failed(_, unresolvedFamilies, _, _, _, _):
            unresolvedFamilies
        }
    }

    var canRevertFailedSave: Bool {
        guard case let .failed(_, _, _, _, _, recovery) = saveState else { return false }
        return recovery == .retryOrRevert
    }

    var saveStatusTitle: String? {
        switch saveState {
        case .idle:
            nil
        case .saving:
            unresolvedPreferenceFamilies.count == 1
                ? "Saving \(unresolvedFamilyNames.first ?? "preference")…"
                : "Saving \(unresolvedPreferenceFamilies.count) preferences…"
        case .failed:
            unresolvedPreferenceFamilies.count == 1
                ? "\(unresolvedFamilyNames.first ?? "Preference") not saved"
                : "\(unresolvedPreferenceFamilies.count) preferences not saved"
        }
    }

    var saveStatusMessage: String? {
        switch saveState {
        case .idle:
            return nil
        case .saving:
            return unresolvedPreferenceFamilies.count == 1
                ? "This change is not saved yet."
                : "These changes are not saved yet: \(unresolvedFamilyList)."
        case let .failed(anchorFamily, _, _, _, failure, recovery):
            let prefix = "Unsaved preferences: \(unresolvedFamilyList)."
            switch recovery {
            case .retryOrRevert:
                return "\(prefix) \(failure.recoveryMessage) Retry saves all listed preferences. Revert restores only \(anchorFamily.displayName) to its last saved value; other listed drafts stay visible and are saved separately."
            case let .retryOnly(families):
                return "\(prefix) \(failure.recoveryMessage) The safe visible state for \(familyList(for: families)) cannot be reverted. Retry saves all listed preferences."
            }
        }
    }

    var saveFailureMessage: String? {
        guard case .failed = saveState,
              let saveStatusTitle,
              let saveStatusMessage else { return nil }
        return "\(saveStatusTitle). \(saveStatusMessage)"
    }

    func retryFailedSave() async {
        guard case let .failed(anchorFamily, _, attempted, _, _, recovery) = saveState else { return }
        apply(attempted)
        await enqueueSave(for: anchorFamily, snapshot: attempted, recovery: recovery)
    }

    func revertFailedSave() async {
        guard case let .failed(anchorFamily, _, _, lastSuccessful, _, recovery) = saveState,
              recovery == .retryOrRevert else { return }
        pendingSave = nil
        restore(anchorFamily, from: lastSuccessful)
        saveState = .idle

        if anchorFamily == .notifications && notificationsEnabled == false {
            cancelReminderEffects()
        }

        if let remainingFamily = changedFamilies(
            between: currentSnapshot,
            and: lastSuccessful
        ).first {
            await enqueueSave(for: remainingFamily)
        }
    }

    private func enqueueSave(
        for family: SettingsPreferenceFamily,
        snapshot: StudySettingsSnapshot? = nil,
        recovery: SettingsSaveRecovery = .retryOrRevert,
        loadGenerationOwner: UInt? = nil,
        notificationOperationOwner: UInt? = nil
    ) async {
        guard loadOperationMayPublish(loadGenerationOwner) else { return }
        if let notificationOperationOwner {
            guard ownsNotificationPermissionOperation(notificationOperationOwner) else { return }
        }
        let attempted = snapshot ?? currentSnapshot
        let effectiveRecovery = mergedRecovery(
            recovery,
            pendingSave?.recovery,
            inFlightRecovery,
            failedSaveRecovery
        )
        pendingSave = PendingSave(
            family: family,
            snapshot: attempted,
            recovery: effectiveRecovery,
            loadGenerationOwner: loadGenerationOwner,
            notificationOperationOwner: notificationOperationOwner
        )
        saveState = .saving(
            anchorFamily: family,
            unresolvedFamilies: unresolvedFamilies(for: attempted, anchor: family),
            attempted: attempted
        )

        guard saveLoopIsRunning == false else { return }
        saveLoopIsRunning = true
        let saveLoopTaskNotificationOwner = notificationOperationOwner
        defer {
            inFlightRecovery = nil
            saveLoopIsRunning = false
        }

        var finalSaveWasLoadOwned = false
        var finalLoadGenerationOwner: UInt?
        while let nextSave = pendingSave {
            pendingSave = nil
            finalSaveWasLoadOwned = nextSave.loadGenerationOwner != nil
            finalLoadGenerationOwner = nextSave.loadGenerationOwner
            guard saveOwnerMayPublish(nextSave) else {
                continue
            }
            let unresolvedFamilies = unresolvedFamilies(
                for: nextSave.snapshot,
                anchor: nextSave.family
            )
            let effectiveRecovery = normalizedRecovery(
                nextSave.recovery,
                for: unresolvedFamilies
            )
            inFlightRecovery = effectiveRecovery
            saveState = .saving(
                anchorFamily: nextSave.family,
                unresolvedFamilies: unresolvedFamilies,
                attempted: nextSave.snapshot
            )

            do {
                try await persistence.saveStudySettings(nextSave.snapshot)
                recordCancelledSaveLoopOwnerIfNeeded(saveLoopTaskNotificationOwner)
                guard saveOwnerMayPublish(nextSave) else {
                    _ = retainSafeOffCompensationIfNeeded(
                        after: nextSave,
                        staleWriteMayHaveCommitted: true
                    )
                    continue
                }
                lastSuccessfulSnapshot = nextSave.snapshot
                inFlightRecovery = nil
                await reminderPreferenceDidCommit(nextSave.snapshot)
            } catch {
                recordCancelledSaveLoopOwnerIfNeeded(saveLoopTaskNotificationOwner)
                guard saveOwnerMayPublish(nextSave) else {
                    if retainSafeOffCompensationIfNeeded(
                        after: nextSave,
                        staleWriteMayHaveCommitted: false,
                        failure: error
                    ) {
                        return
                    }
                    continue
                }
                inFlightRecovery = nil
                if pendingSave != nil {
                    continue
                }

                saveState = .failed(
                    anchorFamily: nextSave.family,
                    unresolvedFamilies: unresolvedFamilies,
                    attempted: nextSave.snapshot,
                    lastSuccessful: lastSuccessfulSnapshot ?? nextSave.snapshot,
                    failure: persistenceFailure(from: error),
                    recovery: effectiveRecovery
                )
                return
            }
        }

        if finalSaveWasLoadOwned,
           !loadOperationMayPublish(finalLoadGenerationOwner) {
            return
        }
        saveState = .idle
    }

    private func loadOperationMayPublish(_ generationOwner: UInt?) -> Bool {
        guard let generationOwner else { return true }
        return generationOwner == latestLoadGeneration && !Task.isCancelled
    }

    private func saveOwnerMayPublish(_ save: PendingSave) -> Bool {
        saveOwnerMayPublish(
            loadGenerationOwner: save.loadGenerationOwner,
            notificationOperationOwner: save.notificationOperationOwner
        )
    }

    private func saveOwnerMayPublish(
        loadGenerationOwner: UInt?,
        notificationOperationOwner: UInt?
    ) -> Bool {
        guard loadOperationMayPublish(loadGenerationOwner) else { return false }
        guard let notificationOperationOwner else { return true }
        return notificationOperationOwner == latestNotificationPermissionOperationGeneration
            && !cancelledNotificationPersistenceOwners.contains(notificationOperationOwner)
    }

    private func recordCancelledSaveLoopOwnerIfNeeded(_ owner: UInt?) {
        guard Task.isCancelled,
              let owner,
              owner == latestNotificationPermissionOperationGeneration else { return }
        cancelledNotificationPersistenceOwners.insert(owner)
    }

    private func retainSafeOffCompensationIfNeeded(
        after staleSave: PendingSave,
        staleWriteMayHaveCommitted: Bool,
        failure: Error? = nil
    ) -> Bool {
        guard staleSave.notificationOperationOwner != nil else { return false }
        if pendingSave?.notificationOperationOwner != nil { return false }

        if staleSave.snapshot.notificationsEnabled == false,
           let failure,
           pendingSave == nil {
            let safeOffSnapshot = currentSnapshot
            inFlightRecovery = nil
            saveState = .failed(
                anchorFamily: .notifications,
                unresolvedFamilies: unresolvedFamilies(
                    for: safeOffSnapshot,
                    anchor: .notifications
                ),
                attempted: safeOffSnapshot,
                lastSuccessful: lastSuccessfulSnapshot ?? safeOffSnapshot,
                failure: persistenceFailure(from: failure),
                recovery: .retryOnly(families: [.notifications])
            )
            return true
        }

        guard staleSave.snapshot.notificationsEnabled else { return false }

        notificationsEnabled = false
        cancelReminderEffects()

        if let pendingSave {
            self.pendingSave = PendingSave(
                family: pendingSave.family,
                snapshot: currentSnapshot,
                recovery: mergedRecovery(
                    pendingSave.recovery,
                    .retryOnly(families: [.notifications])
                ),
                loadGenerationOwner: pendingSave.loadGenerationOwner,
                notificationOperationOwner: nil
            )
            return false
        }

        guard staleWriteMayHaveCommitted else { return false }

        let safeOffSnapshot = currentSnapshot
        pendingSave = PendingSave(
            family: .notifications,
            snapshot: safeOffSnapshot,
            recovery: .retryOnly(families: [.notifications]),
            loadGenerationOwner: nil,
            notificationOperationOwner: nil
        )
        saveState = .saving(
            anchorFamily: .notifications,
            unresolvedFamilies: unresolvedFamilies(
                for: safeOffSnapshot,
                anchor: .notifications
            ),
            attempted: safeOffSnapshot
        )
        return false
    }

    private var unresolvedFamilyNames: [String] {
        familyNames(for: unresolvedPreferenceFamilies)
    }

    private func familyNames(
        for families: Set<SettingsPreferenceFamily>
    ) -> [String] {
        SettingsPreferenceFamily.allCases.compactMap { family in
            families.contains(family) ? family.displayName : nil
        }
    }

    private var unresolvedFamilyList: String {
        familyList(for: unresolvedPreferenceFamilies)
    }

    private func familyList(
        for families: Set<SettingsPreferenceFamily>
    ) -> String {
        let names = familyNames(for: families)
        switch names.count {
        case 0:
            return "None"
        case 1:
            return names[0]
        case 2:
            return names.joined(separator: " and ")
        default:
            let leadingNames = names.dropLast().joined(separator: ", ")
            return "\(leadingNames), and \(names.last ?? "preference")"
        }
    }

    private func unresolvedFamilies(
        for attempted: StudySettingsSnapshot,
        anchor: SettingsPreferenceFamily
    ) -> Set<SettingsPreferenceFamily> {
        var families = Set(
            changedFamilies(
                between: attempted,
                and: lastSuccessfulSnapshot ?? attempted
            )
        )
        families.insert(anchor)
        return families
    }

    private func mergedRecovery(
        _ recoveries: SettingsSaveRecovery?...
    ) -> SettingsSaveRecovery {
        let retryOnlyFamilies = recoveries.reduce(into: Set<SettingsPreferenceFamily>()) {
            families, recovery in
            guard case let .retryOnly(recoveryFamilies)? = recovery else { return }
            families.formUnion(recoveryFamilies)
        }
        return retryOnlyFamilies.isEmpty
            ? .retryOrRevert
            : .retryOnly(families: retryOnlyFamilies)
    }

    private var failedSaveRecovery: SettingsSaveRecovery? {
        guard case let .failed(_, _, _, _, _, recovery) = saveState else {
            return nil
        }
        return recovery
    }

    private func normalizedRecovery(
        _ recovery: SettingsSaveRecovery,
        for unresolvedFamilies: Set<SettingsPreferenceFamily>
    ) -> SettingsSaveRecovery {
        guard case let .retryOnly(retryOnlyFamilies) = recovery else {
            return .retryOrRevert
        }
        let stillUnresolved = retryOnlyFamilies.intersection(unresolvedFamilies)
        return stillUnresolved.isEmpty
            ? .retryOrRevert
            : .retryOnly(families: stillUnresolved)
    }

    private var currentSnapshot: StudySettingsSnapshot {
        StudySettingsSnapshot(
            pronunciationVoicePreference: pronunciationVoicePreference,
            lessonAudioAutoplay: lessonAudioAutoplay,
            reviewAudioAutoplay: reviewAudioAutoplay,
            extraStudyAudioAutoplay: extraStudyAudioAutoplay,
            lessonBatchSize: lessonBatchSize,
            maximumDailyLessons: maximumDailyLessons,
            interleaveAdvancedLessons: interleaveAdvancedLessons,
            reviewSRSUpdateIndicator: reviewSRSUpdateIndicator,
            reviewPresentationOrder: reviewPresentationOrder,
            reviewPromptOrder: reviewPromptOrder,
            studyReminderConfiguration: studyReminderConfiguration,
            notificationsEnabled: notificationsEnabled,
            undoButtonEnabled: undoButtonEnabled,
            reviewCorrectAnswerVisible: reviewCorrectAnswerVisible,
            reviewAutoAdvance: reviewAutoAdvance,
            lastSyncDate: lastSyncDate
        )
    }

    private func apply(_ settings: StudySettingsSnapshot) {
        pronunciationVoicePreference = settings.pronunciationVoicePreference
        lessonAudioAutoplay = settings.lessonAudioAutoplay
        autoplayAudio = settings.lessonAudioAutoplay
        reviewAudioAutoplay = settings.reviewAudioAutoplay
        extraStudyAudioAutoplay = settings.extraStudyAudioAutoplay
        lessonBatchSize = settings.lessonBatchSize
        maximumDailyLessons = settings.maximumDailyLessons
        interleaveAdvancedLessons = settings.interleaveAdvancedLessons
        reviewSRSUpdateIndicator = settings.reviewSRSUpdateIndicator
        reviewPresentationOrder = settings.reviewPresentationOrder
        reviewPromptOrder = settings.reviewPromptOrder
        studyReminderConfiguration = settings.studyReminderConfiguration
        notificationsEnabled = settings.notificationsEnabled
        undoButtonEnabled = settings.undoButtonEnabled
        reviewCorrectAnswerVisible = settings.reviewCorrectAnswerVisible
        reviewAutoAdvance = settings.reviewAutoAdvance
        lastSyncDate = settings.lastSyncDate
    }

    private func restore(
        _ family: SettingsPreferenceFamily,
        from settings: StudySettingsSnapshot
    ) {
        switch family {
        case .pronunciationVoice:
            pronunciationVoicePreference = settings.pronunciationVoicePreference
        case .lessonAudioAutoplay:
            lessonAudioAutoplay = settings.lessonAudioAutoplay
            autoplayAudio = settings.lessonAudioAutoplay
        case .reviewAudioAutoplay:
            reviewAudioAutoplay = settings.reviewAudioAutoplay
        case .extraStudyAudioAutoplay:
            extraStudyAudioAutoplay = settings.extraStudyAudioAutoplay
        case .lessonBatchSize:
            lessonBatchSize = settings.lessonBatchSize
        case .maximumDailyLessons:
            maximumDailyLessons = settings.maximumDailyLessons
        case .interleaveAdvancedLessons:
            interleaveAdvancedLessons = settings.interleaveAdvancedLessons
        case .reviewSRSUpdateIndicator:
            reviewSRSUpdateIndicator = settings.reviewSRSUpdateIndicator
        case .reviewPresentationOrder:
            reviewPresentationOrder = settings.reviewPresentationOrder
        case .reviewPromptOrder:
            reviewPromptOrder = settings.reviewPromptOrder
        case .notifications:
            notificationsEnabled = settings.notificationsEnabled
        case .reminderConfiguration:
            studyReminderConfiguration = settings.studyReminderConfiguration
        case .undoButton:
            undoButtonEnabled = settings.undoButtonEnabled
        case .reviewCorrectAnswerVisibility:
            reviewCorrectAnswerVisible = settings.reviewCorrectAnswerVisible
        case .reviewAutoAdvance:
            reviewAutoAdvance = settings.reviewAutoAdvance
        }
    }

    private func changedFamilies(
        between draft: StudySettingsSnapshot,
        and durable: StudySettingsSnapshot
    ) -> [SettingsPreferenceFamily] {
        SettingsPreferenceFamily.allCases.filter { family in
            switch family {
            case .pronunciationVoice:
                draft.pronunciationVoicePreference != durable.pronunciationVoicePreference
            case .lessonAudioAutoplay:
                draft.lessonAudioAutoplay != durable.lessonAudioAutoplay
            case .reviewAudioAutoplay:
                draft.reviewAudioAutoplay != durable.reviewAudioAutoplay
            case .extraStudyAudioAutoplay:
                draft.extraStudyAudioAutoplay != durable.extraStudyAudioAutoplay
            case .lessonBatchSize:
                draft.lessonBatchSize != durable.lessonBatchSize
            case .maximumDailyLessons:
                draft.maximumDailyLessons != durable.maximumDailyLessons
            case .interleaveAdvancedLessons:
                draft.interleaveAdvancedLessons != durable.interleaveAdvancedLessons
            case .reviewSRSUpdateIndicator:
                draft.reviewSRSUpdateIndicator != durable.reviewSRSUpdateIndicator
            case .reviewPresentationOrder:
                draft.reviewPresentationOrder != durable.reviewPresentationOrder
            case .reviewPromptOrder:
                draft.reviewPromptOrder != durable.reviewPromptOrder
            case .notifications:
                draft.notificationsEnabled != durable.notificationsEnabled
            case .reminderConfiguration:
                draft.studyReminderConfiguration != durable.studyReminderConfiguration
            case .undoButton:
                draft.undoButtonEnabled != durable.undoButtonEnabled
            case .reviewCorrectAnswerVisibility:
                draft.reviewCorrectAnswerVisible != durable.reviewCorrectAnswerVisible
            case .reviewAutoAdvance:
                draft.reviewAutoAdvance != durable.reviewAutoAdvance
            }
        }
    }

    private func persistenceFailure(from error: any Error) -> SettingsPersistenceFailure {
        if error is StudySettingsCompatibilityError { return .unsupportedFormat }
        return error as? SettingsPersistenceFailure ?? .unknown
    }

    private func restoredLoadStateAfterCancellation(
        _ previousState: SettingsLoadState,
        wasLoaded: Bool
    ) -> SettingsLoadState {
        if wasLoaded {
            if case .failed = previousState {
                return previousState
            }
            return .loaded
        }
        if case .loading = previousState {
            return .idle
        }
        return previousState
    }

    private func restoreLoadStateAfterCancellation(
        _ previousState: SettingsLoadState,
        wasLoaded: Bool
    ) {
        isLoaded = wasLoaded
        loadState = restoredLoadStateAfterCancellation(previousState, wasLoaded: wasLoaded)
    }
}

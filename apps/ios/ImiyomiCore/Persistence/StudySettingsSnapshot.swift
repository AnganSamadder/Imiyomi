import Foundation

/// Preferences that directly shape native lesson and review sessions.
public struct StudySettingsSnapshot: Sendable, Hashable {
    public let pronunciationVoicePreference: PronunciationVoicePreference
    public let lessonAudioAutoplay: Bool
    public let reviewAudioAutoplay: Bool
    public let extraStudyAudioAutoplay: Bool
    public let lessonBatchSize: Int
    public let maximumDailyLessons: Int
    public let interleaveAdvancedLessons: Bool
    public let reviewSRSUpdateIndicator: Bool
    public let reviewPresentationOrder: ReviewPresentationOrder
    public let reviewPromptOrder: ReviewPromptOrder
    public let studyReminderConfiguration: StudyReminderConfiguration
    public let notificationsEnabled: Bool
    public let undoButtonEnabled: Bool
    public let reviewCorrectAnswerVisible: Bool
    public let reviewAutoAdvance: Bool
    public let lastSyncDate: Date?

    public var autoplayAudio: Bool { lessonAudioAutoplay }

    public init(
        pronunciationVoicePreference: PronunciationVoicePreference,
        lessonAudioAutoplay: Bool,
        reviewAudioAutoplay: Bool,
        extraStudyAudioAutoplay: Bool,
        lessonBatchSize: Int,
        maximumDailyLessons: Int = 15,
        interleaveAdvancedLessons: Bool = true,
        reviewSRSUpdateIndicator: Bool = true,
        reviewPresentationOrder: ReviewPresentationOrder = .shuffled,
        reviewPromptOrder: ReviewPromptOrder = .spaced,
        studyReminderConfiguration: StudyReminderConfiguration = .defaults,
        notificationsEnabled: Bool = false,
        undoButtonEnabled: Bool,
        reviewCorrectAnswerVisible: Bool = true,
        reviewAutoAdvance: Bool = false,
        lastSyncDate: Date?
    ) {
        self.pronunciationVoicePreference = pronunciationVoicePreference
        self.lessonAudioAutoplay = lessonAudioAutoplay
        self.reviewAudioAutoplay = reviewAudioAutoplay
        self.extraStudyAudioAutoplay = extraStudyAudioAutoplay
        self.lessonBatchSize = lessonBatchSize
        self.maximumDailyLessons = maximumDailyLessons
        self.interleaveAdvancedLessons = interleaveAdvancedLessons
        self.reviewSRSUpdateIndicator = reviewSRSUpdateIndicator
        self.reviewPresentationOrder = reviewPresentationOrder
        self.reviewPromptOrder = reviewPromptOrder
        self.studyReminderConfiguration = studyReminderConfiguration
        self.notificationsEnabled = notificationsEnabled
        self.undoButtonEnabled = undoButtonEnabled
        self.reviewCorrectAnswerVisible = reviewCorrectAnswerVisible
        self.reviewAutoAdvance = reviewAutoAdvance
        self.lastSyncDate = lastSyncDate
    }

    public init(
        autoplayAudio: Bool,
        lessonBatchSize: Int,
        maximumDailyLessons: Int = 15,
        interleaveAdvancedLessons: Bool = true,
        reviewSRSUpdateIndicator: Bool = true,
        reviewPresentationOrder: ReviewPresentationOrder = .shuffled,
        reviewPromptOrder: ReviewPromptOrder = .spaced,
        studyReminderConfiguration: StudyReminderConfiguration = .defaults,
        notificationsEnabled: Bool = false,
        undoButtonEnabled: Bool,
        reviewCorrectAnswerVisible: Bool = true,
        reviewAutoAdvance: Bool = false,
        lastSyncDate: Date?
    ) {
        self.init(
            pronunciationVoicePreference: .preferMasculine,
            lessonAudioAutoplay: autoplayAudio,
            reviewAudioAutoplay: false,
            extraStudyAudioAutoplay: false,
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
}

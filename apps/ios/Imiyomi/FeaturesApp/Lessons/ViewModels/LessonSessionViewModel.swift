import Foundation
import SwiftUI
import WaniKaniCore

struct LessonContentReplayRequest: Equatable {
    let orderedSubjectIDs: [Int]
    let subjects: [SubjectSnapshot]
    let restoredSubjectID: Int?

    init(
        orderedSubjectIDs: [Int],
        subjects: [SubjectSnapshot],
        restoredSubjectID: Int? = nil
    ) {
        self.orderedSubjectIDs = orderedSubjectIDs
        self.subjects = subjects
        self.restoredSubjectID = restoredSubjectID
    }

    var orderedSubjects: [SubjectSnapshot] {
        let subjectsByID = subjects.reduce(into: [Int: SubjectSnapshot]()) { result, subject in
            if result[subject.id] == nil {
                result[subject.id] = subject
            }
        }
        var seen: Set<Int> = []
        return orderedSubjectIDs.compactMap { subjectID in
            guard seen.insert(subjectID).inserted else { return nil }
            return subjectsByID[subjectID]
        }
    }
}

struct LessonPickerGroup: Identifiable, Equatable {
    let level: Int
    let subjectType: String
    let items: [LessonQueueItemSnapshot]

    var id: String { "\(level)-\(subjectType)" }

    var subjectTypeTitle: String {
        LessonSubjectTypePresentation.groupTitle(for: subjectType)
    }

    var title: String { "Level \(level) \(subjectTypeTitle)" }
}

enum LessonSubjectTypePresentation {
    static func groupTitle(for subjectType: String) -> String {
        switch subjectType {
        case "radical": "Radicals"
        case "kanji": "Kanji"
        case "vocabulary": "Vocabulary"
        case "kana_vocabulary": "Kana Vocabulary"
        default: subjectType.capitalized
        }
    }

    static func itemTitle(for subjectType: String) -> String {
        switch subjectType {
        case "radical": "Radical"
        case "kanji": "Kanji"
        case "vocabulary": "Vocabulary"
        case "kana_vocabulary": "Kana Vocabulary"
        default: subjectType.capitalized
        }
    }
}

struct LessonPickerLevelGroup: Identifiable, Equatable {
    let level: Int
    let subjectGroups: [LessonPickerGroup]

    var id: Int { level }
    var title: String { "Level \(level)" }
    var items: [LessonQueueItemSnapshot] { subjectGroups.flatMap(\.items) }
}

struct LessonPronunciationOption: Identifiable, Equatable {
    let audio: PronunciationAudio
    let ordinal: Int

    var id: String { accessibilityIdentifier }

    var voiceName: String {
        guard let name = nonempty(audio.metadata?.voiceActorName) else {
            return "Pronunciation \(ordinal + 1)"
        }
        return name
    }

    var voiceDescription: String {
        if let description = nonempty(audio.metadata?.voiceDescription) {
            return description
        }
        if let gender = nonempty(audio.metadata?.gender) {
            return "\(gender.capitalized) voice"
        }
        return "Voice details unavailable"
    }

    var accessibilityIdentifier: String {
        let actorID = audio.metadata?.voiceActorID ?? 0
        let sourceID = audio.metadata?.sourceID ?? 0
        if actorID != 0 || sourceID != 0 {
            return "lesson-pronunciation-voice-\(actorID)-source-\(sourceID)"
        }
        return "lesson-pronunciation-audio-\(stableURLFingerprint)"
    }

    var accessibilityValue: String { voiceDescription }

    func actionTitle(isPlaying: Bool) -> String {
        "\(isPlaying ? "Stop" : "Play") \(voiceName)"
    }

    private func nonempty(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    private var stableURLFingerprint: String {
        let fingerprint = audio.url.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { partial, byte in
            (partial ^ UInt64(byte)) &* 1_099_511_628_211
        }
        return String(fingerprint, radix: 16)
    }
}

enum LessonPronunciationAssetPolicy: Equatable, Sendable {
    case production
    case hermeticFixture

    fileprivate func permits(_ rawValue: String) -> Bool {
        guard let url = URL(string: rawValue),
              let scheme = url.scheme?.lowercased() else {
            return false
        }

        switch scheme {
        case "https":
            return url.host?.isEmpty == false && url.path != "/" && !url.path.isEmpty
        case "file":
            let host = url.host ?? ""
            return self == .hermeticFixture &&
                url.isFileURL &&
                host.isEmpty &&
                url.path.hasPrefix("/") &&
                url.path != "/"
        default:
            return false
        }
    }
}

private enum LessonPronunciationCatalog {
    static func options(
        from audios: [PronunciationAudio],
        assetPolicy: LessonPronunciationAssetPolicy
    ) -> [LessonPronunciationOption] {
        let grouped = Dictionary(grouping: audios, by: logicalVoiceIdentity)

        var seenIdentities: Set<String> = []
        var options: [LessonPronunciationOption] = []
        for audio in audios {
            let identity = logicalVoiceIdentity(for: audio)
            guard seenIdentities.insert(identity).inserted,
                  let candidates = grouped[identity],
                  let preferredAudio = preferredSupportedAudio(
                      from: candidates,
                      assetPolicy: assetPolicy
                  ) else {
                continue
            }
            options.append(
                LessonPronunciationOption(
                    audio: preferredAudio,
                    ordinal: options.count
                )
            )
        }
        return options
    }

    private static func logicalVoiceIdentity(for audio: PronunciationAudio) -> String {
        let actorID = audio.metadata?.voiceActorID ?? 0
        let sourceID = audio.metadata?.sourceID ?? 0
        if actorID != 0 || sourceID != 0 {
            return "actor:\(actorID)|source:\(sourceID)"
        }

        let metadataIdentity = [
            audio.metadata?.voiceActorName,
            audio.metadata?.gender,
            audio.metadata?.pronunciation
        ]
        .compactMap { value -> String? in
            guard let normalized = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                  !normalized.isEmpty else {
                return nil
            }
            return normalized
        }
        .joined(separator: "|")

        return metadataIdentity.isEmpty ? "url:\(audio.url)" : "metadata:\(metadataIdentity)"
    }

    private static func preferredSupportedAudio(
        from audios: [PronunciationAudio],
        assetPolicy: LessonPronunciationAssetPolicy
    ) -> PronunciationAudio? {
        PronunciationAudioSelector.preferredSupportedAudio(
            from: audios.filter { assetPolicy.permits($0.url) }
        )
    }
}

enum LessonRelatedContentFamily: Equatable, Sendable {
    case components
    case examples
}

enum LessonRelatedContentOwnerFamily: String, CaseIterable, Equatable, Sendable {
    case radicalExamples
    case kanjiComponents
    case kanjiExamples
    case vocabularyComponents

    init?(subjectObject: String, family: LessonRelatedContentFamily) {
        switch (subjectObject, family) {
        case ("radical", .examples):
            self = .radicalExamples
        case ("kanji", .components):
            self = .kanjiComponents
        case ("kanji", .examples):
            self = .kanjiExamples
        case ("vocabulary", .components):
            self = .vocabularyComponents
        default:
            return nil
        }
    }
}

struct LessonRelatedContentState: Equatable, Sendable {
    enum Status: Equatable, Sendable {
        case idle
        case loading
        case loaded
        case partial
        case failed
    }

    let status: Status
    let ownerFamily: LessonRelatedContentOwnerFamily?
    let subjects: [SubjectSnapshot]
    let missingSubjectIDs: [Int]
    let message: String?

    var missingCount: Int { missingSubjectIDs.count }

    static let idle = LessonRelatedContentState(
        status: .idle,
        ownerFamily: nil,
        subjects: [],
        missingSubjectIDs: [],
        message: nil
    )
}

struct LessonMeaningAnswerSourceOwner: Equatable, Sendable {
    let assignmentID: Int
    let subjectID: Int
}

enum LessonMeaningAnswerSourceReadiness: Equatable, Sendable {
    case notRequired
    case pending(LessonMeaningAnswerSourceOwner)
    case ready(LessonMeaningAnswerSourceOwner)
    case failed(LessonMeaningAnswerSourceOwner, String)

    var owner: LessonMeaningAnswerSourceOwner? {
        switch self {
        case .notRequired:
            return nil
        case .pending(let owner), .ready(let owner), .failed(let owner, _):
            return owner
        }
    }
}

@MainActor
final class LessonSessionViewModel: ObservableObject {
    struct QueueFailurePresentation: Equatable, Sendable {
        enum Kind: Equatable, Sendable {
            case offline
            case server(statusCode: Int)
            case rateLimited
            case malformedRateLimit
            case unavailable
            case generic
        }

        static let maximumRetryAfterSeconds = 86_400

        let kind: Kind
        let title: String
        let message: String
        let retryNotBefore: Date?
        let retryIsUnavailable: Bool

        init(error: Error, now: Date) {
            if let reason = (error as? any StudySessionUnavailableError)?.unavailableReason {
                kind = .unavailable
                title = "Lessons unavailable"
                message = reason
                retryNotBefore = nil
                retryIsUnavailable = true
                return
            }
            guard let networkError = error as? NetworkError else {
                kind = .generic
                title = "Unable to load lessons"
                message = "WaniKani couldn’t load lessons. Please try again."
                retryNotBefore = nil
                retryIsUnavailable = false
                return
            }

            switch networkError {
            case .noConnection:
                kind = .offline
                title = "Unable to load lessons"
                message = "You appear to be offline. Reconnect and try again."
                retryNotBefore = nil
                retryIsUnavailable = false
            case .serverError(let statusCode):
                kind = .server(statusCode: statusCode)
                title = "Unable to load lessons"
                message = "WaniKani’s servers couldn’t load lessons (error \(statusCode)). Try again in a moment."
                retryNotBefore = nil
                retryIsUnavailable = false
            case .rateLimited(let retryAfter):
                guard retryAfter <= Self.maximumRetryAfterSeconds else {
                    kind = .malformedRateLimit
                    title = "Lesson retry unavailable"
                    message = "WaniKani returned an invalid retry wait. Reopen Lessons later."
                    retryNotBefore = nil
                    retryIsUnavailable = true
                    return
                }
                kind = .rateLimited
                title = "Lessons are temporarily limited"
                message = "WaniKani is limiting lesson requests."
                retryNotBefore = retryAfter > 0
                    ? now.addingTimeInterval(TimeInterval(retryAfter))
                    : nil
                retryIsUnavailable = false
            case .unauthorized:
                kind = .generic
                title = "Unable to load lessons"
                message = "WaniKani couldn’t authorize the lesson request. Check your account session."
                retryNotBefore = nil
                retryIsUnavailable = false
            case .requestBlockedByPolicy:
                kind = .generic
                title = "Lesson request blocked"
                message = "This app blocked the lesson request. No account data was sent."
                retryNotBefore = nil
                retryIsUnavailable = false
            case .decodingFailed, .invalidURL, .unknown:
                kind = .generic
                title = "Unable to load lessons"
                message = "WaniKani returned lesson data this app couldn’t use. Please try again."
                retryNotBefore = nil
                retryIsUnavailable = false
            }
        }

        func remainingSeconds(at date: Date) -> Int? {
            guard let retryNotBefore else { return nil }
            let remaining = ceil(retryNotBefore.timeIntervalSince(date))
            guard remaining > 0 else { return nil }
            guard remaining < Double(Int.max) else { return Int.max }
            return max(1, Int(remaining))
        }

        func allowsRetry(at date: Date) -> Bool {
            guard !retryIsUnavailable else { return false }
            guard let retryNotBefore else { return true }
            return date >= retryNotBefore
        }

        func retryTitle(at date: Date) -> String {
            if retryIsUnavailable { return "Retry unavailable" }
            guard let remaining = remainingSeconds(at: date) else { return "Retry" }
            return "Retry in \(remaining) \(remaining == 1 ? "second" : "seconds")"
        }

        func accessibilityMessage(at date: Date) -> String {
            guard let remaining = remainingSeconds(at: date) else { return message }
            return "\(message) Retry is available in \(remaining) \(remaining == 1 ? "second" : "seconds")."
        }
    }

    private enum StudyMaterialLoadOutcome: Sendable {
        case loaded(StudyMaterialSnapshot?)
        case failed(String)
    }

    private struct RestoredQuizState {
        let prompts: [LessonQuizPromptSnapshot]
        let consumedGradedPrompt: Bool
        let restoresMeaningGradeForRetry: Bool
    }

    enum State: Equatable {
        case idle
        case loading
        case studying
        case quizzing
        case empty
        case complete
        case failed(String)
    }

    enum QuestionType: Equatable {
        case meaning
        case reading
    }

    struct KanaChartOwner: Equatable {
        let assignmentID: Int
        let subjectID: Int
        let loadGeneration: UInt64
    }

    enum Feedback: Equatable {
        case none
        case correct
        case incorrect(String)
        case submissionFailed(String)
    }

    enum SubmissionActivity: Equatable, Sendable {
        case saving
        case checkingStatus
    }

    enum StudyPrimaryAction: Equatable, Sendable {
        case nextSubject
        case startQuiz
        case finishReplay
    }

    enum StudyToQuizTransition: Equatable, Sendable {
        case unavailable
        case beganQuiz
    }

    enum SessionPersistenceRecovery: Equatable {
        case retryWrite(String)
        case resetQuarantine(String)

        var actionTitle: String {
            switch self {
            case .retryWrite: "Retry Save"
            case .resetQuarantine: "Reset Saved Progress"
            }
        }
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var queueFailure: QueueFailurePresentation?
    @Published private(set) var feedback: Feedback = .none
    @Published private(set) var isSubmitting = false
    @Published private(set) var submissionActivity: SubmissionActivity?
    @Published private(set) var isCheckingAnswer = false
    @Published private(set) var shouldAutoplayAudio = false
    @Published private(set) var pronunciationVoicePreference: PronunciationVoicePreference = .preferMasculine
    @Published private(set) var lessonPickerGroups: [LessonPickerGroup] = []
    @Published private(set) var lessonPickerLevelGroups: [LessonPickerLevelGroup] = []
    @Published private(set) var selectedLessonAssignmentIDs: Set<Int> = []
    @Published private(set) var isLessonPickerLoading = false
    @Published private(set) var lessonPickerError: String?
    @Published private(set) var hasLoadedLessonPicker = false
    @Published private(set) var isStartingPickedLessons = false
    private var lessonPickerLoadGeneration: UInt64 = 0
    @Published private(set) var relatedComponentsState = LessonRelatedContentState.idle
    @Published private(set) var relatedExamplesState = LessonRelatedContentState.idle
    @Published private(set) var studyMaterial: StudyMaterialSnapshot?
    @Published private(set) var isDailyLessonAllowanceExhausted = false
    @Published private(set) var isStudyMaterialLoading = false
    @Published private(set) var isStudyMaterialSaving = false
    @Published private(set) var studyMaterialError: String?
    @Published private(set) var meaningAnswerSourceReadiness: LessonMeaningAnswerSourceReadiness = .notRequired
    @Published private(set) var usagePatterns: [UsagePattern] = []
    @Published private(set) var selectedUsagePatternName: String?
    @Published private(set) var isUsagePatternsLoading = false
    @Published private(set) var usagePatternsError: String?
    @Published private(set) var quizReferenceQuestionType: QuestionType?
    @Published private(set) var isAwaitingCorrectAdvance = false
    @Published private(set) var isAwaitingRetryAdvance = false
    @Published private(set) var pendingCompletionAssignmentID: Int?
    @Published private(set) var completionIntentState: LessonSessionSnapshot.CompletionIntentState?
    @Published private(set) var isStudyNavigationInFlight = false
    @Published private(set) var sessionPersistenceRecovery: SessionPersistenceRecovery?
    @Published var interleaveLessons = true
    @Published var userAnswer = ""

    private let repository: LessonSessionRepositoryProtocol
    private let studyMaterialRepository: StudyMaterialRepositoryProtocol
    private let usagePatternRepository: UsagePatternRepositoryProtocol?
    private let contentReplayRequest: LessonContentReplayRequest?
    private let studyContentNotices: [Int: String]
    private let now: @Sendable () -> Date
    private let studyNow: @Sendable () -> Date
    private var queue: [LessonQueueItemSnapshot] = []
    private var totalAssignmentCount = 0
    private var studyIndex = 0
    private var initialStudyContentLoadGeneration: UInt64 = 0
    private var availableLessonQueue: [LessonQueueItemSnapshot] = []
    private var quizPrompts: [LessonQuizPromptSnapshot] = []
    private var gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot?
    private var gradedIncorrectAnswer: LessonGradedIncorrectAnswerSnapshot?
    private var sessionPersistenceTail: Task<SessionPersistenceFailure?, Never>?
    private var sessionPersistenceGeneration: UInt64 = 0
    private var pendingSessionPersistenceOperation: SessionPersistenceOperation?
    private var stateBeforePersistenceFailure: State?
    private var pendingCompletionAfterPersistenceRecoveryAssignmentID: Int?
    private var pendingCompletionStartedAt: Date?
    private var usagePatternsLoadGeneration: UInt = 0
    private var lessonBatchSize = 5
    // One seed is retained for the session so production stays varied while fixtures can be stable.
    private let pronunciationSelectionSeed: Int
    private let pronunciationAssetPolicy: LessonPronunciationAssetPolicy
    @Published private(set) var questionType: QuestionType = .meaning
    private(set) var isRetired = false
    private var sessionIsActive: Bool { !isRetired && !Task.isCancelled }
    private var loadTask: Task<Void, Never>? = nil
    private var loadGeneration: UInt64 = 0
    private var deferInitialSaveUntilPresented = false
    private var relatedContentGeneration: UInt64 = 0
    private var relatedContentOwner: RelatedContentOwner?
    private var studyMaterialLoadTask: Task<StudyMaterialLoadOutcome, Never>?
    private var studyMaterialLoadSubjectID: Int?
    private var studyMaterialLoadGeneration: UInt64 = 0
    private var studyMaterialReadySubjectID: Int?

    private struct RelatedContentOwner: Equatable {
        let subjectID: Int
        let generation: UInt64
    }

    init(
        repository: LessonSessionRepositoryProtocol,
        studyMaterialRepository: StudyMaterialRepositoryProtocol,
        usagePatternRepository: UsagePatternRepositoryProtocol? = nil,
        pronunciationSelectionSeed: Int? = nil,
        pronunciationAssetPolicy: LessonPronunciationAssetPolicy = .production,
        contentReplayRequest: LessonContentReplayRequest? = nil,
        studyContentNotices: [Int: String] = [:],
        studyNow: (@Sendable () -> Date)? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.repository = repository
        self.studyMaterialRepository = studyMaterialRepository
        self.usagePatternRepository = usagePatternRepository
        self.pronunciationSelectionSeed = pronunciationSelectionSeed ?? Int.random(in: 0...Int.max)
        self.pronunciationAssetPolicy = pronunciationAssetPolicy
        self.contentReplayRequest = contentReplayRequest
        self.studyContentNotices = studyContentNotices
        self.now = now
        self.studyNow = studyNow ?? now
    }

    var currentSubject: SubjectSnapshot? {
        switch state {
        case .studying:
            guard queue.indices.contains(studyIndex) else { return nil }
            return queue[studyIndex].subject
        case .quizzing:
            guard let assignmentID = quizPrompts.first?.assignmentID else {
                return queue.first?.subject
            }
            return queue.first { $0.assignmentID == assignmentID }?.subject
        default:
            return nil
        }
    }

    var currentStudyContentNotice: String? {
        currentSubject.flatMap { studyContentNotices[$0.id] }
    }

    private var currentMeaningAnswerSourceOwner: LessonMeaningAnswerSourceOwner? {
        guard state == .quizzing,
              questionType == .meaning,
              let prompt = quizPrompts.first else {
            return nil
        }
        return meaningAnswerSourceOwner(for: prompt)
    }

    private func meaningAnswerSourceOwner(
        for prompt: LessonQuizPromptSnapshot
    ) -> LessonMeaningAnswerSourceOwner? {
        guard prompt.questionType == .meaning,
              let subjectID = queue.first(where: {
                  $0.assignmentID == prompt.assignmentID
              })?.subject.id else {
            return nil
        }
        return LessonMeaningAnswerSourceOwner(
            assignmentID: prompt.assignmentID,
            subjectID: subjectID
        )
    }

    var isContentReplay: Bool {
        contentReplayRequest != nil
    }

    var progressText: String {
        if state == .complete {
            return "\(totalAssignmentCount)/\(totalAssignmentCount)"
        }
        guard !queue.isEmpty else { return "0/0" }
        if state == .studying {
            let completedCount = max(0, totalAssignmentCount - queue.count)
            return "\(min(completedCount + studyIndex + 1, totalAssignmentCount))/\(totalAssignmentCount)"
        }
        let completedCount = max(0, totalAssignmentCount - queue.count)
        return "\(min(completedCount + 1, totalAssignmentCount))/\(totalAssignmentCount)"
    }

    var quizProgressText: String {
        guard state == .quizzing, currentSubject != nil else {
            return "Subject \(progressText)"
        }
        return "Subject \(progressText) • \(questionLabel) \(quizQuestionProgressText)"
    }

    var quizQuestionProgressText: String {
        guard state == .quizzing, let subject = currentSubject else { return "0/0" }
        let questionCount = subject.hasReadings ? 2 : 1
        let questionPosition = subject.hasReadings && questionType == .reading ? 2 : 1
        return "\(questionPosition)/\(questionCount)"
    }

    var isStudyNavigationBlocked: Bool {
        isStudyNavigationInFlight || isStudyMaterialSaving
    }

    var canStudyPreviousSubject: Bool {
        state == .studying && !isStudyNavigationBlocked && studyIndex > 0
    }

    var isPreviousStudyNavigationLoading: Bool {
        state == .studying && isStudyNavigationInFlight && studyIndex > 0
    }

    var canStudyNextSubject: Bool {
        state == .studying && !isStudyNavigationBlocked && studyIndex + 1 < queue.count
    }

    var previousStudyAccessibilityHint: String {
        guard studyIndex > 0 else {
            return "There is no previous subject available."
        }
        if isStudyMaterialSaving { return "Wait for the study material to finish saving." }
        if isStudyNavigationInFlight {
            return "Wait for the current subject content to finish loading."
        }
        return "Shows the previous subject in this lesson batch."
    }

    var primaryStudyAccessibilityHint: String {
        if isStudyMaterialSaving { return "Wait for the study material to finish saving." }
        if isStudyNavigationInFlight {
            return "Wait for the current subject content to finish loading."
        }
        switch studyPrimaryAction {
        case .nextSubject:
            return "Shows the next subject in this lesson batch."
        case .startQuiz:
            return "Starts the quiz after the final study subject is ready."
        case .finishReplay:
            return "Finishes this read-only lesson replay without changing your progress."
        }
    }

    var studyPrimaryAction: StudyPrimaryAction {
        if studyIndex + 1 < queue.count {
            return .nextSubject
        }
        return contentReplayRequest == nil ? .startQuiz : .finishReplay
    }

    var canOpenLessonPicker: Bool {
        contentReplayRequest == nil && !isStudyMaterialSaving && (
            (state == .studying && studyIndex == 0)
                || (state == .empty && isDailyLessonAllowanceExhausted)
        )
    }

    var selectedLessonCount: Int {
        selectedLessonAssignmentIDs.count
    }

    var availableLessonCount: Int {
        availableLessonQueue.count
    }

    var hasAvailableLessons: Bool {
        !availableLessonQueue.isEmpty
    }

    var canStartPickedLessons: Bool {
        contentReplayRequest == nil && hasLoadedLessonPicker
            && !isLessonPickerLoading && lessonPickerError == nil
            && !isStartingPickedLessons && hasAvailableLessons
    }

    var lessonPickerFooterText: String {
        if isStartingPickedLessons { return "Preparing selected lessons…" }
        if isLessonPickerLoading { return "Loading available lessons…" }
        if lessonPickerError != nil { return "Availability could not be loaded. Retry or cancel." }
        if !hasLoadedLessonPicker { return "Checking available lessons…" }
        if !hasAvailableLessons { return "No lessons are currently available" }
        return selectedLessonCount == 0
            ? "Configured batch size will be used"
            : "\(selectedLessonCount) selected"
    }

    var areAllAvailableLessonsSelected: Bool {
        areAllLessonIDsSelected(availableLessonQueue.map(\.assignmentID))
    }

    var questionLabel: String {
        if questionType == .meaning, currentSubject?.object == "radical" {
            return "Radical Name"
        }
        return questionType == .meaning ? "Meaning" : "Reading"
    }

    var questionPlaceholder: String {
        if questionType == .meaning, currentSubject?.object == "radical" {
            return "Type the name"
        }
        return questionType == .meaning ? "Type the meaning" : "Type the reading"
    }

    var continuingStartsAssignment: Bool {
        isAwaitingCorrectAdvance && gradedCorrectAnswer?.requiresAssignmentCompletion == true
    }

    var primaryQuizActionTitle: String {
        if isCheckingAnswer {
            return "Checking..."
        }
        if isAwaitingCorrectAdvance || isAwaitingRetryAdvance {
            return "Continue"
        }
        if pendingCompletionAssignmentID != nil {
            return completionIntentState == .confirmedNotStarted ? "Retry Save" : "Check Status"
        }
        if answerLookupErrorMessage != nil {
            return "Retry Check"
        }
        if isMeaningAnswerSourcePending {
            return "Loading Answers..."
        }
        return "Submit"
    }

    var primaryQuizProgressTitle: String {
        submissionActivity == .checkingStatus ? "Checking..." : "Saving..."
    }

    var answerLookupErrorMessage: String? {
        guard pendingCompletionAssignmentID == nil,
              let owner = currentMeaningAnswerSourceOwner,
              case .failed(let failedOwner, let errorMessage) = meaningAnswerSourceReadiness,
              failedOwner == owner else {
            return nil
        }
        let detail = errorMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        let sentenceDetail: String
        if detail.isEmpty {
            sentenceDetail = "Study material lookup failed."
        } else if detail.last.map({ ".!?".contains($0) }) == true {
            sentenceDetail = detail
        } else {
            sentenceDetail = "\(detail)."
        }
        return "Meaning synonyms couldn’t be checked. \(sentenceDetail) Your answer remains editable."
    }

    var isMeaningAnswerSourcePending: Bool {
        guard pendingCompletionAssignmentID == nil,
              let owner = currentMeaningAnswerSourceOwner,
              case .pending(let pendingOwner) = meaningAnswerSourceReadiness,
              pendingOwner == owner else {
            return false
        }
        return true
    }

    var isAwaitingSubmissionRetry: Bool {
        pendingCompletionAssignmentID != nil
    }

    var canAcceptAnswerInput: Bool {
        state == .quizzing
            && currentSubject != nil
            && !isSubmitting
            && !isCheckingAnswer
            && meaningAnswerInputIsAvailable
            && !isAwaitingCorrectAdvance
            && !isAwaitingRetryAdvance
            && pendingCompletionAssignmentID == nil
    }

    var canSubmitCurrentAnswer: Bool {
        canAcceptAnswerInput
            && !userAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var kanaChartOwner: KanaChartOwner? {
        guard canAcceptAnswerInput,
              questionType == .reading,
              !isContentReplay,
              let prompt = quizPrompts.first,
              let subject = currentSubject else { return nil }
        return KanaChartOwner(
            assignmentID: prompt.assignmentID,
            subjectID: subject.id,
            loadGeneration: loadGeneration
        )
    }

    func appendKana(_ kana: String, owner: KanaChartOwner) {
        guard kanaChartOwner == owner else { return }
        // Explicit selection commits a pending roman prefix, but leaves existing kana unchanged.
        userAnswer = RomajiKanaConverter.convert(
            userAnswer, targetScript: readingInputScript ?? .hiragana
        ) + kana
    }

    func deleteLastKana(owner: KanaChartOwner) {
        guard kanaChartOwner == owner, !userAnswer.isEmpty else { return }
        userAnswer.removeLast()
    }

    var canPerformPrimaryQuizAction: Bool {
        guard !isSubmitting, !isCheckingAnswer else { return false }
        if isAwaitingCorrectAdvance || isAwaitingRetryAdvance || isAwaitingSubmissionRetry {
            return true
        }
        return canSubmitCurrentAnswer
    }

    private var meaningAnswerInputIsAvailable: Bool {
        guard questionType == .meaning else { return true }
        guard let owner = currentMeaningAnswerSourceOwner else { return false }
        switch meaningAnswerSourceReadiness {
        case .ready(let readyOwner):
            return readyOwner == owner
        case .failed(let failedOwner, _):
            return failedOwner == owner
        case .notRequired, .pending:
            return false
        }
    }

    var canShowQuizReference: Bool {
        quizReferenceQuestionType != nil && feedback != .none
    }

    var subjectPresentation: LessonRelatedSubjectPresentation? {
        currentSubject.map {
            LessonRelatedSubjectPresentation(
                subject: $0,
                context: state == .quizzing ? .quiz : .study
            )
        }
    }

    var quizReferenceTitle: String {
        quizReferenceQuestionType == .reading ? "Reading Details" : "Meaning Details"
    }

    var readingInputScript: RomajiKanaConverter.KanaScript? {
        guard questionType == .reading else { return nil }
        let primaryReadingType = currentSubject?.readings.first(where: \.primary)?.type
        return primaryReadingType?.lowercased() == "onyomi" ? .katakana : .hiragana
    }

    var selectedUsagePattern: UsagePattern? {
        guard let selectedUsagePatternName else { return usagePatterns.first }
        return usagePatterns.first { $0.name == selectedUsagePatternName }
    }

    var pronunciationOptions: [LessonPronunciationOption] {
        guard state == .studying, let subject = currentSubject else { return [] }
        return LessonPronunciationCatalog.options(
            from: subject.pronunciationAudios,
            assetPolicy: pronunciationAssetPolicy
        )
    }

    var pronunciationAudioURL: URL? {
        guard let subject = currentSubject,
              let audio = PronunciationAudioSelector.select(
                  from: pronunciationOptions.map(\.audio),
                  preference: pronunciationVoicePreference,
                  randomIndex: subject.id &+ pronunciationSelectionSeed
              ) else {
            return nil
        }
        return URL(string: audio.url)
    }

    var relatedComponents: [SubjectSnapshot] {
        relatedComponentsState.subjects
    }

    var relatedExamples: [SubjectSnapshot] {
        relatedExamplesState.subjects
    }

    var isRelatedContentLoading: Bool {
        relatedComponentsState.status == .loading || relatedExamplesState.status == .loading
    }

    var relatedContentError: String? {
        relatedComponentsState.message ?? relatedExamplesState.message
    }

    /// Permanently retires this route instance without deleting its durable intent.
    /// Account/route owners revoke repository generations before calling this.
    func retire() {
        guard !isRetired else { return }
        isRetired = true
        loadGeneration &+= 1
        loadTask?.cancel()
        loadTask = nil
        studyMaterialLoadGeneration &+= 1
        studyMaterialLoadTask?.cancel()
        studyMaterialLoadTask = nil
        studyMaterialLoadSubjectID = nil
        studyMaterialReadySubjectID = nil
        relatedContentGeneration &+= 1
        relatedContentOwner = nil
        initialStudyContentLoadGeneration &+= 1
        invalidateAndClearUsagePatterns()
        sessionPersistenceGeneration &+= 1
        sessionPersistenceTail?.cancel()
        sessionPersistenceTail = nil
        isStudyNavigationInFlight = false
        isLessonPickerLoading = false
        isStudyMaterialLoading = false
        isStudyMaterialSaving = false
        isCheckingAnswer = false
        isSubmitting = false
        submissionActivity = nil
        queueFailure = nil
        lessonPickerError = nil
        sessionPersistenceRecovery = nil
        pendingSessionPersistenceOperation = nil
        stateBeforePersistenceFailure = nil
        pendingCompletionAfterPersistenceRecoveryAssignmentID = nil
        pendingCompletionAssignmentID = nil
        pendingCompletionStartedAt = nil
        completionIntentState = nil
        gradedCorrectAnswer = nil
        gradedIncorrectAnswer = nil
        quizReferenceQuestionType = nil
        isAwaitingCorrectAdvance = false
        isAwaitingRetryAdvance = false
        shouldAutoplayAudio = false
        queue = []
        availableLessonQueue = []
        lessonPickerGroups = []
        lessonPickerLevelGroups = []
        selectedLessonAssignmentIDs = []
        quizPrompts = []
        userAnswer = ""
        studyMaterial = nil
        studyMaterialError = nil
        relatedComponentsState = .idle
        relatedExamplesState = .idle
        meaningAnswerSourceReadiness = .notRequired
        feedback = .none
        state = .idle
    }

    func loadWhenPresented() async {
        guard sessionIsActive else { return }
        // Opening Lessons can race the Today prefetch. If the queue is still loading,
        // the load itself will now write the initial position.
        if deferInitialSaveUntilPresented {
            deferInitialSaveUntilPresented = false
            if state == .studying {
                guard await persistSession(), sessionIsActive else { return }
            }
        }
        if state == .studying || state == .quizzing {
            guard sessionPersistenceRecovery == nil,
                  !isStudyMaterialSaving, !isSubmitting,
                  let subjectID = currentSubject?.id else { return }
            // Detail can save personal material while this engine retains its session.
            // Refresh even during answer retry: its obsolete read must not grade synonyms.
            await loadStudyMaterial(subjectID: subjectID, forceRefresh: true)
            return
        }
        // Settings and the local day can change while another tab is visible.
        // Active or recovery sessions keep their owner, draft, and saved queue.
        guard state == .idle || (
            contentReplayRequest == nil && sessionPersistenceRecovery == nil
                && (state == .empty || state == .complete)
        ) else { return }
        await load()
    }

    func load() async {
        await load(prefetch: false)
    }

    private func load(prefetch: Bool) async {
        guard sessionIsActive else { return }
        if let loadTask {
            await loadTask.value
            guard sessionIsActive else { return }
            return
        }

        deferInitialSaveUntilPresented = prefetch
        loadGeneration &+= 1
        let generation = loadGeneration
        let task = Task { [self] in
            await performLoad(generation: generation)
            guard sessionIsActive else { return }
        }
        loadTask = task
        await task.value
        guard sessionIsActive else { return }
        if loadGeneration == generation {
            loadTask = nil
        }
    }

    func cancelQueueLoad() {
        guard state == .loading else { return }
        loadGeneration &+= 1
        loadTask?.cancel()
        loadTask = nil
        queueFailure = nil
        state = .idle
    }

    func retryQueueLoad(at date: Date? = nil) async {
        guard sessionIsActive else { return }
        guard let queueFailure,
              queueFailure.allowsRetry(at: date ?? now()) else { return }
        await load()
        guard sessionIsActive else { return }
    }

    func prefetchIfNeeded() async {
        guard sessionIsActive else { return }
        guard state == .idle else { return }
        await load(prefetch: true)
        guard sessionIsActive else { return }
    }

    private func performLoad(generation: UInt64) async {
        guard sessionIsActive else { return }
        invalidateAndClearUsagePatterns()
        isDailyLessonAllowanceExhausted = false
        studyMaterialLoadGeneration &+= 1
        studyMaterialLoadTask?.cancel()
        studyMaterialLoadTask = nil
        studyMaterialLoadSubjectID = nil
        studyMaterialReadySubjectID = nil
        isStudyMaterialLoading = false
        isCheckingAnswer = false
        meaningAnswerSourceReadiness = .notRequired
        state = .loading
        queueFailure = nil
        feedback = .none
        quizReferenceQuestionType = nil
        isAwaitingCorrectAdvance = false
        isAwaitingRetryAdvance = false
        pendingCompletionAssignmentID = nil
        pendingCompletionStartedAt = nil
        completionIntentState = nil
        gradedCorrectAnswer = nil
        gradedIncorrectAnswer = nil
        userAnswer = ""
        studyMaterial = nil
        studyMaterialError = nil
        let settings = await repository.fetchStudySettings()
        guard sessionIsActive else { return }
        guard isCurrentLoad(generation) else { return }
        pronunciationVoicePreference = settings.pronunciationVoicePreference
        shouldAutoplayAudio = settings.lessonAudioAutoplay
        lessonBatchSize = settings.lessonBatchSize
        interleaveLessons = settings.interleaveAdvancedLessons

        if let contentReplayRequest {
            await loadContentReplay(contentReplayRequest)
            guard sessionIsActive else { return }
            return
        }

        var initialStudyContentLoadToken: UInt64?
        do {
            let fetchedQueue = try await repository.fetchLessonQueue()
            guard sessionIsActive else { return }
            guard isCurrentLoad(generation) else { return }
            queue = fetchedQueue
            let savedSession = try await repository.loadPersistedLessonSession()
            guard sessionIsActive else { return }
            guard isCurrentLoad(generation) else { return }
            if savedSession != nil { deferInitialSaveUntilPresented = false }

            if let savedSession,
               let pendingAssignmentID = savedSession.pendingCompletionAssignmentID,
               !queue.contains(where: { $0.assignmentID == pendingAssignmentID }) {
                totalAssignmentCount = max(savedSession.totalAssignmentCount, queue.count)
                studyIndex = 0
                questionType = savedSession.questionType == .reading ? .reading : .meaning
                userAnswer = nonblank(savedSession.draftAnswer) ?? ""
                self.pendingCompletionAssignmentID = pendingAssignmentID
                pendingCompletionStartedAt = savedSession.pendingCompletionStartedAt
                // A prior denial cannot tell us why the assignment left the queue.
                completionIntentState = .unknown
                feedback = .submissionFailed(
                    savedSession.submissionErrorMessage
                        ?? "Lesson progress still needs to be confirmed."
                )
                quizPrompts = restoredQuizPrompts(from: savedSession, queue: queue)?.prompts
                    ?? makeQuizPrompts(from: queue)
                state = .failed(
                    "WaniKani no longer includes the pending Assignment in this queue. Check its status before continuing."
                )
                await persistSession()
                guard sessionIsActive else { return }
            } else if queue.isEmpty {
                let allowance = try await repository.fetchDailyLessonAllowance()
                guard sessionIsActive else { return }
                guard isCurrentLoad(generation) else { return }
                if allowance == 0 {
                    let available = try await repository.fetchAvailableLessonQueue()
                    guard sessionIsActive else { return }
                    guard isCurrentLoad(generation) else { return }
                    isDailyLessonAllowanceExhausted = !available.isEmpty
                }
                totalAssignmentCount = 0
                studyIndex = 0
                await clearPersistedSession()
                guard sessionIsActive else { return }
                guard sessionPersistenceRecovery == nil else { return }
                state = .empty
            } else if let savedSession {
                var savedAssignmentIDs = Set(savedSession.remainingAssignmentIDs)
                var savedAssignmentOrder = savedSession.remainingAssignmentIDs
                if let pendingAssignmentID = savedSession.pendingCompletionAssignmentID {
                    savedAssignmentIDs.insert(pendingAssignmentID)
                    if !savedAssignmentOrder.contains(pendingAssignmentID) {
                        savedAssignmentOrder.insert(pendingAssignmentID, at: 0)
                    }
                }
                let savedQueue = orderedQueue(
                    queue.filter { savedAssignmentIDs.contains($0.assignmentID) },
                    matching: savedAssignmentOrder
                )
                let canRestoreSavedQueue = !savedQueue.isEmpty
                let didReconcileSavedQueue = savedQueue.count != savedSession.remainingAssignmentIDs.count
                var shouldPersistRestoredSession = didReconcileSavedQueue
                totalAssignmentCount = canRestoreSavedQueue
                    ? max(savedSession.totalAssignmentCount, savedQueue.count)
                    : queue.count
                if canRestoreSavedQueue {
                    queue = savedQueue
                }
                if savedSession.phase == .quizzing,
                   canRestoreSavedQueue,
                   let owner = restoredMeaningAnswerSourceOwner(
                       from: savedSession,
                       queue: queue
                   ) {
                    bindMeaningAnswerSource(to: owner)
                    await prepareMeaningAnswerSource(for: owner, retryFailed: false)
                    guard sessionIsActive else { return }
                }
                if let pendingAssignmentID = savedSession.pendingCompletionAssignmentID,
                   let pendingItem = queue.first(where: {
                       $0.assignmentID == pendingAssignmentID
                   }) {
                    restorePendingCompletionLock(
                        from: savedSession,
                        pendingItem: pendingItem
                    )
                    state = .quizzing
                    await loadStudyMaterial(subjectID: pendingItem.subject.id)
                    guard sessionIsActive else { return }
                    shouldPersistRestoredSession = true
                } else if savedSession.phase == .studying, canRestoreSavedQueue {
                    questionType = .meaning
                    studyIndex = savedSession.currentStudyAssignmentID.flatMap { assignmentID in
                        queue.firstIndex { $0.assignmentID == assignmentID }
                    } ?? 0
                    initialStudyContentLoadToken = beginInitialStudyContentLoad()
                    state = .studying
                } else if savedSession.phase == .quizzing,
                          canRestoreSavedQueue,
                          let restoredQuizState = restoredQuizPrompts(
                            from: savedSession,
                            queue: queue
                          ) {
                    studyIndex = 0
                    quizPrompts = restoredQuizState.prompts
                    let savedCurrentPrompt = savedCurrentQuizPrompt(from: savedSession)
                    let canRestoreCurrentPromptState = savedCurrentPrompt == quizPrompts.first
                        || restoredQuizState.consumedGradedPrompt
                    shouldPersistRestoredSession = shouldPersistRestoredSession
                        || savedSession.quizPrompts != quizPrompts
                    if restoredQuizState.restoresMeaningGradeForRetry,
                       let submittedAnswer = savedSession.gradedCorrectAnswer?.submittedAnswer {
                        userAnswer = submittedAnswer
                    } else {
                        userAnswer = canRestoreCurrentPromptState
                            ? nonblank(savedSession.draftAnswer) ?? ""
                            : ""
                    }
                    if canRestoreCurrentPromptState,
                       let restoredCorrectAnswer = restoredGradedCorrectAnswer(
                           from: savedSession,
                           queue: queue
                       ) {
                        gradedCorrectAnswer = restoredCorrectAnswer
                        questionType = restoredCorrectAnswer.questionType == .reading
                            ? .reading
                            : .meaning
                        userAnswer = restoredCorrectAnswer.submittedAnswer
                        feedback = .correct
                        isAwaitingCorrectAdvance = true
                        quizReferenceQuestionType = questionType
                    } else if canRestoreCurrentPromptState,
                              let restoredIncorrectAnswer = restoredGradedIncorrectAnswer(
                                  from: savedSession,
                                  queue: queue
                              ) {
                        gradedIncorrectAnswer = restoredIncorrectAnswer
                        questionType = restoredIncorrectAnswer.questionType == .reading
                            ? .reading
                            : .meaning
                        userAnswer = restoredIncorrectAnswer.submittedAnswer
                        feedback = .incorrect(restoredIncorrectAnswer.expectedAnswer)
                        isAwaitingRetryAdvance = true
                        quizReferenceQuestionType = questionType
                    } else {
                        syncQuestionTypeWithCurrentPrompt()
                    }
                    bindMeaningAnswerSource(
                        to: quizPrompts.first.flatMap { meaningAnswerSourceOwner(for: $0) }
                    )
                    state = .quizzing
                    if questionType == .meaning {
                        await prepareMeaningAnswerSourceForCurrentPrompt()
                        guard sessionIsActive else { return }
                    } else {
                        await loadStudyMaterial()
                        guard sessionIsActive else { return }
                    }
                } else {
                    studyIndex = 0
                    questionType = .meaning
                    initialStudyContentLoadToken = beginInitialStudyContentLoad()
                    state = .studying
                    shouldPersistRestoredSession = true
                }
                if currentLessonSessionSnapshot() != savedSession {
                    shouldPersistRestoredSession = true
                }
                if shouldPersistRestoredSession {
                    await persistSession()
                    guard sessionIsActive else { return }
                }
            } else {
                totalAssignmentCount = queue.count
                studyIndex = 0
                questionType = .meaning
                initialStudyContentLoadToken = beginInitialStudyContentLoad()
                state = .studying
                if !deferInitialSaveUntilPresented {
                    await persistSession()
                    guard sessionIsActive else { return }
                }
            }
            guard sessionPersistenceRecovery == nil else {
                if let initialStudyContentLoadToken {
                    endInitialStudyContentLoad(initialStudyContentLoadToken)
                }
                return
            }
            if state == .studying, let initialStudyContentLoadToken {
                await loadInitialStudyContent(token: initialStudyContentLoadToken)
                guard sessionIsActive else { return }
            }
        } catch let error as LessonSessionPersistenceError {
            guard isCurrentLoad(generation) else { return }
            presentSessionPersistenceFailure(error, operation: nil)
        } catch {
            guard isCurrentLoad(generation) else { return }
            let presentation = QueueFailurePresentation(error: error, now: now())
            queueFailure = presentation
            state = .failed(presentation.message)
        }
    }

    private func isCurrentLoad(_ generation: UInt64) -> Bool {
        sessionIsActive && generation == loadGeneration
    }

    @discardableResult
    func startQuiz() async -> StudyToQuizTransition {
        guard sessionIsActive else { return .unavailable }
        guard contentReplayRequest == nil,
              state == .studying,
              !isStudyNavigationBlocked else {
            return .unavailable
        }
        guard currentSubject != nil else {
            if queue.isEmpty {
                state = .empty
            }
            return .unavailable
        }
        guard studyIndex == queue.indices.last else { return .unavailable }

        invalidateAndClearUsagePatterns()
        studyIndex = 0
        questionType = .meaning
        feedback = .none
        quizReferenceQuestionType = nil
        isAwaitingCorrectAdvance = false
        isAwaitingRetryAdvance = false
        gradedCorrectAnswer = nil
        gradedIncorrectAnswer = nil
        userAnswer = ""
        quizPrompts = makeQuizPrompts(from: queue)
        bindMeaningAnswerSource(
            to: quizPrompts.first.flatMap { meaningAnswerSourceOwner(for: $0) }
        )
        state = .quizzing
        await persistSession()
        guard sessionIsActive else { return .unavailable }
        await prepareMeaningAnswerSourceForCurrentPrompt()
        guard sessionIsActive else { return .unavailable }
        return .beganQuiz
    }

    func showNextStudySubject() async {
        guard sessionIsActive else { return }
        guard canStudyNextSubject else { return }
        isStudyNavigationInFlight = true
        defer { if !isRetired { isStudyNavigationInFlight = false } }
        studyIndex += 1
        invalidateAndClearUsagePatterns()
        feedback = .none
        if contentReplayRequest == nil {
            await persistSession()
            guard sessionIsActive else { return }
        }
        await loadCurrentStudyContent()
        guard sessionIsActive else { return }
    }

    func showPreviousStudySubject() async {
        guard sessionIsActive else { return }
        guard canStudyPreviousSubject else { return }
        isStudyNavigationInFlight = true
        defer { if !isRetired { isStudyNavigationInFlight = false } }
        studyIndex -= 1
        invalidateAndClearUsagePatterns()
        feedback = .none
        if contentReplayRequest == nil {
            await persistSession()
            guard sessionIsActive else { return }
        }
        await loadCurrentStudyContent()
        guard sessionIsActive else { return }
    }

    func finishContentReplay() {
        guard contentReplayRequest != nil,
              state == .studying,
              !isStudyNavigationInFlight else { return }
        invalidateAndClearUsagePatterns()
        state = .complete
        studyMaterial = nil
        relatedComponentsState = .idle
        relatedExamplesState = .idle
    }

    func loadLessonPicker() async {
        guard sessionIsActive else { return }
        guard contentReplayRequest == nil, !isLessonPickerLoading,
              !isStartingPickedLessons, !Task.isCancelled else { return }
        lessonPickerLoadGeneration &+= 1
        let generation = lessonPickerLoadGeneration
        isLessonPickerLoading = true
        lessonPickerError = nil
        hasLoadedLessonPicker = false
        clearLessonPickerAvailability()
        defer {
            if !isRetired, generation == lessonPickerLoadGeneration {
                isLessonPickerLoading = false
            }
        }

        do {
            let fetchedQueue = try await repository.fetchAvailableLessonQueue()
            guard sessionIsActive else { return }
            guard generation == lessonPickerLoadGeneration, !Task.isCancelled else { return }
            lessonPickerGroups = Dictionary(grouping: fetchedQueue) { item in
                "\(item.subject.level)-\(item.subject.object)"
            }
            .values
            .compactMap { items in
                guard let firstItem = items.first else { return nil }
                return LessonPickerGroup(
                    level: firstItem.subject.level,
                    subjectType: firstItem.subject.object,
                    items: items
                )
            }
            .sorted { lhs, rhs in
                if lhs.level == rhs.level {
                    return subjectTypeOrder(lhs.subjectType) < subjectTypeOrder(rhs.subjectType)
                }
                return lhs.level < rhs.level
            }
            lessonPickerLevelGroups = Dictionary(grouping: lessonPickerGroups, by: \.level)
                .map { level, subjectGroups in
                    LessonPickerLevelGroup(
                        level: level,
                        subjectGroups: subjectGroups.sorted {
                            subjectTypeOrder($0.subjectType) < subjectTypeOrder($1.subjectType)
                        }
                    )
                }
                .sorted { $0.level < $1.level }
            // The repository owns lesson_position and account ordering semantics.
            // Grouping is presentation-only and must not redefine the study queue.
            availableLessonQueue = fetchedQueue
            selectedLessonAssignmentIDs = []
            hasLoadedLessonPicker = true
        } catch {
            guard sessionIsActive else { return }
            guard generation == lessonPickerLoadGeneration,
                  !Task.isCancelled, !(error is CancellationError) else { return }
            clearLessonPickerAvailability()
            lessonPickerError = error.localizedDescription
        }
    }

    func cancelLessonPickerLoad() {
        guard sessionIsActive else { return }
        // A dismissed sheet no longer owns publication, even if its read ignores cancellation.
        lessonPickerLoadGeneration &+= 1
        isLessonPickerLoading = false
        hasLoadedLessonPicker = false
        lessonPickerError = nil
        clearLessonPickerAvailability()
    }

    private func clearLessonPickerAvailability() {
        availableLessonQueue = []
        lessonPickerGroups = []
        lessonPickerLevelGroups = []
        selectedLessonAssignmentIDs = []
    }

    private func loadContentReplay(_ request: LessonContentReplayRequest) async {
        guard sessionIsActive else { return }
        invalidateAndClearUsagePatterns()
        queue = request.orderedSubjects.map { subject in
            // Replay IDs are presentation identities only. The read-only path
            // never submits them as WaniKani Assignment identifiers.
            LessonQueueItemSnapshot(assignmentID: subject.id, subject: subject)
        }
        totalAssignmentCount = queue.count
        studyIndex = request.restoredSubjectID.flatMap { subjectID in
            queue.firstIndex { $0.subject.id == subjectID }
        } ?? 0
        questionType = .meaning
        quizPrompts = []

        guard !queue.isEmpty else {
            state = .empty
            return
        }
        let initialStudyContentLoadToken = beginInitialStudyContentLoad()
        state = .studying
        await loadInitialStudyContent(token: initialStudyContentLoadToken)
        guard sessionIsActive else { return }
    }

    func isLessonSelected(_ assignmentID: Int) -> Bool {
        selectedLessonAssignmentIDs.contains(assignmentID)
    }

    func toggleLessonSelection(_ assignmentID: Int) {
        if selectedLessonAssignmentIDs.contains(assignmentID) {
            selectedLessonAssignmentIDs.remove(assignmentID)
        } else {
            selectedLessonAssignmentIDs.insert(assignmentID)
        }
    }

    func selectAllAvailableLessons() {
        selectedLessonAssignmentIDs = Set(availableLessonQueue.map(\.assignmentID))
    }

    func selectAllLessons(in group: LessonPickerGroup) {
        selectedLessonAssignmentIDs.formUnion(group.items.map(\.assignmentID))
    }

    func areAllLessonsSelected(in group: LessonPickerGroup) -> Bool {
        areAllLessonIDsSelected(group.items.map(\.assignmentID))
    }

    func areAllLessonsSelected(in levelGroup: LessonPickerLevelGroup) -> Bool {
        areAllLessonIDsSelected(levelGroup.items.map(\.assignmentID))
    }

    func toggleAllAvailableLessons() {
        toggleLessonSelection(for: availableLessonQueue.map(\.assignmentID))
    }

    func toggleAllLessons(in group: LessonPickerGroup) {
        toggleLessonSelection(for: group.items.map(\.assignmentID))
    }

    func toggleAllLessons(in levelGroup: LessonPickerLevelGroup) {
        toggleLessonSelection(for: levelGroup.items.map(\.assignmentID))
    }

    @discardableResult
    func startPickedLessons() async -> Bool {
        guard sessionIsActive else { return false }
        guard canStartPickedLessons else { return false }
        isStartingPickedLessons = true
        defer { if !isRetired { isStartingPickedLessons = false } }
        let selectedIDs = selectedLessonAssignmentIDs.isEmpty
            ? Set(availableLessonQueue.prefix(lessonBatchSize).map(\.assignmentID))
            : selectedLessonAssignmentIDs
        let selectedItems = availableLessonQueue.filter { selectedIDs.contains($0.assignmentID) }
        queue = interleaveLessons ? interleaved(selectedItems) : selectedItems
        guard !queue.isEmpty else { return false }

        totalAssignmentCount = queue.count
        studyIndex = 0
        questionType = .meaning
        feedback = .none
        quizReferenceQuestionType = nil
        isAwaitingCorrectAdvance = false
        isAwaitingRetryAdvance = false
        gradedCorrectAnswer = nil
        gradedIncorrectAnswer = nil
        userAnswer = ""
        quizPrompts = []
        invalidateAndClearUsagePatterns()
        let initialStudyContentLoadToken = beginInitialStudyContentLoad()
        state = .studying
        await persistSession()
        guard sessionIsActive else { return false }
        await loadInitialStudyContent(token: initialStudyContentLoadToken)
        guard sessionIsActive else { return false }
        return true
    }

    func selectUsagePattern(named name: String) {
        guard usagePatterns.contains(where: { $0.name == name }) else { return }
        selectedUsagePatternName = name
    }

    private func areAllLessonIDsSelected(_ assignmentIDs: [Int]) -> Bool {
        !assignmentIDs.isEmpty && assignmentIDs.allSatisfy(selectedLessonAssignmentIDs.contains)
    }

    private func toggleLessonSelection(for assignmentIDs: [Int]) {
        guard !assignmentIDs.isEmpty else { return }
        if areAllLessonIDsSelected(assignmentIDs) {
            selectedLessonAssignmentIDs.subtract(assignmentIDs)
        } else {
            selectedLessonAssignmentIDs.formUnion(assignmentIDs)
        }
    }

    func loadUsagePatterns() async {
        guard sessionIsActive, let usagePatternRepository else { return }
        guard state == .studying,
              let subject = currentSubject,
              subject.object == "vocabulary" || subject.object == "kana_vocabulary" else {
            invalidateAndClearUsagePatterns()
            return
        }

        usagePatternsLoadGeneration &+= 1
        let loadGeneration = usagePatternsLoadGeneration
        let subjectID = subject.id
        isUsagePatternsLoading = true
        usagePatternsError = nil
        usagePatterns = []
        selectedUsagePatternName = nil
        defer {
            if loadGeneration == usagePatternsLoadGeneration {
                isUsagePatternsLoading = false
            }
        }

        do {
            let patterns = try await usagePatternRepository.fetchUsagePatterns(for: subject)
            guard sessionIsActive else { return }
            guard usagePatternsLoadMayPublish(loadGeneration, subjectID: subjectID) else { return }
            usagePatterns = patterns
            selectedUsagePatternName = patterns.first?.name
        } catch {
            guard usagePatternsLoadMayPublish(loadGeneration, subjectID: subjectID) else { return }
            usagePatternsError = error.localizedDescription
        }
    }

    private func usagePatternsLoadMayPublish(_ generation: UInt, subjectID: Int) -> Bool {
        sessionIsActive && generation == usagePatternsLoadGeneration
            && state == .studying
            && currentSubject?.id == subjectID
            && !Task.isCancelled
    }

    private func invalidateAndClearUsagePatterns() {
        usagePatternsLoadGeneration &+= 1
        isUsagePatternsLoading = false
        usagePatterns = []
        selectedUsagePatternName = nil
        usagePatternsError = nil
    }

    private func loadCurrentStudyContent() async {
        guard sessionIsActive else { return }
        async let relationships: Void = loadRelatedContent()
        async let material: Void = loadStudyMaterial()
        async let patterns: Void = loadUsagePatterns()
        _ = await (relationships, material, patterns)
        guard sessionIsActive else { return }
    }

    private func beginInitialStudyContentLoad() -> UInt64 {
        initialStudyContentLoadGeneration &+= 1
        isStudyNavigationInFlight = true
        return initialStudyContentLoadGeneration
    }

    private func endInitialStudyContentLoad(_ token: UInt64) {
        guard token == initialStudyContentLoadGeneration else { return }
        isStudyNavigationInFlight = false
    }

    private func loadInitialStudyContent(token: UInt64) async {
        guard sessionIsActive else { return }
        defer { endInitialStudyContentLoad(token) }
        await loadCurrentStudyContent()
        guard sessionIsActive else { return }
    }

    func loadRelatedContent() async {
        guard sessionIsActive else { return }
        guard state == .studying, let subject = currentSubject else {
            return
        }

        relatedContentGeneration &+= 1
        let owner = RelatedContentOwner(
            subjectID: subject.id,
            generation: relatedContentGeneration
        )
        relatedContentOwner = owner

        let componentIDs = orderedUniqueIDs(subject.componentSubjectIDs)
        let exampleIDs = orderedUniqueIDs(subject.amalgamationSubjectIDs)
        relatedComponentsState = initialRelatedContentState(
            for: componentIDs,
            ownerFamily: LessonRelatedContentOwnerFamily(
                subjectObject: subject.object,
                family: .components
            )
        )
        relatedExamplesState = initialRelatedContentState(
            for: exampleIDs,
            ownerFamily: LessonRelatedContentOwnerFamily(
                subjectObject: subject.object,
                family: .examples
            )
        )

        async let components: Void = loadRelatedContentFamily(
            .components,
            requestedIDs: componentIDs,
            declaredIDs: componentIDs,
            retainedSubjects: [],
            owner: owner
        )
        async let examples: Void = loadRelatedContentFamily(
            .examples,
            requestedIDs: exampleIDs,
            declaredIDs: exampleIDs,
            retainedSubjects: [],
            owner: owner
        )
        _ = await (components, examples)
        guard sessionIsActive else { return }
    }

    func retryRelatedContent(_ family: LessonRelatedContentFamily) async {
        guard sessionIsActive else { return }
        guard state == .studying,
              let subject = currentSubject,
              let owner = relatedContentOwner,
              owner.subjectID == subject.id else {
            return
        }

        let current = relatedContentState(for: family)
        guard current.status != .loading, !current.missingSubjectIDs.isEmpty else { return }
        let declaredIDs = orderedUniqueIDs(
            family == .components
                ? subject.componentSubjectIDs
                : subject.amalgamationSubjectIDs
        )
        setRelatedContentState(
            LessonRelatedContentState(
                status: .loading,
                ownerFamily: current.ownerFamily,
                subjects: current.subjects,
                missingSubjectIDs: current.missingSubjectIDs,
                message: nil
            ),
            for: family
        )

        await loadRelatedContentFamily(
            family,
            requestedIDs: current.missingSubjectIDs,
            declaredIDs: declaredIDs,
            retainedSubjects: current.subjects,
            owner: owner
        )
        guard sessionIsActive else { return }
    }

    func loadStudyMaterial() async {
        guard sessionIsActive else { return }
        guard let subject = currentSubject else {
            studyMaterial = nil
            studyMaterialError = nil
            studyMaterialReadySubjectID = nil
            return
        }

        await loadStudyMaterial(subjectID: subject.id)
        guard sessionIsActive else { return }
    }

    private func loadStudyMaterial(subjectID: Int, forceRefresh: Bool = false) async {
        guard sessionIsActive else { return }
        if forceRefresh {
            studyMaterialLoadTask?.cancel()
            studyMaterialLoadTask = nil
            studyMaterialLoadSubjectID = nil
            studyMaterialReadySubjectID = nil
            if let owner = currentMeaningAnswerSourceOwner, owner.subjectID == subjectID {
                meaningAnswerSourceReadiness = .pending(owner)
            }
        }
        if studyMaterialReadySubjectID == subjectID,
           studyMaterialLoadTask == nil,
           studyMaterialError == nil {
            return
        }

        let generation: UInt64
        let task: Task<StudyMaterialLoadOutcome, Never>
        if let activeTask = studyMaterialLoadTask,
           studyMaterialLoadSubjectID == subjectID {
            generation = studyMaterialLoadGeneration
            task = activeTask
        } else {
            if studyMaterialLoadSubjectID != subjectID {
                studyMaterialLoadTask?.cancel()
            }
            studyMaterialLoadGeneration &+= 1
            generation = studyMaterialLoadGeneration
            studyMaterialLoadSubjectID = subjectID
            studyMaterialReadySubjectID = nil
            isStudyMaterialLoading = true
            studyMaterialError = nil
            if studyMaterial?.subjectID != subjectID {
                studyMaterial = nil
            }

            let repository = studyMaterialRepository
            task = Task {
                do {
                    try Task.checkCancellation()
                    var material = try await repository.fetchStudyMaterial(subjectID: subjectID)
                    try Task.checkCancellation()
                    if material == nil {
                        try await repository.syncStudyMaterials(subjectIDs: [subjectID])
                        try Task.checkCancellation()
                        material = try await repository.fetchStudyMaterial(subjectID: subjectID)
                        try Task.checkCancellation()
                    }
                    return .loaded(material)
                } catch {
                    return .failed(error.localizedDescription)
                }
            }
            studyMaterialLoadTask = task
        }

        let outcome = await task.value
        guard sessionIsActive else { return }
        publishStudyMaterialLoad(
            outcome,
            subjectID: subjectID,
            generation: generation
        )
    }

    private func publishStudyMaterialLoad(
        _ outcome: StudyMaterialLoadOutcome,
        subjectID: Int,
        generation: UInt64
    ) {
        guard sessionIsActive, generation == studyMaterialLoadGeneration,
              studyMaterialLoadSubjectID == subjectID else {
            return
        }

        studyMaterialLoadTask = nil
        isStudyMaterialLoading = false
        guard studyMaterialSubjectIsStillRelevant(subjectID) else { return }

        switch outcome {
        case .loaded(let material):
            studyMaterial = material
            studyMaterialError = nil
            studyMaterialReadySubjectID = subjectID
            if let owner = meaningAnswerSourceReadiness.owner,
               owner.subjectID == subjectID,
               meaningAnswerSourceOwnerIsValid(owner) {
                meaningAnswerSourceReadiness = .ready(owner)
            }
        case .failed(let message):
            studyMaterial = nil
            studyMaterialError = message
            studyMaterialReadySubjectID = nil
            if let owner = meaningAnswerSourceReadiness.owner,
               owner.subjectID == subjectID,
               meaningAnswerSourceOwnerIsValid(owner) {
                meaningAnswerSourceReadiness = .failed(owner, message)
            }
        }
    }

    private func studyMaterialSubjectIsStillRelevant(_ subjectID: Int) -> Bool {
        if currentSubject?.id == subjectID {
            return true
        }
        guard let owner = meaningAnswerSourceReadiness.owner else { return false }
        return owner.subjectID == subjectID && meaningAnswerSourceOwnerIsValid(owner)
    }

    private func meaningAnswerSourceOwnerIsValid(
        _ owner: LessonMeaningAnswerSourceOwner
    ) -> Bool {
        queue.contains {
            $0.assignmentID == owner.assignmentID && $0.subject.id == owner.subjectID
        }
    }

    private func meaningAnswerSourceIsReady(
        for owner: LessonMeaningAnswerSourceOwner
    ) -> Bool {
        guard case .ready(let readyOwner) = meaningAnswerSourceReadiness else {
            return false
        }
        return readyOwner == owner
            && studyMaterialReadySubjectID == owner.subjectID
            && studyMaterialError == nil
    }

    private func bindMeaningAnswerSource(
        to owner: LessonMeaningAnswerSourceOwner?
    ) {
        guard let owner, meaningAnswerSourceOwnerIsValid(owner) else {
            meaningAnswerSourceReadiness = .notRequired
            return
        }

        if studyMaterialReadySubjectID == owner.subjectID,
           studyMaterialLoadTask == nil,
           studyMaterialError == nil {
            meaningAnswerSourceReadiness = .ready(owner)
        } else if studyMaterialLoadTask != nil,
                  studyMaterialLoadSubjectID == owner.subjectID {
            meaningAnswerSourceReadiness = .pending(owner)
        } else if studyMaterialLoadSubjectID == owner.subjectID,
                  let studyMaterialError {
            meaningAnswerSourceReadiness = .failed(owner, studyMaterialError)
        } else {
            meaningAnswerSourceReadiness = .pending(owner)
        }
    }

    private func prepareMeaningAnswerSource(
        for owner: LessonMeaningAnswerSourceOwner,
        retryFailed: Bool
    ) async {
        guard sessionIsActive else { return }
        bindMeaningAnswerSource(to: owner)
        switch meaningAnswerSourceReadiness {
        case .ready(let readyOwner) where readyOwner == owner:
            return
        case .failed(let failedOwner, _) where failedOwner == owner && !retryFailed:
            return
        default:
            meaningAnswerSourceReadiness = .pending(owner)
            await loadStudyMaterial(subjectID: owner.subjectID)
            guard sessionIsActive else { return }
        }
    }

    private func prepareMeaningAnswerSourceForCurrentPrompt(
        retryFailed: Bool = false
    ) async {
        guard sessionIsActive else { return }
        guard state == .quizzing,
              let prompt = quizPrompts.first,
              let owner = meaningAnswerSourceOwner(for: prompt) else {
            bindMeaningAnswerSource(to: nil)
            return
        }
        await prepareMeaningAnswerSource(for: owner, retryFailed: retryFailed)
        guard sessionIsActive else { return }
    }

    func saveStudyMaterial(
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async {
        guard let subjectID = currentSubject?.id else { return }
        _ = await performStudyMaterialSave(subjectID: subjectID) {
            SubjectStudyMaterialMutationPayload(
                subjectID: subjectID, meaningNote: meaningNote,
                readingNote: readingNote, meaningSynonyms: meaningSynonyms
            ).normalized
        }
    }

    func saveStudySynonym(_ edit: StudySynonymEdit, subjectID: Int) async -> Bool {
        await performStudyMaterialSave(subjectID: subjectID) {
            let fresh = try await studyMaterialBeforeEdit(subjectID: subjectID)
            let current = fresh?.meaningSynonyms ?? []
            let edited = edit.applying(to: current)
            if edited == current {
                if sessionIsActive, currentSubject?.id == subjectID { studyMaterial = fresh }
                return nil
            }
            return SubjectStudyMaterialMutationPayload(
                subjectID: subjectID, meaningNote: fresh?.meaningNote,
                readingNote: fresh?.readingNote, meaningSynonyms: edited
            )
        }
    }

    func saveStudyNotes(
        meaningNote: String, readingNote: String?, baseline: SubjectStudyMaterialEditBaseline,
        subjectID: Int
    ) async -> Bool {
        await performStudyMaterialSave(subjectID: subjectID) {
            let fresh = try await studyMaterialBeforeEdit(subjectID: subjectID)
            return baseline.merging(
                SubjectStudyMaterialMutationPayload(
                    subjectID: subjectID, meaningNote: meaningNote,
                    readingNote: readingNote, meaningSynonyms: baseline.meaningSynonyms
                ),
                with: fresh
            )
        }
    }

    private func studyMaterialBeforeEdit(subjectID: Int) async throws -> StudyMaterialSnapshot? {
        try await studyMaterialRepository.syncStudyMaterials(subjectIDs: [subjectID])
        guard sessionIsActive, currentSubject?.id == subjectID else { throw CancellationError() }
        let material = try await studyMaterialRepository.fetchStudyMaterial(subjectID: subjectID)
        guard material == nil || material?.subjectID == subjectID else {
            throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
        }
        return material
    }

    private func performStudyMaterialSave(
        subjectID: Int,
        makePayload: () async throws -> SubjectStudyMaterialMutationPayload?
    ) async -> Bool {
        guard sessionIsActive, contentReplayRequest == nil,
              currentSubject?.id == subjectID, !isStudyNavigationBlocked,
              !isStudyMaterialLoading else { return false }
        isStudyMaterialSaving = true
        studyMaterialError = nil
        defer { if !isRetired { isStudyMaterialSaving = false } }

        do {
            let payload = try await makePayload()
            guard sessionIsActive, currentSubject?.id == subjectID else { return false }
            guard let payload else { return true }
            let saved = try await studyMaterialRepository.upsertStudyMaterial(
                subjectID: subjectID,
                meaningNote: payload.meaningNote,
                readingNote: payload.readingNote,
                meaningSynonyms: payload.meaningSynonyms
            )
            guard sessionIsActive, currentSubject?.id == subjectID else { return false }
            guard saved.subjectID == subjectID else {
                throw SubjectStudyMaterialMutationLocalError.mismatchedIdentity
            }
            studyMaterial = saved
            return true
        } catch {
            if sessionIsActive, currentSubject?.id == subjectID {
                studyMaterialError = error.localizedDescription
            }
            return false
        }
    }

    func submitCurrentAnswer() async {
        guard sessionIsActive else { return }
        guard canSubmitCurrentAnswer,
              let subject = currentSubject else {
            return
        }

        if let script = readingInputScript {
            userAnswer = RomajiKanaConverter.convert(userAnswer, targetScript: script)
        }
        let answer = userAnswer
        quizReferenceQuestionType = questionType

        let isCorrect: Bool
        switch questionType {
        case .meaning:
            guard let owner = currentMeaningAnswerSourceOwner else { return }
            if case .failed(let failedOwner, _) = meaningAnswerSourceReadiness,
               failedOwner == owner {
                isCheckingAnswer = true
                defer { if !isRetired { isCheckingAnswer = false } }
                await prepareMeaningAnswerSource(for: owner, retryFailed: true)
                guard sessionIsActive else { return }
            }
            guard currentMeaningAnswerSourceOwner == owner,
                  userAnswer == answer,
                  meaningAnswerSourceIsReady(for: owner) else { return }
            isCorrect = AnswerChecker.checkMeaning(
                answer,
                for: subject,
                userSynonyms: studyMaterial?.meaningSynonyms ?? []
            )
        case .reading:
            isCorrect = AnswerChecker.checkReading(answer, for: subject)
        }

        if isCorrect {
            feedback = .correct
            isAwaitingRetryAdvance = false
            gradedIncorrectAnswer = nil

            guard let currentPrompt = quizPrompts.first else { return }
            let hasRemainingPromptForAssignment = quizPrompts.dropFirst().contains {
                $0.assignmentID == currentPrompt.assignmentID
            }

            gradedCorrectAnswer = LessonGradedCorrectAnswerSnapshot(
                assignmentID: currentPrompt.assignmentID,
                questionType: questionType == .reading ? .reading : .meaning,
                submittedAnswer: answer,
                requiresAssignmentCompletion: !hasRemainingPromptForAssignment
            )

            if hasRemainingPromptForAssignment {
                quizPrompts.removeFirst()
            }
            isAwaitingCorrectAdvance = true
            await persistSession()
            guard sessionIsActive else { return }
        } else {
            let expected = questionType == .meaning
                ? (subject.primaryMeaning ?? subject.acceptedMeanings.first ?? "N/A")
                : (subject.primaryReading ?? subject.acceptedReadings.first ?? "N/A")
            feedback = .incorrect(expected)
            isAwaitingRetryAdvance = true
            guard let currentPrompt = quizPrompts.first else { return }
            gradedCorrectAnswer = nil
            gradedIncorrectAnswer = LessonGradedIncorrectAnswerSnapshot(
                assignmentID: currentPrompt.assignmentID,
                questionType: questionType == .reading ? .reading : .meaning,
                submittedAnswer: answer,
                expectedAnswer: expected
            )
            await persistSession()
            guard sessionIsActive else { return }
        }
    }

    func retryPendingCompletion() async {
        guard sessionIsActive else { return }
        guard let assignmentID = pendingCompletionAssignmentID,
              !isSubmitting else {
            return
        }
        if state == .quizzing,
           quizPrompts.first?.assignmentID != assignmentID {
            return
        }
        guard state == .quizzing || isMissingAssignmentRecovery else { return }

        if completionIntentState == .confirmedNotStarted {
            await saveCompletedAssignment(
                assignmentID: assignmentID,
                answerToRestoreOnFailure: nil
            )
            guard sessionIsActive else { return }
        } else {
            await reconcilePendingCompletion(assignmentID: assignmentID)
            guard sessionIsActive else { return }
        }
    }

    func persistDraftAnswer() async {
        guard sessionIsActive else { return }
        guard state == .quizzing else { return }
        await persistSession()
        guard sessionIsActive else { return }
    }

    func recoverSessionPersistence() async {
        guard sessionIsActive else { return }
        guard let recovery = sessionPersistenceRecovery else { return }
        switch recovery {
        case .retryWrite:
            guard let operation = pendingSessionPersistenceOperation else { return }
            let restoredState = stateBeforePersistenceFailure
            sessionPersistenceRecovery = nil
            pendingSessionPersistenceOperation = nil
            stateBeforePersistenceFailure = nil
            if let restoredState {
                state = restoredState
            }
            let studySubjectID = state == .studying ? currentSubject?.id : nil
            let studyContentToken = studySubjectID.map { _ in beginInitialStudyContentLoad() }
            defer {
                if let studyContentToken, !isRetired {
                    endInitialStudyContentLoad(studyContentToken)
                }
            }
            let didRecover = await enqueueSessionPersistence(operation)
            guard sessionIsActive else { return }
            if didRecover,
               let studyContentToken,
               studyContentToken == initialStudyContentLoadGeneration,
               state == .studying,
               currentSubject?.id == studySubjectID,
               !Task.isCancelled {
                // Failed writes skip study-only content loaders. Reload the
                // recovered owner before allowing study navigation again.
                await loadCurrentStudyContent()
                guard sessionIsActive else { return }
            }
            if didRecover,
               let assignmentID = pendingCompletionAfterPersistenceRecoveryAssignmentID {
                pendingCompletionAfterPersistenceRecoveryAssignmentID = nil
                isSubmitting = true
                submissionActivity = .saving
                await submitPersistedLessonCompletion(assignmentID: assignmentID)
                guard sessionIsActive else { return }
                submissionActivity = nil
                isSubmitting = false
            }
            if sessionPersistenceRecovery == nil, restoredState == nil {
                state = .idle
                await load()
                guard sessionIsActive else { return }
            }
        case .resetQuarantine:
            do {
                try await repository.resetLessonSessionPersistence()
                guard sessionIsActive else { return }
                sessionPersistenceRecovery = nil
                pendingSessionPersistenceOperation = nil
                stateBeforePersistenceFailure = nil
                state = .idle
                await load()
                guard sessionIsActive else { return }
            } catch {
                guard sessionIsActive else { return }
                presentSessionPersistenceFailure(
                    error as? LessonSessionPersistenceError ?? .resetFailed,
                    operation: nil
                )
            }
        }
    }

    func continueAfterCorrectAnswer() async {
        guard sessionIsActive else { return }
        guard state == .quizzing, isAwaitingCorrectAdvance else { return }

        if let gradedCorrectAnswer,
           gradedCorrectAnswer.requiresAssignmentCompletion {
            self.gradedCorrectAnswer = nil
            isAwaitingCorrectAdvance = false
            await saveCompletedAssignment(
                assignmentID: gradedCorrectAnswer.assignmentID,
                answerToRestoreOnFailure: gradedCorrectAnswer.submittedAnswer
            )
            guard sessionIsActive else { return }
            return
        }

        gradedCorrectAnswer = nil
        gradedIncorrectAnswer = nil
        feedback = .none
        quizReferenceQuestionType = nil
        isAwaitingCorrectAdvance = false
        userAnswer = ""
        syncQuestionTypeWithCurrentPrompt()
        bindMeaningAnswerSource(
            to: quizPrompts.first.flatMap { meaningAnswerSourceOwner(for: $0) }
        )
        await persistSession()
        guard sessionIsActive else { return }
        if questionType == .meaning {
            await prepareMeaningAnswerSourceForCurrentPrompt()
            guard sessionIsActive else { return }
        }
    }

    func continueAfterIncorrectAnswer() async {
        guard sessionIsActive else { return }
        guard state == .quizzing,
              isAwaitingRetryAdvance,
              let assignmentID = quizPrompts.first?.assignmentID else {
            return
        }

        let previousSubjectID = currentSubject?.id
        let deferredPrompts = quizPrompts.filter { $0.assignmentID == assignmentID }
        quizPrompts.removeAll { $0.assignmentID == assignmentID }
        quizPrompts.append(contentsOf: deferredPrompts)
        feedback = .none
        quizReferenceQuestionType = nil
        isAwaitingCorrectAdvance = false
        isAwaitingRetryAdvance = false
        gradedCorrectAnswer = nil
        gradedIncorrectAnswer = nil
        userAnswer = ""
        syncQuestionTypeWithCurrentPrompt()
        bindMeaningAnswerSource(
            to: quizPrompts.first.flatMap { meaningAnswerSourceOwner(for: $0) }
        )
        await persistSession()
        guard sessionIsActive else { return }

        if questionType == .meaning {
            await prepareMeaningAnswerSourceForCurrentPrompt()
            guard sessionIsActive else { return }
        } else if currentSubject?.id != previousSubjectID {
            await loadStudyMaterial()
            guard sessionIsActive else { return }
        }
    }

    func nextSubjectWithoutQuiz() async {
        guard sessionIsActive else { return }
        guard contentReplayRequest == nil else { return }
        await moveToNextSubject()
        guard sessionIsActive else { return }
    }

    private func moveToNextSubject() async {
        guard sessionIsActive else { return }
        feedback = .none
        quizReferenceQuestionType = nil
        isAwaitingCorrectAdvance = false
        isAwaitingRetryAdvance = false
        gradedCorrectAnswer = nil
        gradedIncorrectAnswer = nil
        questionType = .meaning
        if let assignmentID = quizPrompts.first?.assignmentID ?? queue.first?.assignmentID {
            quizPrompts.removeAll { $0.assignmentID == assignmentID }
            queue.removeAll { $0.assignmentID == assignmentID }
        }

        await advanceAfterCompletedAssignment()
        guard sessionIsActive else { return }
    }

    private func advanceAfterCompletedAssignment() async {
        guard sessionIsActive else { return }
        pendingCompletionAssignmentID = nil
        pendingCompletionStartedAt = nil
        completionIntentState = nil
        feedback = .none
        quizReferenceQuestionType = nil
        isAwaitingCorrectAdvance = false
        isAwaitingRetryAdvance = false
        gradedCorrectAnswer = nil
        gradedIncorrectAnswer = nil
        userAnswer = ""
        if queue.isEmpty {
            bindMeaningAnswerSource(to: nil)
            state = .complete
            studyMaterial = nil
            quizPrompts = []
            await clearPersistedSession()
            guard sessionIsActive else { return }
        } else {
            syncQuestionTypeWithCurrentPrompt()
            bindMeaningAnswerSource(
                to: quizPrompts.first.flatMap { meaningAnswerSourceOwner(for: $0) }
            )
            state = .quizzing
            await persistSession()
            guard sessionIsActive else { return }
            if questionType == .meaning {
                await prepareMeaningAnswerSourceForCurrentPrompt()
                guard sessionIsActive else { return }
            } else {
                await loadStudyMaterial()
                guard sessionIsActive else { return }
            }
        }
    }

    private func saveCompletedAssignment(
        assignmentID: Int,
        answerToRestoreOnFailure: String?
    ) async {
        guard sessionIsActive else { return }
        isSubmitting = true
        submissionActivity = .saving
        defer {
            if !isRetired {
                submissionActivity = nil
                isSubmitting = false
            }
        }

        pendingCompletionAssignmentID = assignmentID
        if pendingCompletionStartedAt == nil {
            // Freeze study time once; retries and restoration keep this exact intent.
            pendingCompletionStartedAt = studyNow()
        }
        completionIntentState = .unknown
        if let answerToRestoreOnFailure {
            userAnswer = answerToRestoreOnFailure
        }
        let didPersist = await persistSession()
        guard sessionIsActive else { return }
        guard didPersist else {
            pendingCompletionAfterPersistenceRecoveryAssignmentID = assignmentID
            return
        }
        pendingCompletionAfterPersistenceRecoveryAssignmentID = nil
        await submitPersistedLessonCompletion(assignmentID: assignmentID)
        guard sessionIsActive else { return }
    }

    private func submitPersistedLessonCompletion(assignmentID: Int) async {
        guard sessionIsActive else { return }
        guard let startedAt = pendingCompletionStartedAt else {
            presentCompletionFailure("Lesson progress timestamp is missing.")
            await persistSession()
            guard sessionIsActive else { return }
            return
        }
        do {
            try await repository.completeLesson(
                assignmentID: assignmentID,
                startedAt: startedAt
            )
            guard sessionIsActive else { return }
            await finishReconciledCompletion(assignmentID: assignmentID)
            guard sessionIsActive else { return }
        } catch {
            guard sessionIsActive else { return }
            if case WaniKaniAccessDenial.startLesson = error {
                completionIntentState = .confirmedNotStarted
            }
            presentCompletionFailure(error.localizedDescription)
            await persistSession()
            guard sessionIsActive else { return }
        }
    }

    private func reconcilePendingCompletion(assignmentID: Int) async {
        guard sessionIsActive else { return }
        isSubmitting = true
        submissionActivity = .checkingStatus
        defer {
            if !isRetired {
                submissionActivity = nil
                isSubmitting = false
            }
        }

        completionIntentState = .unknown
        await persistSession()
        guard sessionIsActive else { return }

        do {
            let reconciliation = try await repository.reconcileLessonCompletion(assignmentID: assignmentID)
            guard sessionIsActive else { return }
            switch reconciliation {
            case .confirmedStarted:
                await finishReconciledCompletion(assignmentID: assignmentID)
                guard sessionIsActive else { return }
            case .confirmedNotStarted:
                completionIntentState = .confirmedNotStarted
                presentCompletionFailure("WaniKani confirmed this lesson was not started.")
                await persistSession()
                guard sessionIsActive else { return }
            }
        } catch {
            guard sessionIsActive else { return }
            presentCompletionFailure(error.localizedDescription)
            await persistSession()
            guard sessionIsActive else { return }
        }
    }

    private func presentCompletionFailure(_ message: String) {
        feedback = .submissionFailed(message)
        // The missing-assignment screen displays the failure state instead of quiz feedback.
        if isMissingAssignmentRecovery, sessionPersistenceRecovery == nil {
            state = .failed(message)
        }
    }

    var onConfirmedStudyChange: (() -> Void)?

    private func finishReconciledCompletion(assignmentID: Int) async {
        guard sessionIsActive else { return }
        pendingCompletionAssignmentID = nil
        pendingCompletionStartedAt = nil
        completionIntentState = nil
        if quizPrompts.first?.assignmentID == assignmentID {
            quizPrompts.removeFirst()
        }
        queue.removeAll { $0.assignmentID == assignmentID }
        onConfirmedStudyChange?()
        await advanceAfterCompletedAssignment()
        guard sessionIsActive else { return }
    }

    @discardableResult
    private func persistSession() async -> Bool {
        guard sessionIsActive else { return false }
        deferInitialSaveUntilPresented = false
        guard !queue.isEmpty || pendingCompletionAssignmentID != nil else {
            return await clearPersistedSession()
        }
        return await enqueueSessionPersistence(
            .save(currentLessonSessionSnapshot())
        )
    }

    @discardableResult
    private func clearPersistedSession() async -> Bool {
        guard sessionIsActive else { return false }
        return await enqueueSessionPersistence(.clear)
    }

    private enum SessionPersistenceOperation: Sendable {
        case save(LessonSessionSnapshot)
        case clear
    }

    private struct SessionPersistenceFailure: Sendable {
        let error: LessonSessionPersistenceError
        let operation: SessionPersistenceOperation
    }

    @discardableResult
    private func enqueueSessionPersistence(_ operation: SessionPersistenceOperation) async -> Bool {
        guard sessionIsActive else { return false }
        sessionPersistenceGeneration &+= 1
        let generation = sessionPersistenceGeneration
        let precedingTask = sessionPersistenceTail
        let repository = repository
        let task: Task<SessionPersistenceFailure?, Never> = Task { @MainActor [weak self] in
            let precedingFailure = await precedingTask?.value
            guard self?.sessionIsActive == true else {
                return SessionPersistenceFailure(error: .replacementFailed, operation: operation)
            }
            if let precedingFailure {
                return SessionPersistenceFailure(error: precedingFailure.error, operation: operation)
            }
            do {
                switch operation {
                case .save(let snapshot):
                    try await repository.persistLessonSession(snapshot)
                case .clear:
                    try await repository.discardPersistedLessonSession()
                }
                guard self?.sessionIsActive == true else {
                    return SessionPersistenceFailure(error: .replacementFailed, operation: operation)
                }
                return nil
            } catch let error as LessonSessionPersistenceError {
                return SessionPersistenceFailure(error: error, operation: operation)
            } catch {
                return SessionPersistenceFailure(error: .replacementFailed, operation: operation)
            }
        }
        sessionPersistenceTail = task
        let failure = await task.value
        guard sessionIsActive else { return false }
        if sessionPersistenceGeneration == generation { sessionPersistenceTail = nil }
        if let failure, sessionPersistenceGeneration == generation {
            presentSessionPersistenceFailure(failure.error, operation: failure.operation)
        }
        return failure == nil
    }

    private func presentSessionPersistenceFailure(
        _ error: LessonSessionPersistenceError,
        operation: SessionPersistenceOperation?
    ) {
        if stateBeforePersistenceFailure == nil, state != .loading {
            stateBeforePersistenceFailure = state
        }
        pendingSessionPersistenceOperation = operation
        let message = error.localizedDescription
        switch error {
        case .corruptedSessionQuarantined, .resetFailed:
            sessionPersistenceRecovery = .resetQuarantine(message)
        case .replacementFailed:
            sessionPersistenceRecovery = .retryWrite(message)
        }
        state = .failed(message)
    }

    private func currentLessonSessionSnapshot() -> LessonSessionSnapshot {
        let isCompletionRecovery = state == .quizzing || isMissingAssignmentRecovery
        return LessonSessionSnapshot(
            remainingAssignmentIDs: queue.map(\.assignmentID),
            totalAssignmentCount: totalAssignmentCount,
            phase: isCompletionRecovery ? .quizzing : .studying,
            questionType: questionType == .reading ? .reading : .meaning,
            currentStudyAssignmentID: state == .studying && queue.indices.contains(studyIndex)
                ? queue[studyIndex].assignmentID
                : nil,
            quizPrompts: isCompletionRecovery ? quizPrompts : nil,
            draftAnswer: isCompletionRecovery
                && gradedCorrectAnswer == nil
                && gradedIncorrectAnswer == nil
                ? nonblank(userAnswer)
                : nil,
            pendingCompletionAssignmentID: isCompletionRecovery
                ? pendingCompletionAssignmentID
                : nil,
            pendingCompletionStartedAt: isCompletionRecovery
                ? pendingCompletionStartedAt
                : nil,
            completionIntentState: isCompletionRecovery
                ? completionIntentState
                : nil,
            submissionErrorMessage: submissionErrorMessage,
            gradedCorrectAnswer: isCompletionRecovery ? gradedCorrectAnswer : nil,
            gradedIncorrectAnswer: isCompletionRecovery ? gradedIncorrectAnswer : nil
        )
    }

    private var isMissingAssignmentRecovery: Bool {
        guard pendingCompletionAssignmentID != nil else { return false }
        if case .failed = state { return true }
        return false
    }

    private var submissionErrorMessage: String? {
        guard case .submissionFailed(let message) = feedback else { return nil }
        return message
    }

    private func nonblank(_ value: String?) -> String? {
        guard let value,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return value
    }

    private func makeQuizPrompts(from queue: [LessonQueueItemSnapshot]) -> [LessonQuizPromptSnapshot] {
        queue.flatMap { item in
            var prompts = [
                LessonQuizPromptSnapshot(assignmentID: item.assignmentID, questionType: .meaning)
            ]
            if item.subject.hasReadings {
                prompts.append(
                    LessonQuizPromptSnapshot(assignmentID: item.assignmentID, questionType: .reading)
                )
            }
            return prompts
        }
    }

    private func restorePendingCompletionLock(
        from session: LessonSessionSnapshot,
        pendingItem: LessonQueueItemSnapshot
    ) {
        let pendingAssignmentID = pendingItem.assignmentID
        queue = [pendingItem] + queue.filter { $0.assignmentID != pendingAssignmentID }
        let restoredPrompts = restoredQuizPrompts(from: session, queue: queue)?.prompts
            ?? makeQuizPrompts(from: queue)
        let terminalQuestionType: LessonSessionSnapshot.QuestionType = pendingItem.subject.hasReadings
            ? .reading
            : .meaning
        quizPrompts = [
            LessonQuizPromptSnapshot(
                assignmentID: pendingAssignmentID,
                questionType: terminalQuestionType
            )
        ] + restoredPrompts.filter { $0.assignmentID != pendingAssignmentID }
        studyIndex = 0
        questionType = terminalQuestionType == .reading ? .reading : .meaning
        userAnswer = nonblank(session.draftAnswer) ?? ""
        pendingCompletionAssignmentID = pendingAssignmentID
        pendingCompletionStartedAt = session.pendingCompletionStartedAt
        completionIntentState = session.completionIntentState ?? .unknown
        feedback = .submissionFailed(
            session.submissionErrorMessage ?? "Lesson progress still needs to be saved."
        )
        quizReferenceQuestionType = questionType
    }

    private func restoredQuizPrompts(
        from session: LessonSessionSnapshot,
        queue: [LessonQueueItemSnapshot]
    ) -> RestoredQuizState? {
        let validAssignmentIDs = Set(queue.map(\.assignmentID))
        if let savedPrompts = session.quizPrompts, !savedPrompts.isEmpty {
            var seenPrompts = Set<LessonQuizPromptSnapshot>()
            var survivingPrompts = savedPrompts.filter {
                validAssignmentIDs.contains($0.assignmentID)
                    && seenPrompts.insert($0).inserted
            }
            let consumedGradedPrompt = canConsumeSavedGradedCorrectPrompt(
                from: session,
                prompts: survivingPrompts,
                queue: queue
            )
            if consumedGradedPrompt,
               survivingPrompts.first?.questionType == .meaning {
                survivingPrompts.removeFirst()
            }
            let restoresMeaningGradeForRetry = !consumedGradedPrompt
                && restoreConsumedMeaningPromptIfNeeded(
                    from: session,
                    prompts: &survivingPrompts,
                    queue: queue
                )
            let assignmentsWithValidPrompts = Set(
                survivingPrompts
                    .filter { isValid($0, for: queue) }
                    .map(\.assignmentID)
            )
            var repairedPrompts: [LessonQuizPromptSnapshot] = []
            for prompt in survivingPrompts {
                if isValid(prompt, for: queue) {
                    repairedPrompts.append(prompt)
                } else if !assignmentsWithValidPrompts.contains(prompt.assignmentID),
                          !repairedPrompts.contains(where: {
                              $0.assignmentID == prompt.assignmentID
                          }),
                          let item = queue.first(where: {
                              $0.assignmentID == prompt.assignmentID
                          }) {
                    repairedPrompts.append(contentsOf: makeQuizPrompts(from: [item]))
                }
            }

            let repairedAssignmentIDs = Set(repairedPrompts.map(\.assignmentID))
            for item in queue where !repairedAssignmentIDs.contains(item.assignmentID) {
                repairedPrompts.append(contentsOf: makeQuizPrompts(from: [item]))
            }
            return repairedPrompts.isEmpty
                ? nil
                : RestoredQuizState(
                    prompts: repairedPrompts,
                    consumedGradedPrompt: consumedGradedPrompt,
                    restoresMeaningGradeForRetry: restoresMeaningGradeForRetry
                )
        }

        guard savedCurrentQuizPrompt(from: session)?.assignmentID == queue.first?.assignmentID else {
            return nil
        }
        var prompts = makeQuizPrompts(from: queue)
        if session.questionType == .reading,
           queue.first?.subject.hasReadings == true,
           let firstAssignmentID = queue.first?.assignmentID {
            prompts.removeAll {
                $0.assignmentID == firstAssignmentID && $0.questionType == .meaning
            }
        }
        return prompts.isEmpty
            ? nil
            : RestoredQuizState(
                prompts: prompts,
                consumedGradedPrompt: false,
                restoresMeaningGradeForRetry: false
            )
    }

    private func canConsumeSavedGradedCorrectPrompt(
        from session: LessonSessionSnapshot,
        prompts: [LessonQuizPromptSnapshot],
        queue: [LessonQueueItemSnapshot]
    ) -> Bool {
        guard let gradedCorrectAnswer = session.gradedCorrectAnswer,
              session.gradedIncorrectAnswer == nil,
              session.draftAnswer == nil,
              session.pendingCompletionAssignmentID == nil,
              session.submissionErrorMessage == nil,
              gradedCorrectAnswer.questionType == .meaning,
              !gradedCorrectAnswer.requiresAssignmentCompletion,
              !gradedCorrectAnswer.submittedAnswer
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty,
              let queueItem = queue.first(where: {
                  $0.assignmentID == gradedCorrectAnswer.assignmentID
              }),
              queueItem.subject.hasReadings,
              persistedPromptsRepresentConsumedMeaning(
                prompts,
                assignmentID: gradedCorrectAnswer.assignmentID
              ),
              isAcceptedAnswer(
                  gradedCorrectAnswer.submittedAnswer,
                  questionType: .meaning,
                  subject: queueItem.subject
              ) else {
            return false
        }
        return true
    }

    private func persistedPromptsRepresentConsumedMeaning(
        _ prompts: [LessonQuizPromptSnapshot],
        assignmentID: Int
    ) -> Bool {
        if prompts.count >= 2,
           prompts[0] == LessonQuizPromptSnapshot(
            assignmentID: assignmentID,
            questionType: .meaning
           ),
           prompts[1] == LessonQuizPromptSnapshot(
            assignmentID: assignmentID,
            questionType: .reading
           ) {
            return !prompts.dropFirst(2).contains { $0.assignmentID == assignmentID }
        }
        guard prompts.first == LessonQuizPromptSnapshot(
            assignmentID: assignmentID,
            questionType: .reading
        ) else {
            return false
        }
        return !prompts.dropFirst().contains { $0.assignmentID == assignmentID }
    }

    private func restoreConsumedMeaningPromptIfNeeded(
        from session: LessonSessionSnapshot,
        prompts: inout [LessonQuizPromptSnapshot],
        queue: [LessonQueueItemSnapshot]
    ) -> Bool {
        guard let owner = savedGradedMeaningAnswerSourceOwner(from: session, queue: queue),
              persistedPromptsRepresentConsumedMeaning(
                prompts,
                assignmentID: owner.assignmentID
              ),
              prompts.first?.questionType == .reading else {
            return false
        }
        prompts.insert(
            LessonQuizPromptSnapshot(
                assignmentID: owner.assignmentID,
                questionType: .meaning
            ),
            at: 0
        )
        return true
    }

    private func restoredMeaningAnswerSourceOwner(
        from session: LessonSessionSnapshot,
        queue: [LessonQueueItemSnapshot]
    ) -> LessonMeaningAnswerSourceOwner? {
        if let owner = savedGradedMeaningAnswerSourceOwner(from: session, queue: queue) {
            return owner
        }
        guard let savedPrompt = savedCurrentQuizPrompt(from: session) else { return nil }
        return meaningAnswerSourceOwner(for: savedPrompt)
    }

    private func savedGradedMeaningAnswerSourceOwner(
        from session: LessonSessionSnapshot,
        queue: [LessonQueueItemSnapshot]
    ) -> LessonMeaningAnswerSourceOwner? {
        guard session.phase == .quizzing,
              let gradedCorrectAnswer = session.gradedCorrectAnswer,
              session.gradedIncorrectAnswer == nil,
              session.draftAnswer == nil,
              session.pendingCompletionAssignmentID == nil,
              session.submissionErrorMessage == nil,
              gradedCorrectAnswer.questionType == .meaning,
              !gradedCorrectAnswer.requiresAssignmentCompletion,
              !gradedCorrectAnswer.submittedAnswer
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty,
              let subjectID = queue.first(where: {
                  $0.assignmentID == gradedCorrectAnswer.assignmentID
              })?.subject.id else {
            return nil
        }
        return LessonMeaningAnswerSourceOwner(
            assignmentID: gradedCorrectAnswer.assignmentID,
            subjectID: subjectID
        )
    }

    private func savedCurrentQuizPrompt(
        from session: LessonSessionSnapshot
    ) -> LessonQuizPromptSnapshot? {
        if let savedPrompt = session.quizPrompts?.first {
            return savedPrompt
        }
        guard let assignmentID = session.remainingAssignmentIDs.first else {
            return nil
        }
        return LessonQuizPromptSnapshot(
            assignmentID: assignmentID,
            questionType: session.questionType
        )
    }

    private func isValid(
        _ prompt: LessonQuizPromptSnapshot,
        for queue: [LessonQueueItemSnapshot]
    ) -> Bool {
        guard let item = queue.first(where: { $0.assignmentID == prompt.assignmentID }) else {
            return false
        }
        switch prompt.questionType {
        case .meaning:
            return true
        case .reading:
            return item.subject.hasReadings
        }
    }

    private func isCanonicalTerminalPrompt(
        _ prompt: LessonQuizPromptSnapshot?,
        in prompts: [LessonQuizPromptSnapshot],
        queue: [LessonQueueItemSnapshot]
    ) -> Bool {
        guard let prompt,
              let item = queue.first(where: { $0.assignmentID == prompt.assignmentID }) else {
            return false
        }
        let terminalQuestionType: LessonSessionSnapshot.QuestionType = item.subject.hasReadings
            ? .reading
            : .meaning
        return prompt.questionType == terminalQuestionType
            && !prompts.dropFirst().contains { $0.assignmentID == prompt.assignmentID }
    }

    private func restoredGradedCorrectAnswer(
        from session: LessonSessionSnapshot,
        queue: [LessonQueueItemSnapshot]
    ) -> LessonGradedCorrectAnswerSnapshot? {
        guard let gradedCorrectAnswer = session.gradedCorrectAnswer,
              session.gradedIncorrectAnswer == nil,
              session.draftAnswer == nil,
              session.pendingCompletionAssignmentID == nil,
              session.submissionErrorMessage == nil,
              !gradedCorrectAnswer.submittedAnswer
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty,
              let queueItem = queue.first(where: {
                  $0.assignmentID == gradedCorrectAnswer.assignmentID
              }),
              let currentPrompt = quizPrompts.first,
              currentPrompt.assignmentID == gradedCorrectAnswer.assignmentID,
              !quizPrompts.dropFirst().contains(where: {
                  $0.assignmentID == gradedCorrectAnswer.assignmentID
              }) else {
            return nil
        }

        let canonicallyRequiresCompletion: Bool
        switch gradedCorrectAnswer.questionType {
        case .meaning:
            canonicallyRequiresCompletion = !queueItem.subject.hasReadings
        case .reading:
            guard queueItem.subject.hasReadings else { return nil }
            canonicallyRequiresCompletion = true
        }
        guard gradedCorrectAnswer.requiresAssignmentCompletion == canonicallyRequiresCompletion else {
            return nil
        }

        if canonicallyRequiresCompletion {
            guard currentPrompt.questionType == gradedCorrectAnswer.questionType else {
                return nil
            }
        } else {
            guard gradedCorrectAnswer.questionType == .meaning,
                  currentPrompt.questionType == .reading else {
                return nil
            }
        }

        guard isAcceptedAnswer(
            gradedCorrectAnswer.submittedAnswer,
            questionType: gradedCorrectAnswer.questionType,
            subject: queueItem.subject
        ) else {
            return nil
        }

        return gradedCorrectAnswer
    }

    private func restoredGradedIncorrectAnswer(
        from session: LessonSessionSnapshot,
        queue: [LessonQueueItemSnapshot]
    ) -> LessonGradedIncorrectAnswerSnapshot? {
        guard let gradedIncorrectAnswer = session.gradedIncorrectAnswer,
              session.gradedCorrectAnswer == nil,
              session.draftAnswer == nil,
              session.pendingCompletionAssignmentID == nil,
              session.submissionErrorMessage == nil,
              !gradedIncorrectAnswer.submittedAnswer
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty,
              !gradedIncorrectAnswer.expectedAnswer
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty,
              let currentPrompt = quizPrompts.first,
              currentPrompt.assignmentID == gradedIncorrectAnswer.assignmentID,
              currentPrompt.questionType == gradedIncorrectAnswer.questionType,
              let queueItem = queue.first(where: {
                  $0.assignmentID == gradedIncorrectAnswer.assignmentID
              }) else {
            return nil
        }

        let canonicalExpected: String?
        switch gradedIncorrectAnswer.questionType {
        case .meaning:
            canonicalExpected = queueItem.subject.primaryMeaning
                ?? queueItem.subject.acceptedMeanings.first
        case .reading:
            guard queueItem.subject.hasReadings else { return nil }
            canonicalExpected = queueItem.subject.primaryReading
                ?? queueItem.subject.acceptedReadings.first
        }
        guard canonicalExpected == gradedIncorrectAnswer.expectedAnswer else {
            return nil
        }
        guard !isAcceptedAnswer(
            gradedIncorrectAnswer.submittedAnswer,
            questionType: gradedIncorrectAnswer.questionType,
            subject: queueItem.subject
        ) else {
            return nil
        }

        return gradedIncorrectAnswer
    }

    private func isAcceptedAnswer(
        _ answer: String,
        questionType: LessonSessionSnapshot.QuestionType,
        subject: SubjectSnapshot
    ) -> Bool {
        switch questionType {
        case .meaning:
            let cachedSynonyms = studyMaterial?.subjectID == subject.id
                ? studyMaterial?.meaningSynonyms ?? []
                : []
            return AnswerChecker.checkMeaning(
                answer,
                for: subject,
                userSynonyms: cachedSynonyms
            )
        case .reading:
            return AnswerChecker.checkReading(answer, for: subject)
        }
    }

    private func syncQuestionTypeWithCurrentPrompt() {
        guard let prompt = quizPrompts.first else {
            questionType = .meaning
            return
        }
        questionType = prompt.questionType == .reading ? .reading : .meaning
    }

    private func orderedQueue(
        _ queue: [LessonQueueItemSnapshot],
        matching assignmentIDs: [Int]
    ) -> [LessonQueueItemSnapshot] {
        let itemsByID = Dictionary(uniqueKeysWithValues: queue.map { ($0.assignmentID, $0) })
        return assignmentIDs.compactMap { itemsByID[$0] }
    }

    private func interleaved(_ items: [LessonQueueItemSnapshot]) -> [LessonQueueItemSnapshot] {
        let itemsByLevel = Dictionary(grouping: items, by: { $0.subject.level })
        return itemsByLevel.keys.sorted().flatMap { level in
            interleavedSubjectTypes(itemsByLevel[level] ?? [])
        }
    }

    private func interleavedSubjectTypes(
        _ items: [LessonQueueItemSnapshot]
    ) -> [LessonQueueItemSnapshot] {
        let orderedGroups = Dictionary(grouping: items, by: { $0.subject.object })
            .values
            .filter { !$0.isEmpty }
            .sorted { lhs, rhs in
                guard let lhsFirst = lhs.first, let rhsFirst = rhs.first else { return false }
                return subjectTypeOrder(lhsFirst.subject.object) < subjectTypeOrder(rhsFirst.subject.object)
            }

        var result: [LessonQueueItemSnapshot] = []
        var index = 0
        while result.count < items.count {
            for group in orderedGroups where group.indices.contains(index) {
                result.append(group[index])
            }
            index += 1
        }
        return result
    }

    private func subjectTypeOrder(_ subjectType: String) -> Int {
        switch subjectType {
        case "radical": return 0
        case "kanji": return 1
        case "vocabulary": return 2
        case "kana_vocabulary": return 3
        default: return 4
        }
    }

    private func initialRelatedContentState(
        for declaredIDs: [Int],
        ownerFamily: LessonRelatedContentOwnerFamily?
    ) -> LessonRelatedContentState {
        return LessonRelatedContentState(
            status: declaredIDs.isEmpty ? .idle : .loading,
            ownerFamily: ownerFamily,
            subjects: [],
            missingSubjectIDs: declaredIDs,
            message: nil
        )
    }

    private func loadRelatedContentFamily(
        _ family: LessonRelatedContentFamily,
        requestedIDs: [Int],
        declaredIDs: [Int],
        retainedSubjects: [SubjectSnapshot],
        owner: RelatedContentOwner
    ) async {
        guard sessionIsActive else { return }
        guard !requestedIDs.isEmpty else { return }

        do {
            let fetchedSubjects = try await repository.fetchRelatedSubjects(ids: requestedIDs)
            guard sessionIsActive else { return }
            guard canPublishRelatedContent(for: owner) else { return }
            let subjects = mergedRelatedSubjects(
                retainedSubjects + fetchedSubjects,
                matching: declaredIDs
            )
            let resolvedIDs = Set(subjects.map(\.id))
            let missingIDs = declaredIDs.filter { !resolvedIDs.contains($0) }
            let status: LessonRelatedContentState.Status
            if missingIDs.isEmpty {
                status = .loaded
            } else if subjects.isEmpty {
                status = .failed
            } else {
                status = .partial
            }
            setRelatedContentState(
                LessonRelatedContentState(
                    status: status,
                    ownerFamily: relatedContentState(for: family).ownerFamily,
                    subjects: subjects,
                    missingSubjectIDs: missingIDs,
                    message: missingIDs.isEmpty ? nil : unavailableRelatedContentMessage(count: missingIDs.count)
                ),
                for: family
            )
        } catch {
            guard canPublishRelatedContent(for: owner) else { return }
            let retainedIDs = Set(retainedSubjects.map(\.id))
            setRelatedContentState(
                LessonRelatedContentState(
                    status: .failed,
                    ownerFamily: relatedContentState(for: family).ownerFamily,
                    subjects: mergedRelatedSubjects(retainedSubjects, matching: declaredIDs),
                    missingSubjectIDs: declaredIDs.filter { !retainedIDs.contains($0) },
                    message: error.localizedDescription
                ),
                for: family
            )
        }
    }

    private func relatedContentState(
        for family: LessonRelatedContentFamily
    ) -> LessonRelatedContentState {
        switch family {
        case .components: relatedComponentsState
        case .examples: relatedExamplesState
        }
    }

    private func setRelatedContentState(
        _ state: LessonRelatedContentState,
        for family: LessonRelatedContentFamily
    ) {
        switch family {
        case .components:
            relatedComponentsState = state
        case .examples:
            relatedExamplesState = state
        }
    }

    private func canPublishRelatedContent(for owner: RelatedContentOwner) -> Bool {
        sessionIsActive && state == .studying && currentSubject?.id == owner.subjectID && relatedContentOwner == owner
    }

    private func orderedUniqueIDs(_ ids: [Int]) -> [Int] {
        var seen: Set<Int> = []
        return ids.filter { seen.insert($0).inserted }
    }

    private func mergedRelatedSubjects(
        _ subjects: [SubjectSnapshot],
        matching ids: [Int]
    ) -> [SubjectSnapshot] {
        let declaredIDs = Set(ids)
        var subjectsByID: [Int: SubjectSnapshot] = [:]
        for subject in subjects where declaredIDs.contains(subject.id) && subjectsByID[subject.id] == nil {
            subjectsByID[subject.id] = subject
        }
        return ids.compactMap { subjectsByID[$0] }
    }

    private func unavailableRelatedContentMessage(count: Int) -> String {
        count == 1
            ? "1 related subject is unavailable."
            : "\(count) related subjects are unavailable."
    }

    private func orderedSubjects(_ subjects: [SubjectSnapshot], matching ids: [Int]) -> [SubjectSnapshot] {
        mergedRelatedSubjects(subjects, matching: orderedUniqueIDs(ids))
    }
}

import Foundation
import Combine
import WaniKaniCore

struct ExtraStudyLessonReplaySeed: Equatable, Sendable {
    let orderedSubjectIDs: [Int]
    let subjects: [SubjectSnapshot]
}




enum ExtraStudyAuxiliaryFeedback: Equatable, Sendable {
    case acceptedAlternativeMeaning
    case rejectedMeaning

    var message: String {
        switch self {
        case .acceptedAlternativeMeaning:
            "Accepted alternative meaning."
        case .rejectedMeaning:
            "That meaning is not accepted. Try another meaning."
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .acceptedAlternativeMeaning:
            "Accepted alternative meaning"
        case .rejectedMeaning:
            "Answer warning. That meaning is not accepted. Try another meaning."
        }
    }

    var accessibilityIdentifier: String {
        switch self {
        case .acceptedAlternativeMeaning:
            "extra-study-accepted-auxiliary-meaning"
        case .rejectedMeaning:
            "extra-study-rejected-auxiliary-meaning"
        }
    }
}



extension ExtraStudyMode {
    var extraStudyDisplayTitle: String {
        switch self {
        case .recentLessons: "Recent Lessons"
        case .recentMistakes: "Recent Mistakes"
        case .burnedItems: "Burned Items"
        }
    }
}

struct ExtraStudyStaleSessionRecovery: Equatable, Sendable {
    let mode: ExtraStudyMode
    let progressText: String

    var summaryText: String {
        "\(mode.extraStudyDisplayTitle): \(progressText)"
    }

    init(projection: ExtraStudySavedSessionProjection) {
        mode = projection.mode
        progressText = projection.progressText
    }

    init(mode: ExtraStudyMode, protectedLegacyItemCount itemCount: Int) {
        self.mode = mode
        progressText = "\(itemCount) saved \(itemCount == 1 ? "item" : "items")"
    }
}

@MainActor
protocol ExtraStudySessionStoring: AnyObject {
    func loadSession() -> ExtraStudySessionSnapshot?
    func saveSession(_ session: ExtraStudySessionSnapshot)
    func clearSession()
    func loadSessionState() -> ExtraStudySessionStoreLoadState
    func saveSessionState(_ session: ExtraStudySessionSnapshot) -> ExtraStudySessionStoreSaveState
    func quarantineSession()
    func resetQuarantinedSession()
}

enum ExtraStudySessionStoreLoadState: Equatable {
    case empty
    case loaded(ExtraStudySessionSnapshot)
    case writeFailed(ExtraStudySessionSnapshot)
    case corrupt
}

enum ExtraStudySessionStoreSaveState: Equatable {
    case saved
    case failed
    case blockedByCorruption
}

enum ExtraStudySessionStoreScript: Equatable {
    case writeFailsOnce
}

extension ExtraStudySessionStoring {
    func loadSessionState() -> ExtraStudySessionStoreLoadState {
        loadSession().map { .loaded($0) } ?? .empty
    }

    func saveSessionState(_ session: ExtraStudySessionSnapshot) -> ExtraStudySessionStoreSaveState {
        saveSession(session)
        return .saved
    }

    func quarantineSession() {
        clearSession()
    }

    func resetQuarantinedSession() {
        clearSession()
    }
}

@MainActor
final class UserDefaultsExtraStudySessionStore: ExtraStudySessionStoring {
    private let defaults: UserDefaults
    private let key: String
    private let script: ExtraStudySessionStoreScript?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(
        defaults: UserDefaults,
        key: String,
        script: ExtraStudySessionStoreScript? = nil
    ) {
        self.defaults = defaults
        self.key = key
        self.script = script
    }

    static func quarantineKey(for key: String) -> String {
        "\(key).quarantine"
    }

    static func accountScopedKeys(for key: String) -> [String] {
        [
            key,
            pendingWriteKey(for: key),
            quarantineKey(for: key),
            corruptionMarkerKey(for: key),
            writeFailureConsumedKey(for: key)
        ]
    }

    private static func pendingWriteKey(for key: String) -> String {
        "\(key).pendingWrite"
    }

    private static func corruptionMarkerKey(for key: String) -> String {
        "\(key).corrupt"
    }

    private static func writeFailureConsumedKey(for key: String) -> String {
        "\(key).writeFailureConsumed"
    }

    func loadSession() -> ExtraStudySessionSnapshot? {
        switch loadSessionState() {
        case let .loaded(session), let .writeFailed(session):
            return session
        case .empty, .corrupt:
            return nil
        }
    }

    func loadSessionState() -> ExtraStudySessionStoreLoadState {
        guard !hasCorruptionEvidence else { return .corrupt }
        if let pendingValue = defaults.object(forKey: Self.pendingWriteKey(for: key)) {
            guard let pendingData = pendingValue as? Data else {
                quarantine(propertyListData(for: pendingValue))
                return .corrupt
            }
            guard let session = ExtraStudySessionSnapshot.decodeStoredSession(pendingData, using: decoder) else {
                quarantine(pendingData)
                return .corrupt
            }
            return .writeFailed(session)
        }
        guard let storedValue = defaults.object(forKey: key) else { return .empty }
        guard let data = storedValue as? Data else {
            quarantine(propertyListData(for: storedValue))
            return .corrupt
        }

        guard let session = ExtraStudySessionSnapshot.decodeStoredSession(data, using: decoder) else {
            quarantine(data)
            return .corrupt
        }
        return .loaded(session)
    }

    func saveSession(_ session: ExtraStudySessionSnapshot) {
        _ = saveSessionState(session)
    }

    func saveSessionState(_ session: ExtraStudySessionSnapshot) -> ExtraStudySessionStoreSaveState {
        guard !hasCorruptionEvidence else { return .blockedByCorruption }
        let encodedSession: Data
        do {
            encodedSession = try session.encodedForStorage(using: encoder)
        } catch {
            return .failed
        }
        defaults.set(encodedSession, forKey: Self.pendingWriteKey(for: key))
        if script == .writeFailsOnce,
           !defaults.bool(forKey: Self.writeFailureConsumedKey(for: key)) {
            defaults.set(true, forKey: Self.writeFailureConsumedKey(for: key))
            return .failed
        }
        defaults.set(encodedSession, forKey: key)
        defaults.removeObject(forKey: Self.pendingWriteKey(for: key))
        return .saved
    }

    func clearSession() {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: Self.pendingWriteKey(for: key))
    }

    func quarantineSession() {
        guard !hasCorruptionEvidence else { return }
        guard let storedValue = defaults.object(forKey: Self.pendingWriteKey(for: key))
            ?? defaults.object(forKey: key) else {
            defaults.set(true, forKey: Self.corruptionMarkerKey(for: key))
            return
        }
        let evidence = (storedValue as? Data) ?? propertyListData(for: storedValue)
        quarantine(evidence)
    }

    func resetQuarantinedSession() {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: Self.pendingWriteKey(for: key))
        defaults.removeObject(forKey: Self.quarantineKey(for: key))
        defaults.removeObject(forKey: Self.corruptionMarkerKey(for: key))
        defaults.removeObject(forKey: Self.writeFailureConsumedKey(for: key))
    }

    private var hasCorruptionEvidence: Bool {
        defaults.object(forKey: Self.corruptionMarkerKey(for: key)) != nil
            || defaults.object(forKey: Self.quarantineKey(for: key)) != nil
    }

    private func quarantine(_ evidence: Data) {
        // Preserve evidence and the durable guard before removing the active value.
        // A reconstruction therefore cannot interpret a partial quarantine as empty.
        defaults.set(evidence, forKey: Self.quarantineKey(for: key))
        defaults.set(true, forKey: Self.corruptionMarkerKey(for: key))
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: Self.pendingWriteKey(for: key))
    }

    private func propertyListData(for value: Any) -> Data {
        (try? PropertyListSerialization.data(
            fromPropertyList: value,
            format: .binary,
            options: 0
        )) ?? Data(String(reflecting: value).utf8)
    }
}

protocol ExtraStudyQueueRandomizing {
    func randomize(_ subjects: [SubjectSnapshot]) -> [SubjectSnapshot]
}

struct SystemExtraStudyQueueRandomizer: ExtraStudyQueueRandomizing {
    func randomize(_ subjects: [SubjectSnapshot]) -> [SubjectSnapshot] {
        subjects.shuffled()
    }
}

protocol ExtraStudyPronunciationSeedGenerating {
    func makeSeed() -> Int
}

struct SystemExtraStudyPronunciationSeedGenerator: ExtraStudyPronunciationSeedGenerating {
    func makeSeed() -> Int {
        Int.random(in: 0...Int.max)
    }
}

@MainActor
final class ExtraStudyViewModel: ObservableObject {
    private static let recentMistakesMaximumFreshnessLifetime: TimeInterval = 5 * 60
    static let maximumRetryAfterSeconds = 86_400

    enum SessionPersistenceIssue: Equatable {
        case writeFailed
        case corrupt
        case levelUnavailable

        var title: String {
            switch self {
            case .writeFailed: "Extra Study wasn’t saved"
            case .corrupt: "Saved Extra Study data needs reset"
            case .levelUnavailable: "Practice paused"
            }
        }

        var message: String {
            switch self {
            case .writeFailed:
                "Your latest answer and progress are protected for recovery, but the saved session wasn’t updated. Retry Save before continuing or leaving."
            case .corrupt:
                "This device preserved the unreadable saved-session evidence. New Extra Study sessions stay blocked until you explicitly reset it."
            case .levelUnavailable:
                "Your saved session includes a level you can’t access. Sync your account and try again. "
                    + "Your answers will stay on this device."
            }
        }
    }

    enum ModeProgress: Equatable {
        case remainingOfTotal(remaining: Int, total: Int)
        case recentMistakes(count: Int)
        case recentMistakesUnavailable

        var text: String {
            switch self {
            case let .remainingOfTotal(remaining, total):
                return "\(remaining) of \(total) items left"
            case let .recentMistakes(count):
                return ExtraStudyViewModel.mistakeWindowText(count: count)
            case .recentMistakesUnavailable:
                return "Recent mistake count unavailable until queues refresh"
            }
        }
    }

    struct ProtectedLegacySession: Equatable {
        let mode: ExtraStudyMode
        let itemCount: Int
    }

    enum EndSessionPhase: Equatable {
        case active
        case completed
    }

    struct EndSessionConfirmation: Equatable {
        let mode: ExtraStudyMode
        let phase: EndSessionPhase
        let remainingSubjectCount: Int
    }

    enum DirectNavigationResult: Equatable {
        case resumedExistingSession
        case startedRequestedMode
        case unavailable
        case failed(String)
    }

    enum State: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    enum LoadFailure: Equatable, Sendable {
        case offline
        case server(statusCode: Int)
        case rateLimited(retryAfter: Int)
        case other(message: String)
    }

    enum QuestionType: Equatable {
        case meaning
        case reading
    }

    struct KanaChartOwner: Equatable, Identifiable {
        let id = UUID()
    }

    enum Feedback: Equatable {
        case none
        case correct
        case incorrect(expected: String)
        case guidance(ExtraStudyRetryGuidance)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var loadFailure: LoadFailure?
    @Published private(set) var consecutiveLoadFailureCount = 0
    @Published private(set) var retryNotBefore: Date?
    @Published private(set) var loadIsRunning = false
    @Published private(set) var snapshot: ExtraStudySnapshot = .empty
    @Published private(set) var selectedMode: ExtraStudyMode? {
        didSet {
            if selectedMode != oldValue { mixUpHistory = .init() }
        }
    }
    @Published private(set) var mixUpHistory = ExtraStudyMixUpHistory()
    @Published private(set) var currentIndex = 0
    @Published private(set) var questionType: QuestionType = .meaning
    @Published private(set) var feedback: Feedback = .none
    @Published private(set) var completedMode: ExtraStudyMode?
    @Published private(set) var completedQuestionCount = 0
    @Published private(set) var completedSubjectCount = 0
    @Published var requiresExactSpelling: Bool {
        didSet { spellingPreference?.isEnabled = requiresExactSpelling }
    }
    @Published private(set) var shouldAutoplayAudio = false
    @Published private(set) var pronunciationVoicePreference: PronunciationVoicePreference = .preferMasculine
    @Published private(set) var isSessionPresented = false
    @Published private(set) var endSessionConfirmation: EndSessionConfirmation?
    @Published private(set) var protectedLegacySession: ProtectedLegacySession?
    @Published private(set) var savedSessionProjection: ExtraStudySavedSessionProjection?
    @Published private(set) var sessionPersistenceIssue: SessionPersistenceIssue? {
        didSet {
            if sessionPersistenceIssue != nil {
                kanaChartOwner = nil
            }
        }
    }
    @Published private(set) var kanaChartOwner: KanaChartOwner?
    @Published private(set) var isProtectedLegacyDiscardConfirmationPresented = false

    var auxiliaryFeedback: ExtraStudyAuxiliaryFeedback? {
        guard questionType == .meaning,
              let subject = currentSubject else {
            return nil
        }

        switch feedback {
        case .correct:
            let whitelistedMeanings = subject.auxiliaryMeanings
                .filter { $0.type == "whitelist" }
                .map(\.meaning)
            let evaluation = AnswerChecker.evaluate(
                userAnswer,
                for: subject,
                questionKind: .meaning,
                userSynonyms: whitelistedMeanings
            )
            return evaluation == .whitelistedMeaning ? .acceptedAlternativeMeaning : nil
        case .incorrect:
            let rejectedMeanings = subject.auxiliaryMeanings
                .filter { $0.type == "blacklist" }
                .map(\.meaning)
            return AnswerChecker.checkAnswer(userAnswer, against: rejectedMeanings)
                ? .rejectedMeaning
                : nil
        case .none, .guidance:
            return nil
        }
    }
    @Published private(set) var recentMistakesObservedAt: Date?
    @Published private(set) var recentMistakesRefreshDeadline: Date?
    @Published private(set) var recentMistakesRequiresRefresh = false
    @Published var userAnswer = "" {
        didSet {
            if !isApplyingSessionTransition && !isRestoringSession {
                persistSessionIfNeeded()
            }
        }
    }

    private let repository: ExtraStudyRepositoryProtocol
    private let settingsRepository: SettingsRepositoryProtocol?
    private let sessionStore: ExtraStudySessionStoring?
    private let spellingPreference: ExtraStudySpellingPreference?
    private let maximumSubjectLevel: @MainActor () -> Int
    private let rolloverRandomizer: any ExtraStudyQueueRandomizing
    private let pronunciationSeedGenerator: any ExtraStudyPronunciationSeedGenerating
    private let clock: @MainActor () -> Date
    private(set) var pronunciationSelectionSeed: Int?
    private var queue: [SubjectSnapshot] = []
    private var pendingRolloverSubjectIDsByMode: [ExtraStudyMode: [Int]] = [:]
    private var modesAwaitingRollover: Set<ExtraStudyMode> = []
    private var pendingRolloverQueue: (mode: ExtraStudyMode, subjects: [SubjectSnapshot])?
    private var isApplyingSessionTransition = false
    private var isRestoringSession = false
    private var pendingSessionPersistenceSnapshot: ExtraStudySessionSnapshot?
    private var latestLoadGeneration: UInt = 0
    private var recentMistakesExpiryTask: Task<Void, Never>?
    private var activeLoadRecovery: LoadRecovery?

    private struct LoadRecovery {
        let state: State
        let failure: LoadFailure?
        let failureCount: Int
        let retryNotBefore: Date?
        let voicePreference: PronunciationVoicePreference
        let autoplayAudio: Bool
    }

    init(
        repository: ExtraStudyRepositoryProtocol,
        settingsRepository: SettingsRepositoryProtocol? = nil,
        sessionStore: ExtraStudySessionStoring? = nil,
        spellingPreference: ExtraStudySpellingPreference? = nil,
        maximumSubjectLevel: @escaping @MainActor () -> Int = { 60 },
        rolloverRandomizer: any ExtraStudyQueueRandomizing = SystemExtraStudyQueueRandomizer(),
        pronunciationSeedGenerator: any ExtraStudyPronunciationSeedGenerating =
            SystemExtraStudyPronunciationSeedGenerator(),
        clock: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.repository = repository
        self.settingsRepository = settingsRepository
        self.sessionStore = sessionStore
        self.spellingPreference = spellingPreference
        self.requiresExactSpelling = spellingPreference?.isEnabled ?? false
        self.maximumSubjectLevel = maximumSubjectLevel
        self.rolloverRandomizer = rolloverRandomizer
        self.pronunciationSeedGenerator = pronunciationSeedGenerator
        self.clock = clock
    }

    var isStudying: Bool { selectedMode != nil && currentIndex < queue.count }
    var hasResumableSession: Bool { isStudying || completedMode != nil }
    var hasProtectedLegacySession: Bool { protectedLegacySession != nil }
    var isSessionInteractionBlockedByPersistence: Bool {
        sessionPersistenceIssue != nil
    }
    var isShowingStaleSession: Bool {
        guard hasResumableSession || hasProtectedLegacySession else { return false }
        switch state {
        case .loading, .failed:
            return true
        case .idle, .loaded:
            return false
        }
    }
    var staleSessionRecovery: ExtraStudyStaleSessionRecovery? {
        guard isShowingStaleSession else { return nil }
        if let savedSessionProjection {
            return ExtraStudyStaleSessionRecovery(projection: savedSessionProjection)
        }
        if let protectedLegacySession {
            return ExtraStudyStaleSessionRecovery(
                mode: protectedLegacySession.mode,
                protectedLegacyItemCount: protectedLegacySession.itemCount
            )
        }
        return nil
    }
    var isLoadInProgress: Bool {
        loadIsRunning
    }
    var canRetryLoad: Bool {
        canRetryLoad(at: clock())
    }
    var canStartLoadNow: Bool {
        canStartLoad(at: clock())
    }
    var currentSubject: SubjectSnapshot? { isStudying ? queue[currentIndex] : nil }

    var mixUpQuery: ExtraStudyMixUp? {
        guard case .incorrect = feedback, isSessionPresented, state == .loaded,
              !isSessionInteractionBlockedByPersistence, endSessionConfirmation == nil,
              let subject = currentSubject, let characters = subject.characters, !characters.isEmpty else {
            return nil
        }
        return ExtraStudyMixUp(
            prompt: subject, answer: userAnswer, kind: questionType == .meaning ? .meaning : .reading,
            requiresExactSpelling: requiresExactSpelling
        )
    }

    func findMixUp(_ query: ExtraStudyMixUp) async throws -> ExtraStudyMixUp.Result {
        let generation = latestLoadGeneration
        let mistakeID = mixUpHistory.mistakeID
        guard mixUpQuery == query else { throw CancellationError() }
        let result = try await repository.findMixUp(query, in: snapshot)
        try Task.checkCancellation()
        guard generation == latestLoadGeneration, mistakeID == mixUpHistory.mistakeID,
              mixUpQuery == query, canAccess([query.prompt]) else {
            throw CancellationError()
        }
        if case let .matches(prompt, alternatives) = result {
            let maximum = maximumSubjectLevel()
            let visible = alternatives.filter { $0.subject.level > 0 && $0.subject.level <= maximum }
            if visible.count == 1 {
                mixUpHistory.record(query, matchID: visible[0].id)
            }
            return visible.isEmpty ? .noMatch : .matches(prompt: prompt, alternatives: visible)
        }
        return result
    }

    func selectMixUp(_ match: ExtraStudyMixUp.Item, for query: ExtraStudyMixUp, mistakeID: UUID) -> Bool {
        guard mistakeID == mixUpHistory.mistakeID, mixUpQuery == query,
              canAccess([query.prompt, match.subject]) else { return false }
        mixUpHistory.record(query, matchID: match.id)
        return true
    }

    var canOpenKanaChart: Bool {
        isSessionPresented && isStudying && questionType == .reading
            && feedback == .none && !isSessionInteractionBlockedByPersistence
            && endSessionConfirmation == nil
    }

    func beginKanaChart() -> KanaChartOwner? {
        guard canOpenKanaChart else { return nil }
        let owner = KanaChartOwner()
        kanaChartOwner = owner
        return owner
    }

    @discardableResult
    func closeKanaChart(owner: KanaChartOwner) -> Bool {
        guard kanaChartOwner == owner else { return false }
        kanaChartOwner = nil
        return canOpenKanaChart
    }

    func appendKana(_ kana: String, owner: KanaChartOwner) {
        guard kanaChartOwner == owner, canOpenKanaChart else { return }
        userAnswer = RomajiKanaConverter.convert(
            userAnswer, targetScript: readingInputScript ?? .hiragana
        ) + kana
    }

    func deleteLastKana(owner: KanaChartOwner) {
        guard kanaChartOwner == owner, canOpenKanaChart, !userAnswer.isEmpty else { return }
        userAnswer.removeLast()
    }

    var completedLessonReplaySeed: ExtraStudyLessonReplaySeed? {
        guard completedMode == .recentMistakes, !queue.isEmpty else { return nil }
        return ExtraStudyLessonReplaySeed(
            orderedSubjectIDs: queue.map(\.id),
            subjects: queue
        )
    }
    var remainingCount: Int { isStudying ? queue.count - currentIndex : 0 }
    var totalSubjectCount: Int { queue.count }
    var totalQuestionCount: Int {
        queue.reduce(into: 0) { count, subject in
            count += Self.requiresReadingQuestion(for: subject) ? 2 : 1
        }
    }

    var subjectProgressText: String {
        "Subjects: \(completedSubjectCount) of \(totalSubjectCount) complete"
    }

    var questionProgressText: String {
        "Questions: \(completedQuestionCount) of \(totalQuestionCount) complete"
    }

    var completionProgressText: String {
        "Completed \(completedSubjectCount) \(Self.noun("subject", count: completedSubjectCount)) "
            + "and \(completedQuestionCount) \(Self.noun("question", count: completedQuestionCount))"
    }

    var currentModeProgress: ModeProgress? {
        currentModeProgress(at: clock())
    }

    func currentModeProgress(at date: Date) -> ModeProgress? {
        guard let mode = selectedMode ?? completedMode else { return nil }
        switch mode {
        case .recentLessons, .burnedItems:
            return .remainingOfTotal(
                remaining: remainingCount,
                total: totalSubjectCount
            )
        case .recentMistakes:
            guard state == .loaded,
                  recentMistakesIsFresh(at: date) else {
                return .recentMistakesUnavailable
            }
            return .recentMistakes(count: count(for: .recentMistakes))
        }
    }

    var remainingItemProgressText: String {
        currentModeProgress?.text ?? "No active session"
    }

    var questionLabel: String {
        guard questionType == .meaning else { return "Reading" }
        return requiresExactSpelling ? "Meaning • Exact spelling" : "Meaning"
    }

    var answerPlaceholder: String {
        questionType == .meaning ? "Type the meaning" : "Type the reading"
    }

    var primaryActionTitle: String {
        switch feedback {
        case .none:
            return "Submit Answer"
        case .guidance(.checkSpelling):
            return "Edit Answer"
        case .incorrect, .guidance:
            return "Try Again"
        case .correct:
            let finishesSubject = questionType == .reading
                || currentSubject.map { Self.requiresReadingQuestion(for: $0) } != true
            return remainingCount == 1 && finishesSubject ? "Finish" : "Continue"
        }
    }

    var readingInputScript: RomajiKanaConverter.KanaScript? {
        guard questionType == .reading else { return nil }
        return ExtraStudyGrade.readingScript(for: currentSubject)
    }

    var selectedPronunciationAudio: PronunciationAudio? {
        guard feedback == .correct,
              questionType == .reading,
              let subject = currentSubject,
              let audio = PronunciationAudioSelector.select(
                  from: ExtraStudyPronunciationPresentation
                      .playable(from: subject.pronunciationAudios)
                      .map(\.audio),
                  preference: pronunciationVoicePreference,
                  randomIndex: subject.id &+ (pronunciationSelectionSeed ?? 0)
              ) else {
            return nil
        }
        return audio
    }

    var pronunciationAudioURL: URL? {
        selectedPronunciationAudio.flatMap { URL(string: $0.url) }
    }

    var pronunciationVoiceName: String? {
        guard let metadata = selectedPronunciationAudio?.metadata else { return nil }
        let name = metadata.voiceActorName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty {
            return name
        }
        switch metadata.gender.lowercased() {
        case "male": return "Masculine voice"
        case "female": return "Feminine voice"
        default: return nil
        }
    }

    var pronunciationUnavailableMessage: String? {
        guard feedback == .correct,
              questionType == .reading,
              let subject = currentSubject,
              pronunciationAudioURL == nil else {
            return nil
        }
        if subject.pronunciationAudios.isEmpty {
            return "No pronunciation audio is available for this item."
        }
        if selectedPronunciationAudio != nil {
            return "No playable pronunciation audio is available for this item."
        }
        switch pronunciationVoicePreference {
        case .masculineOnly:
            return "No masculine pronunciation is available for this item."
        case .feminineOnly:
            return "No feminine pronunciation is available for this item."
        case .preferMasculine, .preferFeminine, .random:
            return "No playable pronunciation audio is available for this item."
        }
    }

    var loadStatusTitle: String {
        switch state {
        case .idle:
            return "Extra Study is ready to load"
        case .loading:
            return isShowingStaleSession ? "Refreshing saved session" : "Loading Extra Study"
        case .loaded:
            return "Extra Study is up to date"
        case .failed:
            switch loadFailure {
            case .offline:
                return "Extra Study is offline"
            case .server:
                return "Extra Study service unavailable"
            case .rateLimited:
                return "Extra Study refresh paused"
            case .other, .none:
                return "Couldn’t load Extra Study"
            }
        }
    }

    var loadStatusMessage: String {
        let message: String
        switch state {
        case .idle:
            message = "Try loading the latest study queues again."
        case .loading:
            if let staleSessionRecovery {
                message = "\(staleSessionRecovery.summaryText). Your exact saved answer and "
                    + "progress remain available while queue availability refreshes."
            } else {
                message = isShowingStaleSession
                    ? "Your exact saved session and answer remain available while queue availability refreshes."
                    : "Loading the latest read-only study queues."
            }
        case .loaded:
            message = "The latest read-only study queues are available."
        case .failed:
            let savedSessionContext: String
            if let staleSessionRecovery {
                savedSessionContext = " \(staleSessionRecovery.summaryText). This saved session "
                    + "is stale but remains available."
            } else {
                savedSessionContext = isShowingStaleSession
                    ? " Your saved session is stale but remains available."
                    : ""
            }
            switch loadFailure {
            case .offline:
                message = "You appear to be offline.\(savedSessionContext)"
            case let .server(statusCode):
                message = "The service returned status \(statusCode).\(savedSessionContext)"
            case let .rateLimited(retryAfter):
                if retryAfter > 0 {
                    let remaining = max(0, Int(ceil(
                        retryNotBefore?.timeIntervalSince(clock()) ?? 0
                    )))
                    if remaining > 0 {
                        let unit = remaining == 1 ? "second" : "seconds"
                        message = "Extra Study requests are temporarily limited. This app will "
                            + "allow another attempt in \(remaining) \(unit).\(savedSessionContext)"
                    } else {
                        message = "The Extra Study wait has ended. You can retry now.\(savedSessionContext)"
                    }
                } else {
                    message = "Extra Study requests are temporarily limited. Try again shortly.\(savedSessionContext)"
                }
            case let .other(failureMessage):
                message = "\(failureMessage)\(savedSessionContext)"
            case .none:
                message = "The latest study queues could not be loaded."
            }
        }

        guard consecutiveLoadFailureCount > 1 else { return message }
        return "\(message) The refresh has failed \(consecutiveLoadFailureCount) attempts in a row."
    }

    func count(for mode: ExtraStudyMode) -> Int {
        snapshot.subjects(for: mode).count
    }

    func canStart(mode: ExtraStudyMode, at date: Date? = nil) -> Bool {
        guard !isSessionInteractionBlockedByPersistence else { return false }
        guard count(for: mode) > 0 else { return false }
        guard mode == .recentMistakes else { return true }
        return recentMistakesIsFresh(at: date ?? clock())
    }

    func availabilityProgress(
        for mode: ExtraStudyMode,
        at date: Date? = nil
    ) -> ModeProgress {
        let itemCount = count(for: mode)
        switch mode {
        case .recentMistakes:
            guard recentMistakesIsFresh(at: date ?? clock()) else {
                return .recentMistakesUnavailable
            }
            return .recentMistakes(count: itemCount)
        case .recentLessons, .burnedItems:
            return .remainingOfTotal(remaining: itemCount, total: itemCount)
        }
    }

    func availabilityProgressText(for mode: ExtraStudyMode) -> String {
        availabilityProgress(for: mode, at: clock()).text
    }

    func load(now: Date? = nil) async {
        let referenceDate = now ?? clock()
        guard canStartLoad(at: referenceDate) else { return }
        loadIsRunning = true

        latestLoadGeneration += 1
        let loadGeneration = latestLoadGeneration
        let previousState = state
        let previousFailure = loadFailure
        let previousFailureCount = consecutiveLoadFailureCount
        let previousRetryNotBefore = retryNotBefore
        let previousVoicePreference = pronunciationVoicePreference
        let previousAutoplayAudio = shouldAutoplayAudio
        activeLoadRecovery = LoadRecovery(
            state: previousState,
            failure: previousFailure,
            failureCount: previousFailureCount,
            retryNotBefore: previousRetryNotBefore,
            voicePreference: previousVoicePreference,
            autoplayAudio: previousAutoplayAudio
        )
        defer {
            if loadGeneration == latestLoadGeneration {
                loadIsRunning = false
                activeLoadRecovery = nil
            }
        }
        _ = restoreSessionIfAvailable(allowLegacyCatalogResolution: false)
        state = .loading
        if let settingsRepository {
            let settings = await settingsRepository.loadStudySettings()
            guard loadGeneration == latestLoadGeneration else { return }
            guard !Task.isCancelled else {
                restoreLoadStateAfterCancellation(
                    previousState: previousState,
                    previousFailure: previousFailure,
                    previousFailureCount: previousFailureCount,
                    previousRetryNotBefore: previousRetryNotBefore,
                    previousVoicePreference: previousVoicePreference,
                    previousAutoplayAudio: previousAutoplayAudio
                )
                return
            }
            pronunciationVoicePreference = settings.pronunciationVoicePreference
            shouldAutoplayAudio = settings.extraStudyAudioAutoplay
        }
        do {
            let refreshedSnapshot = try await repository.fetchExtraStudy(now: referenceDate)
            guard loadGeneration == latestLoadGeneration else { return }
            guard !Task.isCancelled else {
                restoreLoadStateAfterCancellation(
                    previousState: previousState,
                    previousFailure: previousFailure,
                    previousFailureCount: previousFailureCount,
                    previousRetryNotBefore: previousRetryNotBefore,
                    previousVoicePreference: previousVoicePreference,
                    previousAutoplayAudio: previousAutoplayAudio
                )
                return
            }
            snapshot = refreshedSnapshot
            _ = restoreSessionIfAvailable(allowLegacyCatalogResolution: true)
            markRecentMistakesObserved(
                at: referenceDate,
                sourceValidUntil: refreshedSnapshot.recentMistakesValidUntil
            )
            loadFailure = nil
            consecutiveLoadFailureCount = 0
            retryNotBefore = nil
            state = .loaded
        } catch {
            guard loadGeneration == latestLoadGeneration else { return }
            if error is CancellationError || Task.isCancelled {
                restoreLoadStateAfterCancellation(
                    previousState: previousState,
                    previousFailure: previousFailure,
                    previousFailureCount: previousFailureCount,
                    previousRetryNotBefore: previousRetryNotBefore,
                    previousVoicePreference: previousVoicePreference,
                    previousAutoplayAudio: previousAutoplayAudio
                )
                return
            }
            _ = restoreSessionIfAvailable(allowLegacyCatalogResolution: false)
            let resolvedFailure = Self.loadFailure(from: error)
            loadFailure = resolvedFailure
            consecutiveLoadFailureCount = previousFailureCount + 1
            if case let .rateLimited(retryAfter) = resolvedFailure,
               retryAfter > 0 {
                retryNotBefore = clock().addingTimeInterval(TimeInterval(retryAfter))
            } else {
                retryNotBefore = nil
            }
            state = .failed(error.localizedDescription)
        }
    }

    func retryLoad() async {
        await load(now: clock())
    }

    func cancelLoadForRouteExit() {
        guard loadIsRunning, let recovery = activeLoadRecovery else { return }
        latestLoadGeneration += 1
        loadIsRunning = false
        activeLoadRecovery = nil
        restoreLoadStateAfterCancellation(
            previousState: recovery.state,
            previousFailure: recovery.failure,
            previousFailureCount: recovery.failureCount,
            previousRetryNotBefore: recovery.retryNotBefore,
            previousVoicePreference: recovery.voicePreference,
            previousAutoplayAudio: recovery.autoplayAudio
        )
    }

    func refreshRecentMistakesOnForeground() async {
        let now = clock()
        if !recentMistakesIsFresh(at: now) {
            recentMistakesRequiresRefresh = true
        }
        guard recentMistakesRequiresRefresh else { return }
        await load(now: now)
    }

    func refreshRecentMistakes() async {
        recentMistakesRequiresRefresh = true
        await load(now: clock())
    }

    func canRetryLoad(at date: Date) -> Bool {
        guard case .failed = state,
              canStartLoad(at: date) else {
            return false
        }
        return true
    }

    func canStartLoad(at date: Date) -> Bool {
        guard !loadIsRunning else { return false }
        guard let retryNotBefore else { return true }
        return date >= retryNotBefore
    }

    private func restoreLoadStateAfterCancellation(
        previousState: State,
        previousFailure: LoadFailure?,
        previousFailureCount: Int,
        previousRetryNotBefore: Date?,
        previousVoicePreference: PronunciationVoicePreference,
        previousAutoplayAudio: Bool
    ) {
        state = restoredStateAfterCancellation(previousState)
        loadFailure = previousFailure
        consecutiveLoadFailureCount = previousFailureCount
        retryNotBefore = previousRetryNotBefore
        pronunciationVoicePreference = previousVoicePreference
        shouldAutoplayAudio = previousAutoplayAudio
    }

    private func restoredStateAfterCancellation(_ previousState: State) -> State {
        if case .loading = previousState {
            return .idle
        }
        return previousState
    }

    private static func loadFailure(from error: any Error) -> LoadFailure {
        switch error {
        case NetworkError.noConnection:
            return .offline
        case let NetworkError.serverError(statusCode):
            return .server(statusCode: statusCode)
        case let NetworkError.rateLimited(retryAfter):
            return .rateLimited(
                retryAfter: min(
                    max(0, retryAfter),
                    maximumRetryAfterSeconds
                )
            )
        default:
            return .other(message: error.localizedDescription)
        }
    }

    private func recentMistakesIsFresh(at date: Date) -> Bool {
        guard !recentMistakesRequiresRefresh,
              let recentMistakesRefreshDeadline else {
            return false
        }
        return date < recentMistakesRefreshDeadline
    }

    private func markRecentMistakesObserved(
        at date: Date,
        sourceValidUntil: Date?
    ) {
        recentMistakesObservedAt = date
        recentMistakesRequiresRefresh = false
        recentMistakesExpiryTask?.cancel()
        let maximumDeadline = date.addingTimeInterval(Self.recentMistakesMaximumFreshnessLifetime)
        let sourceDeadline = sourceValidUntil.map { max(date, $0) } ?? maximumDeadline
        let refreshDeadline = min(maximumDeadline, sourceDeadline)
        recentMistakesRefreshDeadline = refreshDeadline
        let delay = max(0, refreshDeadline.timeIntervalSince(clock()))
        recentMistakesExpiryTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            self.recentMistakesRequiresRefresh = true
        }
    }

    func start(mode: ExtraStudyMode) {
        recheckSavedAccess()
        guard !hasProtectedLegacySession else {
            requestDiscardProtectedLegacySession()
            return
        }
        guard !hasResumableSession else {
            resumeSession()
            return
        }
        guard canStart(mode: mode) else { return }
        let maximum = maximumSubjectLevel()
        let eligibleSubjects = snapshot.subjects(for: mode).filter { $0.level > 0 && $0.level <= maximum }
        guard !eligibleSubjects.isEmpty else { return }
        let subjects = queueForStart(mode: mode, eligibleSubjects: eligibleSubjects)
        guard !subjects.isEmpty else { return }
        applySessionTransition {
            queue = subjects
            pronunciationSelectionSeed = pronunciationSeedGenerator.makeSeed()
            selectedMode = mode
            completedMode = nil
            currentIndex = 0
            questionType = .meaning
            feedback = .none
            completedQuestionCount = 0
            completedSubjectCount = 0
            userAnswer = ""
            isSessionPresented = true
            endSessionConfirmation = nil
        }
    }

    func prepareForDirectNavigation(
        to mode: ExtraStudyMode,
        now: Date? = nil
    ) async -> DirectNavigationResult {
        recheckSavedAccess()
        guard !isSessionInteractionBlockedByPersistence else { return .unavailable }
        if hasResumableSession {
            resumeSession()
            return .resumedExistingSession
        }

        await load(now: now)
        guard !Task.isCancelled else { return .unavailable }

        if hasProtectedLegacySession {
            return .unavailable
        }
        if hasResumableSession {
            resumeSession()
            return .resumedExistingSession
        }

        switch state {
        case .loaded:
            guard canStart(mode: mode) else { return .unavailable }
            start(mode: mode)
            return .startedRequestedMode
        case let .failed(message):
            return .failed(message)
        case .idle, .loading:
            return .unavailable
        }
    }

    func submitAnswer() {
        guard !isSessionInteractionBlockedByPersistence,
              isStudying,
              feedback == .none,
              !userAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let subject = currentSubject else {
            return
        }

        let expected: String
        let questionKind: AnswerChecker.QuestionKind
        switch questionType {
        case .meaning:
            expected = subject.primaryMeaning ?? subject.acceptedMeanings.first ?? "Not available"
            questionKind = .meaning
        case .reading:
            expected = subject.primaryReading ?? subject.acceptedReadings.first ?? "Not available"
            questionKind = .reading
        }

        let grade = ExtraStudyGrade(
            userAnswer, for: subject, kind: questionKind, requiresExactSpelling: requiresExactSpelling
        )
        applySessionTransition {
            if let guidance = grade.guidance {
                feedback = .guidance(guidance)
                return
            }
            if questionKind == .reading {
                userAnswer = grade.submittedAnswer
            }
            if grade.isCorrect {
                feedback = .correct
                completedQuestionCount += 1
            } else {
                mixUpHistory.beginMistake()
                feedback = .incorrect(expected: expected)
            }
        }
    }

    func continueAfterFeedback() {
        guard !isSessionInteractionBlockedByPersistence,
              isStudying,
              feedback != .none else { return }

        if case .incorrect = feedback {
            applySessionTransition {
                feedback = .none
                userAnswer = ""
            }
            return
        }

        if case .guidance(let guidance) = feedback {
            applySessionTransition {
                feedback = .none
                if guidance != .checkSpelling { userAnswer = "" }
            }
            return
        }

        if questionType == .meaning,
           let currentSubject,
           Self.requiresReadingQuestion(for: currentSubject) {
            applySessionTransition {
                questionType = .reading
                feedback = .none
                userAnswer = ""
            }
            return
        }

        applySessionTransition {
            completedSubjectCount += 1
            currentIndex += 1
            questionType = .meaning
            feedback = .none
            userAnswer = ""
            if currentIndex >= queue.count, let selectedMode {
                completedMode = selectedMode
                self.selectedMode = nil
            }
        }
    }

    func returnToModes(now: Date? = nil) async {
        guard !isSessionInteractionBlockedByPersistence,
              let completedMode else { return }
        pendingRolloverSubjectIDsByMode[completedMode] = queue.map(\.id)
        modesAwaitingRollover.insert(completedMode)
        pendingRolloverQueue = (completedMode, queue)
        applySessionTransition {
            self.completedMode = nil
            selectedMode = nil
            queue = []
            pronunciationSelectionSeed = nil
            currentIndex = 0
            questionType = .meaning
            feedback = .none
            completedQuestionCount = 0
            completedSubjectCount = 0
            userAnswer = ""
            isSessionPresented = false
            endSessionConfirmation = nil
        }
        await load(now: now)
    }

    private func queueForStart(
        mode: ExtraStudyMode,
        eligibleSubjects: [SubjectSnapshot]
    ) -> [SubjectSnapshot] {
        guard modesAwaitingRollover.remove(mode) != nil else {
            return eligibleSubjects
        }

        let completedQueueSubjectIDs = pendingRolloverSubjectIDsByMode.removeValue(forKey: mode)
        if pendingRolloverQueue?.mode == mode {
            pendingRolloverQueue = nil
        }

        guard eligibleSubjects.count > 1 else {
            return eligibleSubjects
        }

        let randomized = rolloverRandomizer.randomize(eligibleSubjects)
        let eligibleSubjectIDs = eligibleSubjects.map(\.id).sorted()
        let isValidPermutation = randomized.count == eligibleSubjects.count
            && randomized.map(\.id).sorted() == eligibleSubjectIDs
        let candidate = isValidPermutation ? randomized : eligibleSubjects

        guard candidate.map(\.id) == completedQueueSubjectIDs,
              let firstSubject = candidate.first else {
            return candidate
        }
        return Array(candidate.dropFirst()) + [firstSubject]
    }

    func requestEndSession() {
        guard !isSessionInteractionBlockedByPersistence,
              isSessionPresented else { return }

        kanaChartOwner = nil

        if let selectedMode, isStudying {
            endSessionConfirmation = EndSessionConfirmation(
                mode: selectedMode,
                phase: .active,
                remainingSubjectCount: remainingCount
            )
        } else if let completedMode {
            endSessionConfirmation = EndSessionConfirmation(
                mode: completedMode,
                phase: .completed,
                remainingSubjectCount: 0
            )
        }
    }

    func cancelEndSession() {
        endSessionConfirmation = nil
    }

    func keepAndExitSession() {
        guard !isSessionInteractionBlockedByPersistence,
              endSessionConfirmation != nil,
              hasResumableSession else { return }
        endSessionConfirmation = nil
        isSessionPresented = false
    }

    func resumeSession() {
        recheckSavedAccess()
        guard !isSessionInteractionBlockedByPersistence,
              hasResumableSession else { return }
        endSessionConfirmation = nil
        isSessionPresented = true
    }

    func discardSession() {
        guard !isSessionInteractionBlockedByPersistence,
              endSessionConfirmation != nil else { return }
        applySessionTransition { clearPresentedSession() }
    }

    private func clearPresentedSession() {
        selectedMode = nil
        completedMode = nil
        queue = []
        pronunciationSelectionSeed = nil
        currentIndex = 0
        questionType = .meaning
        feedback = .none
        completedQuestionCount = 0
        completedSubjectCount = 0
        userAnswer = ""
        isSessionPresented = false
        endSessionConfirmation = nil
    }

    func recheckSavedAccess() {
        guard hasResumableSession else { return }
        if !canAccess(queue) { holdSavedSession() }
    }

    private func canAccess(_ subjects: [SubjectSnapshot]) -> Bool {
        let maximum = maximumSubjectLevel()
        return subjects.allSatisfy { $0.level > 0 && $0.level <= maximum }
    }

    private func holdSavedSession() {
        // Remove the visible prompt without writing an empty queue over the saved one.
        isRestoringSession = true
        clearPresentedSession()
        isRestoringSession = false
        sessionPersistenceIssue = .levelUnavailable
        savedSessionProjection = nil
        protectedLegacySession = nil
        isProtectedLegacyDiscardConfirmationPresented = false
    }

    func requestDiscardProtectedLegacySession() {
        guard hasProtectedLegacySession else { return }
        isProtectedLegacyDiscardConfirmationPresented = true
    }

    func cancelDiscardProtectedLegacySession() {
        isProtectedLegacyDiscardConfirmationPresented = false
    }

    func discardProtectedLegacySession() {
        guard isProtectedLegacyDiscardConfirmationPresented,
              hasProtectedLegacySession else {
            return
        }
        sessionStore?.clearSession()
        protectedLegacySession = nil
        savedSessionProjection = nil
        isProtectedLegacyDiscardConfirmationPresented = false
    }

    func retrySessionPersistence() {
        guard sessionPersistenceIssue == .writeFailed,
              let sessionStore,
              let pendingSessionPersistenceSnapshot else {
            return
        }

        switch sessionStore.saveSessionState(pendingSessionPersistenceSnapshot) {
        case .saved:
            sessionPersistenceIssue = nil
            self.pendingSessionPersistenceSnapshot = nil
            savedSessionProjection = pendingSessionPersistenceSnapshot.savedSessionProjection
        case .failed:
            sessionPersistenceIssue = .writeFailed
        case .blockedByCorruption:
            sessionPersistenceIssue = .corrupt
        }
    }

    func resetCorruptSession() {
        guard sessionPersistenceIssue == .corrupt,
              let sessionStore else {
            return
        }
        sessionStore.resetQuarantinedSession()
        mixUpHistory = .init()
        sessionPersistenceIssue = nil
        pendingSessionPersistenceSnapshot = nil
        protectedLegacySession = nil
        savedSessionProjection = nil
        isProtectedLegacyDiscardConfirmationPresented = false
    }

    @discardableResult
    private func restoreSessionIfAvailable(allowLegacyCatalogResolution: Bool) -> Bool {
        kanaChartOwner = nil
        recheckSavedAccess()
        guard let sessionStore else {
            pronunciationSelectionSeed = nil
            protectedLegacySession = nil
            savedSessionProjection = nil
            isProtectedLegacyDiscardConfirmationPresented = false
            return false
        }
        if sessionPersistenceIssue == .writeFailed {
            return hasResumableSession
        }

        let session: ExtraStudySessionSnapshot
        // A failed save can leave a newer draft only in memory. Preserve it across a hold.
        let stored = pendingSessionPersistenceSnapshot.map(ExtraStudySessionStoreLoadState.writeFailed)
            ?? sessionStore.loadSessionState()
        switch stored {
        case .empty:
            if sessionPersistenceIssue == .levelUnavailable { sessionPersistenceIssue = nil }
            pronunciationSelectionSeed = nil
            protectedLegacySession = nil
            savedSessionProjection = nil
            isProtectedLegacyDiscardConfirmationPresented = false
            return false
        case let .loaded(savedSession):
            session = savedSession
            sessionPersistenceIssue = nil
            pendingSessionPersistenceSnapshot = nil
        case let .writeFailed(pendingSession):
            session = pendingSession
            sessionPersistenceIssue = .writeFailed
            pendingSessionPersistenceSnapshot = pendingSession
        case .corrupt:
            pronunciationSelectionSeed = nil
            protectedLegacySession = nil
            savedSessionProjection = nil
            sessionPersistenceIssue = .corrupt
            isProtectedLegacyDiscardConfirmationPresented = false
            return false
        }

        let validation = session.validatedRestoration(
            legacyCatalog: allowLegacyCatalogResolution ? snapshot : nil
        )
        let restored: (
            mode: ExtraStudyMode,
            queue: [SubjectSnapshot],
            pendingRolloverSubjectIDsByMode: [ExtraStudyMode: [Int]]
        )
        switch validation {
        case let .restored(mode, queue, pendingRolloverSubjectIDsByMode):
            guard session.phase == .rollover || canAccess(queue) else {
                holdSavedSession()
                return false
            }
            restored = (mode, queue, pendingRolloverSubjectIDsByMode)
            protectedLegacySession = nil
            savedSessionProjection = session.savedSessionProjection
            isProtectedLegacyDiscardConfirmationPresented = false
        case let .unresolvedLegacyQueue(mode, itemCount):
            pronunciationSelectionSeed = nil
            protectedLegacySession = ProtectedLegacySession(mode: mode, itemCount: itemCount)
            savedSessionProjection = nil
            isProtectedLegacyDiscardConfirmationPresented = false
            return false
        case .invalid:
            sessionStore.quarantineSession()
            pronunciationSelectionSeed = nil
            protectedLegacySession = nil
            savedSessionProjection = nil
            sessionPersistenceIssue = .corrupt
            isProtectedLegacyDiscardConfirmationPresented = false
            return false
        }

        isRestoringSession = true

        // A refresh can replace the saved queue even when its mode is unchanged.
        if isStudying, session.pronunciationSelectionSeed != pronunciationSelectionSeed
            || !session.queueSubjectIDs.elementsEqual(queue.lazy.map(\.id)) {
            mixUpHistory = .init()
        }
        queue = restored.queue
        pronunciationSelectionSeed = session.pronunciationSelectionSeed
            ?? pronunciationSeedGenerator.makeSeed()
        currentIndex = session.currentIndex
        questionType = QuestionType(session.questionType)
        feedback = Feedback(session.feedback)
        completedQuestionCount = session.completedQuestionCount
        completedSubjectCount = session.completedSubjectCount
        userAnswer = session.userAnswer
        pendingRolloverSubjectIDsByMode = restored.pendingRolloverSubjectIDsByMode
        modesAwaitingRollover = Set(restored.pendingRolloverSubjectIDsByMode.keys)

        switch session.phase {
        case .active:
            selectedMode = restored.mode
            completedMode = nil
        case .completed:
            selectedMode = nil
            completedMode = restored.mode
        case .rollover:
            selectedMode = nil
            completedMode = nil
            pendingRolloverSubjectIDsByMode[restored.mode] = restored.queue.map(\.id)
            modesAwaitingRollover.insert(restored.mode)
            pendingRolloverQueue = (restored.mode, restored.queue)
            queue = []
        }
        isSessionPresented = session.phase != .rollover
        endSessionConfirmation = nil
        isRestoringSession = false

        if session.queueSubjects == nil || session.pronunciationSelectionSeed == nil {
            persistSessionIfNeeded()
        }
        return true
    }

    nonisolated private static func mistakeWindowText(count: Int) -> String {
        "\(count) \(count == 1 ? "mistake" : "mistakes") in the last 24 hours"
    }

    private static func requiresReadingQuestion(for subject: SubjectSnapshot) -> Bool {
        !subject.acceptedReadings.isEmpty
    }

    private static func noun(_ singular: String, count: Int) -> String {
        count == 1 ? singular : "\(singular)s"
    }

    private func applySessionTransition(_ changes: () -> Void) {
        // The same subject/question can recur after retry; old chart callbacks must stay revoked.
        kanaChartOwner = nil
        isApplyingSessionTransition = true
        changes()
        isApplyingSessionTransition = false
        persistSessionIfNeeded()
    }

    private func persistSessionIfNeeded() {
        guard !isRestoringSession, sessionPersistenceIssue != .levelUnavailable, let sessionStore else { return }

        let phase: ExtraStudySessionSnapshot.Phase
        let mode: ExtraStudyMode
        let persistedQueue: [SubjectSnapshot]
        let persistedCurrentIndex: Int
        let persistedCompletedQuestionCount: Int
        let persistedCompletedSubjectCount: Int
        if let selectedMode {
            phase = .active
            mode = selectedMode
            persistedQueue = queue
            persistedCurrentIndex = currentIndex
            persistedCompletedQuestionCount = completedQuestionCount
            persistedCompletedSubjectCount = completedSubjectCount
        } else if let completedMode {
            phase = .completed
            mode = completedMode
            persistedQueue = queue
            persistedCurrentIndex = currentIndex
            persistedCompletedQuestionCount = completedQuestionCount
            persistedCompletedSubjectCount = completedSubjectCount
        } else if let pendingRolloverQueue {
            phase = .rollover
            mode = pendingRolloverQueue.mode
            persistedQueue = pendingRolloverQueue.subjects
            persistedCurrentIndex = persistedQueue.count
            persistedCompletedQuestionCount = persistedQueue.reduce(into: 0) { count, subject in
                count += Self.requiresReadingQuestion(for: subject) ? 2 : 1
            }
            persistedCompletedSubjectCount = persistedQueue.count
        } else {
            guard sessionPersistenceIssue != .corrupt else { return }
            sessionStore.clearSession()
            pendingSessionPersistenceSnapshot = nil
            sessionPersistenceIssue = nil
            savedSessionProjection = nil
            return
        }

        let session = ExtraStudySessionSnapshot(
            phase: phase,
            modeRawValue: mode.rawValue,
            queueSubjectIDs: persistedQueue.map(\.id),
            queueSubjects: persistedQueue.map { ExtraStudySessionSubject(subject: $0) },
            currentIndex: persistedCurrentIndex,
            questionType: questionType.snapshotValue,
            feedback: feedback.snapshotValue,
            userAnswer: userAnswer,
            completedQuestionCount: persistedCompletedQuestionCount,
            completedSubjectCount: persistedCompletedSubjectCount,
            pronunciationSelectionSeed: pronunciationSelectionSeed,
            pendingRolloverSubjectIDsByModeRawValue:
                pendingRolloverSubjectIDsByMode.isEmpty
                    ? nil
                    : Dictionary(
                        uniqueKeysWithValues: pendingRolloverSubjectIDsByMode.map {
                            ($0.key.rawValue, $0.value)
                        }
                    )
        )
        pendingSessionPersistenceSnapshot = session
        guard sessionPersistenceIssue != .writeFailed,
              sessionPersistenceIssue != .corrupt else {
            return
        }

        switch sessionStore.saveSessionState(session) {
        case .saved:
            pendingSessionPersistenceSnapshot = nil
            sessionPersistenceIssue = nil
            savedSessionProjection = session.savedSessionProjection
        case .failed:
            sessionPersistenceIssue = .writeFailed
        case .blockedByCorruption:
            sessionPersistenceIssue = .corrupt
        }
    }
}

private extension ExtraStudyViewModel.QuestionType {
    init(_ snapshot: ExtraStudySessionSnapshot.QuestionType) {
        switch snapshot {
        case .meaning: self = .meaning
        case .reading: self = .reading
        }
    }

    var snapshotValue: ExtraStudySessionSnapshot.QuestionType {
        switch self {
        case .meaning: .meaning
        case .reading: .reading
        }
    }
}

private extension ExtraStudyViewModel.Feedback {
    init(_ snapshot: ExtraStudySessionSnapshot.Feedback) {
        switch snapshot {
        case .none: self = .none
        case .correct: self = .correct
        case let .incorrect(expected): self = .incorrect(expected: expected)
        case let .guidance(guidance): self = .guidance(guidance)
        }
    }

    var snapshotValue: ExtraStudySessionSnapshot.Feedback {
        switch self {
        case .none: .none
        case .correct: .correct
        case let .incorrect(expected): .incorrect(expected: expected)
        case let .guidance(guidance): .guidance(guidance)
        }
    }
}

import SwiftUI
import WaniKaniCore

struct LessonContextSentencePresentation: Identifiable, Equatable {
    struct ID: Hashable, Sendable {
        let subjectID: Int
        let japanese: String
        let english: String
        let duplicateOccurrence: Int
    }

    private struct ContentIdentity: Hashable {
        let japanese: String
        let english: String
    }

    let id: ID
    let japanese: String
    let english: String

    var accessibilityLabel: String {
        "\(japanese), \(english)"
    }

    var accessibilityIdentifier: String {
        "\(id.subjectID)-\(Self.stableFingerprint(japanese: japanese, english: english))-\(id.duplicateOccurrence)"
    }

    static func presentations(for subject: SubjectSnapshot) -> [Self] {
        var occurrencesByContent: [ContentIdentity: Int] = [:]
        return subject.contextSentences.map { sentence in
            let contentIdentity = ContentIdentity(japanese: sentence.ja, english: sentence.en)
            let duplicateOccurrence = occurrencesByContent[contentIdentity, default: 0]
            occurrencesByContent[contentIdentity] = duplicateOccurrence + 1
            return Self(
                id: ID(
                    subjectID: subject.id,
                    japanese: sentence.ja,
                    english: sentence.en,
                    duplicateOccurrence: duplicateOccurrence
                ),
                japanese: sentence.ja,
                english: sentence.en
            )
        }
    }

    private static func stableFingerprint(japanese: String, english: String) -> String {
        var fingerprint = UInt64(14_695_981_039_346_656_037)
        func include(_ bytes: String.UTF8View) {
            for byte in bytes {
                fingerprint = (fingerprint ^ UInt64(byte)) &* 1_099_511_628_211
            }
        }
        include(japanese.utf8)
        fingerprint = (fingerprint ^ UInt64(31)) &* 1_099_511_628_211
        include(english.utf8)
        return String(fingerprint, radix: 16)
    }
}

enum LessonHintFamily: String, Hashable, Sendable {
    case meaning
    case reading
}

struct LessonHintIdentity: Hashable, Sendable {
    let subjectID: Int
    let family: LessonHintFamily

    var accessibilityIdentifier: String {
        "lesson-\(family.rawValue)-hint"
    }
}

enum LessonMnemonicSectionPresentation {
    static func title(
        for family: LessonHintFamily,
        subjectObject: String
    ) -> String {
        StudyContentLabels.mnemonicTitle(
            for: family == .meaning ? .meaning : .reading,
            subjectObject: subjectObject
        )
    }
}

struct LessonMnemonicContentPresentation: Equatable {
    let text: String
    let hint: String?

    init?(text: String?, hint: String?) {
        guard let text,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        self.text = text
        self.hint = hint.flatMap { value in
            value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : value
        }
    }
}

struct LessonStudyLayoutMode: Equatable {
    let stacksUsagePatterns: Bool
    let reservesMeasuredFooterHeight: Bool

    init(isAccessibilitySize: Bool) {
        stacksUsagePatterns = isAccessibilitySize
        reservesMeasuredFooterHeight = isAccessibilitySize
    }
}

struct LessonWordTypePresentation: Identifiable, Equatable {
    let id: String
    let values: [String]

    init(subject: SubjectSnapshot) {
        id = "\(subject.id)-word-type"
        values = subject.partsOfSpeech.map(Self.humanized)
    }

    var accessibilityValue: String {
        values.joined(separator: ", ")
    }

    private static func humanized(_ value: String) -> String {
        value.replacingOccurrences(of: "_", with: " ").capitalized
    }
}

enum LessonAudioPlaybackAction: Equatable {
    case stopOwnedPlayback
    case play(URL)
    case toggle(URL)
}

enum LessonPronunciationRetryAction: Equatable {
    case revealAvailableControls
    case play(URL)
}

enum LessonPronunciationVerificationScenario: Equatable {
    case live
    case unavailableUntilRetry
    case playbackFailureUntilRetry

    func retryAction(preferredURL: URL?) -> LessonPronunciationRetryAction {
        switch self {
        case .live, .unavailableUntilRetry:
            return .revealAvailableControls
        case .playbackFailureUntilRetry:
            guard let preferredURL else { return .revealAvailableControls }
            return .play(preferredURL)
        }
    }
}

struct LessonPronunciationPresentationPolicy {
    static func showsSection(
        scenario: LessonPronunciationVerificationScenario,
        hasOptions: Bool
    ) -> Bool {
        scenario != .live || hasOptions
    }

    static func allowsPlayback(
        scenario: LessonPronunciationVerificationScenario
    ) -> Bool {
        scenario == .live
    }
}

struct LessonPronunciationStatusPresentation: Equatable {
    let title: String
    let message: String
    let identifier: String
    let retryAccessibilityHint: String

    init?(scenario: LessonPronunciationVerificationScenario) {
        switch scenario {
        case .live:
            return nil
        case .unavailableUntilRetry:
            title = "Pronunciation unavailable"
            message = "This pronunciation recording is temporarily unavailable."
            identifier = "lesson-pronunciation-unavailable"
            retryAccessibilityHint =
                "Checks whether pronunciation controls are available. This does not start playback."
        case .playbackFailureUntilRetry:
            title = "Pronunciation couldn’t be played"
            message = "The recording didn’t play. Your lesson position was not changed."
            identifier = "lesson-pronunciation-playback-error"
            retryAccessibilityHint = "Tries to play this pronunciation again."
        }
    }

    init(playbackErrorMessage: String) {
        title = "Pronunciation couldn’t be played"
        message = playbackErrorMessage
        identifier = "lesson-pronunciation-playback-error"
        retryAccessibilityHint = "Tries to play this pronunciation again."
    }

    var accessibilityLabel: String {
        "\(title). \(message)"
    }
}

struct LessonPronunciationPlaybackErrorPresentation: Equatable {
    let status: LessonPronunciationStatusPresentation
    let failedURL: URL

    static func matching(
        message: String?,
        owner: AudioPlaybackOwner?,
        failedURL: URL?,
        availableURLs: [URL]
    ) -> Self? {
        guard let message,
              owner == .lessons,
              let failedURL,
              availableURLs.contains(failedURL) else {
            return nil
        }
        return Self(
            status: LessonPronunciationStatusPresentation(playbackErrorMessage: message),
            failedURL: failedURL
        )
    }
}

struct LessonPronunciationAccessibilityPolicy {
    static func shouldFocus(
        playbackError: LessonPronunciationPlaybackErrorPresentation?
    ) -> Bool {
        playbackError != nil
    }
}

enum LessonPronunciationRecoveryFocusTarget: Equatable {
    case voice(String)
    case studySubject
}

struct LessonPronunciationRecoveryFocusPolicy {
    static func target(
        retryURL: URL?,
        options: [LessonPronunciationOption]
    ) -> LessonPronunciationRecoveryFocusTarget {
        if let retryURL,
           let retriedOption = options.first(where: { URL(string: $0.audio.url) == retryURL }) {
            return .voice(retriedOption.id)
        }
        guard let firstOption = options.first else { return .studySubject }
        return .voice(firstOption.id)
    }
}

struct LessonPronunciationAccessibilityFocusID: Hashable, Sendable {
    let subjectID: Int
    let optionID: String
}

struct LessonAudioPlaybackPolicy {
    private(set) var isPresentationActive = false
    private(set) var isSceneActive = true

    mutating func presentationDidAppear(
        isSceneActive: Bool,
        autoplayURL: URL?
    ) -> [LessonAudioPlaybackAction] {
        isPresentationActive = true
        self.isSceneActive = isSceneActive
        guard isSceneActive else { return [] }
        return restartActions(autoplayURL: autoplayURL)
    }

    mutating func presentationDidDisappear() -> [LessonAudioPlaybackAction] {
        guard isPresentationActive else { return [] }
        isPresentationActive = false
        return [.stopOwnedPlayback]
    }

    mutating func sceneActivityDidChange(isActive: Bool) -> [LessonAudioPlaybackAction] {
        guard isSceneActive != isActive else { return [] }
        isSceneActive = isActive
        guard isPresentationActive, !isActive else { return [] }
        return [.stopOwnedPlayback]
    }

    func subjectDidChange(autoplayURL: URL?) -> [LessonAudioPlaybackAction] {
        guard isPresentationActive, isSceneActive else { return [] }
        return restartActions(autoplayURL: autoplayURL)
    }

    func didLeaveStudy() -> [LessonAudioPlaybackAction] {
        guard isPresentationActive else { return [] }
        return [.stopOwnedPlayback]
    }

    func toggle(url: URL) -> [LessonAudioPlaybackAction] {
        guard isPresentationActive, isSceneActive else { return [] }
        return [.toggle(url)]
    }

    func retry(url: URL) -> [LessonAudioPlaybackAction] {
        guard isPresentationActive, isSceneActive else { return [] }
        return [.play(url)]
    }

    private func restartActions(autoplayURL: URL?) -> [LessonAudioPlaybackAction] {
        guard let autoplayURL else { return [.stopOwnedPlayback] }
        return [.stopOwnedPlayback, .play(autoplayURL)]
    }
}

struct LessonQuizFeedbackPresentation: Equatable {
    enum Tone: Equatable {
        case success
        case error
    }

    let title: String
    let detail: String
    let systemImage: String
    let tone: Tone

    init?(
        feedback: LessonSessionViewModel.Feedback,
        completionIntentState: LessonSessionSnapshot.CompletionIntentState? = nil
    ) {
        switch feedback {
        case .none:
            return nil
        case .correct:
            title = "Correct"
            detail = "Your answer was accepted."
            systemImage = "checkmark.circle.fill"
            tone = .success
        case .incorrect(let expected):
            title = "Incorrect"
            detail = "Expected: \(expected). This question will return."
            systemImage = "xmark.circle.fill"
            tone = .error
        case .submissionFailed(let message):
            title = "Progress not saved"
            let failureSentence = Self.sentence(from: message)
            switch completionIntentState {
            case .confirmedNotStarted:
                detail = "\(failureSentence) Your answer is preserved. "
                    + "Retry Save will use the preserved answer and assignment."
            case .unknown, .none:
                detail = "\(failureSentence) Your answer is preserved. "
                    + "Check WaniKani status before retrying."
            }
            systemImage = "exclamationmark.triangle.fill"
            tone = .error
        }
    }

    var accessibilityLabel: String {
        "\(title). \(detail)"
    }

    private static func sentence(from message: String) -> String {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "WaniKani could not save this lesson."
        }
        guard trimmed.last.map({ ".!?".contains($0) }) != true else {
            return trimmed
        }
        return "\(trimmed)."
    }
}

enum LessonStudyAccessibilityFocusPolicy {
    static func shouldMoveFocus(
        fromSubjectID: Int?,
        toSubjectID: Int?,
        fromState: LessonSessionViewModel.State,
        toState: LessonSessionViewModel.State
    ) -> Bool {
        guard toState == .studying,
              toSubjectID != nil else { return false }
        return fromState != .studying || fromSubjectID != toSubjectID
    }
}

enum LessonQueueAccessibilityFocusTarget: Equatable {
    case none
    case queueStatus
    case studySubject
    case quizAnswer
}

enum LessonQueueAccessibilityFocusPolicy {
    static func target(
        from previousState: LessonSessionViewModel.State,
        to state: LessonSessionViewModel.State,
        hasQueueFailure: Bool,
        canAcceptAnswerInput: Bool
    ) -> LessonQueueAccessibilityFocusTarget {
        switch state {
        case .loading:
            return previousState == .loading ? .none : .queueStatus
        case .failed where hasQueueFailure:
            return previousState == state ? .none : .queueStatus
        case .studying where previousState == .loading || isQueueFailure(previousState):
            return .studySubject
        case .quizzing where canAcceptAnswerInput &&
                (previousState == .loading || isQueueFailure(previousState)):
            return .quizAnswer
        default:
            return .none
        }
    }

    private static func isQueueFailure(_ state: LessonSessionViewModel.State) -> Bool {
        if case .failed = state { return true }
        return false
    }
}

enum LessonQuizReferencePresentationPolicy {
    static func shouldPresentAutomatically(
        isAwaitingRetryAdvance: Bool,
        canShowQuizReference: Bool,
        isRouteActive: Bool,
        isContentReplay: Bool
    ) -> Bool {
        guard isAwaitingRetryAdvance, canShowQuizReference else { return false }
        // TabView constructs inactive roots; they must not present over the selected route.
        return isRouteActive || isContentReplay
    }
}

struct LessonStudyAccessibilityFocusIntent: Equatable {
    private(set) var deferredSubjectID: Int? = nil
    private(set) var activePickerPresentationID: Int? = nil
    private var pickerPresentationGeneration = 0

    mutating func beginPickerPresentation() -> Int {
        pickerPresentationGeneration += 1
        deferredSubjectID = nil
        activePickerPresentationID = pickerPresentationGeneration
        return pickerPresentationGeneration
    }

    mutating func resolveTransition(
        fromSubjectID: Int?,
        toSubjectID: Int?,
        fromState: LessonSessionViewModel.State,
        toState: LessonSessionViewModel.State,
        isLessonPickerPresented: Bool
    ) -> Int? {
        guard LessonStudyAccessibilityFocusPolicy.shouldMoveFocus(
            fromSubjectID: fromSubjectID,
            toSubjectID: toSubjectID,
            fromState: fromState,
            toState: toState
        ), let toSubjectID else { return nil }

        guard !isLessonPickerPresented else { return nil }

        deferredSubjectID = nil
        return toSubjectID
    }

    mutating func recordSuccessfulPickerCompletion(
        currentSubjectID: Int?,
        state: LessonSessionViewModel.State,
        presentationID: Int
    ) {
        guard activePickerPresentationID == presentationID,
              state == .studying,
              let currentSubjectID else {
            return
        }
        deferredSubjectID = currentSubjectID
    }

    mutating func resolvePickerDismissal(
        currentSubjectID: Int?,
        state: LessonSessionViewModel.State
    ) -> Int? {
        defer {
            activePickerPresentationID = nil
            deferredSubjectID = nil
        }
        guard state == .studying,
              let deferredSubjectID,
              currentSubjectID == deferredSubjectID else { return nil }
        return deferredSubjectID
    }

    mutating func clearDeferredTransition() {
        activePickerPresentationID = nil
        deferredSubjectID = nil
    }
}

private struct LessonPickerPresentation: Identifiable, Equatable {
    let id: Int
}

private struct LessonKanaChartPresentation: Identifiable {
    let id = UUID()
    let owner: LessonSessionViewModel.KanaChartOwner
}

struct LessonStudySubjectAccessibilityPresentation: Equatable {
    let progressText: String
    let subject: LessonRelatedSubjectPresentation

    var semanticOrder: [String] {
        ["Study", "Subject \(progressText)", "Lesson subject", subject.accessibilityLabel]
    }

    var accessibilityLabel: String {
        semanticOrder.joined(separator: ", ")
    }
}

private struct LessonQuizFeedbackView: View {
    let presentation: LessonQuizFeedbackPresentation

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: presentation.systemImage)
                .font(.headline)
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(presentation.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(presentation.detail)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel)
        .accessibilityIdentifier("lesson-quiz-feedback")
    }

    private var tint: Color {
        presentation.tone == .success ? WKColor.success : WKColor.error
    }
}

private struct LessonPronunciationStatusView: View {
    let presentation: LessonPronunciationStatusPresentation
    let retry: () -> Void
    let shouldFocusStatus: Bool
    @AccessibilityFocusState private var isStatusAccessibilityFocused: Bool

    init(
        presentation: LessonPronunciationStatusPresentation,
        retry: @escaping () -> Void,
        shouldFocusStatus: Bool = false
    ) {
        self.presentation = presentation
        self.retry = retry
        self.shouldFocusStatus = shouldFocusStatus
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text(presentation.title)
                        .font(.subheadline.weight(.semibold))
                    Text(presentation.message)
                        .font(.footnote)
                }
                .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(WKColor.warning)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(presentation.accessibilityLabel)
            .accessibilityIdentifier(presentation.identifier)
            .accessibilityFocused($isStatusAccessibilityFocused)

            Button("Retry Pronunciation", action: retry)
                .buttonStyle(.bordered)
                .accessibilityHint(presentation.retryAccessibilityHint)
                .accessibilityIdentifier("lesson-pronunciation-retry")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: shouldFocusStatus, initial: true) { _, shouldFocus in
            isStatusAccessibilityFocused = shouldFocus
        }
    }
}

struct LessonSessionView: View {
    @AppAppearance private var appearance
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @StateObject private var viewModel: LessonSessionViewModel
    @EnvironmentObject private var audioService: AudioPlaybackService
    @State private var lessonPickerPresentation: LessonPickerPresentation?
    @State private var isStudyMaterialPresented = false
    @State private var isQuizReferencePresented = false
    @State private var kanaChartPresentation: LessonKanaChartPresentation?
    @State private var kanaChartDismissalOwner: LessonSessionViewModel.KanaChartOwner?
    @State private var lessonScrollRequest: AppScreenScrollRequest?
    @State private var audioPlaybackPolicy = LessonAudioPlaybackPolicy()
    @State private var studyAccessibilityFocusIntent = LessonStudyAccessibilityFocusIntent()
    @State private var pronunciationVerificationScenario: LessonPronunciationVerificationScenario
    @State private var studyNavigationHeight: CGFloat = 0
    @State private var studyMaterialCardHeight: (subjectID: Int, height: CGFloat)?
    @FocusState private var isAnswerFocused: Bool
    @AccessibilityFocusState private var isStudySubjectAccessibilityFocused: Bool
    @AccessibilityFocusState private var isAnswerAccessibilityFocused: Bool
    @AccessibilityFocusState private var isQuizFeedbackAccessibilityFocused: Bool
    @AccessibilityFocusState private var isQueueStatusAccessibilityFocused: Bool
    @AccessibilityFocusState private var pronunciationAccessibilityFocusID:
        LessonPronunciationAccessibilityFocusID?
    private let onReturnToToday: (() -> Void)?
    private let onContentReplayPositionChanged: ((Int?) -> Void)?
    private let isRouteActive: Bool
    private let makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)?

    private var isLessonPickerPresented: Bool {
        lessonPickerPresentation != nil
    }

    private var studyLayoutMode: LessonStudyLayoutMode {
        LessonStudyLayoutMode(isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
    }

    private var usesCompactQuizLayout: Bool {
        verticalSizeClass == .compact
    }

    private var quizInputScrollTarget: String {
        if dynamicTypeSize.isAccessibilitySize, viewModel.answerLookupErrorMessage != nil {
            // Tall recovery copy needs the answer and retry controls ahead of the identity card.
            return "lesson-quiz-answer-context"
        }
        return "lesson-quiz-input-context"
    }

    private var quizCardLayout: AnyLayout {
        if usesCompactQuizLayout {
            AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        } else {
            AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        }
    }

    private var usesInlineCompactSubmit: Bool {
        usesCompactQuizLayout
            && viewModel.feedback == .none
            && viewModel.canAcceptAnswerInput
            && viewModel.answerLookupErrorMessage == nil
    }

    private var quizEntryLayout: AnyLayout {
        if usesInlineCompactSubmit {
            AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        } else {
            AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        }
    }

    private var usesCompactAccessibilityInput: Bool {
        usesInlineCompactSubmit && dynamicTypeSize.isAccessibilitySize
    }

    init(
        viewModel: LessonSessionViewModel,
        onReturnToToday: (() -> Void)? = nil,
        onContentReplayPositionChanged: ((Int?) -> Void)? = nil,
        isRouteActive: Bool = true,
        makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)? = nil,
        pronunciationVerificationScenario: LessonPronunciationVerificationScenario = .live
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        _pronunciationVerificationScenario = State(initialValue: pronunciationVerificationScenario)
        self.onReturnToToday = onReturnToToday
        self.onContentReplayPositionChanged = onContentReplayPositionChanged
        self.isRouteActive = isRouteActive
        self.makeSubjectDetailViewModel = makeSubjectDetailViewModel
    }

    private var lessonScreen: some View {
        AppScreen(
            title: viewModel.subjectPresentation?.headerTitle ?? "Lessons",
            subtitle: screenSubtitle,
            headerTint: viewModel.currentSubject.map { WKColor.forSubjectType($0.object) },
            showsHeader: viewModel.state != .quizzing && viewModel.state != .studying,
            scrollRequest: lessonScrollRequest
        ) {
            if viewModel.state == .quizzing {
                if !usesCompactQuizLayout {
                    let heading = "\(phaseTitle) • \(viewModel.quizProgressText)"
                    Text(heading.uppercased())
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(.primary)
                        .accessibilityLabel(heading)
                }
            } else if viewModel.state != .studying {
                AppSectionTitle(icon: "book.fill", text: phaseTitle)
            }

            switch viewModel.state {
            case .idle, .loading:
                ProgressView("Loading lessons...")
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
                    .accessibilityLabel("Loading lessons")
                    .accessibilityFocused($isQueueStatusAccessibilityFocused)
                    .accessibilityIdentifier("lesson-loading")
            case .empty:
                AppCard {
                    Text(viewModel.isDailyLessonAllowanceExhausted
                        ? "No recommended lessons remaining today"
                        : viewModel.isContentReplay ? "No lesson content to redo" : "No lessons available")
                        .font(.headline.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(
                        viewModel.isDailyLessonAllowanceExhausted
                            ? "You can still choose unlocked lessons with the Advanced Lesson Picker."
                            : viewModel.isContentReplay
                            ? "None of the requested subjects are available on this device."
                            : "More lessons unlock as you progress through Reviews. Check Today for upcoming reviews or revisit Recent Lessons in Extra Study."
                    )
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    if viewModel.canOpenLessonPicker {
                        advancedLessonPickerButton
                    }
                    if let onReturnToToday {
                        AppPrimaryButton(title: "Return to Today", action: onReturnToToday)
                            .accessibilityIdentifier("lesson-empty-return-to-today")
                            .accessibilityHint("Opens Today without starting a lesson.")
                    }
                }
                .accessibilityIdentifier("lesson-empty-state")
            case .complete:
                AppCard {
                    Text(viewModel.isContentReplay ? "Redo Lessons complete" : "Lesson session complete")
                        .font(.headline.weight(.semibold))
                    Text(
                        viewModel.isContentReplay
                            ? "You reviewed all requested lesson content. WaniKani progress was not changed."
                            : "You’ve finished all queued lessons."
                    )
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    if let onReturnToToday {
                        AppPrimaryButton(title: "Return to Today", action: onReturnToToday)
                            .accessibilityIdentifier(viewModel.isContentReplay
                                ? "lesson-replay-return-to-today"
                                : "lesson-complete-return-to-today")
                            .accessibilityHint(viewModel.isContentReplay
                                ? "Returns to Today without changing WaniKani progress."
                                : "Returns to Today without starting another lesson.")
                    }
                }
            case .failed(let message):
                if let queueFailure = viewModel.queueFailure {
                    lessonQueueFailureCard(queueFailure)
                } else {
                    AppCard {
                        Text(failedStateTitle)
                            .font(.headline.weight(.semibold))
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                            .accessibilityIdentifier("lesson-error")
                        if viewModel.sessionPersistenceRecovery != nil {
                            AppPrimaryButton(
                                title: viewModel.sessionPersistenceRecovery?.actionTitle ?? "Retry"
                            ) {
                                Task { await viewModel.recoverSessionPersistence() }
                            }
                            .accessibilityIdentifier("lesson-persistence-recovery")
                        } else if viewModel.isAwaitingSubmissionRetry {
                            AppPrimaryButton(
                                title: viewModel.isSubmitting
                                    ? viewModel.primaryQuizProgressTitle
                                    : viewModel.primaryQuizActionTitle
                            ) {
                                Task { await viewModel.retryPendingCompletion() }
                            }
                            .disabled(viewModel.isSubmitting)
                            .accessibilityIdentifier("lesson-recovery-status")
                        } else {
                            AppPrimaryButton(title: "Retry") {
                                Task { await viewModel.load() }
                            }
                            .accessibilityIdentifier("lesson-retry")
                        }
                    }
                }
            case .studying:
                if let subject = viewModel.currentSubject {
                    studyContent(subject)
                }
            case .quizzing:
                quizSubjectCard
                    .id("lesson-quiz-input-context")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if viewModel.state == .studying {
                studyNavigation
                    .padding(.horizontal, AppTheme.screenPadding)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial)
                    .overlay(alignment: .top) {
                        Divider()
                    }
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        studyNavigationHeight = height
                    }
            }
        }
    }

    private var navigationLessonScreen: some View {
        lessonScreen
        .toolbar(viewModel.state == .quizzing ? .visible : .hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(appearance.screenBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .toolbar {
            if let owner = viewModel.kanaChartOwner {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isAnswerFocused = false
                        isAnswerAccessibilityFocused = false
                        kanaChartDismissalOwner = owner
                        kanaChartPresentation = LessonKanaChartPresentation(owner: owner)
                    } label: {
                        Text("Kana Chart")
                            .font(.body)
                            .foregroundStyle(Color.primary)
                    }
                    .accessibilityIdentifier("lesson-kana-chart-button")
                    .accessibilityHint("Opens kana and typing hints without submitting your answer.")
                }
            }
        }
    }

    private var lifecycleLessonScreen: some View {
        navigationLessonScreen
        .task(id: isRouteActive) {
            guard isRouteActive else { return }
            await viewModel.loadWhenPresented()
        }
        .onAppear {
            let actions = audioPlaybackPolicy.presentationDidAppear(
                isSceneActive: scenePhase == .active,
                autoplayURL: autoplayPronunciationURL
            )
            performAudioPlaybackActions(actions)
        }
        .onChange(of: scenePhase) { _, phase in
            performAudioPlaybackActions(
                audioPlaybackPolicy.sceneActivityDidChange(isActive: phase == .active)
            )
        }
        .onChange(of: viewModel.currentSubject?.id) { previousSubjectID, subjectID in
            pronunciationAccessibilityFocusID = nil
            if viewModel.state == .studying {
                lessonScrollRequest = AppScreenScrollRequest(target: AppScreenScrollAnchor.header)
            }
            if let subjectID = studyAccessibilityFocusIntent.resolveTransition(
                fromSubjectID: previousSubjectID,
                toSubjectID: subjectID,
                fromState: viewModel.state,
                toState: viewModel.state,
                isLessonPickerPresented: isLessonPickerPresented
            ) {
                focusStudySubjectAfterTransition(subjectID: subjectID)
            }
            if viewModel.isContentReplay, let subjectID {
                onContentReplayPositionChanged?(subjectID)
            }
            performAudioPlaybackActions(
                audioPlaybackPolicy.subjectDidChange(
                    autoplayURL: autoplayPronunciationURL
                )
            )
        }
    }

    private var quizStateLessonScreen: some View {
        lifecycleLessonScreen
        .onChange(of: viewModel.state) { previousState, state in
            switch LessonQueueAccessibilityFocusPolicy.target(
                from: previousState,
                to: state,
                hasQueueFailure: viewModel.queueFailure != nil,
                canAcceptAnswerInput: viewModel.canAcceptAnswerInput
            ) {
            case .queueStatus:
                isAnswerFocused = false
                isAnswerAccessibilityFocused = false
                isQuizFeedbackAccessibilityFocused = false
                isQueueStatusAccessibilityFocused = true
            case .studySubject:
                isQueueStatusAccessibilityFocused = false
            case .quizAnswer:
                isQueueStatusAccessibilityFocused = false
                focusQuizAnswerAfterTransition()
            case .none:
                break
            }
            if let subjectID = studyAccessibilityFocusIntent.resolveTransition(
                fromSubjectID: viewModel.currentSubject?.id,
                toSubjectID: viewModel.currentSubject?.id,
                fromState: previousState,
                toState: state,
                isLessonPickerPresented: isLessonPickerPresented
            ) {
                focusStudySubjectAfterTransition(subjectID: subjectID)
            } else if state != .studying {
                studyAccessibilityFocusIntent.clearDeferredTransition()
                isStudySubjectAccessibilityFocused = false
                pronunciationAccessibilityFocusID = nil
            }
            if previousState == .studying, state != .studying {
                performAudioPlaybackActions(audioPlaybackPolicy.didLeaveStudy())
            }
            if previousState == .studying, state == .quizzing {
                focusQuizAnswerAfterTransition()
            }
            if state == .complete {
                // Completion reveals the header again instead of retaining the quiz scroll position.
                lessonScrollRequest = AppScreenScrollRequest(target: AppScreenScrollAnchor.header)
            }
            if viewModel.isContentReplay && (state == .complete || state == .empty) {
                onContentReplayPositionChanged?(nil)
            }
        }
    }

    private var inputObservedLessonScreen: some View {
        quizStateLessonScreen
        .onChange(of: viewModel.userAnswer) { _, _ in
            Task { await viewModel.persistDraftAnswer() }
        }
        .onChange(of: viewModel.kanaChartOwner) { _, owner in
            guard let presentation = kanaChartPresentation,
                  presentation.owner != owner else { return }
            kanaChartDismissalOwner = nil
            kanaChartPresentation = nil
        }
        .onChange(of: isRouteActive) { _, isActive in
            guard !isActive else { return }
            kanaChartDismissalOwner = nil
            kanaChartPresentation = nil
        }
        .onChange(of: viewModel.canAcceptAnswerInput) { wasAvailable, isAvailable in
            guard !wasAvailable, isAvailable, viewModel.feedback == .none else { return }
            focusQuizAnswerAfterTransition()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            guard viewModel.state == .quizzing,
                  viewModel.feedback == .none,
                  viewModel.canAcceptAnswerInput,
                  isAnswerFocused else { return }
            // Preserve the actionable recovery region when large text exceeds the viewport.
            lessonScrollRequest = AppScreenScrollRequest(target: quizInputScrollTarget)
        }
        .onChange(of: verticalSizeClass) { _, _ in
            guard viewModel.state == .quizzing else { return }
            // Rotation changes the card layout, not ownership of the active native field.
            lessonScrollRequest = AppScreenScrollRequest(target: viewModel.feedback == .none
                ? quizInputScrollTarget
                : quizFeedbackScrollTarget,
                anchor: viewModel.feedback == .none ? .top : .bottom)
        }
        .onChange(of: dynamicTypeSize) { _, _ in
            guard viewModel.state == .quizzing else { return }
            // Text-size changes can move Submit beneath an already visible keyboard.
            lessonScrollRequest = AppScreenScrollRequest(target: viewModel.feedback == .none
                ? quizInputScrollTarget
                : quizFeedbackScrollTarget,
                anchor: viewModel.feedback == .none ? .top : .bottom)
        }
    }

    private var observedLessonScreen: some View {
        inputObservedLessonScreen
        .onChange(of: viewModel.feedback, initial: true) { _, feedback in
            guard feedback != .none else {
                isQuizFeedbackAccessibilityFocused = false
                return
            }
            revealQuizFeedback()
        }
        .onChange(of: viewModel.pendingCompletionAssignmentID, initial: true) { _, assignmentID in
            guard assignmentID != nil else { return }
            revealQuizFeedback()
        }
        .onChange(of: viewModel.isAwaitingRetryAdvance, initial: true) { _, shouldShowDetails in
            guard LessonQuizReferencePresentationPolicy.shouldPresentAutomatically(
                isAwaitingRetryAdvance: shouldShowDetails,
                canShowQuizReference: viewModel.canShowQuizReference,
                isRouteActive: isRouteActive,
                isContentReplay: viewModel.isContentReplay
            ) else { return }
            prepareForQuizReferencePresentation()
            isQuizReferencePresented = true
        }
    }

    var body: some View {
        observedLessonScreen
        .sheet(
            item: $lessonPickerPresentation,
            onDismiss: restoreStudySubjectAccessibilityFocusAfterPickerDismissal
        ) { presentation in
            LessonPickerView(
                viewModel: viewModel,
                onSuccessfulStart: {
                    recordSuccessfulLessonPickerCompletion(presentationID: presentation.id)
                }
            )
                .presentationDetents([.large])
        }
        .sheet(isPresented: $isStudyMaterialPresented) {
            if let subject = viewModel.currentSubject {
                LessonStudyMaterialSheet(subject: subject, viewModel: viewModel)
                    .presentationDetents([.large])
            }
        }
        .sheet(item: $kanaChartPresentation, onDismiss: restoreAnswerFocusAfterKanaChart) { presentation in
            ReviewKanaChartView(
                answer: viewModel.userAnswer,
                onInsert: { kana in
                    guard isRouteActive, kanaChartPresentation?.id == presentation.id else { return }
                    viewModel.appendKana(kana, owner: presentation.owner)
                },
                onBackspace: {
                    guard isRouteActive, kanaChartPresentation?.id == presentation.id else { return }
                    viewModel.deleteLastKana(owner: presentation.owner)
                }
            )
            .presentationDetents([.large])
        }
        .sheet(
            isPresented: $isQuizReferencePresented,
            onDismiss: restoreQuizFeedbackAccessibilityFocus
        ) {
            if let subject = viewModel.currentSubject,
               let questionType = viewModel.quizReferenceQuestionType {
                LessonQuizReferenceSheet(
                    subject: subject,
                    questionType: questionType,
                    studyMaterial: viewModel.studyMaterial
                )
                .presentationDetents([.large])
            }
        }
        .onDisappear {
            viewModel.cancelQueueLoad()
            let actions = audioPlaybackPolicy.presentationDidDisappear()
            performAudioPlaybackActions(actions)
        }
    }

    private var screenSubtitle: String {
        switch viewModel.state {
        case .studying:
            return "Study \(viewModel.progressText)"
        case .quizzing:
            return "Quiz • \(viewModel.quizProgressText)"
        case .empty:
            return viewModel.isContentReplay ? "0 subjects to redo" : "0 lessons • 0 quiz questions"
        default:
            return viewModel.progressText
        }
    }

    private var phaseTitle: String {
        switch viewModel.state {
        case .studying: return "Study"
        case .quizzing: return "Lesson Quiz"
        default: return "Lesson Queue"
        }
    }

    private var failedStateTitle: String {
        if viewModel.sessionPersistenceRecovery != nil {
            return "Lesson progress needs attention"
        }
        if viewModel.isAwaitingSubmissionRetry {
            return "Lesson save needs confirmation"
        }
        return "Unable to load lessons"
    }

    @ViewBuilder
    private func lessonQueueFailureCard(
        _ failure: LessonSessionViewModel.QueueFailurePresentation
    ) -> some View {
        if failure.retryNotBefore != nil {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                lessonQueueFailureCardContent(failure, at: context.date)
            }
        } else {
            lessonQueueFailureCardContent(failure, at: .distantPast)
        }
    }

    private func lessonQueueFailureCardContent(
        _ failure: LessonSessionViewModel.QueueFailurePresentation,
        at date: Date
    ) -> some View {
        AppCard {
            Text(failure.title)
                .font(.headline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text(failure.accessibilityMessage(at: date))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            AppPrimaryButton(title: failure.retryTitle(at: date)) {
                Task { await viewModel.retryQueueLoad(at: date) }
            }
            .disabled(!failure.allowsRetry(at: date))
            .accessibilityHint(
                failure.kind == .unavailable
                    ? failure.message
                    : failure.allowsRetry(at: date)
                    ? "Loads the same Lesson queue again"
                    : "Wait until WaniKani permits another Lesson request"
            )
            .accessibilityIdentifier("lesson-retry")
        }
        .accessibilityElement(children: .contain)
        .accessibilityFocused($isQueueStatusAccessibilityFocused)
        .accessibilityIdentifier("lesson-error")
    }

    @ViewBuilder
    private var quizSubjectCard: some View {
        if let subject = viewModel.currentSubject,
           let presentation = viewModel.subjectPresentation {
            AppCard {
                // AnyLayout keeps the answer bridge mounted when the axes change.
                quizCardLayout {
                    VStack(alignment: .leading, spacing: 10) {
                        LessonSubjectIdentityView(
                            presentation: presentation,
                            font: .system(size: 48, weight: .bold)
                        )
                            .frame(maxWidth: .infinity)
                            .frame(height: 64)
                            .padding(.vertical, usesCompactQuizLayout ? 0 : 10)
                            .background(WKColor.forSubjectType(subject.object))
                            .compositingGroup()
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Quiz subject, \(presentation.accessibilityLabel)")
                            .accessibilityIdentifier("lesson-quiz-subject-identity")
                        HStack(spacing: 10) {
                            AppTagPill(
                                title: Self.subjectTypeLabel(for: subject),
                                tint: WKColor.forSubjectType(subject.object),
                                foreground: .primary
                            )
                            AppTagPill(title: "Level \(subject.level)", tint: appearance.accent, foreground: .primary)
                            if usesCompactQuizLayout {
                                Text(viewModel.progressText)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityLabel("Subject \(viewModel.progressText)")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    quizEntryLayout {
                        VStack(alignment: .leading, spacing: usesCompactAccessibilityInput ? 4 : 10) {
                            quizAnswerContent
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // Keep actions with the field across rotation; reinserting a fixed footer
                        // while its native keyboard stays open can lose the accessory's inset.
                        quizAction
                            .fixedSize(horizontal: usesInlineCompactSubmit, vertical: true)
                            .id("lesson-quiz-actions")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id("lesson-quiz-answer-context")
                }
            }
        }
    }

    @ViewBuilder
    private func studyContent(_ subject: SubjectSnapshot) -> some View {
        let subjectPresentation = LessonRelatedSubjectPresentation(subject: subject)
        let accessibilityPresentation = LessonStudySubjectAccessibilityPresentation(
            progressText: viewModel.progressText,
            subject: subjectPresentation
        )
        AppCard {
            Text("Subject \(viewModel.progressText)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityIdentifier("lesson-study-phase")
            LessonSubjectIdentityView(
                presentation: subjectPresentation,
                font: .system(size: 48, weight: .bold)
            )
                .frame(maxWidth: .infinity)
                .frame(height: 64)
                .padding(.vertical, 10)
                .background(WKColor.forSubjectType(subject.object))
                .compositingGroup()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityPresentation.accessibilityLabel)
                .accessibilityIdentifier("lesson-subject-identity")
                .accessibilityFocused($isStudySubjectAccessibilityFocused)
            Text(japanese: subject.primaryMeaning ?? subject.slug)
                .font(.title2.weight(.bold))
            HStack(spacing: 10) {
                AppTagPill(
                    title: Self.subjectTypeLabel(for: subject),
                    tint: WKColor.forSubjectType(subject.object),
                    foreground: AppTheme.primaryText(for: colorScheme)
                )
                AppTagPill(
                    title: "Level \(subject.level)",
                    tint: appearance.accent,
                    foreground: AppTheme.primaryText(for: colorScheme)
                )
            }
        }
        .id(AppScreenScrollAnchor.header)

        lessonSectionAnchor("lesson-tab-meaning")
        lessonSectionTitle(
            icon: "quote.bubble.fill",
            text: StudyContentLabels.title(for: .meaning, subjectObject: subject.object),
            identifier: "lesson-meanings-section"
        )
        AppCard {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(meaningPresentations(for: subject)) { presentation in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(presentation.meaning)
                            .font(presentation.primary ? .headline : .body)
                        Text(presentation.category)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(
                                presentation.accepted
                                    ? AppTheme.secondaryText(for: colorScheme)
                                    : AppTheme.primaryText(for: colorScheme)
                            )
                            .accessibilityIdentifier("lesson-meaning-\(presentation.id)")
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }

        if let meaningMnemonic = LessonMnemonicContentPresentation(
            text: subject.meaningMnemonic,
            hint: subject.meaningHint
        ) {
            lessonSectionTitle(
                icon: "brain.head.profile",
                text: LessonMnemonicSectionPresentation.title(
                    for: .meaning,
                    subjectObject: subject.object
                )
            )
            AppCard {
                WKMarkupText(text: meaningMnemonic.text)
                    .accessibilityIdentifier("lesson-meaning-mnemonic")
                if let hint = meaningMnemonic.hint {
                    let identity = LessonHintIdentity(subjectID: subject.id, family: .meaning)
                    LessonHintDisclosure(
                        hint: hint,
                        identity: identity
                    )
                    .id(identity)
                }
            }
        }

        studySectionNavigator(for: subject)

        if viewModel.canOpenLessonPicker {
            advancedLessonPickerButton
        }

        if !subject.componentSubjectIDs.isEmpty {
            lessonSectionAnchor("lesson-tab-components")
            relatedSubjectsSection(
                title: componentSectionTitle(for: subject),
                icon: "square.grid.2x2.fill",
                identifier: "lesson-components-section",
                retryIdentifier: "lesson-components-retry",
                state: viewModel.relatedComponentsState,
                family: .components
            )
        }

        if !subject.partsOfSpeech.isEmpty {
            let wordType = LessonWordTypePresentation(subject: subject)
            lessonSectionTitle(
                icon: "tag.fill",
                text: "Word Type",
                identifier: "lesson-parts-of-speech-section"
            )
            AppCard {
                Text(wordType.values.joined(separator: " • "))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Word Type")
                    .accessibilityValue(wordType.accessibilityValue)
                    .accessibilityIdentifier("lesson-word-type-value")
            }
        }

        if !subject.hasReadings {
            studyMaterialSection(subject)
        }

        if !subject.readings.isEmpty {
            lessonSectionAnchor("lesson-tab-reading")
            lessonSectionTitle(
                icon: "book.closed.fill",
                text: "Reading",
                identifier: "lesson-readings-section"
            )
            AppCard {
                StudyReadingsContent(readings: subject.readings, identifierPrefix: "lesson-reading-row")
            }
        }

        if LessonPronunciationPresentationPolicy.showsSection(
            scenario: pronunciationVerificationScenario,
            hasOptions: !viewModel.pronunciationOptions.isEmpty
        ) {
            lessonSectionAnchor("lesson-tab-pronunciation")
            lessonSectionTitle(icon: "speaker.wave.2.fill", text: "Pronunciation")
            AppCard {
                if let presentation = LessonPronunciationStatusPresentation(
                    scenario: pronunciationVerificationScenario
                ) {
                    LessonPronunciationStatusView(
                        presentation: presentation,
                        retry: retryPronunciationVerification
                    )
                } else {
                    ForEach(viewModel.pronunciationOptions) { option in
                        if let url = URL(string: option.audio.url) {
                            pronunciationButton(
                                url: url,
                                option: option,
                                subjectID: subject.id
                            )
                        }
                    }
                    if let playbackError = matchingPronunciationPlaybackError {
                        LessonPronunciationStatusView(
                            presentation: playbackError.status,
                            retry: {
                                retryPronunciationPlaybackError(playbackError)
                            },
                            shouldFocusStatus:
                                LessonPronunciationAccessibilityPolicy.shouldFocus(
                                    playbackError: playbackError
                                )
                        )
                    }
                }
            }
        }

        if let readingMnemonic = LessonMnemonicContentPresentation(
            text: subject.readingMnemonic,
            hint: subject.readingHint
        ) {
            lessonSectionTitle(
                icon: "waveform",
                text: LessonMnemonicSectionPresentation.title(
                    for: .reading,
                    subjectObject: subject.object
                )
            )
            AppCard {
                WKMarkupText(
                    text: readingMnemonic.text,
                    readingForeground: AppTheme.primaryText(for: colorScheme)
                )
                    .accessibilityIdentifier("lesson-reading-mnemonic")
                if let hint = readingMnemonic.hint {
                    let identity = LessonHintIdentity(subjectID: subject.id, family: .reading)
                    LessonHintDisclosure(
                        hint: hint,
                        identity: identity
                    )
                    .id(identity)
                }
            }
        }

        if subject.hasReadings {
            studyMaterialSection(subject)
        }

        if subject.object == "vocabulary" || subject.object == "kana_vocabulary" {
            lessonSectionAnchor("lesson-tab-context")
            usagePatternsSection
        }

        if !subject.contextSentences.isEmpty {
            lessonSectionTitle(
                icon: "text.quote",
                text: "Context Sentences",
                identifier: "lesson-context-section"
            )
            ForEach(LessonContextSentencePresentation.presentations(for: subject)) { sentence in
                LessonContextSentenceCard(presentation: sentence)
            }
        }

        if !subject.amalgamationSubjectIDs.isEmpty {
            lessonSectionAnchor("lesson-tab-examples")
            relatedSubjectsSection(
                title: subject.object == "radical" ? "Examples" : "Vocabulary Examples",
                icon: "rectangle.stack.fill",
                identifier: "lesson-examples-section",
                retryIdentifier: "lesson-examples-retry",
                state: viewModel.relatedExamplesState,
                family: .examples
            )
            if let notice = viewModel.currentStudyContentNotice {
                AppCard {
                    Text("Fixture display content")
                        .font(.headline)
                    Text(notice)
                        .font(.footnote)
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("lesson-fixture-content-notice")
            }
        }

        if studyLayoutMode.reservesMeasuredFooterHeight, studyNavigationHeight > 0 {
            Color.clear
                .frame(height: studyNavigationHeight)
                .accessibilityHidden(true)
        }
    }

    struct StudySection: Identifiable, Equatable {
        let id: String
        let title: String
        let target: String
    }

    private struct LessonMeaningPresentation: Identifiable {
        let id: String
        let meaning: String
        let category: String
        let accepted: Bool
        let primary: Bool
    }

    private func meaningPresentations(for subject: SubjectSnapshot) -> [LessonMeaningPresentation] {
        let meanings = subject.meanings.enumerated().map { index, meaning in
            let identifier: String
            let category: String
            if meaning.primary {
                identifier = "primary-\(index)"
                category = StudyContentLabels.answerRole(primary: meaning.primary, accepted: meaning.acceptedAnswer)
            } else if meaning.acceptedAnswer {
                identifier = "accepted-\(index)"
                category = StudyContentLabels.answerRole(primary: meaning.primary, accepted: meaning.acceptedAnswer)
            } else {
                identifier = "rejected-\(index)"
                category = "Not Accepted"
            }
            return LessonMeaningPresentation(
                id: identifier,
                meaning: meaning.meaning,
                category: category,
                accepted: meaning.acceptedAnswer,
                primary: meaning.primary
            )
        }
        let auxiliaryMeanings = subject.auxiliaryMeanings.enumerated().map { index, meaning in
            let accepted = meaning.type == "whitelist"
            return LessonMeaningPresentation(
                id: "\(accepted ? "whitelist" : "blacklist")-\(index)",
                meaning: meaning.meaning,
                category: StudyContentLabels.answerRole(primary: false, accepted: accepted),
                accepted: accepted,
                primary: false
            )
        }
        return meanings + auxiliaryMeanings
    }

    @ViewBuilder
    private func studySectionNavigator(for subject: SubjectSnapshot) -> some View {
        let sections = Self.studySections(
            for: subject,
            hasPronunciation: !viewModel.pronunciationOptions.isEmpty
        )
        if !sections.isEmpty {
            AppSectionTitle(icon: "rectangle.grid.1x2.fill", text: "Study Sections")
            AppCard {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sections) { section in
                            Button {
                                lessonScrollRequest = AppScreenScrollRequest(target: section.target)
                            } label: {
                                Text(section.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                                    .padding(.horizontal, 4)
                            }
                            .buttonStyle(.bordered)
                            .tint(WKColor.forSubjectType(subject.object))
                            .accessibilityIdentifier("lesson-study-section-\(section.id)")
                            .accessibilityHint("Jumps to the \(section.title) lesson section")
                        }
                    }
                }
                .id(subject.id)
            }
            .accessibilityIdentifier("lesson-study-sections")
        }
    }

    static func studySections(
        for subject: SubjectSnapshot,
        hasPronunciation: Bool
    ) -> [StudySection] {
        switch subject.object {
        case "radical":
            var sections = [
                StudySection(id: "name", title: "Name", target: "lesson-tab-meaning")
            ]
            if !subject.amalgamationSubjectIDs.isEmpty {
                sections.append(
                    StudySection(id: "examples", title: "Examples", target: "lesson-tab-examples")
                )
            }
            return sections
        case "kanji":
            var sections: [StudySection] = []
            if !subject.componentSubjectIDs.isEmpty {
                sections.append(
                    StudySection(id: "radicals", title: "Radicals", target: "lesson-tab-components")
                )
            }
            sections += [
                StudySection(id: "meaning", title: "Meaning", target: "lesson-tab-meaning"),
                StudySection(id: "readings", title: "Readings", target: "lesson-tab-reading")
            ]
            if !subject.amalgamationSubjectIDs.isEmpty {
                sections.append(
                    StudySection(id: "examples", title: "Examples", target: "lesson-tab-examples")
                )
            }
            return sections
        case "vocabulary":
            var sections: [StudySection] = []
            if !subject.componentSubjectIDs.isEmpty {
                sections.append(StudySection(
                    id: "kanji-composition",
                    title: "Kanji Composition",
                    target: "lesson-tab-components"
                ))
            }
            sections += [
                StudySection(id: "meaning", title: "Meaning", target: "lesson-tab-meaning"),
                StudySection(id: "reading", title: "Reading", target: "lesson-tab-reading")
            ] + pronunciationStudySections(hasPronunciation: hasPronunciation) + [
                StudySection(id: "context", title: "Context", target: "lesson-tab-context")
            ]
            return sections
        case "kana_vocabulary":
            return [
                StudySection(id: "meaning", title: "Meaning", target: "lesson-tab-meaning"),
                StudySection(id: "reading", title: "Reading", target: "lesson-tab-reading")
            ] + pronunciationStudySections(hasPronunciation: hasPronunciation) + [
                StudySection(id: "context", title: "Context", target: "lesson-tab-context")
            ]
        default:
            return []
        }
    }

    static func subjectTypeLabel(for subject: SubjectSnapshot) -> String {
        LessonSubjectTypePresentation.itemTitle(for: subject.object)
    }

    private static func pronunciationStudySections(
        hasPronunciation: Bool
    ) -> [StudySection] {
        guard hasPronunciation else { return [] }
        return [
            StudySection(
                id: "pronunciation",
                title: "Pronunciation",
                target: "lesson-tab-pronunciation"
            )
        ]
    }

    private func lessonSectionAnchor(_ identifier: String) -> some View {
        Color.clear
            .frame(height: 0)
            .id(identifier)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var usagePatternsSection: some View {
        if viewModel.isUsagePatternsLoading {
            lessonSectionTitle(
                icon: "square.grid.2x2.fill",
                text: "Patterns of Use",
                identifier: "lesson-patterns-section"
            )
            AppCard {
                ProgressView("Loading usage patterns...")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else if let message = viewModel.usagePatternsError {
            lessonSectionTitle(
                icon: "square.grid.2x2.fill",
                text: "Patterns of Use",
                identifier: "lesson-patterns-section"
            )
            AppCard {
                Text("Unable to load usage patterns")
                    .font(.headline.weight(.semibold))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button("Retry") {
                    Task { await viewModel.loadUsagePatterns() }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("lesson-patterns-retry")
            }
        } else if !viewModel.usagePatterns.isEmpty {
            lessonSectionTitle(
                icon: "square.grid.2x2.fill",
                text: "Patterns of Use",
                identifier: "lesson-patterns-section"
            )
            AppCard {
                if studyLayoutMode.stacksUsagePatterns {
                    VStack(alignment: .leading, spacing: 8) {
                        usagePatternButtons(fillAvailableWidth: true)
                    }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            usagePatternButtons(fillAvailableWidth: false)
                        }
                    }
                }

                if let selectedPattern = viewModel.selectedUsagePattern {
                    Divider()
                    Text("Common Word Combinations")
                        .font(.headline.weight(.semibold))
                    ForEach(selectedPattern.combinations, id: \.self) { combination in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(japanese: combination.japanese)
                                .font(.headline)
                            Text(combination.meaning)
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func usagePatternButtons(fillAvailableWidth: Bool) -> some View {
        ForEach(Array(viewModel.usagePatterns.enumerated()), id: \.element.id) { index, pattern in
            let isSelected = pattern.name == viewModel.selectedUsagePattern?.name
            Button {
                viewModel.selectUsagePattern(named: pattern.name)
            } label: {
                Text(japanese: pattern.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(
                        isSelected ? appearance.accent.legibleForeground : AppTheme.primaryText(for: colorScheme)
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(
                        maxWidth: fillAvailableWidth ? .infinity : nil,
                        alignment: .leading
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(isSelected ? appearance.accent : appearance.accent.opacity(0.12))
                    .clipShape(.rect(cornerRadius: AppTheme.cardRadius))
            }
            .buttonStyle(.plain)
            .frame(
                maxWidth: fillAvailableWidth ? .infinity : nil,
                alignment: .leading
            )
            .accessibilityIdentifier("lesson-pattern-\(index)")
            .accessibilityValue(isSelected ? "Selected" : "Not selected")
        }
    }

    @ViewBuilder
    private func studyMaterialSection(_ subject: SubjectSnapshot) -> some View {
        lessonSectionTitle(
            icon: "note.text",
            text: "Your Study Material",
            identifier: "lesson-study-material-section"
        )
        AppCard {
            if viewModel.isStudyMaterialLoading {
                ProgressView("Loading notes and synonyms...")
            } else {
                if let material = viewModel.studyMaterial {
                    if let meaningNote = material.meaningNote {
                        studyMaterialValue(title: "Meaning Note", value: meaningNote)
                    }
                    if subject.hasReadings, let readingNote = material.readingNote {
                        studyMaterialValue(title: "Reading Note", value: readingNote)
                    }
                    if !material.meaningSynonyms.isEmpty {
                        studyMaterialValue(
                            title: "User Synonyms",
                            value: material.meaningSynonyms.joined(separator: " • ")
                        )
                    }
                } else {
                    Text("Add personal notes or a meaning synonym for this subject.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }

                if let message = viewModel.studyMaterialError {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(WKColor.error)
                    Button("Retry") {
                        Task { await viewModel.loadStudyMaterial() }
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("lesson-study-material-retry")
                }

                if !viewModel.isContentReplay {
                    Button {
                        isStudyMaterialPresented = true
                    } label: {
                        Label("Edit Study Material", systemImage: "square.and.pencil")
                            .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("lesson-study-material-button")
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            guard !viewModel.isStudyMaterialLoading else { return }
            studyMaterialCardHeight = (subject.id, height)
        }
        // Refresh on return without collapsing the notes card and clamping
        // the lesson's scroll offset while the existing material reloads.
        .frame(
            minHeight: viewModel.isStudyMaterialLoading && studyMaterialCardHeight?.subjectID == subject.id
                ? studyMaterialCardHeight?.height : nil,
            alignment: .top
        )
        .id(subject.id)
    }

    private func studyMaterialValue(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Text(japanese: value)
                .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func relatedSubjectsSection(
        title: String,
        icon: String,
        identifier: String,
        retryIdentifier: String,
        state: LessonRelatedContentState,
        family: LessonRelatedContentFamily
    ) -> some View {
        lessonSectionTitle(icon: icon, text: title, identifier: identifier)
        LessonRelatedSubjectsView(
            title: title,
            sectionIdentifier: identifier,
            retryIdentifier: retryIdentifier,
            state: state,
            makeSubjectDetailViewModel: makeSubjectDetailViewModel,
            onRetry: {
                Task { await viewModel.retryRelatedContent(family) }
            }
        )
    }

    private func componentSectionTitle(for subject: SubjectSnapshot) -> String {
        switch subject.object {
        case "kanji": return "Radicals"
        case "vocabulary": return "Kanji Composition"
        default: return "Components"
        }
    }

    @ViewBuilder
    private var studyNavigation: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                previousStudyButton
                primaryStudyButton
            }

            VStack(spacing: 10) {
                previousStudyButton
                primaryStudyButton
            }
        }
    }

    private var previousStudyButton: some View {
        Button {
            Task { await viewModel.showPreviousStudySubject() }
        } label: {
            HStack(spacing: 8) {
                Label("Previous Subject", systemImage: "chevron.left")
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                if viewModel.isPreviousStudyNavigationLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppTheme.primaryText(for: colorScheme))
                        .fixedSize()
                        .accessibilityHidden(true)
                }
            }
            .font(.headline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
        }
        .buttonStyle(.bordered)
        .disabled(!viewModel.canStudyPreviousSubject)
        .opacity(viewModel.canStudyPreviousSubject ? 1 : 0.58)
        .accessibilityIdentifier("lesson-previous-subject-button")
        .accessibilityHint(viewModel.previousStudyAccessibilityHint)
    }

    @ViewBuilder
    private var primaryStudyButton: some View {
        switch viewModel.studyPrimaryAction {
        case .nextSubject:
            AppPrimaryButton(title: "Next Subject") {
                Task { await viewModel.showNextStudySubject() }
            }
            .disabled(viewModel.isStudyNavigationInFlight)
            .lessonStudyNavigationLoadingTreatment(
                isLoading: viewModel.isStudyNavigationInFlight,
                indicatorTint: primaryNavigationIndicatorTint
            )
            .accessibilityIdentifier("lesson-next-subject-button")
            .accessibilityHint(viewModel.primaryStudyAccessibilityHint)
        case .startQuiz:
            AppPrimaryButton(title: "Start Lesson Quiz") {
                Task { await viewModel.startQuiz() }
            }
            .disabled(viewModel.isStudyNavigationInFlight)
            .lessonStudyNavigationLoadingTreatment(
                isLoading: viewModel.isStudyNavigationInFlight,
                indicatorTint: primaryNavigationIndicatorTint
            )
            .accessibilityIdentifier("lesson-start-quiz-button")
            .accessibilityHint(viewModel.primaryStudyAccessibilityHint)
        case .finishReplay:
            Button {
                viewModel.finishContentReplay()
            } label: {
                HStack(spacing: 8) {
                    Text("Finish Redo Lessons")
                        .fixedSize(horizontal: false, vertical: true)
                    if viewModel.isStudyNavigationInFlight {
                        ProgressView()
                            .controlSize(.small)
                            .tint(primaryNavigationIndicatorTint)
                            .fixedSize()
                            .accessibilityHidden(true)
                    }
                }
                .font(.headline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 14)
                .foregroundStyle(
                    appearance.accent.legibleForeground
                )
                .background(appearance.accent)
                .clipShape(RoundedRectangle(cornerRadius: max(10, AppTheme.cardRadius), style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isStudyNavigationInFlight)
            .opacity(viewModel.isStudyNavigationInFlight ? 0.58 : 1)
            .accessibilityIdentifier("lesson-finish-content-replay-button")
            .accessibilityHint(viewModel.primaryStudyAccessibilityHint)
        }
    }

    private var primaryNavigationIndicatorTint: Color {
        WKColor.textPrimary
    }

    private func lessonSectionTitle(
        icon: String,
        text: String,
        identifier: String? = nil
    ) -> some View {
        AppSectionTitle(icon: icon, text: text)
            .accessibilityIdentifier(identifier ?? "")
            .accessibilityAddTraits(.isHeader)
    }

    private func pronunciationButton(
        url: URL,
        option: LessonPronunciationOption,
        subjectID: Int
    ) -> some View {
        let isCurrentAudioPlaying = audioService.isPlaying
            && audioService.currentURL == url
            && audioService.currentOwner == .lessons

        return Button {
            performAudioPlaybackActions(audioPlaybackPolicy.toggle(url: url))
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(option.voiceName)
                    .font(.subheadline.weight(.semibold))
                Text(option.voiceDescription)
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Label(
                    isCurrentAudioPlaying ? "Stop" : "Play",
                    systemImage: isCurrentAudioPlaying ? "stop.circle.fill" : "play.circle.fill"
                )
                .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(option.actionTitle(isPlaying: isCurrentAudioPlaying))
        .accessibilityValue(option.accessibilityValue)
        .accessibilityHint("Plays or stops this pronunciation recording.")
        .accessibilityIdentifier(option.accessibilityIdentifier)
        .accessibilityFocused(
            $pronunciationAccessibilityFocusID,
            equals: LessonPronunciationAccessibilityFocusID(
                subjectID: subjectID,
                optionID: option.id
            )
        )
    }

    @ViewBuilder
    private var quizAnswerContent: some View {
        HStack(spacing: 10) {
            Text(viewModel.questionLabel)
                .accessibilityIdentifier("lesson-question-label")
            if usesCompactQuizLayout {
                Text(viewModel.quizQuestionProgressText)
                    .accessibilityLabel("Question \(viewModel.quizQuestionProgressText)")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.primary)
        RomajiTextField(
            text: $viewModel.userAnswer,
            placeholder: viewModel.questionPlaceholder,
            targetScript: viewModel.readingInputScript,
            onSubmit: submitQuizAnswerFromKeyboard,
            onDismiss: { isAnswerFocused = false }
        )
        .focused($isAnswerFocused)
        .disabled(!viewModel.canAcceptAnswerInput)
        .font(.title3)
        // The compact HStack must not stretch the native field into its keyboard accessory.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, usesCompactAccessibilityInput ? 4 : 10)
        .padding(.horizontal, 12)
        .frame(minHeight: usesCompactAccessibilityInput ? 44 : nil)
        .background(Color(.tertiarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: max(8, AppTheme.cardRadius - 2), style: .continuous))
        .accessibilityIdentifier("lesson-answer-field")
        .accessibilityFocused($isAnswerAccessibilityFocused)

        if let answerLookupErrorMessage = viewModel.answerLookupErrorMessage {
            Label {
                Text(answerLookupErrorMessage)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(WKColor.warning)
            }
            .font(.footnote)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("lesson-answer-lookup-error")
        }
    }

    private func restoreAnswerFocusAfterKanaChart() {
        let owner = kanaChartDismissalOwner
        kanaChartDismissalOwner = nil
        guard let owner, viewModel.kanaChartOwner == owner else { return }
        focusQuizAnswerAfterTransition(chartOwner: owner)
    }

    private func focusQuizAnswerAfterTransition(
        chartOwner: LessonSessionViewModel.KanaChartOwner? = nil
    ) {
        guard isRouteActive, kanaChartPresentation == nil else { return }
        // Normal questions keep their identity; large recovery states prioritize the editable answer.
        lessonScrollRequest = AppScreenScrollRequest(target: quizInputScrollTarget)
        Task { @MainActor in
            await Task.yield()
            guard isRouteActive,
                  kanaChartPresentation == nil,
                  chartOwner == nil || viewModel.kanaChartOwner == chartOwner,
                  viewModel.state == .quizzing,
                  viewModel.feedback == .none,
                  viewModel.canAcceptAnswerInput else { return }
            isQuizFeedbackAccessibilityFocused = false
            isAnswerFocused = true
            isAnswerAccessibilityFocused = true
        }
    }

    private func focusStudySubjectAfterTransition(subjectID: Int) {
        isStudySubjectAccessibilityFocused = false
        Task { @MainActor in
            await Task.yield()
            guard viewModel.state == .studying,
                  viewModel.currentSubject?.id == subjectID,
                  !isLessonPickerPresented else { return }
            isStudySubjectAccessibilityFocused = true
        }
    }

    private func restoreStudySubjectAccessibilityFocusAfterPickerDismissal() {
        guard let subjectID = studyAccessibilityFocusIntent.resolvePickerDismissal(
            currentSubjectID: viewModel.currentSubject?.id,
            state: viewModel.state
        ) else { return }
        // A successful batch can keep the same subject, so its ID change cannot reset the scroll.
        lessonScrollRequest = AppScreenScrollRequest(target: AppScreenScrollAnchor.header)
        focusStudySubjectAfterTransition(subjectID: subjectID)
    }

    private var advancedLessonPickerButton: some View {
        Button {
            presentLessonPicker()
        } label: {
            Label("Advanced Lesson Picker", systemImage: "slider.horizontal.3")
                .font(.headline.weight(.semibold))
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("lesson-picker-button")
    }

    private func presentLessonPicker() {
        let presentationID = studyAccessibilityFocusIntent.beginPickerPresentation()
        lessonPickerPresentation = LessonPickerPresentation(id: presentationID)
    }

    private func recordSuccessfulLessonPickerCompletion(presentationID: Int) {
        studyAccessibilityFocusIntent.recordSuccessfulPickerCompletion(
            currentSubjectID: viewModel.currentSubject?.id,
            state: viewModel.state,
            presentationID: presentationID
        )
    }

    private func submitQuizAnswerFromKeyboard() {
        guard viewModel.canSubmitCurrentAnswer else { return }
        isAnswerFocused = false
        isAnswerAccessibilityFocused = false
        Task {
            await viewModel.submitCurrentAnswer()
            if viewModel.canAcceptAnswerInput {
                focusQuizAnswerAfterTransition()
            }
        }
    }

    private func performPrimaryQuizAction() {
        isAnswerFocused = false
        isAnswerAccessibilityFocused = false
        Task {
            if viewModel.isAwaitingCorrectAdvance {
                await viewModel.continueAfterCorrectAnswer()
            } else if viewModel.isAwaitingRetryAdvance {
                await viewModel.continueAfterIncorrectAnswer()
            } else if viewModel.isAwaitingSubmissionRetry {
                await viewModel.retryPendingCompletion()
            } else {
                await viewModel.submitCurrentAnswer()
            }
            if viewModel.canAcceptAnswerInput {
                focusQuizAnswerAfterTransition()
            }
        }
    }

    private var quizFeedbackScrollTarget: String {
        "lesson-quiz-actions"
    }

    private func revealQuizFeedback() {
        isAnswerFocused = false
        isAnswerAccessibilityFocused = false
        lessonScrollRequest = AppScreenScrollRequest(target: quizFeedbackScrollTarget, anchor: .bottom)
        Task { @MainActor in
            await Task.yield()
            guard viewModel.feedback != .none, !isQuizReferencePresented else { return }
            isQuizFeedbackAccessibilityFocused = true
        }
    }

    private func prepareForQuizReferencePresentation() {
        isAnswerFocused = false
        isAnswerAccessibilityFocused = false
        isQuizFeedbackAccessibilityFocused = false
    }

    private func restoreQuizFeedbackAccessibilityFocus() {
        Task { @MainActor in
            await Task.yield()
            guard viewModel.feedback != .none, !isQuizReferencePresented else { return }
            isQuizFeedbackAccessibilityFocused = true
        }
    }

    private var quizAction: some View {
        VStack(spacing: 8) {
            quizFeedback

            if viewModel.canShowQuizReference {
                Button {
                    prepareForQuizReferencePresentation()
                    isQuizReferencePresented = true
                } label: {
                    Label("View \(viewModel.quizReferenceTitle)", systemImage: "eye.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("lesson-quiz-reference-button")
                .accessibilityHint("Shows details for the question you just answered")
            }

            AppPrimaryButton(
                title: viewModel.isSubmitting
                    ? viewModel.primaryQuizProgressTitle
                    : viewModel.primaryQuizActionTitle,
                action: performPrimaryQuizAction
            )
            .disabled(!viewModel.canPerformPrimaryQuizAction)
            .accessibilityIdentifier("lesson-submit-button")
        }
    }

    @ViewBuilder
    private var quizFeedback: some View {
        if let presentation = LessonQuizFeedbackPresentation(
            feedback: viewModel.feedback,
            completionIntentState: viewModel.completionIntentState
        ) {
            LessonQuizFeedbackView(presentation: presentation)
                .accessibilityFocused($isQuizFeedbackAccessibilityFocused)
        }
    }

    private var autoplayPronunciationURL: URL? {
        guard LessonPronunciationPresentationPolicy.allowsPlayback(
            scenario: pronunciationVerificationScenario
        ), viewModel.shouldAutoplayAudio else {
            return nil
        }
        return viewModel.pronunciationAudioURL
    }

    private var matchingPronunciationPlaybackError:
        LessonPronunciationPlaybackErrorPresentation? {
        LessonPronunciationPlaybackErrorPresentation.matching(
            message: audioService.playbackErrorMessage,
            owner: audioService.playbackErrorOwner,
            failedURL: audioService.playbackErrorURL,
            availableURLs: viewModel.pronunciationOptions.compactMap {
                URL(string: $0.audio.url)
            }
        )
    }

    private func retryPronunciationVerification() {
        let retryAction = pronunciationVerificationScenario.retryAction(
            preferredURL: viewModel.pronunciationAudioURL
        )
        pronunciationVerificationScenario = .live
        switch retryAction {
        case .revealAvailableControls:
            requestPronunciationRecoveryFocus(retryURL: viewModel.pronunciationAudioURL)
        case .play(let url):
            performAudioPlaybackActions(audioPlaybackPolicy.retry(url: url))
            requestPronunciationRecoveryFocus(retryURL: url)
        }
    }

    private func retryPronunciationPlaybackError(
        _ playbackError: LessonPronunciationPlaybackErrorPresentation
    ) {
        performAudioPlaybackActions(audioPlaybackPolicy.retry(url: playbackError.failedURL))
        requestPronunciationRecoveryFocus(retryURL: playbackError.failedURL)
    }

    private func requestPronunciationRecoveryFocus(retryURL: URL?) {
        guard let subjectID = viewModel.currentSubject?.id else { return }
        let target = LessonPronunciationRecoveryFocusPolicy.target(
            retryURL: retryURL,
            options: viewModel.pronunciationOptions
        )
        pronunciationAccessibilityFocusID = nil
        isStudySubjectAccessibilityFocused = false

        Task { @MainActor in
            await Task.yield()
            guard audioPlaybackPolicy.isPresentationActive,
                  audioPlaybackPolicy.isSceneActive,
                  viewModel.state == .studying,
                  viewModel.currentSubject?.id == subjectID,
                  matchingPronunciationPlaybackError == nil else {
                return
            }

            switch target {
            case .voice(let optionID):
                guard viewModel.pronunciationOptions.contains(where: { $0.id == optionID }) else {
                    lessonScrollRequest = AppScreenScrollRequest(target: AppScreenScrollAnchor.header)
                    isStudySubjectAccessibilityFocused = true
                    return
                }
                pronunciationAccessibilityFocusID = LessonPronunciationAccessibilityFocusID(
                    subjectID: subjectID,
                    optionID: optionID
                )
            case .studySubject:
                lessonScrollRequest = AppScreenScrollRequest(target: AppScreenScrollAnchor.header)
                isStudySubjectAccessibilityFocused = true
            }
        }
    }

    private func performAudioPlaybackActions(_ actions: [LessonAudioPlaybackAction]) {
        for action in actions {
            switch action {
            case .stopOwnedPlayback:
                audioService.stop(owner: .lessons)
            case .play(let url):
                audioService.play(url: url, owner: .lessons)
            case .toggle(let url):
                audioService.toggle(url: url, owner: .lessons)
            }
        }
    }
}

private extension View {
    func lessonStudyNavigationLoadingTreatment(
        isLoading: Bool,
        indicatorTint: Color
    ) -> some View {
        opacity(isLoading ? 0.58 : 1)
            .overlay(alignment: .trailing) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(indicatorTint)
                        .padding(.trailing, 14)
                        .accessibilityHidden(true)
                }
            }
    }
}

private struct LessonHintDisclosure: View {
    let hint: String
    let identity: LessonHintIdentity
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            WKMarkupText(text: hint, font: .subheadline)
                .padding(.top, 4)
        } label: {
            Text("Hint")
        }
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .accessibilityHint(isExpanded ? "Collapses the hint." : "Expands the hint.")
        .accessibilityIdentifier(identity.accessibilityIdentifier)
    }
}

private struct LessonContextSentenceCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let presentation: LessonContextSentencePresentation

    var body: some View {
        AppCard {
            Text(japanese: presentation.japanese)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            Text(presentation.english)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel)
        .accessibilityIdentifier("lesson-context-sentence-\(presentation.accessibilityIdentifier)")
    }
}


private struct LessonRelatedSubjectsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: String
    let sectionIdentifier: String
    let retryIdentifier: String
    let state: LessonRelatedContentState
    let makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)?
    let onRetry: () -> Void

    private var columns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.flexible(), spacing: 12)]
        }
        return [GridItem(.adaptive(minimum: 132), spacing: 12)]
    }

    var body: some View {
        AppCard {
            if !state.subjects.isEmpty {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(state.subjects) { subject in
                        if let makeSubjectDetailViewModel {
                            NavigationLink {
                                SubjectDetailView(
                                    viewModel: makeSubjectDetailViewModel(subject.id),
                                    makeDetailViewModel: makeSubjectDetailViewModel,
                                    showsAdjacentNavigation: false
                                )
                                .toolbar(.visible, for: .navigationBar)
                            } label: {
                                LessonRelatedSubjectCard(subject: subject)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("lesson-related-subject-\(subject.id)")
                            .accessibilityHint(
                                "Opens the native subject definition. Swipe back to return to this lesson."
                            )
                        } else {
                            LessonRelatedSubjectCard(subject: subject)
                        }
                    }
                }
                .accessibilityIdentifier("\(sectionIdentifier)-items")
            }

            switch state.status {
            case .loading:
                ProgressView(
                    state.subjects.isEmpty
                        ? "Loading \(title.lowercased())..."
                        : "Updating \(title.lowercased())..."
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("\(sectionIdentifier)-loading")
            case .partial, .failed:
                relationshipFailure
            case .idle, .loaded:
                EmptyView()
            }
        }
    }

    private var relationshipFailure: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text(
                    state.status == .partial
                        ? "Some \(title.lowercased()) are unavailable"
                        : "Unable to load \(title.lowercased())"
                )
                .font(.headline.weight(.semibold))
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(WKColor.warning)
            }

            if let message = state.message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }

            Button(action: onRetry) {
                Text("Retry")
                    .frame(minWidth: 44, minHeight: 44)
            }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(retryIdentifier)
                .accessibilityLabel("Retry \(title.lowercased())")
                .accessibilityHint("Retries only the unavailable \(title.lowercased()).")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("\(sectionIdentifier)-unavailable")
    }
}

private struct LessonRelatedSubjectCard: View {
    let presentation: LessonRelatedSubjectPresentation

    init(subject: SubjectSnapshot) {
        presentation = LessonRelatedSubjectPresentation(subject: subject)
    }

    var body: some View {
        VStack(spacing: 8) {
            LessonSubjectIdentityView(presentation: presentation)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .padding(.vertical, 8)
                .background(WKColor.forSubjectType(presentation.subject.object))
                .compositingGroup()
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            Text(presentation.meaning)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .top)
        .padding(10)
        .background(Color(.tertiarySystemBackground))
        .compositingGroup()
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel)
        .accessibilityIdentifier("lesson-related-subject-\(presentation.id)")
    }
}

private struct LessonSubjectIdentityView: View {
    let presentation: LessonRelatedSubjectPresentation
    var font: Font = .title2.weight(.bold)

    var body: some View {
        Group {
            switch presentation.identity {
            case .characters(let characters):
                Text(japanese: characters)
                    .font(font)
            case .artwork:
                SubjectGlyphView(subject: presentation.subject, font: font)
            case .slug(let slug):
                Text(japanese: slug)
                    .font(font)
                    .minimumScaleFactor(0.6)
            }
        }
        .foregroundStyle(WKColor.textPrimary)
        .accessibilityHidden(true)
    }
}

private struct LessonQuizReferenceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppAppearance private var appearance

    let subject: SubjectSnapshot
    let questionType: LessonSessionViewModel.QuestionType
    let studyMaterial: StudyMaterialSnapshot?

    private var title: String {
        StudyContentLabels.title(
            for: questionType == .meaning ? .meaning : .reading, subjectObject: subject.object
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    AppCard {
                        Text(japanese: subject.characters ?? subject.slug)
                            .font(.largeTitle.weight(.bold))
                        Text(japanese: subject.primaryMeaning ?? subject.slug)
                            .font(.headline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }

                    if questionType == .meaning {
                        meaningDetails
                    } else {
                        readingDetails
                    }
                }
                .padding(AppTheme.screenPadding)
            }
            .background(appearance.screenBackground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(appearance.screenBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                            .font(.body)
                            .foregroundStyle(Color.primary)
                    }
                    .tint(Color.primary)
                    .accessibilityIdentifier("lesson-quiz-reference-dismiss")
                }
            }
        }
        .tint(appearance.accent)
    }

    @ViewBuilder
    private var meaningDetails: some View {
        AppSectionTitle(icon: "quote.bubble.fill", text: "Answers")
            .accessibilityElement(children: .combine)
        AppCard {
            ForEach(Array(subject.meanings.enumerated()), id: \.offset) { _, meaning in
                VStack(alignment: .leading, spacing: 3) {
                    Text(meaning.meaning)
                        .font(meaning.primary ? .headline.weight(.semibold) : .body)
                    if subject.meanings.count > 1 || !meaning.acceptedAnswer {
                        Text(StudyContentLabels.answerRole(primary: meaning.primary, accepted: meaning.acceptedAnswer))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }

        if let mnemonic = subject.meaningMnemonic, !mnemonic.isEmpty {
            AppSectionTitle(icon: "brain.head.profile", text: StudyContentLabels.mnemonicTitle(
                for: .meaning, subjectObject: subject.object, nested: true
            ))
            AppCard {
                WKMarkupText(text: mnemonic)
                    .accessibilityIdentifier("lesson-quiz-reference-mnemonic")
                if let hint = subject.meaningHint, !hint.isEmpty {
                    Text("Hint")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    WKMarkupText(text: hint, font: .subheadline)
                }
            }
        }

        if let note = studyMaterial?.meaningNote, !note.isEmpty {
            AppSectionTitle(icon: "note.text", text: "Your Note")
            AppCard { Text(japanese: note) }
        }

        // Missing or foreign-subject material does not establish an empty list.
        if let material = studyMaterial, material.subjectID == subject.id {
            AppSectionTitle(icon: "quote.bubble.fill", text: "User Synonyms")
                .accessibilityElement(children: .combine)
            AppCard {
                Text(
                    japanese: material.meaningSynonyms.isEmpty
                        ? "No user synonyms added"
                        : material.meaningSynonyms.joined(separator: " • ")
                )
                .font(.body)
                .accessibilityIdentifier("lesson-quiz-reference-user-synonyms")
            }
        }
    }

    @ViewBuilder
    private var readingDetails: some View {
        AppSectionTitle(icon: "book.closed.fill", text: "Answers")
        AppCard {
            StudyReadingsContent(readings: subject.readings)
        }

        if let mnemonic = subject.readingMnemonic, !mnemonic.isEmpty {
            AppSectionTitle(icon: "waveform", text: StudyContentLabels.mnemonicTitle(
                for: .reading, subjectObject: subject.object, nested: true
            ))
            AppCard {
                WKMarkupText(text: mnemonic)
                    .accessibilityIdentifier("lesson-quiz-reference-mnemonic")
                if let hint = subject.readingHint, !hint.isEmpty {
                    Text("Hint")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    WKMarkupText(text: hint, font: .subheadline)
                }
            }
        }

        if let note = studyMaterial?.readingNote, !note.isEmpty {
            AppSectionTitle(icon: "note.text", text: "Your Note")
            AppCard { Text(japanese: note) }
        }
    }
}

private struct LessonStudyMaterialSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: LessonSessionViewModel
    let subject: SubjectSnapshot

    @State private var meaningNote: String
    @State private var readingNote: String
    @State private var meaningSynonyms: [String]
    @State private var synonymInput = ""

    init(subject: SubjectSnapshot, viewModel: LessonSessionViewModel) {
        self.subject = subject
        self.viewModel = viewModel
        _meaningNote = State(initialValue: viewModel.studyMaterial?.meaningNote ?? "")
        _readingNote = State(initialValue: viewModel.studyMaterial?.readingNote ?? "")
        _meaningSynonyms = State(initialValue: viewModel.studyMaterial?.meaningSynonyms ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Meaning Note") {
                    TextEditor(text: $meaningNote)
                        .frame(minHeight: 96)
                        .accessibilityIdentifier("lesson-meaning-note-editor")
                }

                if subject.hasReadings {
                    Section("Reading Note") {
                        TextEditor(text: $readingNote)
                            .frame(minHeight: 96)
                            .accessibilityIdentifier("lesson-reading-note-editor")
                    }
                }

                Section {
                    ForEach(meaningSynonyms, id: \.self) { synonym in
                        HStack {
                            Text(japanese: synonym)
                            Spacer()
                            Button {
                                meaningSynonyms.removeAll { $0.caseInsensitiveCompare(synonym) == .orderedSame }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove \(synonym)")
                        }
                    }

                    HStack {
                        TextField("Add meaning synonym", text: $synonymInput)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit(addSynonym)
                            .accessibilityIdentifier("lesson-synonym-field")
                        Button("Add", action: addSynonym)
                            .disabled(synonymInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("lesson-add-synonym-button")
                    }
                } header: {
                    Text("User Synonyms")
                } footer: {
                    Text("Meaning synonyms are accepted as correct lesson-quiz answers.")
                }

                if let message = viewModel.studyMaterialError {
                    Section {
                        Text(message)
                            .foregroundStyle(WKColor.error)
                    }
                }
            }
            .navigationTitle("Study Material")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(viewModel.isStudyMaterialSaving ? "Saving..." : "Save") {
                        Task {
                            await viewModel.saveStudyMaterial(
                                meaningNote: meaningNote,
                                readingNote: subject.hasReadings ? readingNote : nil,
                                meaningSynonyms: meaningSynonyms
                            )
                            if viewModel.studyMaterialError == nil {
                                dismiss()
                            }
                        }
                    }
                    .disabled(viewModel.isStudyMaterialSaving)
                    .accessibilityIdentifier("lesson-save-study-material-button")
                }
            }
        }
    }

    private func addSynonym() {
        let trimmed = synonymInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !meaningSynonyms.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else {
            synonymInput = ""
            return
        }
        meaningSynonyms.append(trimmed)
        synonymInput = ""
    }
}

private struct LessonPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var reloadGeneration = 0
    @ObservedObject var viewModel: LessonSessionViewModel
    let onSuccessfulStart: () -> Void

    private var actionTextTint: Color {
        // Keep pink text legible on both the grouped rows and section backgrounds.
        colorScheme == .dark
            ? Color(red: 1, green: 112.0 / 255, blue: 207.0 / 255) // #FF70CF
            : Color(red: 184.0 / 255, green: 0, blue: 122.0 / 255) // #B8007A
    }

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLessonPickerLoading
                    || (!viewModel.hasLoadedLessonPicker && viewModel.lessonPickerError == nil) {
                    ProgressView {
                        Text("Loading available lessons...")
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let message = viewModel.lessonPickerError {
                    ContentUnavailableView {
                        Label("Unable to load lessons", systemImage: "exclamationmark.triangle.fill")
                    } description: {
                        Text(message)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    } actions: {
                        Button("Retry") {
                            reloadGeneration += 1
                        }
                        .tint(actionTextTint)
                    }
                } else {
                    lessonList
                }
            }
            .navigationTitle("Lesson Picker")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .tint(actionTextTint)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                pickerFooter
            }
        }
        .task(id: reloadGeneration) {
            await viewModel.loadLessonPicker()
        }
        .onDisappear {
            viewModel.cancelLessonPickerLoad()
        }
    }

    private var lessonList: some View {
        List {
            Section {
                Text("Select items to build your lesson queue, or let the app use your configured batch size. Interleave mixes subject types while preserving level order.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))

                Button(viewModel.areAllAvailableLessonsSelected ? "Deselect All" : "Select All") {
                    viewModel.toggleAllAvailableLessons()
                }
                .tint(actionTextTint)
                .accessibilityIdentifier("lesson-picker-select-all")
                .accessibilityValue(
                    "\(viewModel.selectedLessonCount) of \(viewModel.availableLessonCount) selected"
                )
                .disabled(!viewModel.hasAvailableLessons)

                Toggle("Interleave Lessons", isOn: $viewModel.interleaveLessons)
                    .disabled(!viewModel.hasAvailableLessons)
                    .accessibilityIdentifier("lesson-picker-interleave-toggle")
                    .accessibilityValue(viewModel.interleaveLessons ? "On" : "Off")
            }

            if !viewModel.hasAvailableLessons {
                Section {
                    ContentUnavailableView {
                        Label {
                            Text("No Lessons Available")
                                .lineLimit(nil)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "tray")
                        }
                    } description: {
                        Text("Your lesson queue is empty. New lessons will appear here after they unlock.")
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("lesson-picker-empty-state")
                }
            }

            ForEach(viewModel.lessonPickerLevelGroups) { levelGroup in
                Section {
                    ForEach(levelGroup.subjectGroups) { group in
                        lessonSubjectGroup(group)
                    }
                } header: {
                    HStack {
                        Text(levelGroup.title)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        Spacer()
                        Button(viewModel.areAllLessonsSelected(in: levelGroup)
                            ? "Deselect Level"
                            : "Select All") {
                            viewModel.toggleAllLessons(in: levelGroup)
                        }
                        .tint(actionTextTint)
                        .font(.caption.weight(.semibold))
                        .textCase(nil)
                        .accessibilityLabel(
                            "\(viewModel.areAllLessonsSelected(in: levelGroup) ? "Deselect" : "Select all") " +
                                "Level \(levelGroup.level) lessons"
                        )
                        .accessibilityIdentifier("lesson-picker-level-\(levelGroup.level)-select-all")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func lessonSubjectGroup(_ group: LessonPickerGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(group.subjectTypeTitle)
                    .font(.headline)
                Spacer()
                Button(viewModel.areAllLessonsSelected(in: group) ? "Deselect All" : "Select All") {
                    viewModel.toggleAllLessons(in: group)
                }
                .tint(actionTextTint)
                .font(.subheadline.weight(.semibold))
                .accessibilityLabel(
                    "\(viewModel.areAllLessonsSelected(in: group) ? "Deselect" : "Select all") " +
                        "\(group.subjectTypeTitle) in Level \(group.level)"
                )
                .accessibilityIdentifier("lesson-picker-\(group.id)-select-all")
            }

            ForEach(group.items) { item in
                Button {
                    viewModel.toggleLessonSelection(item.assignmentID)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: viewModel.isLessonSelected(item.assignmentID)
                            ? "checkmark.circle.fill"
                            : "circle")
                            .foregroundStyle(WKColor.forSubjectType(item.subject.object))
                            .accessibilityHidden(true)
                        Text(japanese: item.subject.characters ?? item.subject.slug)
                            .font(.title3.weight(.semibold))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(japanese: item.subject.primaryMeaning ?? item.subject.slug)
                                .foregroundStyle(.primary)
                            Text(LessonSubjectTypePresentation.itemTitle(for: item.subject.object))
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "\(item.subject.primaryMeaning ?? item.subject.slug), " +
                        "\(LessonSubjectTypePresentation.itemTitle(for: item.subject.object)), " +
                        "Level \(item.subject.level)"
                )
                .accessibilityValue(viewModel.isLessonSelected(item.assignmentID) ? "Selected" : "Not selected")
                .accessibilityAddTraits(
                    viewModel.isLessonSelected(item.assignmentID) ? .isSelected : []
                )
            }
        }
        .padding(.vertical, 4)
    }

    private var pickerFooter: some View {
        VStack(spacing: 8) {
            Text(viewModel.lessonPickerFooterText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            AppPrimaryButton(title: "Batch, Please") {
                Task {
                    if await viewModel.startPickedLessons() {
                        onSuccessfulStart()
                        dismiss()
                    }
                }
            }
            .accessibilityIdentifier("lesson-picker-batch-button")
            .disabled(!viewModel.canStartPickedLessons)
        }
        .padding(.horizontal, AppTheme.screenPadding)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Divider() }
    }
}

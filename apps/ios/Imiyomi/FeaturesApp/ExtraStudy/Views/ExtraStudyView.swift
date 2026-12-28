import SwiftUI
import WaniKaniCore

@MainActor
enum ExtraStudySceneLifecycle {
    /// Stops only Extra Study-owned pronunciation when the app is interrupted.
    /// The caller refreshes rolling queue data only after an active transition.
    static func handle(
        _ phase: ScenePhase,
        audioService: AudioPlaybackService
    ) -> Bool {
        guard phase == .active else {
            audioService.stop(owner: .extraStudy)
            return false
        }
        return true
    }
}

@MainActor
struct ExtraStudyLessonReplayRouting {
    let makeViewModel: (LessonContentReplayRequest) -> LessonSessionViewModel
    let restoredSubjectID: ([Int]) -> Int?
    let savePosition: (Int?, [Int]) -> Void
    let onReturnToToday: () -> Void
    var makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)?
}

struct ExtraStudyView: View {
    @AppAppearance private var appearance
    private struct LessonReplayPresentation: Identifiable {
        let id = UUID()
        let orderedSubjectIDs: [Int]
        let viewModel: LessonSessionViewModel
    }

    private struct SubjectDetailPresentation: Identifiable {
        let subject: SubjectSnapshot
        var id: Int { subject.id }
    }

    @ObservedObject var viewModel: ExtraStudyViewModel
    @EnvironmentObject private var audioService: AudioPlaybackService
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isAnswerFocused: Bool
    @State private var isSoftwareKeyboardPresented = false
    @State private var isChoosingSpelling = false
    @State private var resumeEditingAfterSpelling = false
    @State private var answerFocusTask: Task<Void, Never>?
    @State private var studyScrollRequest: AppScreenScrollRequest?
    @State private var isCorruptSessionResetConfirmationPresented = false
    @State private var lessonReplayPresentation: LessonReplayPresentation?
    @State private var subjectDetailPresentation: SubjectDetailPresentation?
    @State private var kanaChartPresentation: ExtraStudyViewModel.KanaChartOwner?
    @State private var kanaChartDismissalOwner: ExtraStudyViewModel.KanaChartOwner?
    @State private var isRouteActive = false
    private let lessonReplayRouting: ExtraStudyLessonReplayRouting?

    private var studyCardLayout: AnyLayout {
        verticalSizeClass == .compact
            ? AnyLayout(HStackLayout(alignment: .top, spacing: AppTheme.spacing))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: needsTighterSpacing ? 5 : AppTheme.spacing))
    }

    private var usesInlineStudySubmit: Bool {
        verticalSizeClass == .compact
            && viewModel.feedback == .none
            && !viewModel.isSessionInteractionBlockedByPersistence
    }

    private var studyEntryLayout: AnyLayout {
        usesInlineStudySubmit
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: needsTighterSpacing ? 5 : 10))
    }

    private var usesCompactInput: Bool {
        needsTighterSpacing || (usesInlineStudySubmit && dynamicTypeSize.isAccessibilitySize)
    }

    init(
        viewModel: ExtraStudyViewModel,
        lessonReplayRouting: ExtraStudyLessonReplayRouting? = nil
    ) {
        self.viewModel = viewModel
        self.lessonReplayRouting = lessonReplayRouting
    }

    var body: some View {
        presentedScreen
    }

    private let practiceNote = "Optional practice that never changes your SRS"

    private var studyScreen: some View {
        AppScreen(
            title: "Extra Study",
            subtitle: practiceNote,
            showsHeader: !viewModel.isSessionPresented || !viewModel.isStudying || viewModel.hasProtectedLegacySession,
            protectsBottomSafeArea: !isSoftwareKeyboardPresented,
            scrollRequest: studyScrollRequest
        ) {
            if let issue = viewModel.sessionPersistenceIssue {
                sessionPersistenceIssueCard(issue)
            }

            if viewModel.isShowingStaleSession {
                savedSessionLoadStatus
            }

            if viewModel.hasProtectedLegacySession {
                protectedLegacySessionState
            } else if !viewModel.isSessionPresented, viewModel.hasResumableSession {
                savedSessionState
            } else if viewModel.isSessionPresented, viewModel.completedMode != nil {
                completionState
            } else if viewModel.isSessionPresented, viewModel.isStudying {
                studySession
            } else {
                modeSelection
            }
        }
        .navigationTitle("Extra Study")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(appearance.screenBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .toolbar {
            if viewModel.questionType == .meaning, viewModel.feedback == .none,
               viewModel.completedMode == nil, !viewModel.hasProtectedLegacySession,
               !viewModel.isSessionInteractionBlockedByPersistence {
                let spelling = ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        resumeEditingAfterSpelling = isAnswerFocused
                        cancelAnswerFocusRequest()
                        isAnswerFocused = false
                        isChoosingSpelling = true
                    } label: {
                        Text("Spelling")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(appearance.screenBackground.legibleForeground)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(appearance.screenBackground)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(viewModel.requiresExactSpelling ? "Exact" : "Allows typos")
                    .accessibilityHint("Choose whether to retry typos in meaning answers. Reviews stay the same.")
                    .accessibilityIdentifier("extra-study-spelling-menu")
                }
                if #available(iOS 26.0, *) {
                    spelling.sharedBackgroundVisibility(.hidden)
                } else {
                    spelling
                }
            }
            if isEditingAnswer {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        cancelAnswerFocusRequest()
                        isAnswerFocused = false
                    } label: {
                        Label("Hide Keyboard", systemImage: "keyboard.chevron.compact.down")
                    }
                    .foregroundStyle(Color.primary)
                    .accessibilityHint("Keep your draft without grading it and reveal Subject Details and End Session.")
                    .accessibilityIdentifier("extra-study-hide-keyboard")
                }
            }
            if viewModel.canOpenKanaChart {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kana Chart") {
                        guard isRouteActive, scenePhase == .active,
                              let owner = viewModel.beginKanaChart() else { return }
                        cancelAnswerFocusRequest()
                        isAnswerFocused = false
                        kanaChartDismissalOwner = owner
                        kanaChartPresentation = owner
                    }
                    .foregroundStyle(Color.primary)
                    .accessibilityIdentifier("extra-study-kana-chart-button")
                    .accessibilityHint("Opens kana and typing hints without submitting your answer.")
                }
            }
        }
    }

    private var observedScreen: some View {
        studyScreen
        .onAppear {
            viewModel.recheckSavedAccess()
            isRouteActive = true
        }
        .task {
            if viewModel.state == .idle {
                await viewModel.load()
            }
        }
        .onChange(of: viewModel.feedback) { _, feedback in
            if feedback == .correct, viewModel.questionType == .reading {
                autoplayPronunciationIfNeeded()
            } else {
                audioService.stop(owner: .extraStudy)
            }
        }
        .onChange(of: viewModel.endSessionConfirmation) { previous, confirmation in
            if previous != nil,
               confirmation == nil,
               viewModel.isSessionPresented,
               viewModel.isStudying,
               viewModel.feedback == .none {
                isAnswerFocused = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                cancelAnswerFocusRequest()
                dismissKanaChartWithoutRestoringFocus()
            } else {
                viewModel.recheckSavedAccess()
            }
            guard ExtraStudySceneLifecycle.handle(
                phase,
                audioService: audioService
            ) else {
                return
            }
            Task {
                await viewModel.refreshRecentMistakesOnForeground()
            }
        }
        .onChange(of: isAnswerFocused) { _, focused in
            // The keyboard already animates this transition. Don't animate the same scroll twice.
            if focused {
                revealStudyAnswer()
            }
        }
        .onChange(of: viewModel.kanaChartOwner) { _, owner in
            if let presentation = kanaChartPresentation, presentation != owner {
                dismissKanaChartWithoutRestoringFocus()
            }
        }
        .onChange(of: viewModel.userAnswer) { _, _ in
            // Keep the field and action visible without starting an animation on every keystroke.
            if isAnswerFocused {
                revealStudyAnswer()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            // Keyboard-safe-area insets are not tab-bar height; do not cover the answer controls.
            isSoftwareKeyboardPresented = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
            isSoftwareKeyboardPresented = false
            // Once grading dismisses the keyboard, bring the mode and counts back below the bar.
            // With less vertical space, keep the answer and correction action in view.
            if isRouteActive, viewModel.isSessionPresented, viewModel.isStudying,
               viewModel.feedback != .none, verticalSizeClass != .compact, !dynamicTypeSize.isAccessibilitySize {
                studyScrollRequest = AppScreenScrollRequest(target: AppScreenScrollAnchor.contentTop, animation: nil)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            // Correct the final position once the keyboard has reduced the viewport.
            if isAnswerFocused {
                revealStudyAnswer()
            }
        }
        .onChange(of: verticalSizeClass) { _, _ in
            if isAnswerFocused {
                revealStudyAnswer()
            }
        }
        .onChange(of: dynamicTypeSize) { _, _ in
            if isAnswerFocused {
                revealStudyAnswer()
            }
        }
    }

    private var presentedScreen: some View {
        observedScreen
        .confirmationDialog("Spelling in Extra Study", isPresented: $isChoosingSpelling, titleVisibility: .visible) {
            Button(viewModel.requiresExactSpelling ? "Allow minor typos" : "Require exact spelling") {
                viewModel.requiresExactSpelling.toggle()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This applies to meaning answers in Extra Study. Your regular reviews stay the same.")
        }
        .onChange(of: isChoosingSpelling) { _, presented in
            guard !presented, resumeEditingAfterSpelling else { return }
            resumeEditingAfterSpelling = false
            requestAnswerFocusAfterTransition()
        }
        .sheet(isPresented: endSessionConfirmationBinding) {
            endSessionConfirmationSheet
        }
        .sheet(isPresented: protectedLegacyDiscardConfirmationBinding) {
            protectedLegacyDiscardConfirmationSheet
        }
        .sheet(isPresented: $isCorruptSessionResetConfirmationPresented) {
            corruptSessionResetConfirmationSheet
        }
        .onDisappear {
            isRouteActive = false
            dismissKanaChartWithoutRestoringFocus()
            cancelAnswerFocusRequest()
            viewModel.cancelLoadForRouteExit()
            audioService.stop(owner: .extraStudy)
        }
        .sheet(item: $kanaChartPresentation, onDismiss: restoreAnswerFocusAfterKanaChart) { owner in
            ReviewKanaChartView(
                answer: viewModel.userAnswer,
                onInsert: { kana in
                    guard isRouteActive, scenePhase == .active, kanaChartPresentation == owner else { return }
                    viewModel.appendKana(kana, owner: owner)
                },
                onBackspace: {
                    guard isRouteActive, scenePhase == .active, kanaChartPresentation == owner else { return }
                    viewModel.deleteLastKana(owner: owner)
                }
            )
            .presentationDetents([.large])
        }
        .sheet(item: $subjectDetailPresentation) { presentation in
            NavigationStack {
                ExtraStudySubjectDetailView(subject: presentation.subject)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                subjectDetailPresentation = nil
                            }
                            .foregroundStyle(Color.primary)
                            .accessibilityIdentifier("extra-study-subject-details-done")
                        }
                    }
            }
        }
        .sheet(item: $lessonReplayPresentation) { presentation in
            NavigationStack {
                LessonSessionView(
                    viewModel: presentation.viewModel,
                    onReturnToToday: {
                        lessonReplayPresentation = nil
                        dismiss()
                        lessonReplayRouting?.onReturnToToday()
                    },
                    onContentReplayPositionChanged: { subjectID in
                        lessonReplayRouting?.savePosition(
                            subjectID,
                            presentation.orderedSubjectIDs
                        )
                    },
                    makeSubjectDetailViewModel: lessonReplayRouting?.makeSubjectDetailViewModel
                )
            }
            .presentationDetents([.large])
        }
    }

    private func sessionPersistenceIssueCard(
        _ issue: ExtraStudyViewModel.SessionPersistenceIssue
    ) -> some View {
        AppCard {
            Label(issue.title, systemImage: "externaldrive.badge.exclamationmark")
                .font(.headline.weight(.semibold))
                .foregroundStyle(WKColor.error)
            Text(issue.message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            switch issue {
            case .levelUnavailable:
                Button("Check Access Again") {
                    Task { await viewModel.load() }
                }
                .appProminentButtonStyle()
                .disabled(!viewModel.canStartLoadNow)
                .accessibilityHint("Checks whether your saved practice can resume")
                .accessibilityIdentifier("extra-study-session-check-access")
            case .writeFailed:
                Button("Retry Save") {
                    viewModel.retrySessionPersistence()
                }
                .appProminentButtonStyle()
                .accessibilityHint("Retries the exact latest local Extra Study snapshot")
                .accessibilityIdentifier("extra-study-session-save-retry")
            case .corrupt:
                Button("Reset Saved Session", role: .destructive) {
                    isCorruptSessionResetConfirmationPresented = true
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Asks before removing quarantined local session evidence")
                .accessibilityIdentifier("extra-study-session-corruption-reset")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("extra-study-session-persistence-issue")
    }

    @ViewBuilder
    private var modeSelection: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading study queues…")
                .frame(maxWidth: .infinity, alignment: .center)
        case .failed:
            AppCard {
                Label(viewModel.loadStatusTitle, systemImage: "exclamationmark.triangle.fill")
                    .font(.headline.weight(.semibold))
                loadFailureRecovery(
                    title: "Try Again",
                    identifier: "extra-study-load-retry"
                )
            }
        case .loaded:
            AppSectionTitle(icon: "bolt.fill", text: "Practice Modes")
            ForEach(ExtraStudyMode.allCases) { mode in
                Button {
                    viewModel.start(mode: mode)
                } label: {
                    AppCard {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: icon(for: mode))
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(tint(for: mode))
                                .frame(width: 30)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(title(for: mode))
                                    .font(.headline.weight(.semibold))
                                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                                Text(description(for: mode))
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                Text(viewModel.availabilityProgressText(for: mode))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                                    .accessibilityIdentifier("extra-study-\(mode.rawValue)-availability")
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canStart(mode: mode))
                .accessibilityLabel(
                    "\(title(for: mode)), \(viewModel.availabilityProgressText(for: mode))"
                )
                .accessibilityHint(description(for: mode))
                .accessibilityIdentifier("extra-study-\(mode.rawValue)")
            }

            if viewModel.recentMistakesRequiresRefresh {
                Button("Refresh Recent Mistakes") {
                    Task { await viewModel.refreshRecentMistakes() }
                }
                .appProminentButtonStyle()
                .accessibilityHint("Refreshes the rolling 24-hour mistake count")
                .accessibilityIdentifier("extra-study-recent-mistakes-refresh")
            }

            Text("Extra Study is read-only practice. It does not submit reviews or change SRS stages.")
                .font(.footnote)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityIdentifier("extra-study-read-only-note")
        }
    }

    @ViewBuilder
    private var savedSessionLoadStatus: some View {
        AppCard {
            switch viewModel.state {
            case .loading:
                HStack(alignment: .top, spacing: 12) {
                    ProgressView()
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(viewModel.loadStatusTitle)
                            .font(.headline.weight(.semibold))
                        Text(viewModel.loadStatusMessage)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                }
                .accessibilityElement(children: .combine)
            case .failed:
                Label(viewModel.loadStatusTitle, systemImage: "exclamationmark.triangle.fill")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.orange)
                loadFailureRecovery(
                    title: "Retry Queue Refresh",
                    identifier: "extra-study-stale-session-retry"
                )
            case .idle, .loaded:
                EmptyView()
            }
        }
        .accessibilityIdentifier("extra-study-saved-session-load-status")
    }

    private var savedSessionState: some View {
        AppCard {
            Label("Session saved", systemImage: "bookmark.fill")
                .font(.title2.bold())
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            if let mode = viewModel.selectedMode {
                Text("\(title(for: mode)): \(viewModel.remainingItemProgressText).")
                    .font(.body)
            } else if let mode = viewModel.completedMode {
                Text("Your completed \(title(for: mode)) session is ready to review.")
                    .font(.body)
            }
            Text(
                "Your exact answer and progress remain on this device until you resume "
                    + "or explicitly discard the session."
            )
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            AppPrimaryButton(title: "Resume Session") {
                viewModel.resumeSession()
                isAnswerFocused = viewModel.isStudying && viewModel.feedback == .none
            }
            .accessibilityHint("Returns to the saved Extra Study question or completion screen")
            .accessibilityIdentifier("extra-study-resume-saved-session")
        }
        .accessibilityIdentifier("extra-study-saved-session")
    }

    private var protectedLegacySessionState: some View {
        AppCard {
            Label("Saved session needs recovery", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                .font(.title2.bold())
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            if let session = viewModel.protectedLegacySession {
                Text(
                    "An older \(title(for: session.mode)) session with \(session.itemCount) "
                        + "\(subjectWord(for: session.itemCount)) is still saved."
                )
                .font(.body)
            }
            Text(
                "Its subjects are not available right now. Try loading again before discarding; "
                    + "starting another mode is blocked so this progress cannot be overwritten."
            )
            .font(.subheadline)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                AppPrimaryButton(title: "Try Loading Again") {
                    Task { await viewModel.load() }
                }
                .disabled(!viewModel.canStartLoadNow)
            }
            Button("Discard Saved Session", role: .destructive) {
                viewModel.requestDiscardProtectedLegacySession()
            }
            .frame(minHeight: 44)
            .accessibilityHint("Asks for confirmation before permanently removing this session")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("extra-study-protected-legacy-session")
    }

    private func loadFailureRecovery(
        title: String,
        identifier: String
    ) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: 12) {
                Text(viewModel.loadStatusMessage)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Button(title) {
                    Task { await viewModel.retryLoad() }
                }
                .appProminentButtonStyle()
                .disabled(!viewModel.canRetryLoad)
                .accessibilityIdentifier(identifier)
                .accessibilityHint("Refreshes Extra Study queue availability")
            }
        }
    }

    private var usesPortraitKeyboard: Bool {
        isSoftwareKeyboardPresented && verticalSizeClass != .compact && viewModel.feedback == .none
    }

    private var needsTighterSpacing: Bool {
        usesPortraitKeyboard && dynamicTypeSize >= .xxLarge
    }

    private var studySession: some View {
        VStack(alignment: .leading, spacing: usesPortraitKeyboard ? 8 : AppTheme.spacing) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title(for: viewModel.selectedMode ?? .recentLessons))
                        .font(.headline.weight(.semibold))
                    Spacer()
                    Text(viewModel.remainingItemProgressText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("extra-study-item-progress")
                }
                Text("Practice won’t change your SRS.")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }

            AppCard(verticalPadding: usesPortraitKeyboard ? 8 : 16) {
                VStack(alignment: .leading, spacing: usesPortraitKeyboard ? 4 : 8) {
                    Text(viewModel.subjectProgressText)
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("extra-study-subject-progress")
                    Text(viewModel.questionProgressText)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .accessibilityIdentifier("extra-study-question-progress")
                    ProgressView(
                        value: Double(viewModel.completedQuestionCount),
                        total: Double(max(viewModel.totalQuestionCount, 1))
                    )
                    .accessibilityHidden(true)
                }
            }

            if let subject = viewModel.currentSubject {
                AppCard(verticalPadding: usesPortraitKeyboard ? 8 : 16) {
                    // Change axes without replacing the active native answer field.
                    studyCardLayout {
                        studySubjectIdentity(subject)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        studyEntryLayout {
                            VStack(alignment: .leading, spacing: usesCompactInput ? 4 : 10) {
                                studyAnswerInput
                                feedback
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            primaryStudyAction
                                .fixedSize(horizontal: usesInlineStudySubmit, vertical: true)
                        }
                        // The native field must not stretch to the neighboring glyph's height.
                        .fixedSize(horizontal: false, vertical: usesInlineStudySubmit)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.bottom, usesPortraitKeyboard ? 8 : 0)
                .id("extra-study-answer-context")

                if !isEditingAnswer {
                    AppCard {
                        if let query = viewModel.mixUpQuery {
                            ExtraStudyMixUpButton(query: query, lookup: viewModel.findMixUp)
                                .id(ObjectIdentifier(viewModel))
                        }

                        subjectDetailsButton(subject)
                            .buttonStyle(.bordered)
                            .tint(Color.primary)

                        if viewModel.feedback == .correct,
                           viewModel.questionType == .reading,
                           let url = viewModel.pronunciationAudioURL {
                            let voiceName = viewModel.pronunciationVoiceName
                            let isPlaying = audioService.isPlaying
                                && audioService.currentURL == url
                                && audioService.currentOwner == .extraStudy
                            let playbackFailed = audioService.playbackErrorURL == url
                                && audioService.playbackErrorOwner == .extraStudy

                            Text(
                                "Voice: \(voiceName ?? "Available audio") • "
                                    + viewModel.pronunciationVoicePreference.displayName
                            )
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                .accessibilityIdentifier("extra-study-pronunciation-voice")

                            Button {
                                audioService.toggle(url: url, owner: .extraStudy)
                            } label: {
                                Label(
                                    pronunciationActionTitle(
                                        voiceName: voiceName,
                                        isPlaying: isPlaying,
                                        playbackFailed: playbackFailed
                                    ),
                                    systemImage: isPlaying
                                        ? "stop.fill"
                                        : "speaker.wave.2.fill"
                                )
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(Color.primary)
                            }
                            .buttonStyle(.bordered)
                            .tint(Color.primary)
                            .accessibilityHint(
                                playbackFailed
                                    ? "Retries the same pronunciation without changing study progress"
                                    : "Plays or stops the selected pronunciation"
                            )
                            .accessibilityIdentifier("extra-study-pronunciation-audio")

                            if playbackFailed,
                               let message = audioService.playbackErrorMessage {
                                Label(message, systemImage: "exclamationmark.triangle.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(WKColor.error)
                                    .accessibilityLabel("Pronunciation error. \(message)")
                                    .accessibilityIdentifier("extra-study-pronunciation-error")
                            }
                        } else if let message = viewModel.pronunciationUnavailableMessage {
                            Label(message, systemImage: "speaker.slash.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                .accessibilityIdentifier("extra-study-pronunciation-unavailable")
                        }
                    }

                    endSessionButton
                }
            }
        }
        .onAppear { isAnswerFocused = viewModel.feedback == .none }
    }

    // Reserve the space for the question while typing. Dismissing never grades the draft.
    private var isEditingAnswer: Bool {
        (isAnswerFocused || isSoftwareKeyboardPresented) && viewModel.isSessionPresented && viewModel.isStudying
            && viewModel.feedback == .none && !viewModel.hasProtectedLegacySession
    }

    private func subjectDetailsButton(_ subject: SubjectSnapshot) -> some View {
        Button {
            subjectDetailPresentation = SubjectDetailPresentation(subject: subject)
        } label: {
            Label("Subject Details", systemImage: "info.circle.fill")
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(Color.primary)
        }
        .accessibilityHint(
            "Shows local study content without changing this answer or progress"
        )
        .accessibilityIdentifier("extra-study-subject-details")
    }

    private func studySubjectIdentity(_ subject: SubjectSnapshot) -> some View {
        let presentation = ExtraStudySubjectPresentation(subject: subject)
        return VStack(alignment: .leading, spacing: needsTighterSpacing ? 4 : 10) {
            ZStack {
                SubjectGlyphView(subject: subject, font: .largeTitle.bold())
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: verticalSizeClass == .compact || needsTighterSpacing ? 64 : 88)
            .padding(.vertical, verticalSizeClass == .compact || usesPortraitKeyboard ? 0 : 8)
            .background(WKColor.forSubjectType(subject.object))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(presentation.displayName)
            .accessibilityIdentifier("extra-study-prompt")

            Text("\(presentation.subjectTypeLabel) • \(presentation.levelText)")
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityLabel(presentation.identityAccessibilityLabel)
                .accessibilityIdentifier("extra-study-subject-identity")
        }
    }

    @ViewBuilder
    private var studyAnswerInput: some View {
        Text(viewModel.questionLabel)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(appearance.accent)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("extra-study-question")

        Group {
            if viewModel.feedback == .none {
                studyAnswerField
            } else {
                // Submitted answers can wrap. A disabled single-line editor can clip kana and long meanings.
                Text(japanese: viewModel.userAnswer)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(Text(japanese: "Your answer: \(viewModel.userAnswer)"))
                    .accessibilityIdentifier("extra-study-submitted-answer")
            }
        }
        .font(.title3)
        .padding(.vertical, usesCompactInput ? 4 : 10)
        .padding(.horizontal, 12)
        .frame(minHeight: usesCompactInput ? 44 : nil)
        .background(Color(.tertiarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: max(8, AppTheme.cardRadius - 2)))
    }

    private var studyAnswerField: some View {
        // Both question types use the same editor throughout typing and rotation.
        RomajiTextField(
            text: $viewModel.userAnswer,
            placeholder: "Answer",
            targetScript: viewModel.readingInputScript,
            onSubmit: submitAnswer,
            onDismiss: {
                guard isAnswerFocused, viewModel.feedback == .none else { return }
                cancelAnswerFocusRequest()
                isAnswerFocused = false
            }
        )
        .focused($isAnswerFocused)
        .accessibilityLabel(viewModel.answerPlaceholder)
        .accessibilityIdentifier("extra-study-answer")
        .disabled(viewModel.isSessionInteractionBlockedByPersistence)
    }

    private var primaryStudyAction: some View {
        let isDisabled = viewModel.isSessionInteractionBlockedByPersistence
            || (viewModel.feedback == .none
                && viewModel.userAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        return AppEntrySubmitButton(title: viewModel.primaryActionTitle) {
            if viewModel.feedback == .none {
                submitAnswer()
            } else {
                audioService.stop(owner: .extraStudy)
                viewModel.continueAfterFeedback()
                requestAnswerFocusAfterTransition()
            }
        }
        .disabled(isDisabled)
        .accessibilityIdentifier("extra-study-primary-action")
    }

    private func revealStudyAnswer() {
        guard isRouteActive, scenePhase == .active,
              kanaChartPresentation == nil,
              viewModel.isSessionPresented,
              viewModel.isStudying,
              viewModel.feedback == .none,
              !viewModel.isSessionInteractionBlockedByPersistence,
              viewModel.endSessionConfirmation == nil,
              subjectDetailPresentation == nil,
              lessonReplayPresentation == nil else { return }
        // Keep the action in view even with a long refresh notice above the question.
        studyScrollRequest = AppScreenScrollRequest(
            target: "extra-study-answer-context",
            anchor: verticalSizeClass == .compact ? .top : .bottom,
            animation: nil
        )
    }

    private func submitAnswer() {
        cancelAnswerFocusRequest()
        isAnswerFocused = false
        viewModel.submitAnswer()
    }

    private func requestAnswerFocusAfterTransition() {
        cancelAnswerFocusRequest()
        guard let subjectID = viewModel.currentSubject?.id,
              let mode = viewModel.selectedMode else { return }
        let questionType = viewModel.questionType
        answerFocusTask = Task { @MainActor in
            guard viewModel.isSessionPresented else { return }
            // Let the next editor appear before requesting focus.
            await Task.yield()
            guard !Task.isCancelled,
                  isRouteActive, kanaChartPresentation == nil,
                  scenePhase == .active,
                  viewModel.isSessionPresented,
                  viewModel.isStudying,
                  viewModel.currentSubject?.id == subjectID,
                  viewModel.selectedMode == mode,
                  viewModel.questionType == questionType,
                  viewModel.feedback == .none,
                  !viewModel.isSessionInteractionBlockedByPersistence,
                  viewModel.endSessionConfirmation == nil,
                  subjectDetailPresentation == nil,
                  lessonReplayPresentation == nil else { return }
            isAnswerFocused = true
        }
    }

    private func cancelAnswerFocusRequest() {
        answerFocusTask?.cancel()
        answerFocusTask = nil
    }

    private func dismissKanaChartWithoutRestoringFocus() {
        if let owner = kanaChartDismissalOwner {
            viewModel.closeKanaChart(owner: owner)
        }
        kanaChartDismissalOwner = nil
        kanaChartPresentation = nil
    }

    private func restoreAnswerFocusAfterKanaChart() {
        guard let owner = kanaChartDismissalOwner else { return }
        kanaChartDismissalOwner = nil
        guard viewModel.closeKanaChart(owner: owner) else { return }
        requestAnswerFocusAfterTransition()
    }

    private func autoplayPronunciationIfNeeded() {
        guard viewModel.shouldAutoplayAudio,
              let url = viewModel.pronunciationAudioURL,
              !(audioService.currentURL == url && audioService.currentOwner == .extraStudy) else {
            return
        }
        audioService.play(url: url, owner: .extraStudy)
    }

    private func pronunciationActionTitle(
        voiceName: String?,
        isPlaying: Bool,
        playbackFailed: Bool
    ) -> String {
        let pronunciation = voiceName.map { "\($0) pronunciation" }
            ?? "pronunciation audio"
        if isPlaying {
            return "Stop \(pronunciation)"
        }
        if playbackFailed {
            return "Retry \(pronunciation)"
        }
        return "Play \(pronunciation)"
    }

    private var guidanceText: Color {
        colorScheme == .dark ? WKColor.warning : Color(red: 0.48, green: 0.29, blue: 0.02)
    }

    @ViewBuilder
    private var feedback: some View {
        switch viewModel.feedback {
        case .none:
            EmptyView()
        case .correct:
            VStack(alignment: .leading, spacing: 8) {
                Label("Correct", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.successText(for: colorScheme))
                    .accessibilityLabel("Correct answer")
                    .accessibilityIdentifier("extra-study-correct")
                auxiliaryFeedback
            }
        case .incorrect(let expected):
            VStack(alignment: .leading, spacing: 8) {
                Label("Incorrect. Expected: \(expected)", systemImage: "xmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.errorText(for: colorScheme))
                    .accessibilityLabel("Incorrect answer. Expected: \(expected)")
                    .accessibilityIdentifier("extra-study-incorrect")
                auxiliaryFeedback
            }
        case .guidance(let guidance):
            Label(guidance.message, systemImage: "exclamationmark.bubble.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(guidanceText)
                .accessibilityLabel("Answer guidance. \(guidance.message)")
                .accessibilityIdentifier("extra-study-guidance")
        }
    }

    @ViewBuilder
    private var auxiliaryFeedback: some View {
        if let auxiliaryFeedback = viewModel.auxiliaryFeedback {
            Label(auxiliaryFeedback.message, systemImage: "exclamationmark.bubble.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(guidanceText)
                .accessibilityLabel(auxiliaryFeedback.accessibilityLabel)
                .accessibilityIdentifier(auxiliaryFeedback.accessibilityIdentifier)
        }
    }

    private var completionState: some View {
        AppCard {
            Label("Practice complete", systemImage: "checkmark.seal.fill")
                .font(.title2.bold())
                .foregroundStyle(AppTheme.successText(for: colorScheme))
            Text(
                "\(viewModel.completionProgressText) in "
                    + "\(title(for: viewModel.completedMode ?? .recentLessons))."
            )
                .font(.body)
                .accessibilityIdentifier("extra-study-completion-progress")
            Text("Your SRS progress was not changed.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            if viewModel.completedMode == .recentMistakes,
               viewModel.completedLessonReplaySeed != nil,
               lessonReplayRouting != nil {
                AppPrimaryButton(title: "Redo Lessons") {
                    presentLessonReplay()
                }
                .accessibilityHint(
                    "Opens read-only lesson content for the completed Recent Mistakes subjects"
                )
                .accessibilityIdentifier("extra-study-redo-lessons")
            }
            AppPrimaryButton(title: "Back to Practice Modes") {
                Task {
                    await viewModel.returnToModes()
                }
            }
            .accessibilityIdentifier("extra-study-completion-dismiss")
            endSessionButton
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("extra-study-complete")
        .id("extra-study-completion-context")
        .onAppear {
            cancelAnswerFocusRequest()
            isAnswerFocused = false
            studyScrollRequest = AppScreenScrollRequest(target: "extra-study-completion-context")
        }
    }

    private var endSessionButton: some View {
        Button("End Session") {
            isAnswerFocused = false
            audioService.stop(owner: .extraStudy)
            viewModel.requestEndSession()
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
        .buttonStyle(.plain)
        .disabled(viewModel.isSessionInteractionBlockedByPersistence)
        .accessibilityHint("Choose whether to keep this session for later or discard its progress")
        .accessibilityIdentifier("extra-study-end")
    }

    private func title(for mode: ExtraStudyMode) -> String {
        mode.extraStudyDisplayTitle
    }

    private func presentLessonReplay() {
        guard let lessonReplayRouting,
              let seed = viewModel.completedLessonReplaySeed else { return }
        let unresolvedRequest = LessonContentReplayRequest(
            orderedSubjectIDs: seed.orderedSubjectIDs,
            subjects: seed.subjects
        )
        let orderedSubjectIDs = unresolvedRequest.orderedSubjects.map(\.id)
        let request = LessonContentReplayRequest(
            orderedSubjectIDs: orderedSubjectIDs,
            subjects: seed.subjects,
            restoredSubjectID: lessonReplayRouting.restoredSubjectID(orderedSubjectIDs)
        )
        lessonReplayPresentation = LessonReplayPresentation(
            orderedSubjectIDs: orderedSubjectIDs,
            viewModel: lessonReplayRouting.makeViewModel(request)
        )
    }

    private func description(for mode: ExtraStudyMode) -> String {
        switch mode {
        case .recentLessons: "Started items that have not reached Guru"
        case .recentMistakes: "Latest incorrect reviews from the past 24 hours"
        case .burnedItems: "Optional refreshers for stage 9 items"
        }
    }

    private func icon(for mode: ExtraStudyMode) -> String {
        switch mode {
        case .recentLessons: "book.pages.fill"
        case .recentMistakes: "exclamationmark.arrow.triangle.2.circlepath"
        case .burnedItems: "flame.fill"
        }
    }

    private func tint(for mode: ExtraStudyMode) -> Color {
        switch mode {
        case .recentLessons: WKColor.radical
        case .recentMistakes: WKColor.warning
        case .burnedItems: WKColor.success
        }
    }
}

private struct ExtraStudySubjectDetailView: View {
    @AppAppearance private var appearance
    let subject: SubjectSnapshot

    @EnvironmentObject private var audioService: AudioPlaybackService
    @Environment(\.colorScheme) private var colorScheme

    private var presentation: ExtraStudySubjectPresentation {
        ExtraStudySubjectPresentation(subject: subject)
    }

    var body: some View {
        AppScreen(
            title: presentation.displayName,
            subtitle: presentation.primaryMeaning,
            showsHeader: false
        ) {
            identitySection
            meaningSection
            readingSection
            mnemonicSections
            contextSections
            pronunciationSection
        }
        .navigationTitle("Subject Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(appearance.screenBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .onDisappear {
            audioService.stop(owner: .extraStudy)
        }
    }

    private var identitySection: some View {
        AppCard {
            Text("\(presentation.subjectTypeLabel) • \(presentation.levelText)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .frame(maxWidth: .infinity, alignment: .leading)
            SubjectGlyphView(subject: subject, font: .system(size: 64, weight: .bold))
                .frame(maxWidth: .infinity)
                .frame(height: 112)
                .padding(.vertical, 12)
                .background(WKColor.forSubjectType(subject.object))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(presentation.primaryMeaning)
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.identityAccessibilityLabel)
        .accessibilityIdentifier("extra-study-detail-identity")
    }

    private var meaningSection: some View {
        Group {
            AppSectionTitle(
                icon: "quote.bubble.fill",
                text: StudyContentLabels.title(for: .meaning, subjectObject: subject.object)
            )
            AppCard {
                LabeledContent("Primary", value: presentation.primaryMeaning)
                    .accessibilityElement(children: .combine)

                if !presentation.acceptedAlternativeMeanings.isEmpty {
                    Divider()
                    Text("Also Accepted")
                        .font(.subheadline.weight(.semibold))
                    Text(presentation.acceptedAlternativeMeanings.joined(separator: " • "))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("extra-study-detail-accepted-meanings")
                }

                if !presentation.notAcceptedMeanings.isEmpty {
                    Divider()
                    notAcceptedHeading
                    Text(presentation.notAcceptedMeanings.joined(separator: " • "))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("These meanings are part of the subject data but are graded incorrect.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            }
            .accessibilityIdentifier("extra-study-detail-meanings")
        }
    }

    @ViewBuilder
    private var readingSection: some View {
        if let primaryReading = presentation.primaryReading {
            AppSectionTitle(icon: "book.closed.fill", text: "Reading")
            AppCard {
                readingRow(
                    primaryReadingLabel(primaryReading),
                    answer: primaryReading
                )

                if !presentation.acceptedAlternativeReadings.isEmpty {
                    Divider()
                    Text("Also Accepted")
                        .font(.subheadline.weight(.semibold))
                    ForEach(presentation.acceptedAlternativeReadings, id: \.self) { reading in
                        readingRow(reading.typeLabel, answer: reading)
                    }
                }

                if !presentation.notAcceptedReadings.isEmpty {
                    Divider()
                    notAcceptedHeading
                    ForEach(presentation.notAcceptedReadings, id: \.self) { reading in
                        readingRow(reading.typeLabel, answer: reading)
                    }
                }
            }
            .accessibilityIdentifier("extra-study-detail-readings")
        }
    }

    private var notAcceptedHeading: some View {
        Label {
            Text("Not Accepted as Answers")
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(WKColor.warning)
        }
        .font(.subheadline.weight(.semibold))
    }

    @ViewBuilder
    private func readingRow(
        _ label: String?,
        answer: ExtraStudySubjectPresentation.ReadingAnswer
    ) -> some View {
        if let label {
            LabeledContent(label) { Text(japanese: answer.text) }
                .accessibilityElement(children: .combine)
        } else {
            Text(japanese: answer.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func primaryReadingLabel(_ reading: ExtraStudySubjectPresentation.ReadingAnswer) -> String? {
        let hasAlternatives = !presentation.acceptedAlternativeReadings.isEmpty
            || !presentation.notAcceptedReadings.isEmpty
        return [hasAlternatives ? "Primary" : nil, reading.typeLabel]
            .compactMap { $0 }.joined(separator: " ").nonEmptyExtraStudyText
    }

    @ViewBuilder
    private var mnemonicSections: some View {
        if let mnemonic = subject.meaningMnemonic?.nonEmptyExtraStudyText {
            AppSectionTitle(icon: "brain.head.profile", text: StudyContentLabels.mnemonicTitle(
                for: .meaning, subjectObject: subject.object
            ))
            AppCard {
                WKMarkupText(text: mnemonic)
                    .accessibilityIdentifier("extra-study-detail-meaning-mnemonic")
                if let hint = subject.meaningHint?.nonEmptyExtraStudyText {
                    DisclosureGroup("Hint") {
                        WKMarkupText(text: hint, font: .subheadline)
                            .padding(.top, 4)
                    }
                }
            }
        }

        if let mnemonic = subject.readingMnemonic?.nonEmptyExtraStudyText {
            AppSectionTitle(icon: "waveform", text: StudyContentLabels.mnemonicTitle(
                for: .reading, subjectObject: subject.object
            ))
            AppCard {
                WKMarkupText(text: mnemonic)
                    .accessibilityIdentifier("extra-study-detail-reading-mnemonic")
                if let hint = subject.readingHint?.nonEmptyExtraStudyText {
                    DisclosureGroup("Hint") {
                        WKMarkupText(text: hint, font: .subheadline)
                            .padding(.top, 4)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var contextSections: some View {
        if !subject.partsOfSpeech.isEmpty {
            AppSectionTitle(icon: "tag.fill", text: "Parts of Speech")
            AppCard {
                Text(
                    subject.partsOfSpeech
                        .map { $0.replacingOccurrences(of: "_", with: " ") }
                        .joined(separator: " • ")
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        if !subject.contextSentences.isEmpty {
            AppSectionTitle(icon: "text.quote", text: "Context Sentences")
            ForEach(subject.contextSentences, id: \.self) { sentence in
                AppCard {
                    Text(japanese: sentence.ja)
                        .font(.headline)
                    Text(sentence.en)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder
    private var pronunciationSection: some View {
        let playableAudios = ExtraStudyPronunciationPresentation.playable(
            from: subject.pronunciationAudios
        )
        if !playableAudios.isEmpty {
            AppSectionTitle(icon: "speaker.wave.2.fill", text: "Pronunciation")
            AppCard {
                ForEach(playableAudios) { presentation in
                    let audio = presentation.audio
                    let url = presentation.url
                    let isPlaying = audioService.isPlaying
                        && audioService.currentURL == url
                        && audioService.currentOwner == .extraStudy
                    let playbackFailed = audioService.playbackErrorURL == url
                        && audioService.playbackErrorOwner == .extraStudy
                    Button {
                        audioService.toggle(url: url, owner: .extraStudy)
                    } label: {
                        HStack {
                            Label(
                                pronunciationActionTitle(
                                    isPlaying: isPlaying,
                                    playbackFailed: playbackFailed
                                ),
                                systemImage: isPlaying ? "stop.fill" : "speaker.wave.2.fill"
                            )
                            Spacer()
                            if let voiceName = audio.metadata?.voiceActorName.nonEmptyExtraStudyText {
                                Text(voiceName)
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                            }
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(
                        playbackFailed
                            ? "Retries the same pronunciation without changing study progress"
                            : "Plays or stops this subject pronunciation"
                    )

                    if playbackFailed,
                       let message = audioService.playbackErrorMessage {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(WKColor.error)
                            .accessibilityLabel("Pronunciation error. \(message)")
                    }
                }
            }
            .accessibilityIdentifier("extra-study-detail-pronunciation")
        }
    }

    private func pronunciationActionTitle(
        isPlaying: Bool,
        playbackFailed: Bool
    ) -> String {
        if isPlaying {
            return "Stop pronunciation"
        }
        if playbackFailed {
            return "Retry pronunciation"
        }
        return "Play pronunciation"
    }
}

private extension String {
    var nonEmptyExtraStudyText: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private extension ExtraStudyView {
    var corruptSessionResetConfirmationSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Reset unreadable Extra Study data?")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(
                    "Imiyomi will remove this unreadable session from your iPhone. This won’t submit answers "
                        + "or change your account progress."
                )
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 12) {
                    Button(role: .destructive) {
                        isCorruptSessionResetConfirmationPresented = false
                        viewModel.resetCorruptSession()
                    } label: {
                        Label("Reset Saved Session", systemImage: "trash")
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .tint(.red)
                    Button(role: .cancel) {
                        isCorruptSessionResetConfirmationPresented = false
                    } label: {
                        endSessionActionLabel("Cancel")
                    }
                }
                .buttonStyle(.bordered)
            }
            .padding(24)
            .padding(.top, 12)
        }
        .foregroundStyle(Color.primary)
        .background(appearance.screenBackground)
        .accessibilityIdentifier("extra-study-corruption-reset-confirmation")
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    var protectedLegacyDiscardConfirmationSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Discard saved Extra Study session?")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(
                    "This older session cannot be reconstructed yet. Discarding it permanently "
                        + "removes its saved queue and answer progress."
                )
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 12) {
                    Button(role: .destructive) {
                        viewModel.discardProtectedLegacySession()
                    } label: {
                        Label("Discard Saved Session", systemImage: "trash")
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .tint(.red)
                    Button(role: .cancel) {
                        viewModel.cancelDiscardProtectedLegacySession()
                    } label: {
                        endSessionActionLabel("Cancel")
                    }
                }
                .buttonStyle(.bordered)
            }
            .padding(24)
            .padding(.top, 12)
        }
        .foregroundStyle(Color.primary)
        .background(appearance.screenBackground)
        .accessibilityIdentifier("extra-study-legacy-discard-confirmation")
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    var endSessionConfirmationSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(endSessionConfirmationTitle)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(endSessionConfirmationMessage)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 12) {
                    Button {
                        viewModel.keepAndExitSession()
                        dismiss()
                    } label: {
                        endSessionActionLabel("Keep and Exit")
                    }
                    Button(role: .destructive) {
                        viewModel.discardSession()
                    } label: {
                        Label("Discard Session", systemImage: "trash")
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .tint(.red)
                    Button(role: .cancel) {
                        viewModel.cancelEndSession()
                    } label: {
                        endSessionActionLabel("Cancel")
                    }
                }
                .buttonStyle(.bordered)
            }
            .padding(24)
            .padding(.top, 12)
        }
        .foregroundStyle(Color.primary)
        .background(appearance.screenBackground)
        .accessibilityIdentifier("extra-study-end-confirmation")
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    func endSessionActionLabel(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44)
    }

    private var protectedLegacyDiscardConfirmationBinding: Binding<Bool> {
        Binding(
            get: { viewModel.isProtectedLegacyDiscardConfirmationPresented },
            set: { isPresented in
                if !isPresented {
                    viewModel.cancelDiscardProtectedLegacySession()
                }
            }
        )
    }

    private var endSessionConfirmationBinding: Binding<Bool> {
        Binding(
            get: { viewModel.endSessionConfirmation != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.cancelEndSession()
                }
            }
        )
    }

    private var endSessionConfirmationTitle: String {
        guard let confirmation = viewModel.endSessionConfirmation else {
            return "End Extra Study Session?"
        }
        return "End \(title(for: confirmation.mode))?"
    }

    private var endSessionConfirmationMessage: String {
        guard let confirmation = viewModel.endSessionConfirmation else { return "" }
        switch confirmation.phase {
        case .active:
            let count = confirmation.remainingSubjectCount
            return "This session has \(count) \(subjectWord(for: count)) left. "
                + "Keep and Exit preserves your exact answer and progress. "
                + "Discard Session removes them from this device."
        case .completed:
            return "This completed session has not been dismissed. "
                + "Keep and Exit preserves its completion summary. "
                + "Discard Session removes it from this device."
        }
    }

    private func subjectWord(for count: Int) -> String {
        count == 1 ? "subject" : "subjects"
    }
}

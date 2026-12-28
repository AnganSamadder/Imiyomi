import Foundation
import SwiftUI
import WaniKaniCore

@MainActor
protocol LinguisticEnrichmentProviding: AnyObject {
    func enrich(subject: SubjectSnapshot) async -> EnrichedDetail
}

extension LinguisticEnrichmentManager: LinguisticEnrichmentProviding {}

@MainActor
protocol ReviewPresentationAudioPlaying: AnyObject {
    var currentURL: URL? { get }
    func play(url: URL, owner: AudioPlaybackOwner)
    func toggle(url: URL, owner: AudioPlaybackOwner)
}

extension AudioPlaybackService: ReviewPresentationAudioPlaying {}

/// One fail-closed boundary for every presentation-only outbound effect. The
/// wrapped services are never touched unless the active Review session is ready
/// and outside a retry deadline.
@MainActor
final class ReviewPresentationEffects: LinguisticEnrichmentProviding {
    private let audioService: any ReviewPresentationAudioPlaying
    private let enrichmentProvider: any LinguisticEnrichmentProviding
    private let isAllowedClosure: @MainActor () -> Bool

    init(
        audioService: any ReviewPresentationAudioPlaying,
        enrichmentProvider: any LinguisticEnrichmentProviding,
        isAllowed: @escaping @MainActor () -> Bool
    ) {
        self.audioService = audioService
        self.enrichmentProvider = enrichmentProvider
        isAllowedClosure = isAllowed
    }

    var isAllowed: Bool { isAllowedClosure() }

    func enrich(subject: SubjectSnapshot) async -> EnrichedDetail {
        guard isAllowed else { return .empty }
        return await enrichmentProvider.enrich(subject: subject)
    }

    func autoplayIfAllowed(url: URL?, enabled: Bool) {
        guard isAllowed,
              enabled,
              let url,
              audioService.currentURL != url else {
            return
        }
        audioService.play(url: url, owner: .reviews)
    }

    func toggleIfAllowed(url: URL) {
        guard isAllowed else { return }
        audioService.toggle(url: url, owner: .reviews)
    }

}

@MainActor
struct ReviewPresentationDependencies {
    let audioService: AudioPlaybackService
    let enrichmentProvider: any LinguisticEnrichmentProviding

    static func production() -> ReviewPresentationDependencies {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.reviewPresentation)
        return ReviewPresentationDependencies(
            audioService: AudioPlaybackService(requestPolicy: .currentProcess),
            enrichmentProvider: LinguisticEnrichmentManager()
        )
    }
}

enum ReviewAnswerAccessibilityFocusTarget: Hashable {
    case correction
    case result
    case submissionError
}

enum ReviewAnswerAccessibilityFocusPolicy {
    static func target(
        phase: ReviewSessionViewModel.ReviewPhase,
        hasCorrection: Bool,
        hasSubmissionError: Bool = false
    ) -> ReviewAnswerAccessibilityFocusTarget? {
        if phase == .feedback {
            return .result
        }
        if hasSubmissionError {
            return .submissionError
        }
        return hasCorrection ? .correction : nil
    }
}

enum ReviewAnswerInputFocusPolicy {
    static func shouldFocus(
        isReady: Bool,
        phase: ReviewSessionViewModel.ReviewPhase,
        hasSubmissionError: Bool,
        isKanaChartPresented: Bool
    ) -> Bool {
        isReady && phase == .answering && !hasSubmissionError && !isKanaChartPresented
    }
}

struct ReviewStudyColumn {
    static let maximumWidth: CGFloat = 600

    let balancingInsets: EdgeInsets
    let width: CGFloat

    init(safeFrame: CGRect, windowMidX: CGFloat, layoutDirection: LayoutDirection) {
        // Padding one side moves the midpoint by half the padding.
        let imbalance = 2 * (windowMidX - safeFrame.midX)
        // Center a capped column when it fits. On narrow displays, use the safe width
        // for studying instead of reserving a second rail's worth of empty space.
        let cappedWidthWithMargins = Self.maximumWidth + 2 * AppTheme.screenPadding
        let amount = min(abs(imbalance), max(0, safeFrame.width - cappedWidthWithMargins))
        let padLeading = (imbalance > 0) == (layoutDirection == .leftToRight)
        balancingInsets = EdgeInsets(top: 0, leading: padLeading ? amount : 0,
                                     bottom: 0, trailing: padLeading ? 0 : amount)
        width = min(Self.maximumWidth, max(0, safeFrame.width - amount - 2 * AppTheme.screenPadding))
    }
}

private extension VerticalAlignment {
    // Keep the prompt beside the field even when a correction appears beneath it.
    enum ReviewEditorCenter: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat { dimensions[VerticalAlignment.center] }
    }

    static let reviewEditorCenter = VerticalAlignment(ReviewEditorCenter.self)
}

private extension View {
    @ViewBuilder
    func cancelReviewPromptCorrectionOnScroll(_ pending: Binding<Bool>) -> some View {
        if #available(iOS 18.0, *) {
            onScrollPhaseChange { _, phase in
                if pending.wrappedValue, phase == .tracking || phase == .interacting {
                    pending.wrappedValue = false
                }
            }
        } else {
            self
        }
    }
}

@MainActor
struct ReviewSessionView: View {
    private static let minimumWidthForSideBySidePrompt: CGFloat = 260

    private enum PromptPlacement: Equatable {
        case fullHeader, aboveAnswer, aboveAnswerWithSubmit, narrowAboveAnswerWithSubmit
        case besideAnswer, besideAnswerWithSubmit

        var hasInlineSubmit: Bool {
            self == .aboveAnswerWithSubmit || self == .narrowAboveAnswerWithSubmit || self == .besideAnswerWithSubmit
        }

        var isBesideAnswer: Bool { self == .besideAnswer || self == .besideAnswerWithSubmit }

        var showsKanaChartInToolbar: Bool { isBesideAnswer || self == .narrowAboveAnswerWithSubmit }

        var layout: AnyLayout {
            switch self {
            case .besideAnswer, .besideAnswerWithSubmit:
                AnyLayout(HStackLayout(alignment: .reviewEditorCenter, spacing: 8))
            case .aboveAnswer, .aboveAnswerWithSubmit, .narrowAboveAnswerWithSubmit:
                AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            case .fullHeader: AnyLayout(VStackLayout(alignment: .leading, spacing: AppTheme.spacing))
            }
        }
    }

    private let windowMidX: CGFloat?
    @Environment(\.isSampleAccount) private var isSampleAccount
    @Environment(\.layoutDirection) private var layoutDirection
    @AppAppearance private var appearance
    @StateObject private var viewModel: ReviewSessionViewModel
    @StateObject private var audioService: AudioPlaybackService
    private let presentationEffects: ReviewPresentationEffects
    private let makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)?
    private let historyLessonReplayRouting: ReviewHistoryLessonReplayRouting?
    @State private var showingHistory = false
    @State private var sessionSetup: ReviewSessionSetup?
    @State private var confirmingStaleArchive = false
    @State private var confirmingDeniedReview = false
    @State private var showingKanaChart = false
    @State private var promptScrollRequest: AppScreenScrollRequest?
    @State private var canCorrectPromptOffset = false
    @Namespace private var studyViewport
    @Environment(\.pixelLength) private var pixelLength
    @StateObject private var enrichment = SubjectEnrichmentViewModel()
    @FocusState private var isInputFocused: Bool
    @AccessibilityFocusState private var focusedAnswerFeedback: ReviewAnswerAccessibilityFocusTarget?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var minimumWidthForInlineCount: CGFloat = 260
    @ScaledMetric(relativeTo: .body) private var fullPromptMinimumHeight: CGFloat = 235
    @ScaledMetric(relativeTo: .body) private var stackedPromptMinimumHeight: CGFloat = 150
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    let onNavigateToTab: ((AppRoute) -> Void)?
    private let onReviewOffline: (@MainActor () -> Void)?

    init(
        windowMidX: CGFloat?,
        viewModel: ReviewSessionViewModel,
        presentationDependencies: ReviewPresentationDependencies,
        makeSubjectDetailViewModel: (@MainActor (Int) -> SubjectDetailViewModel)? = nil,
        historyLessonReplayRouting: ReviewHistoryLessonReplayRouting? = nil,
        onNavigateToTab: ((AppRoute) -> Void)? = nil,
        onReviewOffline: (@MainActor () -> Void)? = nil
    ) {
        self.windowMidX = windowMidX
        _viewModel = StateObject(wrappedValue: viewModel)
        _audioService = StateObject(wrappedValue: presentationDependencies.audioService)
        let effects = ReviewPresentationEffects(
            audioService: presentationDependencies.audioService,
            enrichmentProvider: presentationDependencies.enrichmentProvider,
            isAllowed: { [weak viewModel] in
                viewModel?.remotePresentationEffectsAllowed ?? false
            }
        )
        presentationEffects = effects
        self.makeSubjectDetailViewModel = makeSubjectDetailViewModel
        self.historyLessonReplayRouting = historyLessonReplayRouting
        self.onNavigateToTab = onNavigateToTab
        self.onReviewOffline = onReviewOffline
    }

    // MARK: - Computed

    /// Katakana for on'yomi reading prompts, hiragana otherwise.
    private var readingScript: RomajiKanaConverter.KanaScript {
        guard viewModel.prompt?.questionType == .reading,
              let primaryType = viewModel.currentSubject?.readings.first(where: { $0.primary })?.type else {
            return .hiragana
        }
        return primaryType == "onyomi" ? .katakana : .hiragana
    }

    private var subjectTint: Color {
        WKColor.forSubjectType(viewModel.currentSubject?.object ?? "")
    }

    private var actionTint: Color {
        appearance.accent
    }

    private var isAnswerRecoveryPresented: Bool {
        viewModel.state == .ready
            && viewModel.phase == .answering
            && viewModel.submissionError != nil
    }

    // Decide before reserving footer space so moving Submit cannot change this decision.
    private func needsInlineSubmit(in availableSize: CGSize, columnWidth: CGFloat) -> Bool {
        let constrainedHeight = verticalSizeClass == .compact ? stackedPromptMinimumHeight : fullPromptMinimumHeight
        return dynamicTypeSize.isAccessibilitySize && isInputFocused
            && availableSize.height < constrainedHeight && columnWidth >= Self.minimumWidthForSideBySidePrompt
            && viewModel.phase == .answering && viewModel.submissionError == nil
    }

    private var pinsFeedbackActions: Bool {
        viewModel.phase == .feedback && verticalSizeClass == .compact && !dynamicTypeSize.isAccessibilitySize
    }

    private var footerPadding: CGFloat {
        guard verticalSizeClass == .compact else { return 10 }
        return isInputFocused ? 0 : 2
    }

    private var headerTint: Color? {
        guard let type = viewModel.currentSubject?.object ?? viewModel.prompt?.subjectType else {
            return nil
        }
        return WKColor.forSubjectType(type)
    }

    private var headerTrailingText: String? {
        guard viewModel.state == .ready else { return nil }
        let noun = viewModel.remainingQuestionCount == 1 ? "question" : "questions"
        return "\(viewModel.remainingQuestionCount) \(noun) left"
    }

    private var wrapUpAccessibilityValue: String {
        guard viewModel.isWrapUpEnabled else { return "Off" }
        let noun = viewModel.wrapUpRemainingCount == 1 ? "review" : "reviews"
        return "\(viewModel.wrapUpRemainingCount) \(noun) remaining"
    }

    private func displayReading(_ reading: String, type: String?) -> String {
        guard type?.lowercased() == "onyomi" else { return reading }
        return reading.applyingTransform(.hiraganaToKatakana, reverse: false) ?? reading
    }

    private func promptPlacement(in studySize: CGSize, inlineSubmit: Bool) -> PromptPlacement {
        guard viewModel.state == .ready, viewModel.phase == .answering, isInputFocused else {
            return .fullHeader
        }
        if inlineSubmit {
            if verticalSizeClass == .compact { return .besideAnswerWithSubmit }
            // At 350 points the accessibility prompt fits beside its subject.
            return studySize.width < 350 ? .narrowAboveAnswerWithSubmit : .aboveAnswerWithSubmit
        }
        if studySize.height >= fullPromptMinimumHeight { return .fullHeader }
        if studySize.height < stackedPromptMinimumHeight, studySize.width >= Self.minimumWidthForSideBySidePrompt,
           studySize.width > studySize.height,
           !dynamicTypeSize.isAccessibilitySize {
            return .besideAnswer
        }
        return .aboveAnswer
    }

    // MARK: - Body

    private func sessionScreen(
        placement: PromptPlacement, showsCountBelowHeader: Bool, columnInsets: EdgeInsets, studyHeight: CGFloat
    ) -> some View {
        AppScreen(
            title: viewModel.prompt?.subjectCharacters ?? "Reviews",
            subtitle: viewModel.prompt?.subjectLabel ?? "Session",
            headerTint: headerTint,
            studyQuestion: viewModel.prompt?.questionType.rawValue,
            headerTrailingText: dynamicTypeSize.isAccessibilitySize ? nil : headerTrailingText,
            headerSubject: viewModel.currentSubject,
            showsHeader: viewModel.state != .complete && viewModel.state != .ready,
            maximumContentWidth: ReviewStudyColumn.maximumWidth,
            contentInsets: columnInsets,
            contentTopPadding: placement == .fullHeader ? nil : 0,
            addsScrollTail: placement != .narrowAboveAnswerWithSubmit,
            scrollRequest: promptScrollRequest
        ) {
            switch viewModel.state {
            case .idle, .loading:
                ProgressView("Loading review queue...")
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 24)

            case .ready:
                readyContent(placement: placement, showsCountBelowHeader: showsCountBelowHeader,
                             studyHeight: studyHeight)

            case .empty:
                AppCard {
                    if viewModel.offersNewSessionForReleasedReviews && !viewModel.isReviewingOffline {
                        Text("A review is ready again.")
                            .font(.headline.weight(.semibold))
                    } else if viewModel.sessionSize != nil && !viewModel.isReviewingOffline {
                        Text("No subjects remain in this session.")
                            .font(.headline.weight(.semibold))
                        Text("Open Reviews again to check what’s due.")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    } else {
                        Text(viewModel.isReviewingOffline ? "No more offline reviews are ready." : "No reviews are ready yet.")
                            .font(.headline.weight(.semibold))
                        Text(viewModel.isReviewingOffline ? "Reconnect to check for more reviews." :
                                "Check Today for your next review time, or complete lessons to schedule new reviews.")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }

                    if viewModel.offersNewSessionForReleasedReviews && !viewModel.isReviewingOffline {
                        newReleasedReviewSessionButton
                    } else {
                        AppPrimaryButton(title: viewModel.isReviewingOffline ? "Done" : "Return to Today") {
                            Task { await viewModel.returnToToday() }
                        }
                        .disabled(viewModel.isClearingSessionForNavigation)
                        .accessibilityIdentifier("review-empty-today-button")
                    }
                    sessionPersistenceNotice
                }

            case .complete:
                completionContent

            case .pendingSubmission(let message):
                pendingSubmissionContent(message: message)

            case .reconciliationRequired(let message):
                reconciliationRequiredContent(message: message)

            case .failed(let message):
                loadFailureContent(message: message)
            }
        }
        .cancelReviewPromptCorrectionOnScroll($canCorrectPromptOffset)
        .onChange(of: placement == .besideAnswerWithSubmit ? studyHeight : nil) { _, height in
            canCorrectPromptOffset = (height ?? 0) > 0 && canAlignFocusedPrompt
            if canCorrectPromptOffset { alignFocusedPrompt() }
        }
    }

    private var canAlignFocusedPrompt: Bool {
        isInputFocused && !showingHistory && !showingKanaChart
            && !isAnswerRecoveryPresented && viewModel.answerCorrection == nil
    }

    private func alignFocusedPrompt() {
        // Another scroll animation can compete with the keyboard's own movement during rotation.
        promptScrollRequest = AppScreenScrollRequest(target: AppScreenScrollAnchor.contentTop, animation: nil)
    }

    private func loadFailureContent(message: String) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            AppCard {
                Text("Unable to start reviews")
                    .font(.headline.weight(.semibold))
                Text(viewModel.retryStatusMessage(fallback: message, at: context.date))
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                retryButton(
                    title: viewModel.loadUnavailableReason == nil ? "Retry" : "Retry unavailable",
                    accessibilityIdentifier: "review-load-retry-button"
                ) {
                    await viewModel.retryLoad()
                }
                .disabled(!viewModel.canRetryLoad(at: context.date))
                .accessibilityHint(viewModel.loadUnavailableReason ?? "")
                if viewModel.staleReviewCount > 0 {
                    Button("Archive stale work and continue") {
                        confirmingStaleArchive = true
                    }
                    .disabled(viewModel.isArchivingStaleWork)
                    .accessibilityIdentifier("review-archive-stale-work-button")
                }
                sessionPersistenceNotice
            }
        }
    }

    var body: some View {
        GeometryReader { available in
            let safeFrame = available.frame(in: .global)
            let column = ReviewStudyColumn(
                safeFrame: safeFrame, windowMidX: windowMidX ?? safeFrame.midX, layoutDirection: layoutDirection
            )
            let inlineSubmit = needsInlineSubmit(in: available.size, columnWidth: column.width)
            let showsCountBelowHeader = dynamicTypeSize.isAccessibilitySize || column.width < minimumWidthForInlineCount
            VStack(spacing: 0) {
                if viewModel.isReviewingOffline {
                    Text(viewModel.offlineReviewStatusText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .accessibilityIdentifier("offline-review-status")
                } else if let message = viewModel.offlineSyncMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .accessibilityIdentifier("offline-review-sync-status")
                }
                // This proposal already excludes system chrome, the keyboard and the footer below.
                GeometryReader { study in
                    let placement = promptPlacement(in: CGSize(width: column.width, height: study.size.height),
                                                    inlineSubmit: inlineSubmit)
                    sessionScreen(placement: placement, showsCountBelowHeader: showsCountBelowHeader,
                                  columnInsets: column.balancingInsets, studyHeight: study.size.height)
                        .toolbar { toolbarContent(placement: placement) }
                }
                .coordinateSpace(.named(studyViewport))
                let pinsSubmit = viewModel.phase == .answering && !isAnswerRecoveryPresented && !inlineSubmit
                if viewModel.state == .ready, pinsSubmit || pinsFeedbackActions {
                    actionFooter(columnInsets: column.balancingInsets)
                }
            }
        }
        .scrollDismissesKeyboard(isAnswerRecoveryPresented ? .never : .immediately)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(appearance.screenBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .toolbar(viewModel.state == .complete ? .hidden : .visible, for: .tabBar)
        .confirmationDialog(
            "Archive stale review work?", isPresented: $confirmingStaleArchive, titleVisibility: .visible
        ) {
            Button("Archive and rebuild queue") {
                Task { await viewModel.archiveStaleWorkAndReload() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            let noun = viewModel.staleReviewCount == 1 ? "review" : "reviews"
            Text(
                "Saved work for \(viewModel.staleReviewCount) \(noun) no longer matches the current review schedule. " +
                    "Keep the answers and original session in Saved Work, rebuild the active queue, and reset Undo. " +
                    "Compatible work stays saved. Uncertain submissions keep their existing recovery actions."
            )
        }
        .sheet(item: $sessionSetup, onDismiss: restoreAnswerInputFocus) { setup in
            ReviewSessionSizeSheet(setup: setup, viewModel: viewModel)
        }
        .onChange(of: viewModel.reviewSessionSetup?.id) { _, id in
            if sessionSetup?.id != id { sessionSetup = nil }
        }
        .sheet(isPresented: $showingHistory) {
            SessionHistoryPanel(
                records: viewModel.attemptHistory,
                cooldownRecords: viewModel.cooldownLastAnswers,
                reviewViewModel: viewModel,
                presentationEffects: presentationEffects,
                makeSubjectDetailViewModel: makeSubjectDetailViewModel,
                lessonReplayRouting: historyLessonReplayRouting
            )
        }
        .sheet(isPresented: $showingKanaChart) {
            ReviewKanaChartView(
                answer: viewModel.userAnswer,
                onInsert: viewModel.appendKana,
                onBackspace: viewModel.deleteLastKana
            )
        }
        .task {
            if viewModel.shouldLoadOnAppearance {
                await viewModel.load()
            } else {
                await viewModel.refreshFeedbackPreferences()
            }
            // Establish initial focus before enrichment can suspend an interactive session.
            restoreAnswerInputFocus()
            updateAnswerAccessibilityFocus()
            await prefetchEnrichmentIfNeeded(for: viewModel.currentSubject)
        }
        .onChange(of: viewModel.navigateToTab) { _, newRoute in
            if newRoute != nil, let route = viewModel.consumeNavigationRequest() {
                onNavigateToTab?(route)
            }
        }
        .onChange(of: viewModel.currentSubject?.id) { _, _ in
            Task {
                await prefetchEnrichmentIfNeeded(for: viewModel.currentSubject)
            }
        }
        .onChange(of: viewModel.phase) { _, phase in
            restoreAnswerInputFocus()
            if phase == .feedback {
                autoplayPronunciationIfNeeded()
            }
            updateAnswerAccessibilityFocus()
        }
        .onChange(of: viewModel.answerCorrection) { _, _ in
            updateAnswerAccessibilityFocus()
        }
        .onChange(of: viewModel.submissionError) { _, error in
            if error != nil, viewModel.phase == .answering {
                // Show recovery first; a deliberate field tap can still resume editing.
                isInputFocused = false
            }
            updateAnswerAccessibilityFocus()
        }
        .task(id: viewModel.userAnswer) {
            // Draft edits need recovery, not a full queue save for each key.
            // SwiftUI cancels the previous delay when the answer changes.
            do {
                try await Task.sleep(for: .milliseconds(200))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await viewModel.persistVisibleSessionFromView()
        }
        .onDisappear {
            // Flush a draft if navigation cancels its typing-pause save.
            Task { await viewModel.persistVisibleSessionFromView() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            Task { await viewModel.persistVisibleSessionFromView() }
        }
        .onChange(of: showingKanaChart) { _, isPresented in
            if !isPresented {
                restoreAnswerInputFocus()
            }
        }
        .environmentObject(audioService)
    }

    private func actionFooter(columnInsets: EdgeInsets) -> some View {
        actionButtons
            .centeredContentColumn(maxWidth: ReviewStudyColumn.maximumWidth)
            .padding(.horizontal, AppTheme.screenPadding)
            .padding(columnInsets)
            .padding(.vertical, footerPadding)
            .fixedSize(horizontal: false, vertical: true)
            .background {
                if isInputFocused {
                    Color(uiColor: ReviewKeyboardAppearance.backgroundColor)
                        .ignoresSafeArea(.all, edges: [.bottom, .horizontal])
                } else {
                    appearance.screenBackground
                        .ignoresSafeArea(.container, edges: [.bottom, .horizontal])
                }
            }
            .overlay(alignment: .top) { Divider() }
    }

    private func pendingSubmissionContent(message: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                AppCard {
                    Label("Review ready to save", systemImage: "icloud.and.arrow.up")
                        .font(.headline.weight(.semibold))
                    Text("Your completed answers are stored on this device.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    Text(viewModel.retryStatusMessage(fallback: message, at: context.date))
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.errorText(for: colorScheme))
                        .accessibilityIdentifier("review-submission-error")
                    if viewModel.pendingSubmissionNeedsConnection {
                        Text("Reconnect to finish sending this review.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        retryButton(
                            title: viewModel.pendingSubmissionActionTitle,
                            accessibilityIdentifier: "review-retry-save-button"
                        ) {
                            await viewModel.retrySubmission()
                        }
                        if viewModel.canContinuePastDeniedReview {
                            setAsideDeniedReviewButton
                        }
                    }
                }
            }
            cooldownAnswerContextCard
            sessionPersistenceNotice
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var setAsideDeniedReviewButton: some View {
        Button {
            confirmingDeniedReview = true
        } label: {
            AppActionButtonLabel(title: "Set aside and continue")
        }
        .appSecondaryButtonStyle()
        .accessibilityIdentifier("review-continue-past-denied")
        .confirmationDialog(
            "Set this review aside?", isPresented: $confirmingDeniedReview, titleVisibility: .visible
        ) {
            Button("Continue reviews") {
                Task { await viewModel.continuePastDeniedReview() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("""
                Your answers will stay in Saved Work for reference only. You’ll need to complete this \
                review on WaniKani.
                """)
        }
    }

    private func reconciliationRequiredContent(message: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                AppCard {
                    Label(viewModel.isReviewingOffline ? "Review saved on this device" : "Review status needs confirmation",
                          systemImage: "questionmark.icloud")
                        .font(.headline.weight(.semibold))
                    Text("Your answer is saved on this device. You can set this review aside and keep studying.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    Text(viewModel.retryStatusMessage(fallback: viewModel.isReviewingOffline ?
                         "Check its status when you’re back online." : message, at: context.date))
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.errorText(for: colorScheme))
                        .accessibilityIdentifier("review-reconciliation-status")
                    if !viewModel.isReviewingOffline {
                        retryButton(
                            title: viewModel.pendingSubmissionActionTitle,
                            accessibilityIdentifier: "review-check-status-button"
                        ) {
                            await viewModel.retrySubmission()
                        }
                    }
                    Button {
                        Task { await viewModel.continuePastUnconfirmedReview() }
                    } label: {
                        AppActionButtonLabel(title: "Continue reviews")
                    }
                    .appSecondaryButtonStyle()
                    .disabled(!viewModel.canContinuePastUnconfirmedReview)
                    .accessibilityIdentifier("review-continue-past-unconfirmed")
                    if let onReviewOffline {
                        Button(action: onReviewOffline) { AppActionButtonLabel(title: "Continue offline") }
                            .appSecondaryButtonStyle()
                            .disabled(!viewModel.canContinuePastUnconfirmedReview)
                            .accessibilityIdentifier("review-continue-offline")
                    }
                }
            }
            cooldownAnswerContextCard
            sessionPersistenceNotice
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var cooldownAnswerContextCard: some View {
        if let context = viewModel.cooldownAnswerContext {
            AppCard {
                Label("Saved answer context", systemImage: "externaldrive.badge.checkmark")
                    .font(.headline.weight(.semibold))

                Label(
                    context.wasCorrect ? "Correct" : "Incorrect",
                    systemImage: context.wasCorrect
                        ? "checkmark.circle.fill"
                        : "xmark.circle.fill"
                )
                .foregroundStyle(
                    context.wasCorrect
                        ? AppTheme.successText(for: colorScheme)
                        : AppTheme.errorText(for: colorScheme)
                )

                Text(japanese: "Your answer: \(context.userAnswer)")
                    .font(.subheadline.weight(.medium))
                    .accessibilityIdentifier("review-cooldown-saved-answer")

                if let feedbackHint = context.feedbackHint {
                    Text(feedbackHint)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .accessibilityIdentifier("review-cooldown-feedback-hint")
                }

                Text(
                    "Queue checkpoint: \(context.queuedPromptCount) "
                        + (context.queuedPromptCount == 1 ? "prompt" : "prompts")
                        + " retained."
                )
                .font(.footnote)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityIdentifier("review-cooldown-queue-context")

                Text(cooldownWrapUpText(context))
                    .font(.footnote)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .accessibilityIdentifier("review-cooldown-wrap-up-context")

                Text("This context is read-only until the saved Review can continue safely.")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            .accessibilityIdentifier("review-cooldown-answer-context")
        }
    }

    private func cooldownWrapUpText(
        _ context: ReviewSessionViewModel.CooldownAnswerContext
    ) -> String {
        guard context.isWrapUpEnabled else { return "Wrap Up: Off" }
        let noun = context.wrapUpRemainingCount == 1 ? "review" : "reviews"
        return "Wrap Up boundary: \(context.wrapUpRemainingCount) \(noun) remaining."
    }

    private func retryButton(
        title: String,
        accessibilityIdentifier: String,
        action: @escaping @MainActor () async -> Void
    ) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = viewModel.pendingSubmissionSecondsRemaining(at: context.date)
            AppPrimaryButton(
                title: remaining > 0 ? "\(title) in \(remaining)s" : title
            ) {
                Task { await action() }
            }
            .disabled(viewModel.isSubmitting || viewModel.isArchivingStaleWork || remaining > 0)
            .accessibilityIdentifier(accessibilityIdentifier)
        }
    }

    private var completionMessage: String {
        if isSampleAccount { return "These results reset when you exit the sample." }
        if viewModel.isReviewingOffline { return "Your answers are saved on this device." }
        if let size = viewModel.sessionSize {
            return "You chose \(size.selected) of \(size.available) subjects. Open Reviews again for the rest."
        }
        return "Your progress is saved. Check Today for remaining and upcoming reviews."
    }

    private var completionContent: some View {
        AppCard {
            Label("Review session complete", systemImage: "checkmark.seal.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppTheme.successText(for: colorScheme))
            Text(completionMessage)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 112), spacing: 12)],
                alignment: .leading,
                spacing: 12
            ) {
                completionMetric(
                    value: viewModel.completionSummary.answers,
                    label: "Answers",
                    identifier: "review-completion-answers"
                )
                completionMetric(
                    value: viewModel.completionSummary.correct,
                    label: "Correct",
                    identifier: "review-completion-correct"
                )
                completionMetric(
                    value: viewModel.completionSummary.incorrect,
                    label: "Incorrect",
                    identifier: "review-completion-incorrect"
                )
                completionMetric(
                    value: viewModel.completionSummary.subjectsReviewed,
                    label: "Items",
                    identifier: "review-completion-items"
                )
            }
            .accessibilityIdentifier("review-completion-summary")

            if viewModel.offersNewSessionForReleasedReviews && !viewModel.isReviewingOffline {
                newReleasedReviewSessionButton
                Button("Return to Today") { Task { await viewModel.returnToToday() } }
                    .appSecondaryButtonStyle()
                    .disabled(viewModel.isClearingSessionForNavigation)
                    .accessibilityIdentifier("review-completion-today-button")
            } else {
                AppPrimaryButton(title: viewModel.isReviewingOffline ? "Done" : "Return to Today") {
                    Task { await viewModel.returnToToday() }
                }
                .disabled(viewModel.isClearingSessionForNavigation)
                .accessibilityIdentifier("review-completion-today-button")
            }

            if !viewModel.isReviewingOffline {
                Text("Want to revisit missed items? Recent Mistakes is available in Extra Study.")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))

                Button {
                    Task { await viewModel.showExtraStudy() }
                } label: {
                    Label("Open Extra Study", systemImage: "arrow.counterclockwise")
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                        .frame(maxWidth: .infinity)
                }
                .appSecondaryButtonStyle()
                .disabled(viewModel.isClearingSessionForNavigation)
                .accessibilityIdentifier("review-completion-recent-mistakes-button")
                .accessibilityHint("Opens optional practice modes, including Recent Mistakes, without changing SRS stages")
            }
            sessionPersistenceNotice
        }
    }

    private var newReleasedReviewSessionButton: some View {
        AppPrimaryButton(title: "Start a New Review Session") {
            Task { await viewModel.startNewSessionForReleasedReviews() }
        }
        .disabled(viewModel.isClearingSessionForNavigation)
        .accessibilityIdentifier("review-start-released-session")
    }

    @ViewBuilder
    private var sessionPersistenceNotice: some View {
        if let notice = viewModel.sessionPersistenceNotice {
            Label(notice, systemImage: "externaldrive.badge.exclamationmark")
                .font(.footnote)
                .foregroundStyle(AppTheme.errorText(for: colorScheme))
                .accessibilityIdentifier("review-session-persistence-error")
        }
    }

    private func completionMetric(value: Int, label: String, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value, format: .number)
                .font(.title2.weight(.bold))
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            appearance.cardBorder.opacity(0.45),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label), \(value)")
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private func toolbarContent(placement: PromptPlacement) -> some ToolbarContent {
        if #available(iOS 27.1, *) {
            // The active Wrap Up label is a short number that also fits in the vertical bar.
            reviewToolbarItems(placement: placement).axisBehavior(.verticalPreferred)
        } else {
            reviewToolbarItems(placement: placement)
        }
    }

    @ToolbarContentBuilder
    private func reviewToolbarItems(placement: PromptPlacement) -> some ToolbarContent {
        if !isSampleAccount, let setup = viewModel.reviewSessionSetup {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    isInputFocused = false
                    sessionSetup = viewModel.reviewSessionSetup
                } label: {
                    if verticalSizeClass == .compact || dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "number")
                    } else if let size = viewModel.sessionSize {
                        Text("\(size.selected) of \(size.available)")
                    } else {
                        Text("Session size")
                    }
                }
                .disabled(viewModel.isSubmitting)
                .accessibilityLabel("Session size")
                .accessibilityValue("\(viewModel.sessionSize?.selected ?? setup.available) of \(setup.available) subjects")
                .accessibilityHint("Filter by type or level and choose how many subjects to review")
                .accessibilityIdentifier("review-session-size")
            }
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
            if placement.showsKanaChartInToolbar, viewModel.prompt?.questionType == .reading {
                kanaChartToolbarButton
            }

            Button {
                Task {
                    await viewModel.setWrapUpEnabled(!viewModel.isWrapUpEnabled)
                }
            } label: {
                wrapUpToolbarLabel
            }
            .foregroundStyle(Color.primary)
            .disabled(viewModel.state != .ready || viewModel.isSubmitting)
            .accessibilityIdentifier("review-wrap-up-button")
            .accessibilityLabel(viewModel.isWrapUpEnabled ? "Cancel Wrap Up" : "Wrap Up")
            .accessibilityValue(wrapUpAccessibilityValue)
            .accessibilityHint(
                viewModel.isWrapUpEnabled
                    ? "Continue the full review session"
                    : "Finish started subjects and the current subject, or up to ten whole subjects, " +
                        (viewModel.isReviewingOffline ? "then leave offline reviews" : "then return to Today")
            )

            Button("Last Answers", systemImage: "checkmark.circle") {
                showingHistory = true
            }
            .tint(actionTint)
            .accessibilityIdentifier("review-last-answers-button")
            .accessibilityHint(lastAnswersAccessibilityHint)
        }
    }

    private var wrapUpToolbarLabel: some View {
        // Keep one toolbar label so both states expose the same accessibility value contract.
        ZStack {
            if viewModel.isWrapUpEnabled {
                Text(viewModel.wrapUpRemainingCount, format: .number)
                    .font(.body.monospacedDigit().weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            } else {
                Image(systemName: "clock")
            }
        }
    }

    private var lastAnswersAccessibilityHint: String {
        if !viewModel.attemptHistory.isEmpty {
            return "Shows this session’s answers and opens Saved Work"
        }
        if !viewModel.cooldownLastAnswers.isEmpty {
            return "Shows read-only answers and opens Saved Work"
        }
        return "Opens answer history and Saved Work"
    }

    // MARK: - Ready content

    private func promptAndEditor(
        placement: PromptPlacement, showsCountBelowHeader: Bool, studyHeight: CGFloat
    ) -> some View {
        let inlineLandscape = placement == .besideAnswerWithSubmit
        // The layout moves the same header (including loaded radical artwork) and editor.
        // Rotation must not recreate the native field while it holds marked text or a selection.
        return placement.layout {
            promptHeader(placement: placement, showsCountBelowHeader: showsCountBelowHeader)
                // The scroll view proposes unlimited height. Fit both lines above the landscape keyboard.
                .frame(maxHeight: inlineLandscape ? max(44, studyHeight) : nil)

            if placement == .fullHeader {
                readyStatus(showsCount: showsCountBelowHeader)
            }

            AppCard(verticalPadding: placement.isBesideAnswer || placement.hasInlineSubmit ? 0 : 16) {
                if viewModel.phase == .answering {
                    answeringInput(placement: placement)
                } else {
                    feedbackDisplay
                }
            }
            .frame(
                minWidth: inlineLandscape ? 0 : nil,
                maxWidth: inlineLandscape ? .infinity : nil
            )
        }
        .onGeometryChange(for: Bool.self) { [studyViewport, pixelLength] row in
            guard inlineLandscape, row.size.height <= studyHeight + pixelLength else { return false }
            return row.frame(in: .named(studyViewport)).minY < -pixelLength
        } action: { clipped in
            // The focused field can shift the row after the viewport stops resizing. Correct only once.
            guard clipped, canCorrectPromptOffset, canAlignFocusedPrompt else { return }
            canCorrectPromptOffset = false
            alignFocusedPrompt()
        }
    }

    @ViewBuilder
    private func readyContent(
        placement: PromptPlacement, showsCountBelowHeader: Bool, studyHeight: CGFloat
    ) -> some View {
        promptAndEditor(placement: placement, showsCountBelowHeader: showsCountBelowHeader, studyHeight: studyHeight)

        if placement != .fullHeader {
            readyStatus(showsCount: true, abbreviatesCount: placement == .narrowAboveAnswerWithSubmit)
        }

        reviewInputHelpers(placement: placement)

        // Keep navigation actions above details so answer flow stays primary.
        if viewModel.phase == .feedback, !pinsFeedbackActions {
            actionButtons
        }

        if viewModel.phase == .feedback, let subject = viewModel.currentSubject {
            SubjectDetailsPanel(
                subject: subject,
                reviewViewModel: viewModel,
                prefetchedEnrichment: enrichment.values[subject.id],
                initiallyExpanded: false,
                focusedQuestionType: viewModel.prompt?.questionType,
                showsPronunciationAudio: viewModel.isDetailsPronunciationAudioAvailable,
                presentationEffects: presentationEffects,
                makeSubjectDetailViewModel: makeSubjectDetailViewModel
            )
        }
    }

    private func promptHeader(placement: PromptPlacement, showsCountBelowHeader: Bool) -> some View {
        AppHeroHeader(
            title: viewModel.prompt?.subjectCharacters ?? "Reviews",
            subtitle: viewModel.prompt?.subjectLabel,
            tint: headerTint,
            trailingText: placement == .fullHeader && !showsCountBelowHeader
                ? headerTrailingText : nil,
            subject: viewModel.currentSubject,
            studyQuestion: viewModel.prompt?.questionType.rawValue,
            compactPresentation: placement == .fullHeader ? nil : .init(
                titleIdentifier: "review-active-subject",
                subtitleIdentifier: "review-active-question-kind",
                stacksSubtitle: placement == .narrowAboveAnswerWithSubmit,
                twoLineSubject: placement == .besideAnswerWithSubmit ? viewModel.prompt?.compactSubjectLabel : nil
            )
        )
        // Share the row evenly so a long subject or draft leaves room for the other.
        .lineLimit(placement == .besideAnswerWithSubmit ? 2 : nil)
        // Allow two lines of kana to fit beside the answer type when the keyboard leaves little height.
        .minimumScaleFactor(placement == .besideAnswerWithSubmit ? 0.45 : 1)
        .frame(
            minWidth: placement == .besideAnswerWithSubmit ? 0 : nil,
            maxWidth: placement == .besideAnswerWithSubmit ? .infinity : nil,
            alignment: .leading
        )
    }

    @ViewBuilder
    private func readyStatus(showsCount: Bool, abbreviatesCount: Bool = false) -> some View {
        if showsCount, let count = headerTrailingText {
            Text(abbreviatesCount ? "\(viewModel.remainingQuestionCount) left" : count)
                .accessibilityLabel(count)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("review-question-count")
        }

        if viewModel.sessionPersistenceNotice != nil {
            AppCard {
                sessionPersistenceNotice
            }
        }
    }

    private var kanaChartToolbarButton: some View {
        Button("Kana Chart", systemImage: "character.book.closed", action: showKanaChart)
            .accessibilityIdentifier("review-kana-chart-button")
            .disabled(viewModel.isSubmitting)
            .accessibilityHint("Opens a tappable hiragana reference for this answer")
    }

    private var kanaChartButton: some View {
        Button(action: showKanaChart) {
            Label("Kana Chart", systemImage: "character.book.closed")
                .foregroundStyle(Color.primary)
                .frame(minWidth: 44, maxWidth: .infinity)
        }
        .accessibilityIdentifier("review-kana-chart-button")
        .disabled(viewModel.isSubmitting)
        .accessibilityHint("Opens a tappable hiragana reference for this answer")
    }

    private func showKanaChart() {
        isInputFocused = false
        showingKanaChart = true
    }

    @ViewBuilder
    private func reviewInputHelpers(placement: PromptPlacement) -> some View {
        if viewModel.phase == .answering, viewModel.prompt?.questionType == .reading {
            if !placement.showsKanaChartInToolbar {
                kanaChartButton
                    .appSecondaryButtonStyle()
                    .tint(subjectTint)
            }
        } else if viewModel.isPronunciationAudioAvailable,
                  let url = viewModel.pronunciationAudioURL {
            Button {
                presentationEffects.toggleIfAllowed(url: url)
            } label: {
                Label(
                    audioService.isPlaying && audioService.currentURL == url
                        ? "Stop pronunciation audio"
                        : "Play pronunciation audio",
                    systemImage: audioService.isPlaying && audioService.currentURL == url
                        ? "stop.fill"
                        : "speaker.wave.2.fill"
                )
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity)
            }
            .appSecondaryButtonStyle()
            .tint(subjectTint)
            .accessibilityIdentifier("review-pronunciation-audio-button")
            .accessibilityHint("Plays the vocabulary reading you answered correctly")
        }
    }

    private func autoplayPronunciationIfNeeded() {
        presentationEffects.autoplayIfAllowed(
            url: viewModel.pronunciationAudioURL,
            enabled: viewModel.shouldAutoplayAudio
        )
    }

    // MARK: - Answering input

    @ViewBuilder
    private func answeringInput(placement: PromptPlacement) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if placement == .fullHeader {
                Text(viewModel.prompt?.placeholder ?? "Enter answer")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }

            answerEntryRow(placement: placement)

            if let submissionError = viewModel.submissionError {
                Label(submissionError, systemImage: "externaldrive.badge.exclamationmark")
                    .font(.subheadline)
                    .foregroundStyle(
                        colorScheme == .dark
                            ? AppTheme.primaryText(for: colorScheme)
                            : AppTheme.errorText(for: colorScheme)
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("review-answer-persistence-error")
                    .accessibilityFocused($focusedAnswerFeedback, equals: .submissionError)

                // Scroll the error and its action together while the draft remains editable.
                actionButtons
            }

            if let correction = viewModel.answerFeedbackText,
               let correctionKind = viewModel.answerCorrection {
                Label(
                    correction,
                    systemImage: correctionKind == .blacklistedMeaning
                        ? "exclamationmark.triangle.fill"
                        : "arrow.left.arrow.right.circle.fill"
                )
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(
                        correctionKind == .blacklistedMeaning
                            ? AppTheme.errorText(for: colorScheme)
                            : AppTheme.secondaryText(for: colorScheme)
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(
                        answerCorrectionAccessibilityLabel(
                            correction,
                            kind: correctionKind
                        )
                    )
                    .accessibilityFocused($focusedAnswerFeedback, equals: .correction)
                    .accessibilityIdentifier(
                        correctionKind == .blacklistedMeaning
                            ? "review-answer-auxiliary-warning"
                            : "review-answer-kind-correction"
                    )
            }
        }
    }

    private func answerEntryRow(placement: PromptPlacement) -> some View {
        HStack(spacing: 8) {
            answerEntryField(placement: placement)
            if placement.hasInlineSubmit {
                submitButton(inline: true)
            }
        }
        .alignmentGuide(.reviewEditorCenter) { $0[VerticalAlignment.center] }
    }

    private func answerEntryField(placement: PromptPlacement) -> some View {
        Group {
            if viewModel.prompt?.questionType == .reading {
                RomajiTextField(
                    text: $viewModel.userAnswer,
                    placeholder: viewModel.prompt?.placeholder ?? "Enter reading",
                    targetScript: readingScript,
                    onSubmit: {
                        Task { await viewModel.submitCurrentAnswer() }
                    },
                    onDismiss: { isInputFocused = false }
                )
                .focused($isInputFocused)
            } else {
                TextField(
                    viewModel.prompt?.placeholder ?? "Enter meaning",
                    text: $viewModel.userAnswer,
                    prompt: Text(viewModel.prompt?.placeholder ?? "Enter meaning")
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($isInputFocused)
            }
        }
        .accessibilityIdentifier("review-answer-field")
        .font(.title3)
        .padding(.vertical, placement.isBesideAnswer || placement.hasInlineSubmit ? 2 : 10)
        .padding(.horizontal, 12)
        .frame(minHeight: placement.isBesideAnswer || placement.hasInlineSubmit ? 44 : nil)
        .background {
            // Padding taps focus the same editor. Taps on its text retain native cursor and selection handling.
            Color(.tertiarySystemBackground)
                .onTapGesture { isInputFocused = true }
                .accessibilityHidden(true)
        }
        .disabled(viewModel.isSubmitting)
        .clipShape(RoundedRectangle(cornerRadius: max(8, AppTheme.cardRadius - 2), style: .continuous))
        .onSubmit {
            Task { await viewModel.submitCurrentAnswer() }
        }
    }

    private func answerCorrectionAccessibilityLabel(
        _ correction: String,
        kind: ReviewSessionViewModel.AnswerCorrection
    ) -> String {
        let promptKind = viewModel.prompt?.questionType.rawValue ?? "Answer"
        switch kind {
        case .questionKind:
            return "\(promptKind) correction. \(correction)"
        case .retryGuidance:
            return "\(promptKind) correction. \(correction) Your answer remains editable. No mistake was recorded."
        case .blacklistedMeaning:
            let answer = viewModel.userAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(promptKind) warning. \(correction) Your answer, \(answer), remains editable."
        }
    }

    // MARK: - Feedback display

    @ViewBuilder
    private var feedbackDisplay: some View {
        VStack(spacing: 6) {
            let wasCorrect = viewModel.lastAnswerCorrect == true
            let answer = viewModel.userAnswer.isEmpty ? "No answer" : viewModel.userAnswer

            Label(
                wasCorrect ? "Correct" : "Incorrect",
                systemImage: wasCorrect ? "checkmark.circle.fill" : "xmark.circle.fill"
            )
                .font(.headline.weight(.semibold))
                .foregroundStyle(
                    wasCorrect
                        ? AppTheme.successText(for: colorScheme)
                        : AppTheme.errorText(for: colorScheme)
                )
                .accessibilityIdentifier("review-answer-result")
                .accessibilityLabel(wasCorrect ? "Correct" : "Incorrect")
                .accessibilityValue("Your answer: \(answer)")
                .accessibilityFocused($focusedAnswerFeedback, equals: .result)

            Text(japanese: viewModel.userAnswer.isEmpty ? "—" : viewModel.userAnswer)
                .font(.title3.weight(.medium))
                .accessibilityHidden(true)

            if viewModel.lastAnswerCorrect == false && viewModel.shouldShowCorrectAnswer {
                let expected: String = {
                    switch viewModel.prompt?.questionType {
                    case .meaning: return viewModel.currentSubject?.primaryMeaning ?? "—"
                    case .reading:
                        if let primary = viewModel.currentSubject?.readings.first(where: { $0.primary }) {
                            return displayReading(primary.reading, type: primary.type)
                        }
                        return viewModel.currentSubject?.primaryReading ?? "—"
                    case .none:    return "—"
                    }
                }()
                Text(japanese: "Correct: \(expected)")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }

            if let hint = viewModel.answerFeedbackText {
                Label(hint, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("review-answer-hint")
            }

            if let submissionError = viewModel.submissionError {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(
                        "Review wasn’t saved. " + viewModel.retryStatusMessage(
                            fallback: submissionError,
                            at: context.date
                        )
                    )
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.errorText(for: colorScheme))
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("review-submission-error")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    // MARK: - Action buttons

    private func submitButton(inline: Bool = false) -> some View {
        let title = viewModel.answerSubmissionActionTitle
        let submit: () -> Void = { Task { await viewModel.submitCurrentAnswer() } }
        return Group {
            if inline {
                Button(action: submit) {
                    Label(title, systemImage: "arrow.forward")
                        .labelStyle(.iconOnly)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(actionTint.legibleForeground)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(actionTint, in: .rect(cornerRadius: AppTheme.cardRadius))
                }
                .buttonStyle(.plain)
            } else {
                AppPrimaryButton(title: title, tint: actionTint, action: submit)
            }
        }
        .disabled(viewModel.isSubmitting || viewModel.isStudyMaterialEditorSaving)
        .accessibilityIdentifier("review-submit-button")
    }

    @ViewBuilder
    private var actionButtons: some View {
        if viewModel.phase == .answering {
            submitButton()
        } else {
            feedbackActionsLayout {
                if viewModel.canUndo && viewModel.isUndoEnabled {
                    Button {
                        Task { await viewModel.undo() }
                    } label: {
                        AppActionButtonLabel(title: "← Undo", expands: dynamicTypeSize.isAccessibilitySize)
                            .padding(.horizontal, 12)
                            .foregroundStyle(.primary)
                            .background(.quaternary, in: AppActionButtonLabel.shape)
                            .overlay {
                                AppActionButtonLabel.shape
                                    .strokeBorder(appearance.secondaryControlBorder, lineWidth: AppTheme.strokeWidth)
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isStudyMaterialEditorSaving)
                    .accessibilityLabel("Undo last answer")
                    .accessibilityIdentifier("review-undo-button")
                }

                if viewModel.submissionError == nil {
                    AppPrimaryButton(
                        title: isSampleAccount ? "Continue sample" : viewModel.feedbackActionTitle,
                        tint: actionTint
                    ) {
                        Task { await viewModel.next() }
                    }
                    .disabled(viewModel.isSubmitting || viewModel.isStudyMaterialEditorSaving)
                    .accessibilityIdentifier("review-next-button")
                } else {
                    retryButton(title: "Retry Save →", accessibilityIdentifier: "review-next-button") {
                        await viewModel.retrySubmission()
                    }
                }
            }
        }
    }

    private var feedbackActionsLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    private func restoreAnswerInputFocus() {
        isInputFocused = ReviewAnswerInputFocusPolicy.shouldFocus(
            isReady: viewModel.state == .ready,
            phase: viewModel.phase,
            hasSubmissionError: viewModel.submissionError != nil,
            isKanaChartPresented: showingKanaChart
        )
    }

    private func updateAnswerAccessibilityFocus() {
        let target = ReviewAnswerAccessibilityFocusPolicy.target(
            phase: viewModel.phase,
            hasCorrection: viewModel.answerCorrection != nil,
            hasSubmissionError: viewModel.submissionError != nil
        )
        guard focusedAnswerFeedback != target else { return }
        focusedAnswerFeedback = target
    }

    // MARK: - Enrichment prefetch

    @MainActor
    private func prefetchEnrichmentIfNeeded(for subject: SubjectSnapshot?) async {
        guard presentationEffects.isAllowed, let subject else { return }
        await enrichment.load(
            subject: subject,
            provider: presentationEffects,
            isAllowed: { presentationEffects.isAllowed }
        )
    }
}

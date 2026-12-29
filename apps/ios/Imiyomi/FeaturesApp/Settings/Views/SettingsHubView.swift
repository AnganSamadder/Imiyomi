import SwiftUI
import UIKit
import WaniKaniCore

enum NotificationSettingsRecoveryState: Equatable {
    case idle
    case confirming
    case opening
    case awaitingForeground
    case recordedInFixture
    case failed
}

@MainActor
protocol NotificationSettingsRecoveryRecording: AnyObject {
    func recordFixtureRecovery()
}

@MainActor
final class InMemoryNotificationSettingsRecoveryRecorder: NotificationSettingsRecoveryRecording {
    private(set) var fixtureRecoveryCount = 0

    func recordFixtureRecovery() {
        fixtureRecoveryCount += 1
    }
}

struct NotificationSettingsRecoveryTransition: Equatable {
    let state: NotificationSettingsRecoveryState
    let urlToOpen: URL?
}

enum NotificationSettingsRecoveryFlow {
    static var destinationURL: URL? {
        URL(string: UIApplication.openNotificationSettingsURLString)
    }

    static func begin(from state: NotificationSettingsRecoveryState) -> NotificationSettingsRecoveryState {
        guard state != .opening else { return state }
        return .confirming
    }

    @MainActor
    static func continueAfterConfirmation(
        isFixtureIsolated: Bool,
        recorder: any NotificationSettingsRecoveryRecording
    ) -> NotificationSettingsRecoveryTransition {
        if isFixtureIsolated {
            recorder.recordFixtureRecovery()
            return .init(state: .recordedInFixture, urlToOpen: nil)
        }
        return .init(state: .opening, urlToOpen: destinationURL)
    }

    static func completeOpen(accepted: Bool) -> NotificationSettingsRecoveryState {
        accepted ? .awaitingForeground : .failed
    }

    static func returnedToForeground(from state: NotificationSettingsRecoveryState) -> NotificationSettingsRecoveryState {
        state == .awaitingForeground ? .idle : state
    }

    static func dismissFailure(from state: NotificationSettingsRecoveryState) -> NotificationSettingsRecoveryState {
        state == .failed ? .idle : state
    }
}

@MainActor
final class SettingsLoadTaskOwner: ObservableObject {
    private var activeTask: Task<Void, Never>?
    private var latestGeneration: UInt = 0

    var hasActiveTask: Bool {
        activeTask != nil
    }

    func start(_ operation: @escaping @MainActor () async -> Void) {
        guard activeTask == nil else { return }
        latestGeneration += 1
        let generation = latestGeneration
        activeTask = Task { @MainActor [weak self] in
            await operation()
            self?.finish(generation: generation)
        }
    }

    func cancel() {
        activeTask?.cancel()
    }

    deinit {
        activeTask?.cancel()
    }

    private func finish(generation: UInt) {
        guard generation == latestGeneration else { return }
        activeTask = nil
    }
}

struct SettingsHubView: View {
    @AppAppearance private var appearance
    @ObservedObject var viewModel: SettingsHubViewModel
    @ObservedObject private var themeController: ThemeController
    @ObservedObject private var authSession: AppAuthenticationSession
    private let tokenValidator: any APITokenValidating
    private let onboardingProgressStore: OnboardingProgressStoring
    @StateObject private var syncRetryCoordinator = SettingsSyncRetryCoordinator()
    @ObservedObject private var loadTaskOwner: SettingsLoadTaskOwner
    private let entitlementSourceState: @MainActor () -> WaniKaniEntitlementSourceState?
    private let notificationSettingsRecoveryRecorder: any NotificationSettingsRecoveryRecording
    let onOpenCommunity: (@MainActor () -> Void)?
    let onSignOut: @MainActor () -> Void
    private let onRetrySync: @MainActor () async -> Void
    @Environment(\.isSampleAccount) private var isSampleAccount
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @AccessibilityFocusState private var saveFailureFocusPage: Page?
    @AccessibilityFocusState private var loadFailureFocusPage: Page?
    @State private var visiblePage: Page?
    @State private var notificationRecoveryState: NotificationSettingsRecoveryState = .idle

    init(
        viewModel: SettingsHubViewModel,
        loadTaskOwner: SettingsLoadTaskOwner,
        themeController: ThemeController,
        authSession: AppAuthenticationSession,
        tokenValidator: any APITokenValidating,
        onboardingProgressStore: OnboardingProgressStoring,
        entitlementSourceState: @escaping @MainActor () -> WaniKaniEntitlementSourceState?,
        onOpenCommunity: (@MainActor () -> Void)? = nil,
        onSignOut: @escaping @MainActor () -> Void,
        notificationSettingsRecoveryRecorder: (any NotificationSettingsRecoveryRecording)? = nil,
        onRetrySync: @escaping @MainActor () async -> Void = {}
    ) {
        self.viewModel = viewModel
        self.loadTaskOwner = loadTaskOwner
        self.themeController = themeController
        self.authSession = authSession
        self.tokenValidator = tokenValidator
        self.onboardingProgressStore = onboardingProgressStore
        self.entitlementSourceState = entitlementSourceState
        self.onOpenCommunity = onOpenCommunity
        self.onSignOut = onSignOut
        self.notificationSettingsRecoveryRecorder = notificationSettingsRecoveryRecorder
            ?? InMemoryNotificationSettingsRecoveryRecorder()
        self.onRetrySync = onRetrySync
    }

    private enum Page: Hashable {
        case hub, appearance, study, audio, notifications, dataAccount, help
        case authentication, onboarding

        var loadRetryIdentifier: String {
            switch self {
            case .audio: "settings-audio-load-retry"
            case .study: "settings-study-load-retry"
            default: "settings-notification-load-retry"
            }
        }
    }

    var body: some View {
        pageLifecycle(.hub) {
            AppScreen(title: "Settings", subtitle: isSampleAccount ? "Sample account" : "App and study controls") {
                sharedPreferenceStatus(for: .hub)
                preferenceDestinations
            }
        }
    }

    private var preferenceDestinations: some View {
        AppCard {
            NavigationLink {
                existingDestination(.appearance) {
                    AppearanceSettingsView(themeController: themeController)
                }
            } label: {
                destinationLabel(
                    "Appearance",
                    detail: "\(themeController.colorTheme.displayName) · \(themeController.themeMode.displayName)",
                    icon: "paintpalette.fill"
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Appearance")
            .accessibilityValue(
                "\(themeController.colorTheme.displayName), \(themeController.themeMode.displayName)"
            )
            .accessibilityHint("Choose display mode and an app-wide color theme")
            .accessibilityIdentifier("settings-appearance")
            Divider()
            NavigationLink {
                studyDestination
            } label: {
                destinationLabel("Study", detail: "Lessons and reviews", icon: "graduationcap.fill")
            }
            .accessibilityIdentifier("settings-study")
            Divider()
            NavigationLink {
                audioDestination
            } label: {
                destinationLabel("Audio", detail: "Voice and autoplay", icon: "speaker.wave.2.fill")
            }
            .accessibilityIdentifier("settings-audio")
            Divider()
            NavigationLink {
                notificationsDestination
            } label: {
                destinationLabel(
                    "Notifications",
                    detail: isSampleAccount ? "Off in the sample account" : "Study reminders and website email",
                    icon: "bell.fill"
                )
            }
            .accessibilityIdentifier("settings-notifications")
            Divider()
            NavigationLink {
                dataAccountDestination
            } label: {
                destinationLabel(
                    "Data and Account",
                    detail: isSampleAccount ? "Exit sample" : "Sync, access, and account tools",
                    icon: "person.crop.rectangle.fill"
                )
            }
            .accessibilityIdentifier("settings-data-account")
            Divider()
            NavigationLink {
                existingDestination(.help) {
                    HelpKnowledgeView(
                        authSession: authSession,
                        tokenValidator: tokenValidator
                    )
                }
            } label: {
                destinationLabel(
                    "Help and Guides",
                    detail: isSampleAccount ? "Learning method and topics" : "Learning method and official resources",
                    icon: "questionmark.circle.fill"
                )
            }
            .foregroundStyle(.primary)
            .tint(Color.primary)
            .accessibilityIdentifier("settings-help-guide")
            Divider()
            if let onOpenCommunity {
                Button(action: onOpenCommunity) {
                    destinationLabel(
                        "Community", detail: isSampleAccount ? "Sample discussion" : "Forum discussions",
                        icon: "bubble.left.and.bubble.right.fill"
                    )
                }
                .accessibilityIdentifier("settings-community")
            } else {
                SecureExternalHandoffButton(destination: .community)
            }
            Divider()
            NavigationLink {
                ImiyomiAboutView()
            } label: {
                destinationLabel(
                    "About Imiyomi",
                    detail: isSampleAccount ? "Privacy and credits" : "Privacy, feedback, and credits",
                    icon: "info.circle.fill"
                )
            }
            .accessibilityIdentifier("settings-about")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .tint(Color.primary)
    }

    private func destinationLabel(_ title: String, detail: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var studyDestination: some View {
        pageLifecycle(.study) {
            AppScreen(title: "Study", showsHeader: false) {
                sharedPreferenceStatus(for: .study)
                studySection
            }
            .navigationTitle("Study")
        }
    }

    @ViewBuilder
    private var studySection: some View {
        if viewModel.isLoaded {
            AppSectionTitle(icon: "gearshape.fill", text: "Study Preferences")
            AppCard {
                VStack(alignment: .leading, spacing: 10) {

                    Stepper(
                        value: binding(
                            get: { viewModel.lessonBatchSize },
                            set: viewModel.setLessonBatchSize
                        ),
                        in: 3...10
                    ) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Preferred Lesson Batch Size")
                            Text("\(viewModel.lessonBatchSize) items")
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                    }
                    .accessibilityIdentifier("settings-lesson-batch-size")
                    .accessibilityLabel("Preferred Lesson Batch Size")
                    .accessibilityValue("\(viewModel.lessonBatchSize) items")
                    .accessibilityHint("Adjustable from 3 to 10 items before each lesson quiz")
                    .disabled(viewModel.preferenceControlsDisabled)

                    Divider()

                    Stepper(
                        value: binding(
                            get: { viewModel.maximumDailyLessons },
                            set: viewModel.setMaximumDailyLessons
                        ),
                        in: 0...100
                    ) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Maximum Recommended Daily Lessons")
                            Text("\(viewModel.maximumDailyLessons) Today’s Lessons")
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                            Text("Advanced Lessons remain available beyond this limit.")
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                    }
                    .accessibilityIdentifier("settings-maximum-daily-lessons")
                    .disabled(viewModel.preferenceControlsDisabled)

                    Divider()

                    VStack(alignment: .leading, spacing: 2) {
                        Toggle("Interleave Advanced Lessons", isOn: binding(
                            get: { viewModel.interleaveAdvancedLessons },
                            set: viewModel.setInterleaveAdvancedLessons
                        ))
                        .accessibilityIdentifier("settings-interleave-advanced-lessons")
                        Text("Mix selected subject types when possible.")
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                    .disabled(viewModel.preferenceControlsDisabled)

                    Divider()

                    VStack(alignment: .leading, spacing: 2) {
                        Toggle("SRS Update Indicator During Reviews", isOn: binding(
                            get: { viewModel.reviewSRSUpdateIndicator },
                            set: viewModel.setReviewSRSUpdateIndicator
                        ))
                        .accessibilityIdentifier("settings-review-srs-indicator")
                        Text("Show the completed item’s SRS change in Last Answers.")
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                    .disabled(viewModel.preferenceControlsDisabled)

                    Divider()

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Subject Priority")
                        Picker("Review Ordering", selection: binding(
                            get: { viewModel.reviewPresentationOrder },
                            set: viewModel.setReviewPresentationOrder
                        )) {
                            ForEach(ReviewPresentationOrder.allCases) { order in
                                Text(order.displayName).tag(order)
                            }
                        }
                        .accessibilityIdentifier("settings-review-ordering")
                        Text(viewModel.reviewPresentationOrder.explanation)
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                    .disabled(viewModel.preferenceControlsDisabled)

                    Divider()

                    ReviewPromptOrderPicker(selection: binding(
                        get: { viewModel.reviewPromptOrder },
                        set: viewModel.setReviewPromptOrder
                    ))
                    .disabled(viewModel.preferenceControlsDisabled)

                    Divider()

                    VStack(alignment: .leading, spacing: 2) {
                        Toggle("Show correct answers after mistakes", isOn: binding(
                            get: { viewModel.reviewCorrectAnswerVisible },
                            set: viewModel.setReviewCorrectAnswerVisible
                        ))
                        .accessibilityIdentifier("settings-review-correct-answer")
                        .accessibilityHint("Off hides the correct answer below a mistaken answer. Answers remain available in Details.")
                        .disabled(viewModel.preferenceControlsDisabled)
                        Text("On by default. Turn off to hide the inline answer; Details still shows it.")
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 2) {
                        Toggle("Undo answers", isOn: binding(
                            get: { viewModel.undoButtonEnabled },
                            set: viewModel.setUndoButtonEnabled
                        ))
                        .accessibilityHint(
                            "Shows an Undo action after an answered Review question, before moving to the next question"
                        )
                        .accessibilityIdentifier("settings-undo-button")
                        .disabled(viewModel.preferenceControlsDisabled)

                        Text("Show Undo in Imiyomi after you answer a review question. You can undo until you move on.")
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }

                    if !isSampleAccount {
                        Divider()

                        VStack(alignment: .leading, spacing: 2) {
                            Toggle("Auto-advance on exact answers", isOn: binding(
                                get: { viewModel.reviewAutoAdvance },
                                set: viewModel.setReviewAutoAdvance
                            ))
                            .accessibilityIdentifier("settings-review-auto-advance")
                            .accessibilityHint("With VoiceOver or Switch Control on, you always choose when to continue.")
                            .disabled(viewModel.preferenceControlsDisabled || !viewModel.canConfigureReviewAutoAdvance)

                            Text(viewModel.canConfigureReviewAutoAdvance
                                ? "For this account, move on after 2 seconds online and send completed reviews to WaniKani. Tap Pause to stay. Typos and alternate answers wait for you."
                                : "Sync to verify this account before turning on auto-advance.")
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                    }
                }
            }
        }
    }

    private var audioDestination: some View {
        pageLifecycle(.audio) {
            AppScreen(title: "Audio", showsHeader: false) {
                sharedPreferenceStatus(for: .audio)
                audioSection
            }
            .navigationTitle("Audio")
        }
    }

    @ViewBuilder
    private var audioSection: some View {
        if viewModel.isLoaded {
            AppSectionTitle(icon: "speaker.wave.2.fill", text: "Audio Preferences")
            AppCard {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Pronunciation voice", selection: binding(
                        get: { viewModel.pronunciationVoicePreference },
                        set: viewModel.setPronunciationVoicePreference
                    )) {
                        ForEach(PronunciationVoicePreference.allCases) { preference in
                            Text(preference.displayName).tag(preference)
                        }
                    }
                    .accessibilityIdentifier("settings-pronunciation-voice")
                    .disabled(viewModel.preferenceControlsDisabled)

                    Divider()

                    Toggle("Autoplay lesson audio", isOn: binding(
                        get: { viewModel.lessonAudioAutoplay },
                        set: viewModel.setLessonAudioAutoplay
                    ))
                    .accessibilityIdentifier("settings-lesson-audio-autoplay")
                    .disabled(viewModel.preferenceControlsDisabled)

                    Divider()

                    Toggle("Autoplay review audio", isOn: binding(
                        get: { viewModel.reviewAudioAutoplay },
                        set: viewModel.setReviewAudioAutoplay
                    ))
                    .accessibilityIdentifier("settings-review-audio-autoplay")
                    .disabled(viewModel.preferenceControlsDisabled)

                    Divider()

                    Toggle("Autoplay Extra Study audio", isOn: binding(
                        get: { viewModel.extraStudyAudioAutoplay },
                        set: viewModel.setExtraStudyAudioAutoplay
                    ))
                    .accessibilityIdentifier("settings-extra-study-audio-autoplay")
                    .disabled(viewModel.preferenceControlsDisabled)
                }
            }
        }
    }

    private var notificationsDestination: some View {
        pageLifecycle(.notifications) {
            AppScreen(title: "Notifications", showsHeader: false) {
                sharedPreferenceStatus(for: .notifications)
                if isSampleAccount {
                    AppCard {
                        Text("The sample account doesn’t schedule study reminders or send email.")
                            .accessibilityIdentifier("settings-sample-notifications")
                    }
                } else {
                    notificationsSection
                    WebsiteEmailPreferencesSection()
                }
            }
            .navigationTitle("Notifications")
        }
    }

    @ViewBuilder
    private var notificationsSection: some View {
        if viewModel.isLoaded {
            AppSectionTitle(icon: "bell.fill", text: "Notifications")
            AppCard {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Study reminders", isOn: binding(
                        get: { viewModel.notificationsEnabled },
                        set: viewModel.setNotificationsEnabled
                    ))
                    .disabled(
                        viewModel.preferenceControlsDisabled
                            || (viewModel.notificationPermissionState == .denied && !viewModel.notificationsEnabled)
                    )
                    .accessibilityIdentifier("settings-study-notifications")

                    Divider()

                    HStack(alignment: .firstTextBaseline) {
                        Text("Permission")
                        Spacer()
                        Text(viewModel.notificationStatusText)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("settings-notification-permission")
                    }

                    Text(
                        "When Today refreshes, Imiyomi schedules reminders on this iPhone using your choices below."
                    )
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))

                    if let status = viewModel.studyReminderStatus {
                        StudyReminderStatusView(status: status, retry: viewModel.retryStudyReminders)
                    }

                    if viewModel.notificationPermissionState == .denied {
                        Divider()
                        Button("Open iOS notification settings") {
                            notificationRecoveryState = NotificationSettingsRecoveryFlow.begin(
                                from: notificationRecoveryState
                            )
                        }
                        .accessibilityIdentifier("settings-open-notification-settings")
                        .disabled(notificationRecoveryState == .opening)

                        if notificationRecoveryState == .recordedInFixture {
                            Label(
                                "Fixture recovery recorded locally. iOS Settings was not opened.",
                                systemImage: "checkmark.shield.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                            .accessibilityIdentifier("settings-notification-recovery-fixture-recorded")
                        }
                    }

                    if let notificationErrorMessage = viewModel.notificationErrorMessage {
                        Text(notificationErrorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("settings-notification-error")
                    }
                }
            }
            StudyReminderChoicesView(
                configuration: viewModel.studyReminderConfiguration,
                saved: viewModel.savedStudyReminderConfiguration,
                disabled: viewModel.preferenceControlsDisabled,
                apply: viewModel.setStudyReminderConfiguration
            )
            .id(viewModel.studyReminderConfiguration)
        }
    }

    private var dataAccountDestination: some View {
        pageLifecycle(.dataAccount) {
            AppScreen(title: "Data and Account", showsHeader: false) {
                sharedPreferenceStatus(for: .dataAccount)
                if isSampleAccount {
                    AppCard {
                        Text("Sample account")
                            .font(.headline)
                        Text("Your progress and settings reset when you leave the sample. No account is connected.")
                        Button("Exit sample", action: onSignOut)
                            .appSecondaryButtonStyle()
                            .controlSize(.large)
                            .accessibilityIdentifier("settings-exit-sample")
                    }
                } else {
                    dataAccountSections
                }
            }
            .navigationTitle("Data and Account")
        }
    }

    @ViewBuilder
    private var dataAccountSections: some View {
        if let syncFreshnessPresentation = viewModel.syncFreshnessPresentation {
            SettingsSyncFreshnessSection(
                presentation: syncFreshnessPresentation,
                isRetrying: syncRetryCoordinator.isRetrying,
                onRetry: {
                    Task { @MainActor in
                        await syncRetryCoordinator.retry(using: onRetrySync)
                    }
                }
            )
        }

        if let accessInformation = viewModel.accessInformation {
            WaniKaniAccessInformationSection(information: accessInformation)
        }

        AppSectionTitle(icon: "person.crop.circle.badge.checkmark", text: "Account and App")
        AppCard {
            NavigationLink("Authentication") {
                existingDestination(.authentication) {
                    AuthTokenView(
                        authSession: authSession,
                        tokenValidator: tokenValidator
                    )
                }
            }
            .foregroundStyle(.primary)
            .tint(Color.primary)
            NavigationLink("Onboarding") {
                existingDestination(.onboarding) {
                    OnboardingFlowView(
                        entryPoint: .settings,
                        progressStore: onboardingProgressStore,
                        onExit: { _ in }
                    )
                }
            }
            .foregroundStyle(.primary)
            .tint(Color.primary)
        }

        AppSectionTitle(icon: "safari.fill", text: "Official WaniKani Websites")
        AppCard {
            SecureExternalHandoffButton(destination: .apiTokens)
            Divider()
            SecureExternalHandoffButton(destination: .appSettings)
        }

        AppCard {
            Text("Attributions")
                .font(.headline.weight(.semibold))
            ForEach(LinguisticEnrichmentManager.attributionEntries, id: \.self) { entry in
                Text(entry)
                    .font(.caption)
                    .foregroundStyle(.primary)
            }
        }

        AppCard {
            ConfirmedSignOutButton(
                accessibilityIdentifier: "settings-sign-out",
                onConfirm: onSignOut
            )
        }
    }

    // Keep recovery and the destination in separate bounds. An inset lets the
    // token field scroll behind the save message and intercepts taps on it.
    private func existingDestination<Content: View>(
        _ page: Page,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let destination = content()
        return pageLifecycle(page) {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    if viewModel.loadState != .loaded || viewModel.hasUnsavedPreference {
                        let status = VStack(alignment: .leading, spacing: AppTheme.spacing) {
                            sharedPreferenceStatus(for: page)
                        }
                        .padding(AppTheme.screenPadding)

                        ViewThatFits(in: .vertical) {
                            status.fixedSize(horizontal: false, vertical: true)
                            ScrollView { status }
                                .frame(maxHeight: geometry.size.height / 2)
                        }
                        .background(appearance.screenBackground)
                    }
                    destination.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    @ViewBuilder
    private func sharedPreferenceStatus(for page: Page) -> some View {
        if viewModel.showsRetainedLoadStatus {
            retainedLoadStatus(for: page)
        } else if !viewModel.isLoaded {
            AppCard {
                settingsLoadStatus(
                    familyName: "settings",
                    retryIdentifier: page.loadRetryIdentifier,
                    page: page
                )
            }
        }
        if viewModel.hasUnsavedPreference {
            AppCard {
                settingsSaveStatus(for: page)
            }
        }
    }

    @ViewBuilder
    private func retainedLoadStatus(for page: Page) -> some View {
        AppCard {
            switch viewModel.loadState {
            case let .failed(failure):
                VStack(alignment: .leading, spacing: 6) {
                    Label(
                        "Showing saved settings",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.orange)

                    Text(
                        "\(failure.recoveryMessage) Your last loaded values remain visible, "
                            + "and no setting was changed."
                    )
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                .accessibilityElement(children: .combine)
                .accessibilityFocused(
                    $loadFailureFocusPage,
                    equals: page
                )

                Button("Retry loading settings") {
                    loadTaskOwner.start { [viewModel] in
                        await viewModel.retryLoad()
                    }
                }
                .appProminentButtonStyle()
                .disabled(!viewModel.canRetryLoad)
                .accessibilityIdentifier("settings-retained-load-retry")
                .accessibilityHint("Refreshes all settings; retained controls stay disabled until loading succeeds")
            case .loading:
                HStack(alignment: .top, spacing: 12) {
                    ProgressView()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Refreshing saved settings")
                            .font(.headline.weight(.semibold))
                        Text("Your last loaded values remain visible and disabled until refresh completes.")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings-retained-load-progress")
            case .idle, .loaded:
                EmptyView()
            }
        }
    }

    private func pageLifecycle<Content: View>(
        _ page: Page,
        @ViewBuilder content: () -> Content
    ) -> some View {
        notificationRecoveryPresentation(content(), on: page)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                visiblePage = page
                refreshVisiblePageContext()
                focusFailures(on: page)
                if !isSampleAccount, page == .notifications, viewModel.loadState == .loaded {
                    Task { @MainActor [viewModel] in
                        await viewModel.refreshNotificationPermission()
                    }
                }
                if page == .hub, viewModel.loadState == .idle, !viewModel.hasUnsavedPreference {
                    loadTaskOwner.start { [viewModel] in
                        await viewModel.load()
                    }
                }
            }
            .refreshable {
                guard !viewModel.hasUnsavedPreference, !viewModel.isLoadInProgress else { return }
                loadTaskOwner.start { [viewModel] in
                    await viewModel.load()
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard visiblePage == page, newPhase == .active else { return }
                notificationRecoveryState = NotificationSettingsRecoveryFlow.returnedToForeground(
                    from: notificationRecoveryState
                )
                refreshVisiblePageContext()
                guard !isSampleAccount, viewModel.loadState == .loaded else { return }
                Task { @MainActor in
                    await viewModel.refreshNotificationPermission()
                }
            }
            .onChange(of: viewModel.saveState) { _, _ in
                guard visiblePage == page else { return }
                focusFailures(on: page)
            }
            .onChange(of: viewModel.loadState) { _, _ in
                guard visiblePage == page else { return }
                focusFailures(on: page)
            }
            .onDisappear {
                if visiblePage == page {
                    visiblePage = nil
                }
                // Pushing from the hub must not cancel its initial load or retry.
                // A destination relinquishes a held retry when it leaves the screen.
                if page != .hub {
                    loadTaskOwner.cancel()
                }
            }
    }

    private func notificationRecoveryPresentation<Content: View>(
        _ content: Content, on page: Page
    ) -> some View {
        content
            .alert(
                "Open iOS notification settings?",
                isPresented: Binding(
                    get: { visiblePage == page && notificationRecoveryState == .confirming },
                    set: {
                        if visiblePage == page, !$0, notificationRecoveryState == .confirming {
                            notificationRecoveryState = .idle
                        }
                    }
                )
            ) {
                Button("Continue to iOS Settings") {
                    openNotificationSettingsRecovery()
                }
                Button("Cancel", role: .cancel) {
                    notificationRecoveryState = .idle
                }
            } message: {
                Text(
                    "Allow notifications for Imiyomi in iOS Settings, then return here. "
                        + "Your website settings won’t change."
                )
            }
            .alert(
                "Couldn’t Open iOS Settings",
                isPresented: Binding(
                    get: { visiblePage == page && notificationRecoveryState == .failed },
                    set: {
                        if visiblePage == page, !$0 {
                            notificationRecoveryState = NotificationSettingsRecoveryFlow.dismissFailure(
                                from: notificationRecoveryState
                            )
                        }
                    }
                )
            ) {
                Button("Retry") {
                    openNotificationSettingsRecovery()
                }
                Button("Cancel", role: .cancel) {
                    notificationRecoveryState = .idle
                }
            } message: {
                Text("iOS Settings did not open. Try again or cancel and keep notifications blocked.")
            }
    }

    private func refreshVisiblePageContext() {
        guard !isSampleAccount else { return }
        viewModel.updateEntitlementSourceState(entitlementSourceState())
        viewModel.refreshSyncFreshness()
    }

    private func focusFailures(on page: Page) {
        saveFailureFocusPage = nil
        loadFailureFocusPage = nil
        if case .failed = viewModel.saveState {
            saveFailureFocusPage = page
        } else if case .failed = viewModel.loadState {
            loadFailureFocusPage = page
        }
    }

    private func openNotificationSettingsRecovery() {
        guard !isSampleAccount else { return }
        let transition = NotificationSettingsRecoveryFlow.continueAfterConfirmation(
            isFixtureIsolated: viewModel.usesFixtureIsolatedPersistence,
            recorder: notificationSettingsRecoveryRecorder
        )
        notificationRecoveryState = transition.state
        guard notificationRecoveryState == .opening else { return }
        guard let url = transition.urlToOpen else {
            notificationRecoveryState = .failed
            return
        }
        openURL(url) { accepted in
            Task { @MainActor in
                notificationRecoveryState = NotificationSettingsRecoveryFlow.completeOpen(
                    accepted: accepted
                )
            }
        }
    }

    @ViewBuilder
    private func settingsSaveStatus(for page: Page) -> some View {
        if viewModel.activeSaveFamily != nil {
            Group {
                switch viewModel.saveState {
                case .idle:
                    EmptyView()
                case .saving:
                    HStack(alignment: .top, spacing: 12) {
                        ProgressView()
                            .controlSize(.small)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(viewModel.saveStatusTitle ?? "Saving setting…")
                                .font(.headline.weight(.semibold))
                            Text(viewModel.saveStatusMessage ?? "This change is not saved yet.")
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("settings-save-in-progress")
                case .failed:
                    failedSaveStatus(for: page)
                }
            }
        }
    }

    @ViewBuilder
    private func failedSaveStatus(for page: Page) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(
                viewModel.saveStatusTitle ?? "Setting not saved",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.headline.weight(.semibold))
            .foregroundStyle(
                colorScheme == .dark
                    ? AppTheme.primaryText(for: colorScheme)
                    : AppTheme.errorText(for: colorScheme)
            )

            Text(viewModel.saveStatusMessage ?? "Retry the same preference value.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
        .accessibilityElement(children: .combine)
        .accessibilityFocused($saveFailureFocusPage, equals: page)

        HStack(spacing: 12) {
            Button("Retry") {
                Task { @MainActor in
                    await viewModel.retryFailedSave()
                }
            }
            .appProminentButtonStyle()
            .accessibilityIdentifier("settings-save-retry")
            .accessibilityHint("Attempts to save every listed unsaved preference again")

            if viewModel.canRevertFailedSave {
                Button("Revert") {
                    Task { @MainActor in
                        await viewModel.revertFailedSave()
                    }
                }
                .buttonStyle(.bordered)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                .accessibilityIdentifier("settings-save-revert")
                .accessibilityHint("Restores only this preference to its last saved value")
            }
        }
    }

    @ViewBuilder
    private func settingsLoadStatus(
        familyName: String,
        retryIdentifier: String,
        page: Page
    ) -> some View {
        switch viewModel.loadState {
        case .idle:
            Text("Settings have not loaded yet.")
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            Button("Load settings") {
                loadTaskOwner.start { [viewModel] in
                    await viewModel.load()
                }
            }
            .appProminentButtonStyle()
            .accessibilityIdentifier("settings-load-start")
        case .loading:
            ProgressView("Loading \(familyName)…")
                .frame(maxWidth: .infinity, alignment: .center)
        case .loaded:
            EmptyView()
        case let .failed(failure):
            VStack(alignment: .leading, spacing: 6) {
                Label("Couldn’t load \(familyName)", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.red)
                Text("\(failure.recoveryMessage) No settings were changed. Try loading them again.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            .accessibilityElement(children: .combine)
            .accessibilityFocused($loadFailureFocusPage, equals: page)

            Button("Retry") {
                loadTaskOwner.start { [viewModel] in
                    await viewModel.retryLoad()
                }
            }
            .appProminentButtonStyle()
            .disabled(!viewModel.canRetryLoad)
            .accessibilityIdentifier(retryIdentifier)
            .accessibilityHint("Attempts to load \(familyName) again")
        }
    }

    private func binding<Value>(
        get: @escaping () -> Value,
        set: @escaping @MainActor (Value) async -> Void
    ) -> Binding<Value> {
        Binding(
            get: get,
            set: { value in
                Task { @MainActor in
                    await set(value)
                }
            }
        )
    }
}

private struct WebsiteEmailPreferencesSection: View {
    private let presentation = WebsiteEmailPreferencesMapping.presentation
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppSectionTitle(icon: "envelope.badge.fill", text: "Website email preferences")
        AppCard {
            Text(presentation.introduction)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings-website-email-preferences-introduction")

            SecureExternalHandoffButton(destination: presentation.handoffDestination)
        }
    }
}

private struct SettingsSyncFreshnessSection: View {
    let presentation: SettingsSyncFreshnessPresentation
    let isRetrying: Bool
    let onRetry: @MainActor () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppSectionTitle(icon: "arrow.triangle.2.circlepath", text: "Data Freshness")
        AppCard {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(statusColor)
                    .frame(width: 24)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(presentation.title)
                        .font(.headline.weight(.semibold))
                    Text(presentation.detail)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("settings-sync-freshness-status")

            if let lastSuccessfulSyncAt = presentation.lastSuccessfulSyncAt {
                Divider()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Last successful sync")
                        .font(.caption.weight(.semibold))
                    Text(
                        lastSuccessfulSyncAt,
                        format: .dateTime
                            .year()
                            .month(.abbreviated)
                            .day()
                            .hour()
                            .minute()
                    )
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings-last-successful-sync")
            }

            Divider()
            Text(presentation.dataScopeDetail)
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings-sync-data-scope")

            if !presentation.recoveryDetail.isEmpty {
                Text(presentation.recoveryDetail)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(statusColor)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-sync-recovery-guidance")
            }

            if presentation.allowsSyncRetry {
                Button {
                    onRetry()
                } label: {
                    HStack(spacing: 8) {
                        if isRetrying {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text(isRetrying ? "Syncing…" : "Retry Sync")
                    }
                    .frame(maxWidth: .infinity)
                }
                .appProminentButtonStyle()
                .disabled(isRetrying)
                .accessibilityHint("Retries synchronization for the signed-in account.")
                .accessibilityIdentifier("settings-sync-retry")
            }
        }
        .accessibilityIdentifier("settings-sync-freshness")
    }

    private var systemImage: String {
        switch presentation.state {
        case .neverSynced:
            "arrow.triangle.2.circlepath"
        case .fresh:
            "checkmark.circle.fill"
        case .staleButUsable:
            "clock.badge.exclamationmark"
        case .failedLastAttempt:
            "exclamationmark.triangle.fill"
        }
    }

    private var statusColor: Color {
        switch presentation.state {
        case .neverSynced:
            AppTheme.secondaryText(for: colorScheme)
        case .fresh:
            .green
        case .staleButUsable:
            .orange
        case .failedLastAttempt:
            .red
        }
    }
}

private struct WaniKaniAccessInformationSection: View {
    let information: WaniKaniAccessInformation

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppSectionTitle(icon: "lock.shield.fill", text: "WaniKani Access")
        AppCard {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: information.statusSystemImage)
                    .foregroundStyle(statusColor)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(information.statusTitle)
                        .font(.headline)
                    Text(information.statusDetail)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("WaniKani access status")
            .accessibilityValue("\(information.statusTitle). \(information.statusDetail)")
            .accessibilityIdentifier("settings-wanikani-access-status")

            Divider()

            WaniKaniAccessRangeRow(
                title: "Free access",
                range: information.freeRange,
                detail: information.freeDetail,
                accessibilityIdentifier: "settings-wanikani-access-free"
            )

            Divider()

            WaniKaniAccessRangeRow(
                title: "Premium access",
                range: information.premiumRange,
                detail: information.premiumDetail,
                accessibilityIdentifier: "settings-wanikani-access-premium"
            )
        }
        .accessibilityIdentifier("settings-wanikani-access")
    }

    private var statusColor: Color {
        switch information.state {
        case .free:
            .blue
        case .activePremium:
            .green
        case .stale:
            .orange
        case .unavailable:
            AppTheme.secondaryText(for: colorScheme)
        }
    }
}

private struct WaniKaniAccessRangeRow: View {
    let title: String
    let range: String
    let detail: String
    let accessibilityIdentifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.body.weight(.semibold))
            Text(range)
                .font(.subheadline)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

@MainActor
private struct HelpKnowledgeView: View {
    @Environment(\.isSampleAccount) private var isSampleAccount
    @StateObject private var viewModel = HelpKnowledgeViewModel()
    @ObservedObject private var authSession: AppAuthenticationSession
    private let tokenValidator: any APITokenValidating
    private let helpSystemActionPolicy: HelpSystemActionPolicy
    private let helpShareRecorder: any HelpShareRecording
    private let helpHandoffRecorder: any HelpOfficialHandoffRecording

    init(
        authSession: AppAuthenticationSession,
        tokenValidator: any APITokenValidating,
        helpSystemActionPolicy: HelpSystemActionPolicy = .currentProcess,
        helpShareRecorder: (any HelpShareRecording)? = nil,
        helpHandoffRecorder: (any HelpOfficialHandoffRecording)? = nil
    ) {
        self.authSession = authSession
        self.tokenValidator = tokenValidator
        self.helpSystemActionPolicy = helpSystemActionPolicy
        self.helpShareRecorder = helpShareRecorder ?? HelpInMemoryShareRecorder()
        self.helpHandoffRecorder = helpHandoffRecorder ?? HelpInMemoryHandoffRecorder()
    }

    var body: some View {
        AppScreen(
            title: "Imiyomi Help",
            subtitle: isSampleAccount ? "Sample account · Offline guide" : "Native guide and official destinations"
        ) {
            HelpKnowledgeSearchCard(viewModel: viewModel)
            HelpThirdPartyIdentitySection()

            switch viewModel.searchState {
            case .browsing:
                HelpMethodSection(
                    systemActionPolicy: helpSystemActionPolicy,
                    shareRecorder: helpShareRecorder
                )
                HelpKnowledgeCategorySection(viewModel: viewModel)
                accountAndResources
            case .results(let query, let count):
                HelpKnowledgeResultsSection(
                    query: query,
                    count: count,
                    articles: viewModel.searchResults
                )
            case .noResults(let query):
                HelpKnowledgeEmptySearchCard(query: query)
                accountAndResources
            }
        }
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("help-knowledge-screen")
    }

    @ViewBuilder
    private var accountAndResources: some View {
        if !isSampleAccount {
            HelpPublicFooterSection(
                authSession: authSession,
                tokenValidator: tokenValidator,
                systemActionPolicy: helpSystemActionPolicy,
                handoffRecorder: helpHandoffRecorder
            )
            HelpOfficialResourcesSection()
        }
    }
}

@MainActor
private struct HelpPublicFooterSection: View {
    @ObservedObject var authSession: AppAuthenticationSession
    let tokenValidator: any APITokenValidating
    let systemActionPolicy: HelpSystemActionPolicy
    let handoffRecorder: any HelpOfficialHandoffRecording

    var body: some View {
        AppSectionTitle(icon: "person.2.fill", text: "Accounts and Credits")
        AppCard {
            Text("Official public destinations")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Text("Create a WaniKani account on the official website or connect an existing account to Imiyomi.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(HelpPublicFooterAction.allCases) { action in
                Divider()
                switch action.route {
                case .official(let destination):
                    HelpOfficialHandoffButton(
                        destination: destination,
                        detailOverride: action.detail,
                        systemActionPolicy: systemActionPolicy,
                        handoffRecorder: handoffRecorder
                    )
                case .nativeAPITokenAuthentication:
                    NavigationLink {
                        AuthTokenView(
                            authSession: authSession,
                            tokenValidator: tokenValidator,
                            focusTokenFieldOnAppear: true
                        )
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "person.crop.circle.badge.checkmark")
                                .frame(width: 24)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(action.title)
                                    .font(.body.weight(.semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(action.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .layoutPriority(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier(action.accessibilityIdentifier)
                    .accessibilityHint("Opens Imiyomi’s API token entry for an existing WaniKani account")
                }
            }

            Divider()
            VStack(alignment: .leading, spacing: 3) {
                Text(HelpPublicFooterAttribution.relationship)
                    .font(.headline)
                Text(HelpPublicFooterAttribution.copyright)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("help-public-footer-attribution")
        }
        .accessibilityIdentifier("help-public-footer-section")
    }
}

private struct HelpThirdPartyIdentitySection: View {
    @Environment(\.isSampleAccount) private var isSampleAccount

    var body: some View {
        AppSectionTitle(icon: "info.circle.fill", text: "About Imiyomi")
        AppCard {
            Text("Imiyomi is an unofficial WaniKani client. Neither WaniKani nor Tofugu makes or supports Imiyomi.")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("help-third-party-identity")

            Text("Know the meaning. Remember the reading.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            NavigationLink {
                ImiyomiAboutView()
            } label: {
                Label(
                    isSampleAccount ? "Privacy and Credits" : "Privacy, Feedback, and Credits",
                    systemImage: "info.circle"
                )
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("help-about-imiyomi")

            ForEach(HelpSupportResponsibility.allCases) { responsibility in
                Divider()
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: responsibility.systemImage)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(responsibility.title)
                            .font(.body.weight(.semibold))
                        Text(responsibility.guidance)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }

            if !isSampleAccount {
                Divider()
                HelpOfficialHandoffButton(
                    destination: .iosAppGuide,
                    detailOverride: "Read the official guide to support for third-party iOS apps."
                )
            }
        }
    }
}

@MainActor
private struct HelpKnowledgeSearchCard: View {
    @Environment(\.isSampleAccount) private var isSampleAccount
    @ObservedObject var viewModel: HelpKnowledgeViewModel
    @FocusState private var searchIsFocused: Bool

    var body: some View {
        AppSectionTitle(icon: "magnifyingglass", text: "Search Help")
        AppCard {
            TextField("What would you like to know?", text: $viewModel.query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchIsFocused)
                .accessibilityIdentifier("help-knowledge-search")

            Text(
                isSampleAccount
                    ? "Search the topics included in the sample account."
                    : "This curated native index provides common starting points. "
                        + "The official Knowledge site remains the complete source."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            if viewModel.hasSearchInput {
                Button("Clear Search") {
                    viewModel.clearSearch()
                    searchIsFocused = true
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("help-knowledge-search-clear")
                .accessibilityHint("Clears the query and returns to help categories")
            }

            if !isSampleAccount {
                Divider()
                HelpOfficialHandoffButton(destination: .knowledgeGuide)
            }
        }
    }
}

@MainActor
private struct HelpMethodSection: View {
    @Environment(\.isSampleAccount) private var isSampleAccount
    let systemActionPolicy: HelpSystemActionPolicy
    let shareRecorder: any HelpShareRecording

    @State private var shareRequest: HelpShareRequest?
    @State private var shareResult: HelpShareResult?

    var body: some View {
        AppSectionTitle(icon: "brain.head.profile", text: "How You Learn")
        AppCard {
            Text("These six steps show how lessons and reviews fit together. Work at your own pace.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(HelpMethodConcept.allCases) { concept in
                if concept.position > 1 { Divider() }
                HStack(alignment: .top, spacing: 12) {
                    Text("\(concept.position)")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(.purple, in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(concept.title)
                            .font(.headline)
                        Text(concept.explanation)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Step \(concept.position), \(concept.title). \(concept.explanation)")
            }

            if !isSampleAccount {
                Divider()
                HelpOfficialHandoffButton(destination: .methodGuide)

                Button("Share Official Method Guide", systemImage: "square.and.arrow.up") {
                    prepareShare()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityIdentifier("help-method-share")
                .accessibilityHint("Prepares the exact official guide for the iOS share sheet")

                if let shareResult {
                    Label(shareResult.message, systemImage: shareResult.systemImage)
                        .font(.caption)
                        .foregroundStyle(shareResult.isFailure ? Color.red : Color.secondary)
                        .accessibilityIdentifier("help-method-share-result")
                }
            }
        }
        .sheet(item: isSampleAccount ? .constant(nil) : $shareRequest) { request in
            HelpActivityShareSheet(request: request) { result in
                shareResult = result
                shareRequest = nil
            }
        }
    }

    private func prepareShare() {
        guard let request = HelpShareRequest.methodGuide() else {
            shareResult = .rejected
            return
        }

        switch HelpShareBoundary.prepare(
            request: request,
            systemActionPolicy: systemActionPolicy,
            recorder: shareRecorder
        ) {
        case .present(let request):
            shareResult = nil
            shareRequest = request
        case .recordedInFixture:
            shareResult = .fixtureRecorded
        case .rejected:
            shareResult = .rejected
        }
    }
}

private enum HelpShareResult {
    case completed
    case cancelled
    case failed
    case fixtureRecorded
    case rejected

    var message: String {
        switch self {
        case .completed:
            "Share completed."
        case .cancelled:
            "Share cancelled. Nothing was sent by this app."
        case .failed:
            "The system could not complete sharing."
        case .fixtureRecorded:
            "Fixture share recorded locally. No system share activity was started."
        case .rejected:
            "Sharing was blocked because the guide address was not approved."
        }
    }

    var systemImage: String {
        switch self {
        case .completed: "checkmark.circle.fill"
        case .cancelled: "xmark.circle"
        case .failed: "exclamationmark.triangle.fill"
        case .fixtureRecorded, .rejected: "exclamationmark.shield.fill"
        }
    }

    var isFailure: Bool {
        switch self {
        case .failed, .rejected: true
        case .completed, .cancelled, .fixtureRecorded: false
        }
    }
}

@MainActor
private struct HelpActivityShareSheet: UIViewControllerRepresentable {
    let request: HelpShareRequest
    let onResult: @MainActor (HelpShareResult) -> Void

    func makeUIViewController(context _: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: [request.message, request.url],
            applicationActivities: nil
        )
        controller.completionWithItemsHandler = { _, completed, _, error in
            let result: HelpShareResult = if error != nil {
                .failed
            } else if completed {
                .completed
            } else {
                .cancelled
            }
            Task { @MainActor in
                onResult(result)
            }
        }
        return controller
    }

    func updateUIViewController(
        _: UIActivityViewController,
        context _: Context
    ) {}
}

@MainActor
private struct HelpKnowledgeCategorySection: View {
    @Environment(\.isSampleAccount) private var isSampleAccount
    @ObservedObject var viewModel: HelpKnowledgeViewModel

    var body: some View {
        AppSectionTitle(icon: "books.vertical.fill", text: "Browse Knowledge")
        ForEach(HelpKnowledgeCategory.allCases) { category in
            AppCard {
                Text(category.displayName)
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)

                ForEach(viewModel.articles(in: category)) { article in
                    HelpKnowledgeArticleRow(article: article)
                }

                if !isSampleAccount {
                    Divider()
                    HelpOfficialHandoffButton(destination: category.destination)
                }
            }
        }
    }
}

private struct HelpKnowledgeArticleRow: View {
    @Environment(\.isSampleAccount) private var isSampleAccount
    let article: HelpKnowledgeArticle

    var body: some View {
        if isSampleAccount {
            VStack(alignment: .leading, spacing: 3) {
                Text(article.title).font(.body.weight(.semibold))
                Text(article.summary).font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            HelpOfficialHandoffButton(destination: article.destination, detailOverride: article.summary)
        }
    }
}

private struct HelpKnowledgeResultsSection: View {
    let query: String
    let count: Int
    let articles: [HelpKnowledgeArticle]

    var body: some View {
        AppSectionTitle(icon: "text.magnifyingglass", text: "Search Results")
        AppCard {
            Text("Showing \(count) result\(count == 1 ? "" : "s") for “\(query)”")
                .font(.headline)
                .accessibilityIdentifier("help-search-result-summary")

            ForEach(articles) { article in
                Divider()
                Text(article.category.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HelpKnowledgeArticleRow(article: article)
            }
        }
        .accessibilityIdentifier("help-search-results")
    }
}

private struct HelpKnowledgeEmptySearchCard: View {
    @Environment(\.isSampleAccount) private var isSampleAccount
    let query: String

    var body: some View {
        AppSectionTitle(icon: "magnifyingglass", text: "Search Results")
        AppCard {
            ContentUnavailableView(
                "No results for “\(query)”",
                systemImage: "magnifyingglass",
                description: Text(
                    isSampleAccount
                        ? "Try a broader term."
                        : "Try a broader term or search the complete official Knowledge Guide."
                )
            )
            .accessibilityIdentifier("help-search-empty")
        }
    }
}

private struct HelpOfficialResourcesSection: View {
    var body: some View {
        AppSectionTitle(icon: "message.fill", text: "WaniKani Support")
        AppCard {
            HelpOfficialHandoffButton(destination: .support)
        }

        AppSectionTitle(icon: "waveform.path.ecg", text: "Service Status")
        AppCard {
            Text("Status is not cached here. These official browser pages show the current state and timestamp.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HelpOfficialHandoffButton(destination: .serviceStatus)
            Divider()
            HelpOfficialHandoffButton(destination: .incidentHistory)
            Divider()
            HelpOfficialHandoffButton(destination: .incidentFeed)
        }

        AppSectionTitle(icon: "link", text: "Knowledge Links")
        AppCard {
            HelpOfficialHandoffButton(destination: .knowledgeSource)
            Divider()
            HelpOfficialHandoffButton(destination: .knowledgeSocial)
            Divider()
            HelpOfficialHandoffButton(destination: .knowledgeFeed)
        }

        AppCard {
            Text("Official Knowledge attribution")
                .font(.headline)
            Text("WaniKani Knowledge is © Tofugu LLC. All rights reserved.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("help-knowledge-attribution")
    }
}

struct HelpOfficialHandoffButton: View {
    let destination: HelpOfficialDestination
    var detailOverride: String?
    private let systemActionPolicy: HelpSystemActionPolicy
    private let handoffRecorder: any HelpOfficialHandoffRecording

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isConfirming = false
    @State private var handoffState: HelpOfficialHandoffState = .idle
    @State private var fixtureRecordedDestination: HelpOfficialDestination?
    @State private var awaitsForegroundFocusRestore = false
    @AccessibilityFocusState private var originIsFocused: Bool

    init(
        destination: HelpOfficialDestination,
        detailOverride: String? = nil,
        systemActionPolicy: HelpSystemActionPolicy = .currentProcess,
        handoffRecorder: (any HelpOfficialHandoffRecording)? = nil
    ) {
        self.destination = destination
        self.detailOverride = detailOverride
        self.systemActionPolicy = systemActionPolicy
        self.handoffRecorder = handoffRecorder ?? HelpInMemoryHandoffRecorder()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                fixtureRecordedDestination = nil
                isConfirming = true
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: destination.systemImage)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(destination.title)
                            .font(.body.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(detailOverride ?? destination.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 8)
                    if handoffState.isOpening {
                        ProgressView()
                            .accessibilityLabel("Opening \(destination.title)")
                    } else {
                        Image(systemName: "arrow.up.right.square")
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Asks before opening an exact approved official destination in your default browser")
            .accessibilityValue(
                fixtureRecordedDestination == destination
                    ? "Fixture handoff recorded locally. No browser or external transport was started."
                    : "Ready"
            )
            .accessibilityIdentifier(destination.accessibilityIdentifier)
            .accessibilityFocused($originIsFocused)
            .disabled(handoffState.isOpening)

            if fixtureRecordedDestination == destination {
                Label(
                    "Fixture handoff recorded locally. No browser or external transport was started.",
                    systemImage: "checkmark.shield.fill"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("\(destination.accessibilityIdentifier)-fixture-recorded")
            }
        }
        .confirmationDialog(
            "Open \(destination.title)?",
            isPresented: $isConfirming,
            titleVisibility: .visible
        ) {
            Button("Continue in Browser") {
                openDestination()
            }
            Button("Cancel", role: .cancel) {
                handoffState = HelpOfficialHandoffFlow.cancel(
                    destination: destination,
                    currentState: handoffState
                )
                restoreOriginFocus()
            }
        } message: {
            Text("This opens your default browser. Your API token and app session are never shared.")
        }
        .alert(
            handoffState.failureTitle ?? "Couldn’t Open Destination",
            isPresented: Binding(
                get: { handoffState.isFailure },
                set: { _ in }
            )
        ) {
            Button("Retry") {
                openDestination()
            }
            .accessibilityIdentifier("\(destination.accessibilityIdentifier)-retry")
            Button("Cancel", role: .cancel) {
                handoffState = HelpOfficialHandoffFlow.cancel(
                    destination: destination,
                    currentState: handoffState
                )
                restoreOriginFocus()
            }
            .accessibilityIdentifier("\(destination.accessibilityIdentifier)-cancel")
        } message: {
            Text(handoffState.failureMessage ?? "The destination could not be opened.")
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active, awaitsForegroundFocusRestore else { return }
            awaitsForegroundFocusRestore = false
            restoreOriginFocus()
        }
    }

    private func openDestination() {
        let transition = HelpOfficialHandoffFlow.begin(
            destination: destination,
            currentState: handoffState,
            candidateURL: HelpOfficialLinkPolicy.url(for: destination)
        )
        handoffState = transition.state
        guard let url = transition.urlToOpen else { return }

        let request = HelpOfficialHandoffRequest(destination: destination, url: url)
        switch HelpOfficialHandoffBoundary.prepare(
            request: request,
            systemActionPolicy: systemActionPolicy,
            recorder: handoffRecorder
        ) {
        case .recordedInFixture:
            handoffState = HelpOfficialHandoffFlow.complete(
                destination: destination,
                accepted: true,
                currentState: handoffState
            )
            fixtureRecordedDestination = destination
            restoreOriginFocus()
        case .unavailableInFixture:
            completeFixtureFailure(.unavailable)
        case .requestOpen(let request):
            openURL(request.url) { accepted in
                Task { @MainActor in
                    handoffState = HelpOfficialHandoffFlow.complete(
                        destination: destination,
                        accepted: accepted,
                        currentState: handoffState
                    )
                    if accepted {
                        awaitsForegroundFocusRestore = true
                        restoreOriginFocus()
                    }
                }
            }
        case .rejected:
            completeFixtureFailure(.policyRejected)
        }
    }

    private func completeFixtureFailure(_ failure: HelpOfficialHandoffFailure) {
        Task { @MainActor in
            // Let a Retry action dismiss the existing alert while state is opening before
            // presenting the deterministic fixture failure again on the next run-loop turn.
            await Task.yield()
            handoffState = .failed(destination, failure)
        }
    }

    private func restoreOriginFocus() {
        Task { @MainActor in
            await Task.yield()
            originIsFocused = true
        }
    }
}

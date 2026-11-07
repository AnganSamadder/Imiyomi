import SwiftUI

@MainActor
struct OnboardingFlowView: View {
    private enum HeadingFocus: Hashable {
        case learningLoop
        case memorySystem
        case connectAccount
    }

    @StateObject private var viewModel: OnboardingFlowViewModel
    // Only stable guide steps are restored. Reading and disclosure state stay local.
    @State private var showsLearningLoop: Bool
    @State private var showsSuccessStories = false
    @State private var scrollRequest: AppScreenScrollRequest?
    @AccessibilityFocusState private var focusedHeading: HeadingFocus?
    @Environment(\.dismiss) private var dismiss

    private let onExit: (OnboardingFlowExit) -> Void

    init(
        entryPoint: OnboardingEntryPoint,
        progressStore: OnboardingProgressStoring,
        onExit: @escaping (OnboardingFlowExit) -> Void
    ) {
        _viewModel = StateObject(
            wrappedValue: OnboardingFlowViewModel(
                entryPoint: entryPoint,
                progressStore: progressStore
            )
        )
        _showsLearningLoop = State(initialValue: entryPoint == .settings)
        self.onExit = onExit
    }

    /// Compatibility entry for the existing Settings route.
    /// Root integration should inject its retained, account-independent store.
    init() {
        self.init(
            entryPoint: .settings,
            progressStore: InMemoryOnboardingProgressStore(),
            onExit: { _ in }
        )
    }

    var body: some View {
        AppScreen(
            title: currentContent.title,
            subtitle: currentContent.subtitle,
            headerTint: currentContent.tint,
            headerTrailingText: "Step \(viewModel.stepPosition) of \(viewModel.stepCount)",
            showsHeader: !showsWelcome,
            scrollRequest: scrollRequest
        ) {
            progress
            stepContent
            navigationControls
            if viewModel.currentStep == .learningLoop, showsLearningLoop {
                DisclosureGroup(isExpanded: $showsSuccessStories) {
                    successStoriesContent
                        .padding(.top, 12)
                } label: {
                    Text("Read member stories")
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("onboarding-success-stories-toggle")
            }
        }
        .navigationTitle("Getting Started")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.canSkip {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Skip") {
                        if let exit = viewModel.skip() {
                            handleExit(exit)
                        }
                    }
                    .accessibilityHint("Skips the introduction and continues to authentication")
                    .accessibilityIdentifier("onboarding-skip")
                }
            } else if viewModel.entryPoint == .settings,
                      viewModel.currentStep != .connectAccount {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        handleExit(viewModel.done())
                    }
                    .accessibilityHint("Closes the onboarding guide")
                    .accessibilityIdentifier("onboarding-settings-done")
                }
            }
        }
        .onChange(of: viewModel.currentStep, initial: true) { previousStep, step in
            if previousStep != step {
                if step == .learningLoop {
                    showsLearningLoop = true
                }
                scrollRequest = AppScreenScrollRequest(target: AppScreenScrollAnchor.contentTop)
            }
            focusedHeading = headingFocus(for: step)
        }
    }

    private var progress: some View {
        ProgressView(
            value: Double(viewModel.stepPosition),
            total: Double(viewModel.stepCount)
        )
        .tint(currentContent.tint)
        .accessibilityLabel("Onboarding progress")
        .accessibilityValue("Step \(viewModel.stepPosition) of \(viewModel.stepCount)")
        .accessibilityIdentifier("onboarding-progress")
    }

    @ViewBuilder
    private var stepContent: some View {
        switch viewModel.currentStep {
        case .learningLoop:
            learningLoopContent
        case .memorySystem:
            memorySystemContent
        case .connectAccount:
            connectAccountContent
        }
    }

    private var learningLoopContent: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing) {
            stepHeading(
                showsWelcome ? "Start studying with WaniKani" : "Build a Daily Learning Loop",
                icon: "arrow.triangle.2.circlepath",
                focus: .learningLoop
            )
            if showsWelcome {
                Text("Connect your WaniKani account to start studying, or take a quick look at lessons and reviews.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                learningLoopGuide
            }
        }
    }

    private var learningLoopGuide: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing) {
            AppCard {
                onboardingPoint(
                    icon: "book.pages.fill",
                    title: "Do available Lessons",
                    detail: "Learn radicals, kanji, and vocabulary in manageable groups."
                )
                onboardingPoint(
                    icon: "checkmark.bubble.fill",
                    title: "Complete Reviews",
                    detail: "Recall each item when WaniKani schedules it."
                )
                onboardingPoint(
                    icon: "calendar.badge.clock",
                    title: "Return for due work",
                    detail: "Come back when reviews are due. Short, regular sessions keep the learning cycle moving."
                )
            }
            Text("This native introduction summarizes WaniKani’s public Getting Started guide. Your lessons and reviews remain part of your existing WaniKani account.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var successStoriesContent: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing) {
            AppSectionTitle(icon: "person.3.fill", text: "Member Success Stories")
            Text("From Japanese residents to self-learners, WaniKani members use the same learning system to make reading progress.")
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("onboarding-success-stories-heading")

            ForEach(OnboardingFlowViewModel.successStories) { story in
                successStoryCard(story)
            }

            Text("These brief accounts paraphrase four member stories featured on WaniKani’s public website.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func successStoryCard(_ story: OnboardingSuccessStory) -> some View {
        AppCard {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: story.systemImage)
                    .font(.title2)
                    .foregroundStyle(currentContent.tint)
                    .frame(width: 32)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 8) {
                    Text(story.title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(story.summary)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(story.attribution)
                            .font(.subheadline.weight(.semibold))
                        Text(story.contextLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding-success-story-\(story.id)")
    }

    private var memorySystemContent: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing) {
            stepHeading(
                "Remember with Mnemonics and SRS",
                icon: "brain.head.profile",
                focus: .memorySystem
            )
            AppCard {
                onboardingPoint(
                    icon: "text.book.closed.fill",
                    title: "Use the story",
                    detail: "Mnemonics give each meaning and reading a memorable hook."
                )
                onboardingPoint(
                    icon: "clock.arrow.circlepath",
                    title: "Review at the right time",
                    detail: "The spaced repetition system schedules recall as your memory changes."
                )
                onboardingPoint(
                    icon: "chart.line.uptrend.xyaxis",
                    title: "Keep moving forward",
                    detail: "Correct reviews advance items; mistakes bring them back sooner."
                )
            }
            Text("The app preserves that learning priority while adapting navigation and controls for iPhone.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var connectAccountContent: some View {
        VStack(alignment: .leading, spacing: AppTheme.spacing) {
            stepHeading(
                "Connect Your Existing Account",
                icon: "person.crop.circle.badge.checkmark",
                focus: .connectAccount
            )
            AppCard {
                Text("This app connects to an existing WaniKani account with an API token. The WaniKani website continues to use its normal email and password sign-in—not this token field.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                Label("Treat the token like a password. It is a secret Bearer credential and must be sent only over HTTPS.", systemImage: "lock.shield.fill")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)

                Text("If WaniKani asks you to sign in, sign up, or recover your website account, finish that on the official site. Returning here keeps this step available.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            AppSectionTitle(icon: "person.badge.plus", text: "Need a WaniKani Account?")
            AppCard {
                HelpOfficialHandoffButton(destination: .publicSignup)
            }

            AppSectionTitle(icon: "safari.fill", text: "Official API Token Settings")
            AppCard {
                SecureExternalHandoffButton(destination: .apiTokens)
            }
        }
    }

    private var navigationControls: some View {
        VStack(spacing: 12) {
            if viewModel.canSkip {
                AppPrimaryButton(title: "Connect account", tint: currentContent.tint) {
                    if let exit = viewModel.connectAccount() {
                        handleExit(exit)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .accessibilityHint("Opens secure API token entry and skips the remaining guide")
                .accessibilityIdentifier("onboarding-connect-account")
            }

            if showsWelcome {
                Button {
                    showsLearningLoop = true
                    focusedHeading = .learningLoop
                } label: {
                    Text("Learn how study works")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows a short guide to lessons and reviews")
                .accessibilityIdentifier("onboarding-learn-study")
            } else {
                AppPrimaryButton(title: viewModel.primaryActionTitle, tint: currentContent.tint) {
                    if let exit = viewModel.performPrimaryAction() {
                        handleExit(exit)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .accessibilityHint(primaryActionHint)
                .accessibilityIdentifier("onboarding-primary-action")
            }

            if viewModel.canGoBack {
                Button {
                    viewModel.goBack()
                } label: {
                    Label("Back", systemImage: "chevron.backward")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Returns to the previous onboarding step")
                .accessibilityIdentifier("onboarding-back")
            }
        }
    }

    private var showsWelcome: Bool {
        viewModel.entryPoint == .firstLaunch
            && viewModel.currentStep == .learningLoop
            && !showsLearningLoop
    }

    private var primaryActionHint: String {
        if viewModel.currentStep == .connectAccount {
            return viewModel.entryPoint == .firstLaunch
                ? "Finishes the introduction and continues to authentication"
                : "Closes the onboarding guide"
        }
        return "Continues to the next onboarding step"
    }

    private func handleExit(_ exit: OnboardingFlowExit) {
        onExit(exit)
        if viewModel.entryPoint == .settings {
            dismiss()
        }
    }

    @ViewBuilder
    private func stepHeading(
        _ title: String,
        icon: String,
        focus: HeadingFocus? = nil
    ) -> some View {
        let heading = Label(title, systemImage: icon)
            .font(.title2.bold())
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("onboarding-step-heading")

        if let focus {
            heading.accessibilityFocused($focusedHeading, equals: focus)
        } else {
            heading
        }
    }

    private func headingFocus(for step: OnboardingStep) -> HeadingFocus {
        switch step {
        case .learningLoop:
            .learningLoop
        case .memorySystem:
            .memorySystem
        case .connectAccount:
            .connectAccount
        }
    }

    private func onboardingPoint(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(currentContent.tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var currentContent: OnboardingStepContent {
        switch viewModel.currentStep {
        case .learningLoop:
            return OnboardingStepContent(
                title: "How WaniKani Works",
                subtitle: "Lessons, Reviews, every day",
                tint: .blue
            )
        case .memorySystem:
            return OnboardingStepContent(
                title: "Make It Stick",
                subtitle: "Mnemonics plus spaced repetition",
                tint: .purple
            )
        case .connectAccount:
            return OnboardingStepContent(
                title: "Connect WaniKani",
                subtitle: "Use an API token from your account",
                tint: .pink
            )
        }
    }
}

private struct OnboardingStepContent {
    let title: String
    let subtitle: String
    let tint: Color
}

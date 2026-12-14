import SwiftUI

@MainActor
struct OnboardingFlowView: View {
    private enum HeadingFocus: Hashable {
        case learningLoop
        case memorySystem
        case connectAccount
    }

    @StateObject private var viewModel: OnboardingFlowViewModel
    // Only stable guide steps are restored. The welcome and guide share the first step.
    @State private var showsLearningLoop: Bool
    @State private var showsSample = false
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
                    .accessibilityHint("Skips the guide and opens API token entry")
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
                showsWelcome ? "Imiyomi" : "Build a Daily Learning Loop",
                icon: "arrow.triangle.2.circlepath",
                focus: .learningLoop
            )
            if showsWelcome {
                Text("Unofficial WaniKani client")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Connect your existing WaniKani account to study online.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                learningLoopGuide
            }
        }
    }

    private var learningLoopGuide: some View {
        AppCard {
            onboardingPoint(
                icon: "book.pages.fill",
                title: "Start a lesson",
                detail: "Learn radicals, kanji and vocabulary in small groups."
            )
            onboardingPoint(
                icon: "checkmark.bubble.fill",
                title: "Take the quiz",
                detail: "Items you pass move into your review queue."
            )
            onboardingPoint(
                icon: "calendar.badge.clock",
                title: "Come back for reviews",
                detail: "Recall each item when WaniKani schedules it."
            )
        }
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
                    detail: "Correct answers move items ahead. Mistakes bring them back sooner."
                )
            }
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
                ImiyomiTokenGuidance()
                Divider()
                SecureExternalHandoffButton(destination: .apiTokens)
                Text("If WaniKani asks you to sign in, do that on its website. Then return here with your token.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                privacyLink
            }

            AppSectionTitle(icon: "person.badge.plus", text: "Need a WaniKani Account?")
            AppCard {
                HelpOfficialHandoffButton(destination: .publicSignup)
            }
        }
    }

    private func welcomeActionLabel(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
    }

    private var privacyLink: some View {
        NavigationLink {
            ImiyomiPrivacyView()
        } label: {
            Text("Privacy")
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
        .accessibilityIdentifier("onboarding-privacy")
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
                    scrollRequest = AppScreenScrollRequest(target: AppScreenScrollAnchor.contentTop)
                    focusedHeading = .learningLoop
                } label: {
                    welcomeActionLabel("Learn how study works")
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows a short guide to lessons and reviews")
                .accessibilityIdentifier("onboarding-learn-study")

                Button {
                    showsSample = true
                } label: {
                    welcomeActionLabel("Try a sample")
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens a practice session without connecting your account")
                .accessibilityIdentifier("onboarding-sample")
                .sheet(isPresented: $showsSample) {
                    ImiyomiSampleView()
                }

                privacyLink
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
                ? "Finishes the guide and opens API token entry"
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

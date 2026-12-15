import SwiftUI
import WaniKaniCore

extension EnvironmentValues {
    @Entry var isSampleAccount = false
}

/// A sample starts at Today. Exiting and opening it again constructs an independent account.
@MainActor
final class SampleAccountSession: Identifiable {
    let id = UUID()
    let container: SampleAccountContainer
    let authentication = AppAuthenticationSession.sampleAccount()
    let onboarding = InMemoryOnboardingProgressStore()
    let navigation: SubjectNavigationRestorationCoordinator
    let activation: SubjectNavigationActivation?
    let effects: RootReviewAccountEffectCoordinator
    let theme: ThemeController

    init(colorTheme: AppColorTheme) {
        let container = SampleAccountContainer()
        self.container = container
        theme = ThemeController.sampleAccount(colorTheme: colorTheme)
        let navigation = SubjectNavigationRestorationCoordinator(store: InMemorySubjectNavigationRestorationStore())
        self.navigation = navigation
        activation = navigation.activate(accountScope: id.uuidString)
        effects = RootReviewAccountEffectCoordinator(container: container)
        effects.activateAccount(revision: authentication.accountRevision)
    }

    func close() async {
        container.close()
        navigation.clearActiveAccount()
        await effects.cancelAndClearAccountScope()
    }
}

@MainActor
struct SampleAccountView: View {
    let session: SampleAccountSession
    @ObservedObject private var theme: ThemeController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var parentScheme
    @State private var showingGuide = false
    @State private var exiting = false
    @State private var notice: String?

    init(session: SampleAccountSession) {
        self.session = session
        theme = session.theme
    }

    var body: some View {
        VStack(spacing: 0) {
            sampleHeader
            Divider()
            RootAppFlowView(
                container: session.container,
                // Read the sample's latest study preferences when a queue is first opened.
                shouldPrefetchQueues: false,
                themeController: theme,
                authSession: session.authentication,
                tokenValidator: SampleAccountTransport(),
                onboardingProgressStore: session.onboarding,
                subjectNavigationCoordinator: session.navigation,
                subjectNavigationActivation: session.activation,
                subjectNavigationCandidates: session.container.subjectNavigationCandidates,
                onSubjectNavigationFailure: { notice = $0 },
                reviewEffectCoordinator: session.effects,
                onSignOut: exit
            )
        }
        .disabled(exiting)
        .interactiveDismissDisabled()
        .sheet(isPresented: $showingGuide) {
            SampleAccountGuide()
        }
        .alert("Sample account", isPresented: Binding(
            get: { notice != nil },
            set: { if !$0 { notice = nil } }
        )) {
            Button("OK") { notice = nil }
        } message: {
            Text(notice ?? "")
        }
        .environment(\.isSampleAccount, true)
        .environment(\.appColorTheme, theme.colorTheme)
        .environment(\.colorScheme, theme.preferredColorScheme ?? parentScheme)
        .preferredColorScheme(theme.preferredColorScheme)
        .environment(\.secureExternalHandoffURLResolver, { _ in nil })
        .environment(\.openURL, OpenURLAction { _ in
            notice = "Links to other apps and websites stay closed in the sample."
            return .handled
        })
    }

    private var sampleHeader: some View {
        HStack {
            Button {
                showingGuide = true
            } label: {
                Label("Sample account", systemImage: "info.circle")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
            }
            .accessibilityHint("Shows the sample answers and explains what stays on this device")
            .accessibilityIdentifier("sample-account-guide")
            Spacer(minLength: 8)
            Button("Exit", action: exit)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Exit sample")
                .accessibilityHint("Discards the sample session and returns to the one-word exercise")
                .accessibilityIdentifier("sample-account-exit")
        }
        .buttonStyle(.plain)
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal)
        .background(.bar)
    }

    private func exit() {
        guard !exiting else { return }
        exiting = true
        Task {
            await session.close()
            dismiss()
        }
    }
}

private struct SampleAccountGuide: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppAppearance private var appearance

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("This sample uses fictional data. You can study, edit notes and try different settings.")
                    Text("Your sample work stays on this iPhone and resets when you exit.")
                }
                Section {
                    Text(japanese: "山   mountain   やま (yama)")
                    Text("Open Reviews. Type the meaning or reading shown above when prompted.")
                } header: {
                    Text("Try a review").foregroundStyle(Color(uiColor: .label))
                }
                Section {
                    Text(japanese: "川   river   かわ (kawa)")
                    Text("Open Lessons. Study the word, then answer the quiz.")
                } header: {
                    Text("Try a lesson").foregroundStyle(Color(uiColor: .label))
                }
                Section {
                    Text("Search for mountain on Today, check Progress or choose a theme in Settings.")
                    Text("Community has a fictional discussion about 山.")
                    Text("Account connections, audio, external links and reminders are off in the sample.")
                } header: {
                    Text("Explore").foregroundStyle(Color(uiColor: .label))
                }
            }
            .navigationTitle("Sample account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(appearance.screenBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            .toolbar {
                LegibleToolbarAction(
                    title: "Done", placement: .topBarTrailing, background: appearance.screenBackground,
                    id: "sample-account-guide-done", hint: "Returns to the sample account"
                ) { dismiss() }
            }
        }
    }
}

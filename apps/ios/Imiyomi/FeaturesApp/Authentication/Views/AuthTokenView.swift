import SwiftUI
import WaniKaniCore

@MainActor
struct AuthTokenView: View {
    private enum Session {
        case account(AuthenticationManager, AuthenticationSignInCoordinator)
        case native(AppAuthenticationSession, any APITokenValidating)
    }

    private let session: Session
    private let focusTokenFieldOnAppear: Bool

    init(authentication: AuthenticationManager, coordinator: AuthenticationSignInCoordinator) {
        session = .account(authentication, coordinator)
        focusTokenFieldOnAppear = false
    }

    init(authSession: AppAuthenticationSession, tokenValidator: any APITokenValidating,
         focusTokenFieldOnAppear: Bool = false) {
        session = .native(authSession, tokenValidator)
        self.focusTokenFieldOnAppear = focusTokenFieldOnAppear
    }

    var body: some View {
        switch session {
        case let .account(authentication, coordinator):
            AccountAuthenticationForm(authentication: authentication, coordinator: coordinator)
        case let .native(authentication, validator):
            NativeAuthenticationForm(authentication: authentication, validator: validator,
                                     focusTokenFieldOnAppear: focusTokenFieldOnAppear)
        }
    }
}

@MainActor
private struct AccountAuthenticationForm: View {
    @ObservedObject var authentication: AuthenticationManager
    @ObservedObject var coordinator: AuthenticationSignInCoordinator

    var body: some View {
        AuthTokenForm(isAuthenticated: authentication.isAuthenticated, coordinator: coordinator)
    }
}

@MainActor
private struct NativeAuthenticationForm: View {
    @ObservedObject var authentication: AppAuthenticationSession
    let validator: any APITokenValidating
    let focusTokenFieldOnAppear: Bool

    var body: some View {
        AuthTokenForm(isAuthenticated: authentication.isAuthenticated,
                      coordinator: authentication.signInCoordinator(validator: validator),
                      focusTokenFieldOnAppear: focusTokenFieldOnAppear,
                      transactionBoundary: authentication.performAccountTransition,
                      nativeSession: authentication)
    }
}

@MainActor
private struct AuthTokenForm: View {
    @AppAppearance private var appearance
    let isAuthenticated: Bool
    @ObservedObject var coordinator: AuthenticationSignInCoordinator
    var focusTokenFieldOnAppear = false
    var transactionBoundary: AuthenticationSignInCoordinator.LocalTransactionBoundary = { $0() }
    var nativeSession: AppAuthenticationSession?
    private enum Operation { case connect, replace, retry, signOut }
    @State private var requestedOperation = Operation.connect
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appColorTheme) private var colorTheme
    @State private var submissionRequestID: UUID?
    @State private var confirmsReplacement = false
    @State private var showsSample = false
    @State private var sampleAccount: SampleAccountSession?
    @FocusState private var isTokenFieldFocused: Bool
    @AccessibilityFocusState private var isTokenFieldAccessibilityFocused: Bool
    @AccessibilityFocusState private var isErrorFocused: Bool
    @AccessibilityFocusState private var isRecoveryFocused: Bool

    var body: some View {
        AppScreen(title: "Imiyomi", subtitle: "Unofficial WaniKani client") {
            if nativeSession?.needsAccountRecovery == true {
                Text("You’re still signed in with your previous token. Some local data may already have been cleared.")
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("authentication-connected")
            } else {
                tokenEntry
            }
            recoveryActions
            if nativeSession?.needsAccountRecovery != true { guidance }
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(appearance.screenBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .fullScreenCover(item: $sampleAccount) { session in
            SampleAccountView(session: session)
        }
        .alert("Replace this API token?", isPresented: $confirmsReplacement) {
            Button("Replace Token and Clear Data", role: .destructive) {
                requestLocalTransaction(.replace)
            }
            Button("Cancel", role: .cancel) {
                coordinator.cancelVerification()
            }
        } message: {
            Text("""
                Imiyomi will remove the current token and local account history, then sync again. This \
                also applies to a new token for the same account. Your app preferences and progress on \
                WaniKani stay intact.
                """)
        }
        .task(id: submissionRequestID) {
            guard let requestID = submissionRequestID else { return }
            switch requestedOperation {
            case .connect: _ = await coordinator.submit(using: transactionBoundary)
            case .replace: _ = await coordinator.confirmReplacement(using: transactionBoundary)
            case .retry: _ = await coordinator.retryTransaction(using: transactionBoundary)
            case .signOut: _ = await coordinator.signOut(using: transactionBoundary)
            }
            guard !Task.isCancelled, submissionRequestID == requestID else { return }
            submissionRequestID = nil
            confirmsReplacement = coordinator.needsReplacementConfirmation
            focusResult()
        }
        .onDisappear {
            submissionRequestID = nil
            confirmsReplacement = false
            if let nativeSession {
                nativeSession.authenticationFormDidDisappear()
            } else {
                coordinator.dismiss()
            }
        }
        .onAppear {
            if nativeSession?.needsAccountRecovery == true {
                isRecoveryFocused = true
            } else if focusTokenFieldOnAppear && !showsSample && sampleAccount == nil {
                focusTokenField()
            }
        }
    }

    @ViewBuilder private var tokenEntry: some View {
        if isAuthenticated {
            AppSectionTitle(icon: "checkmark.shield.fill", text: "Current Session")
            AppCard {
                HStack(alignment: .top) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AppTheme.successText(for: colorScheme))
                        .accessibilityHidden(true)
                    Text("You are already signed in.")
                        .font(.headline)
                        .foregroundStyle(AppTheme.successText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("authentication-connected")
                }
                Text("You can stay signed in, replace the token below, or sign out.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                ConfirmedSignOutButton(accessibilityIdentifier: "authentication-sign-out") {
                    requestLocalTransaction(.signOut)
                }
                    .disabled(submissionRequestID != nil || coordinator.isSubmitting)
            }
        }
        AppSectionTitle(icon: "lock.fill", text: isAuthenticated ? "Replace API Token" : "API Token")
        AppCard {
            Text("Enter your WaniKani API token")
                .font(.subheadline)
                .foregroundStyle(.primary)
            Text("""
                Use a v2 token from WaniKani Settings. A read-only token lets you browse. Lessons, \
                reviews and edits can change your WaniKani account.
                """)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
            if offersSample {
                Text("Enter **\(AuthenticationTokenDraftState.sampleKey)** to try a fictional account. Progress resets on exit.")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("authentication-sample-key")
            }
            SecureField("API token", text: Binding(
                get: { coordinator.draft.token },
                set: {
                    coordinator.replaceToken(with: $0)
                    isErrorFocused = false
                }
            ))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .disabled(coordinator.isSubmitting || submissionRequestID != nil)
            .submitLabel(.go)
            .focused($isTokenFieldFocused)
            .accessibilityFocused($isTokenFieldAccessibilityFocused)
            .accessibilityLabel("WaniKani API token")
            .accessibilityIdentifier("wanikani-api-token-field")
            .onSubmit(requestSubmission)
            .padding(12)
            .background(Color(.tertiarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if let message = coordinator.failureMessage(at: context.date) {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("authentication-error")
                        .accessibilityFocused($isErrorFocused)
                }
                if coordinator.isSubmitting || coordinator.failureMessage(at: context.date) != nil {
                    Button {
                        submissionRequestID = nil
                        coordinator.cancelVerification()
                        focusTokenField()
                    } label: {
                        Text("Cancel")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("authentication-verification-cancel")
                    .accessibilityHint("Cancels verification and clears the credential draft.")
                }
                if coordinator.isSubmitting { ProgressView() }
                AppPrimaryButton(
                    title: opensSample && coordinator.allowsSubmission(at: context.date)
                        ? "Open sample account" : coordinator.actionTitle(at: context.date),
                    action: requestSubmission
                )
                .disabled(submissionRequestID != nil || !coordinator.allowsSubmission(at: context.date))
                .accessibilityIdentifier("authentication-continue")
            }
            .buttonStyle(.borderless)
            if coordinator.blockedBySavedWork {
                SavedWorkGuidance()
                if !isAuthenticated {
                    ConfirmedSignOutButton(accessibilityIdentifier: "authentication-clear-residual-work") {
                        requestLocalTransaction(.signOut)
                    }
                }
            }
            Divider()
            SecureExternalHandoffButton(destination: .apiTokens)
                .disabled(submissionRequestID != nil || coordinator.isSubmitting)
        }
    }

    @ViewBuilder private var recoveryActions: some View {
        if let recovery = coordinator.recoveryPresentation {
            AppSectionTitle(icon: "exclamationmark.triangle.fill", text: "Account Change Needs Attention")
            AppCard {
                Label(recovery.title, systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundStyle(AppTheme.errorText(for: colorScheme))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isRecoveryFocused)
                    .accessibilityIdentifier("authentication-transaction-error")
                Text(recovery.message)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
                AppPrimaryButton(title: recovery.retryTitle) {
                    requestLocalTransaction(.retry)
                }
                .disabled(submissionRequestID != nil)
                .accessibilityIdentifier("authentication-transaction-retry")
                .accessibilityHint("Retries the same account change without displaying your credential.")
                Button("Cancel") {
                    submissionRequestID = nil
                    if let nativeSession, nativeSession.needsAccountRecovery {
                        nativeSession.cancelAccountRecovery()
                    } else {
                        coordinator.cancelRecovery()
                        if recovery.operation == .login { focusTokenField() }
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("authentication-transaction-cancel")
                .accessibilityHint("Discards this retry. Cleanup already completed is not undone.")
            }
        }
    }

    private var guidance: some View {
        AppCard {
            DisclosureGroup("Token permissions") {
                ImiyomiTokenGuidance()
                    .padding(.top, 8)
            }
            .accessibilityIdentifier("authentication-token-permissions")
            if offersSample {
                Divider()
                Button("Try a sample") {
                    isTokenFieldFocused = false
                    showsSample = true
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier("authentication-sample")
                .sheet(isPresented: $showsSample) { ImiyomiSampleView() }
            }
            Divider()
            NavigationLink("Privacy") { ImiyomiPrivacyView() }
                .frame(minHeight: 44)
                .accessibilityIdentifier("authentication-privacy")
        }
        .disabled(submissionRequestID != nil || coordinator.isSubmitting)
    }
}

extension AuthTokenForm {
    private var offersSample: Bool {
        !isAuthenticated && coordinator.recoveryPresentation == nil
    }

    private var opensSample: Bool {
        offersSample && coordinator.draft.isSampleKey
    }

    private func requestSubmission() {
        guard submissionRequestID == nil, sampleAccount == nil, coordinator.allowsSubmission(at: Date()) else { return }
        isTokenFieldFocused = false
        isTokenFieldAccessibilityFocused = false
        isErrorFocused = false
        isRecoveryFocused = false
        if opensSample {
            coordinator.cancelVerification()
            sampleAccount = SampleAccountSession(colorTheme: colorTheme)
            return
        }
        requestedOperation = .connect
        submissionRequestID = UUID()
    }

    private func requestLocalTransaction(_ operation: Operation) {
        guard submissionRequestID == nil else { return }
        isTokenFieldFocused = false
        requestedOperation = operation
        submissionRequestID = UUID()
    }

    private func focusResult() {
        isErrorFocused = coordinator.draft.verificationError != nil
        isRecoveryFocused = coordinator.recoveryPresentation != nil
    }

    private func focusTokenField() {
        isErrorFocused = false
        isRecoveryFocused = false
        isTokenFieldFocused = true
        isTokenFieldAccessibilityFocused = true
    }
}

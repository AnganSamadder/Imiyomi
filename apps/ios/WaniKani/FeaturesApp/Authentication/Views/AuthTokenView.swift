import SwiftUI
import WaniKaniCore

@MainActor
struct AuthTokenView: View {
    @ObservedObject var authentication: AuthenticationManager
    @ObservedObject var coordinator: AuthenticationSignInCoordinator
    @State private var submissionRequestID: UUID?
    @State private var confirmsSignOut = false
    @FocusState private var isTokenFieldFocused: Bool
    @AccessibilityFocusState private var isTokenFieldAccessibilityFocused: Bool
    @AccessibilityFocusState private var isErrorFocused: Bool
    @AccessibilityFocusState private var isRecoveryFocused: Bool

    var body: some View {
        Form {
            if authentication.isAuthenticated {
                Section("Current Session") {
                    HStack(alignment: .top) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                        Text("You are already signed in.")
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("authentication-connected")
                    }
                    Text("You can stay signed in, replace the token below, or sign out.")
                    Button("Sign Out", role: .destructive) { confirmsSignOut = true }
                        .accessibilityIdentifier("authentication-sign-out")
                }
            }
            Section(authentication.isAuthenticated ? "Replace API Token" : "API Token") {
                Text("Enter your WaniKani API token")
                SecureField("wk_xxxxxxxxx", text: Binding(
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
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if let message = coordinator.failureMessage(at: context.date) {
                        Text(message)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("authentication-error")
                            .accessibilityFocused($isErrorFocused)
                        Button {
                            submissionRequestID = nil
                            coordinator.cancelVerification()
                            focusTokenField()
                        } label: {
                            Text("Cancel")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("authentication-verification-cancel")
                        .accessibilityHint("Clears the failed credential draft.")
                    }
                    Button(action: requestSubmission) {
                        HStack {
                            if coordinator.isSubmitting { ProgressView() }
                            Text(coordinator.actionTitle(at: context.date))
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .disabled(submissionRequestID != nil || !coordinator.allowsSubmission(at: context.date))
                    .accessibilityIdentifier("authentication-continue")
                }
                .buttonStyle(.borderless)
            }
            if let recovery = coordinator.recoveryPresentation {
                Section("Account Change Needs Attention") {
                    Label(recovery.title, systemImage: "exclamationmark.triangle.fill")
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($isRecoveryFocused)
                        .accessibilityIdentifier("authentication-transaction-error")
                    Text(recovery.message)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(recovery.retryTitle) {
                        _ = coordinator.retryTransaction()
                        focusResult()
                    }
                    .accessibilityIdentifier("authentication-transaction-retry")
                    .accessibilityHint("Retries the same account change without displaying your credential.")
                    Button("Cancel") {
                        coordinator.cancelRecovery()
                        if recovery.operation == .login { focusTokenField() }
                    }
                    .accessibilityIdentifier("authentication-transaction-cancel")
                    .accessibilityHint("Discards this retry. Cleanup already completed is not undone.")
                }
            }
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Sign out of WaniKani?", isPresented: $confirmsSignOut) {
            Button("Sign Out and Remove Token", role: .destructive) {
                submissionRequestID = nil
                _ = coordinator.signOut()
                focusResult()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the saved API token and cancels pending token verification on this iPhone.")
        }
        .task(id: submissionRequestID) {
            guard let requestID = submissionRequestID else { return }
            _ = await coordinator.submit()
            guard !Task.isCancelled, submissionRequestID == requestID else { return }
            submissionRequestID = nil
            focusResult()
        }
        .onDisappear {
            submissionRequestID = nil
            coordinator.dismiss()
        }
    }

    private func requestSubmission() {
        guard submissionRequestID == nil, coordinator.allowsSubmission(at: Date()) else { return }
        isTokenFieldFocused = false
        isTokenFieldAccessibilityFocused = false
        isErrorFocused = false
        isRecoveryFocused = false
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

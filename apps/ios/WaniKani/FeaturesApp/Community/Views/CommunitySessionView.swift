import SwiftUI

struct CommunitySessionView: View {
    @ObservedObject var viewModel: CommunitySessionViewModel

    let onAuthorizationBoundary: (CommunityAuthorizationBoundaryIntent) -> Void
    let onRevocationBoundary: (CommunityRevocationBoundaryIntent) -> Void

    @State private var showsAuthorizationConfirmation = false
    @State private var showsLocalSignOutConfirmation = false
    @State private var showsRevocationConfirmation = false

    var body: some View {
        AppScreen(title: "Community Session", subtitle: "Separate, least-privilege authorization") {
            AppCard {
                Label("Community authorization is separate", systemImage: "person.badge.shield.checkmark")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Your WaniKani API token is never sent to the Community. Public discussions remain available while signed out.")
                    .font(.body)
                Text("This screen never displays, copies, or logs a Community credential.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            stateContent
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if viewModel.state == .idle {
                await viewModel.load()
            }
        }
        .alert("Continue to Official Community Authorization?", isPresented: $showsAuthorizationConfirmation) {
            Button("Continue to Authorization Review") {
                if let intent = viewModel.prepareAuthorizationBoundary() {
                    onAuthorizationBoundary(intent)
                }
            }
            Button("Cancel", role: .cancel) {
                viewModel.cancelAuthorizationBoundary()
            }
        } message: {
            Text("You will review the exact read and write scopes before any authorization is granted. The app will return unchanged if you cancel.")
        }
        .alert("Sign Out on This Device?", isPresented: $showsLocalSignOutConfirmation) {
            Button("Sign Out on This Device", role: .destructive) {
                Task { await viewModel.signOutOnDevice() }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This removes the local Community credential. It does not revoke authorization on other devices.")
        }
        .alert("Review Full Community Revocation?", isPresented: $showsRevocationConfirmation) {
            Button("Continue to Revocation Review", role: .destructive) {
                onRevocationBoundary(.revokeEverywhere)
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Full revocation is a separate server action. You will review it again before the app sends anything.")
        }
    }

    @ViewBuilder
    private var stateContent: some View {
        switch viewModel.state {
        case .idle, .checking:
            AppCard {
                ProgressView("Checking Community session…")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("community-session-checking")
            }
        case .signedOut:
            sessionStatusCard(
                title: "Signed Out of Community",
                message: "Browsing public topics and search does not require authorization.",
                icon: "person.crop.circle.badge.xmark"
            )
            authorizationCard
        case .authorizationPending:
            sessionStatusCard(
                title: "Authorization Not Completed",
                message: "No Community credential has been accepted yet. Continue only when you are ready to review the official authorization screen.",
                icon: "hourglass"
            )
            AppCard {
                Button("Resume Authorization Review") {
                    showsAuthorizationConfirmation = true
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity, minHeight: 44)
                Button("Cancel Authorization") {
                    viewModel.cancelAuthorizationBoundary()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
        case .authorized:
            sessionStatusCard(
                title: "Community Authorization Active",
                message: "Authenticated Community actions are available only when the current screen and server permissions allow them.",
                icon: "checkmark.shield.fill"
            )
            AppCard {
                Button("Sign Out on This Device", role: .destructive) {
                    showsLocalSignOutConfirmation = true
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: 44)
                Button("Review Full Revocation…", role: .destructive) {
                    showsRevocationConfirmation = true
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
        case .expired:
            invalidSessionContent(
                title: "Community Authorization Expired",
                message: "The stored authorization is no longer valid. Reauthorize to use account actions."
            )
        case .revoked:
            invalidSessionContent(
                title: "Community Authorization Revoked",
                message: "The Community no longer accepts this authorization. Reauthorize only if you want account actions again."
            )
        case .permissionDenied:
            invalidSessionContent(
                title: "Community Permission Changed",
                message: "The current authorization does not permit this action. Public browsing remains available."
            )
        case .clearing:
            AppCard {
                ProgressView(clearProgressTitle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("community-session-clearing")
            }
        case .secureLoadFailed:
            recoveryCard(
                title: "Couldn’t Read Community Session",
                message: "The secure session store could not be read. No account action is available until this check succeeds.",
                retryTitle: "Retry Session Check",
                retry: { await viewModel.load() }
            )
        case .secureClearFailed:
            secureClearRecoveryCard
        }
    }

    private var clearProgressTitle: String {
        switch viewModel.clearOperation {
        case .accountData:
            "Clearing Community account data…"
        case .localSignOut, .none:
            "Removing the local Community session…"
        }
    }

    @ViewBuilder
    private var secureClearRecoveryCard: some View {
        switch viewModel.clearOperation {
        case .accountData:
            recoveryCard(
                title: "Couldn’t Clear Community Account Data",
                message: "Community account data may still be present. The app will not claim that the account was cleared.",
                retryTitle: "Retry Account Clear",
                retry: { await viewModel.retrySecureClear() }
            )
        case .localSignOut, .none:
            recoveryCard(
                title: "Couldn’t Remove Community Session",
                message: "The local credential may still be present. The app will not claim that you are signed out.",
                retryTitle: "Retry Local Sign Out",
                retry: { await viewModel.retrySecureClear() }
            )
        }
    }

    private var authorizationCard: some View {
        AppCard {
            Text("Requested access")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(CommunityAuthorizationScope.allCases, id: \.self) { scope in
                Label(scope.explanation, systemImage: scope == .read ? "eye" : "square.and.pencil")
                    .font(.subheadline)
            }
            Button("Review Community Authorization") {
                showsAuthorizationConfirmation = true
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityHint("Opens a confirmation before the official Community authorization boundary")
            .accessibilityIdentifier("community-session-authorize")
        }
    }

    private func invalidSessionContent(title: String, message: String) -> some View {
        Group {
            sessionStatusCard(title: title, message: message, icon: "exclamationmark.shield.fill")
            authorizationCard
            AppCard {
                Button("Clear Stored Community Session", role: .destructive) {
                    showsLocalSignOutConfirmation = true
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
    }

    private func sessionStatusCard(title: String, message: String, icon: String) -> some View {
        AppCard {
            Label(title, systemImage: icon)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.body)
            Text("Official destination: community.wanikani.com")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityIdentifier("community-session-status")
    }

    private func recoveryCard(
        title: String,
        message: String,
        retryTitle: String,
        retry: @escaping () async -> Void
    ) -> some View {
        AppCard {
            Label(title, systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.body)
            Button(retryTitle) {
                Task { await retry() }
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityIdentifier("community-session-recovery")
    }
}

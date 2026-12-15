import SwiftUI

struct CommunitySessionView: View {
    @ObservedObject var viewModel: CommunitySessionViewModel

    let onAuthorizationBoundary: (CommunityAuthorizationBoundaryIntent) -> Void
    let onRevocationBoundary: (CommunityRevocationBoundaryIntent) -> Void

    @State private var showsAuthorizationConfirmation = false
    @State private var showsLocalSignOutConfirmation = false
    @State private var showsRevocationConfirmation = false

    var body: some View {
        AppScreen(title: "Community Session", subtitle: "Public reading and website participation") {
            AppCard {
                Label("Community authorization is separate", systemImage: "person.crop.circle")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Your WaniKani API token is never sent to the Community. Public discussions remain available while signed out.")
                    .font(.body)
                Text("This screen never displays, copies, or logs a Community credential.")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }

            if viewModel.boundaryAvailability == .unavailable {
                CommunityReadOnlyParticipationCard(accessibilityIdentifier: "community-session-reader-notice")
            }
            stateContent
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if viewModel.state == .idle {
                await viewModel.load()
            }
        }
        .alert("Review Local Authorization Fixture?", isPresented: $showsAuthorizationConfirmation) {
            Button("Record Fixture Review") {
                if let intent = viewModel.prepareAuthorizationBoundary() {
                    onAuthorizationBoundary(intent)
                }
            }
            Button("Cancel", role: .cancel) {
                viewModel.cancelAuthorizationBoundary()
            }
        } message: {
            Text("This records a local fixture review only. No official authorization screen opens and no permission is granted.")
        }
        .alert("Sign Out on This Device?", isPresented: $showsLocalSignOutConfirmation) {
            Button("Sign Out on This Device", role: .destructive) {
                Task { await viewModel.signOutOnDevice() }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This removes the local Community credential. It does not revoke authorization on other devices.")
        }
        .alert("Review Local Revocation Fixture?", isPresented: $showsRevocationConfirmation) {
            Button("Record Fixture Review") {
                if let intent = viewModel.prepareRevocationBoundary() {
                    onRevocationBoundary(intent)
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This records a local fixture review only. No credential is removed and no server revocation is sent.")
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
                title: "Local Authorization Review Only",
                message: "This fixture review has not granted authorization or changed the stored credential. Live authorization remains unavailable.",
                icon: "hourglass"
            )
            AppCard {
                Button("Review Fixture Again") {
                    showsAuthorizationConfirmation = true
                }
                .appProminentButtonStyle()
                .frame(maxWidth: .infinity, minHeight: 44)
                Button("Cancel Fixture Review") {
                    viewModel.cancelAuthorizationBoundary()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
        case .authorizationUnavailable:
            unavailableBoundaryContent(
                title: "Community Authorization Setup Unavailable",
                message: "Native Community authorization is not implemented yet. No official handoff has started and no permission has been granted. You can still browse public discussions."
            )
        case .revocationUnavailable:
            unavailableBoundaryContent(
                title: "Server Revocation Unavailable",
                message: "In-app Community revocation is not implemented yet. No server request has been sent. Removing a stored credential on this device does not revoke it elsewhere."
            )
        case .credentialStored:
            sessionStatusCard(
                title: "Community Credential Stored",
                message: "Authorization has not been verified. A stored credential does not enable Community account actions.",
                icon: "lock.fill"
            )
            AppCard {
                Button("Sign Out on This Device", role: .destructive) {
                    showsLocalSignOutConfirmation = true
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: 44)
                if viewModel.boundaryAvailability == .fixtureReviewOnly {
                    Button("Review Local Revocation Fixture…") {
                        showsRevocationConfirmation = true
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity, minHeight: 44)
                } else {
                    Text(
                        "Manage Community access on the official website. "
                            + "Removing the local credential does not revoke access elsewhere."
                    )
                        .font(.subheadline)
                }
            }
            authorizationCard
        case .expired:
            invalidSessionContent(
                title: "Community Authorization Expired",
                message: "The stored authorization was reported as expired. Account actions remain unavailable."
            )
        case .revoked:
            invalidSessionContent(
                title: "Community Authorization Revoked",
                message: "The stored authorization was reported as revoked. Public browsing remains available."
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
                message: "The secure session store could not be read. Reading a stored credential does not verify Community authorization.",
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

    @ViewBuilder
    private var authorizationCard: some View {
        if viewModel.boundaryAvailability == .fixtureReviewOnly {
            AppCard {
                Text("Local authorization test")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Local fixture review only. These scopes are not granted.")
                    .font(.body)
                ForEach(CommunityAuthorizationScope.allCases, id: \.self) { scope in
                    Label(scope.explanation, systemImage: scope == .read ? "eye" : "square.and.pencil")
                        .font(.subheadline)
                }
                Button("Review Local Authorization Fixture") {
                    showsAuthorizationConfirmation = true
                }
                .appProminentButtonStyle()
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityHint("Reviews a local fixture without granting permission.")
                .accessibilityIdentifier("community-session-authorize")
            }
        }
    }

    private func unavailableBoundaryContent(title: String, message: String) -> some View {
        AppCard {
            Label(title, systemImage: "info.circle")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                viewModel.dismissUnavailableBoundary()
            } label: {
                Text("Back to Session Status")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
        .accessibilityIdentifier("community-session-unavailable")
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
                .foregroundStyle(.primary)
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
            .appProminentButtonStyle()
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityIdentifier("community-session-recovery")
    }
}

struct CommunityReadOnlyParticipationCard: View {
    @Environment(\.isSampleAccount) private var isSampleAccount
    let accessibilityIdentifier: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppCard {
            Label("Read-only Community", systemImage: "text.bubble.fill")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if isSampleAccount {
                Text("These posts and names are fictional. You can read and search them without visiting the forum.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(
                    "Browse public discussions here. Use the official forum website to reply, "
                        + "start discussions, like posts or manage your Community account."
                )
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
                SecureExternalHandoffButton(destination: .community)
                Text("Opens the official forum home page at community.wanikani.com.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

import SwiftUI

/// Presents bootstrap recovery without deciding cache eligibility. The caller must
/// pass a presentation derived from the already-evaluated root policy and retain
/// the policy guard immediately before transitioning into cached mode.
@MainActor
struct CachedContinuationRecoveryView: View {
    let syncFailureMessage: String
    let presentation: CachedContinuationRecoveryPresentation?
    let onRetrySync: @MainActor () -> Void
    let onContinueWithCachedData: (@MainActor () -> Void)?
    let onSignOut: @MainActor () -> Void

    var librarySyncDate: Date? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppCard {
            Label("Sync unavailable", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(AppTheme.errorText(for: colorScheme))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("authentication-sync-failure-title")

            Text(syncFailureMessage)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("authentication-sync-failure-message")

            AppPrimaryButton(title: "Retry Sync", action: onRetrySync)
                .accessibilityHint("Retries the account synchronization.")
                .accessibilityIdentifier("authentication-sync-retry")
        }

        if let presentation, let onContinueWithCachedData {
            if let librarySyncDate {
                AppCard {
                    Label("Read-only library", systemImage: "books.vertical")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text("Last synced \(librarySyncDate.formatted(date: .abbreviated, time: .shortened))")
                        .font(.subheadline)
                        .accessibilityIdentifier("offline-library-last-sync")
                    Text("Search saved definitions. Reconnect for lessons and reviews.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: onContinueWithCachedData) {
                        Text("Browse Saved Definitions")
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityIdentifier("offline-library-open")
                }
            } else {
                cachedData(presentation, action: onContinueWithCachedData)
            }
        }

        AppCard {
            ConfirmedSignOutButton(
                accessibilityIdentifier: "authentication-sync-sign-out",
                onConfirm: onSignOut
            )
            .buttonStyle(.bordered)
            .accessibilityHint("Asks before signing out and clearing account data on this device.")
        }
    }

    @ViewBuilder
    private func cachedData(
        _ presentation: CachedContinuationRecoveryPresentation, action: @escaping @MainActor () -> Void
    ) -> some View {
        AppSectionTitle(icon: "externaldrive.fill", text: "Cached Data")
        AppCard {
            Label(
                presentation.availabilityTitle,
                systemImage: presentation.availabilitySymbol
            )
            .font(.headline)
            .foregroundStyle(
                presentation.isEligible
                    ? AppTheme.successText(for: colorScheme)
                    : AppTheme.errorText(for: colorScheme)
            )
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("authentication-cached-availability")

            Text(presentation.freshness)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("authentication-cached-freshness")

            if let unavailableReason = presentation.unavailableReason {
                Text(unavailableReason)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.errorText(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("authentication-cached-unavailable-reason")
            }

            ForEach(presentation.limitations, id: \.self) { limitation in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "info.circle")
                        .accessibilityHidden(true)
                    Text(limitation)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityElement(children: .combine)
            }

            AppPrimaryButton(
                title: "Continue with Cached Data",
                action: action
            )
            .disabled(!presentation.isEligible)
            .accessibilityHint(presentation.continueAccessibilityHint)
            .accessibilityIdentifier("authentication-cached-continue")
        }
    }
}
